# Chapter 5 — Testing Database & Model Code

## Core Idea

A PML test that touches the CDB is running inside a live, transactional production database. Two things follow, and they dominate everything else in this chapter:

1. **Isolation is your job.** PML Unit gives you a fresh object, not a fresh database. Nothing rolls back automatically.
2. **The current element is ambient state.** `!!CE` is whatever the user last clicked. A test that reads it passes on your machine, in that module, with that selection, and fails everywhere else.

The rest is mechanics: how to make a scratch element, how to clean it up, which queries are safe to run from a test, and which parts of model code cannot be tested at all.

## Frameworks Introduced

### Database writes — `UNDOABLE` groups, it does not revert

The delivered PMLLIB wraps destructive operations in an `UNDOABLE` object (213 construction sites across `.pmlobj`/`.pmlfrm`), which registers a named step the user can reverse with the product's Undo command:

```pml
!undo = object UNDOABLE()
!undo.description('Deleted element "' & !!ce.namn & '"')
!undo.undoAction(|call !!deleteUndoActions()|)
!undo.redoAction(|call !!deleteUndoActions()|)
!undo.add()
-- ... do the destructive work ...
!undo.endUndoable()
```

Read from `aba/Functions/deletece.pmlfnc` (the `object UNDOABLE()` … `.add()` … `.endUndoable()` block) and `deletemembers.pmlfnc`, `deleteselection.pmlfnc`, `equiconn.pmlfnc` — the same five-line shape appears in each.

**Important correction to the obvious assumption**: `UNDOABLE` groups a change into one reversible *step for the user's Undo command*, but it exposes **no programmatic revert** — there is no `.undo()` method on it. So an `UNDOABLE` in a test does not roll your test back; it only means a human can undo the whole step afterwards.

A test therefore has to clean up by doing the inverse operation itself, and the `UNDOABLE` is for the benefit of whoever is sitting in front of the session:

```pml
define method .testDeleteDetachesMembers(!assert is PmlAssert)

    !zone = !this.createScratchZone()
    !assert.isUnset(!zone.badRef(), 'scratch zone should exist')

    !undo = object UNDOABLE()
    !undo.description('PML Unit: test-scoped delete')
    !undo.add()

    !zone.delete()

    !assert.isTrue(!zone.badRef(), 'deleted element should be a bad reference')

    !undo.endUndoable()
    -- the inverse operation is ours to perform: tearDown() sweeps /<scratchName>

endmethod
```

The ordering matters: open `.add()` immediately before the mutating call, so the user's undo step contains exactly one change and nothing else.

For read-only assertions `UNDOABLE` is unnecessary — open one only when the test writes. An empty undoable is itself a visible step in the user's undo history, which is noise in somebody else's session.

**Do not confuse this with PML 1 `MARK` / `UNDO` command words.** Those are command-line transaction verbs aimed at macros, not a PML 2 API surface; the PML 2 idiom that survives in delivered code is `UNDOABLE`, and it is not a substitute for a real rollback. If you genuinely need to reverse something programmatically, do the inverse operation (delete what you created, restore the old value) — do not invent transaction syntax.

### Scratch elements: create under a known owner, delete in `tearDown`

```pml
define method .createScratchZone() is DBREF

    -- create under WORLD (/), never under !!CE: the CE may be a NOZZ,
    -- which is not a legal owner for a ZONE
    !name = '*PU' & !this.stamp()
    !cmd  = 'NEW ZONE /' & !name & ' OWNER /*'
    $!cmd
    handle ANY
        return object DBREF()
    endhandle

    return object DBREF('/' & !name)

endmethod
```

`$!cmd` on its own line **executes the string as a command** — this is the delivered idiom for building a command dynamically (e.g. `aba/Functions/abadradefaults.pmlfnc` L35, `$!command` followed by a trailing trap). Note the ordering: the command is the whole expression `$!cmd`, so the `handle` that follows guards it — not the string assignment above it.

Two rules that keep this safe:

- **Create under a stable owner** (`/*`), never under `!!CE` — the CE is ambient and may be a member that legally cannot own the type you want.
- **Name scratch elements with a recognisable prefix** (`*PU`, for "PML Unit") so a failed cleanup run is findable and sweepable rather than silently polluting the model.

`tearDown` then removes everything the prefix owns:

```pml
define method .tearDown()

    !scratch = object DBREF('/' & !this.scratchName)
    if (!scratch.badRef().not()) then
        !scratch.delete()
        handle ANY
        endhandle
    endif

endmethod
```

The trailing `handle ANY / endhandle` with nothing inside is deliberate: cleanup must never raise on the failure path, or the real failure is replaced by a cleanup failure ([ch04](ch04-diagnostics-and-failure-triage.md)).

### The `!!CE` traps

`!!CE` is session-global ambient state. In a test:

| Do not | Do |
|---|---|
| read `!!CE` to get "the element under test" | create the element yourself, hold it in a member |
| assume `!!CE` is a `ZONE` because your test ran in the Zones module | assert the type first, or pass the element explicitly |
| write `!!CE.attribute = ...` and assert afterwards | write to your own DBREF, assert on it |
| use the single-bang `!ce` while meaning the global | use `!!CE`, or snapshot once: `!ce = !!CE` |

The last row is the single-bang arity defect: `!ce` is an **unset local**, so `!ce.type` returns nothing rather than the current element's type. The gate flags bare single-bang reads (W006) precisely because they make a test pass for a bogus reason.

```pml
-- WRONG: !ce is an unset local; this asserts on nothing
define method .testCurrentIsZone(!assert is PmlAssert)
    !assert.equal(!ce.type, 'ZONE')
endmethod

-- RIGHT: snapshot the global deliberately, and assert on the snapshot's set-ness first
define method .testCurrentIsZone(!assert is PmlAssert)
    !ce = !!CE
    !assert.isUnset(!ce, 'no current element')
    !assert.equal(!ce.type, 'ZONE', 'expected a ZONE current element, got ' & !ce.type)
endmethod
```

Even the right-hand version only makes sense in an *interactive* sanity suite. For regression tests, pass the element in:

```pml
define method .testOwnerOfReturnsSite(!assert is PmlAssert)
    !zone = !this.createScratchZone()
    !assert.equal(!zone.owner().type, 'WORLD', 'scratch zone owns under /*')
endmethod
```

### What is safe to query in a test

| Query | Safe in a test? | Note |
|---|---|---|
| `!ref.badRef()`, `.unset()` | yes | pure, no DB round-trip |
| `!ref.type`, `.name`, `.refno` | yes | element metadata |
| `!ref.attribute('BORE')` / `!ref.:BORE` | yes | may raise on a type without that attribute — trap it |
| `!ref.owner`, `.members()` | yes | `owner` gives the parent element, `members()` the children |
| pseudo-attributes (`POS WRT`, `BBOX`, `CUTL`) | yes, but slow | engine-evaluated; avoid in tight loops |
| `object COLLECTION()` with filter | yes | prefer scoped, filtered queries; an unfiltered full-DB scan is a test that hangs |
| `NEW` / `.delete()` / attribute writes | only inside an `UNDOABLE` | mutates the live model |

**COLLECTION discipline** — always scope and bound:

```pml
!coll = object COLLECTION()
!coll.type('ZONE')
!coll.scope(object DBREF('/*'))
!expr = object EXPRESSION(|NAME match '*PU*'|)
!coll.filter(!expr)
!hits = !coll.results()
!assert.equal(!hits.size(), 1, 'exactly one scratch zone should exist')
```

### Catalogue vs design vs draft

The three database roots behave differently under test:

- **Design (`/`)** — elements you can create and delete; isolate with `UNDOABLE` + a scratch prefix.
- **Catalogue (`/CAT`)** — shared reference data. Never create or delete from a test; a component created in a catalogue pollutes every project that reads it. Test read-only lookups, or build an in-memory fake of the spec tables you need.
- **Draft (`/DRA`)** — drawings are heavyweight and open in an SDI window. Do not open drawings from a unit test; extract the geometry/naming logic into a function and test that.

### Modules and the "wrong module" failure

Most PML functions only exist inside their module's context (`DESIGN`, `DRAFT`, `OUTFITTING`, `PARAGON`). A test that calls `!!appPFDwg.something()` outside the pipe-fabrication module gets `(2,779) Method not found`, not a meaningful failure. So:

- Keep unit tests to code that is **module-independent** (pure functions, string/collection handling, UDO logic).
- For module-bound code, test the extracted part, or document the required module at the top of the test file:

```pml
-- Preconditions: run in the DESIGN module with a project open.
-- Non-DESIGN sessions will fail with (2,779); this is expected, not a bug.
define object DesignZoneTest
endobject
```

## Key Concepts

- **Fresh object, dirty database**: isolation is explicit.
- **`UNDOABLE`** groups a change into one user-visible undo step; it is not a rollback and has no `.undo()`.
- **Scratch prefix + stable owner** makes cleanup findable and safe.
- **`!!CE` is ambient**: pass elements in, never inherit them.
- **Catalogue is read-only from tests**; drafts are out of scope.
- **Module context** limits which code is even callable.

## Mental Models

- **A PML test is an assertion in the middle of live data.** Everything you create, you must also destroy — including on the "it failed halfway" path.
- **`!!CE` is the mouse cursor, not a parameter.** Treat reading it in a test the way you would treat reading the OS clipboard in a unit test.
- **Test the seam, not the engine.** DB access is the engine; the seam is where you can inject a value.

## Anti-patterns

- **Creating elements under `!!CE`.** Works in one module, fails in the next, leaves orphans in a third.
- **Relying on the user's undo to clean up.** The user will not click it. Clean up in `tearDown`.
- **Assertions that need an alert to have been shown.** Alerts are not observable ([ch02](ch02-assertions-and-pmlassert.md)).
- **Unbounded `COLLECTION` queries.** A full-database scan from a test can take minutes and will be blamed on the framework.
- **Writing to the catalogue** to set up a fixture. Pollutes every project on the machine.
- **`!ce` (single bang) meaning the current element.** Silent, and the gate flags it.
- **Assuming `UNDOABLE` reverts your test.** It does not; the inverse operation is yours to write.
- **Depending on which module the runner is open in** without documenting it.

## Code Examples

**Full isolated test case** with scratch lifecycle:

```pml
define object ZoneHierarchyTest
    member .scratchName is STRING
endobject

-- A run-unique suffix keeps back-to-back runs from colliding. DATETIME is a
-- built-in object; do not depend on a module-specific stamp function.
define method .stamp() is STRING
    !now = object DATETIME()
    return !now.date().string() & !now.month().string() & !now.year().string()
endmethod

define method .setup()
    !this.scratchName = '*PU' & !this.stamp()
endmethod

define method .tearDown()
    !scratch = object DBREF('/' & !this.scratchName)
    if (!scratch.badRef().not()) then
        !scratch.delete()
        handle ANY
        endhandle
    endif
    !this.scratchName = ''
endmethod

define method .testZoneOwnsUnderWorld(!assert is PmlAssert)

    !undo = object UNDOABLE()
    !undo.description('PML Unit scratch zone')
    !undo.add()

    !cmd = 'NEW ZONE /' & !this.scratchName & ' OWNER /*'
    $!cmd
    handle ANY
        !assert.fail('could not create scratch zone /' & !this.scratchName)
    endhandle

    !zone = object DBREF('/' & !this.scratchName)
    !assert.isUnset(!zone.badRef(), 'scratch zone should have been created')

    !assert.equal(!zone.owner.type, 'WORLD', 'a top-level zone owns under /*')
    !assert.equal(!zone.name, !this.scratchName, 'name round-trips')

    !undo.endUndoable()

endmethod
```

**Asserting a hierarchy read without mutating anything**:

```pml
define method .testCeHierarchyIsReadable(!assert is PmlAssert)

    !ce = !!CE
    !assert.isUnset(!ce, 'select a site or zone first')
    !assert.isUnset(!ce.badRef(), 'current element must be a live reference')

    !owner = !ce.owner
    !assert.isSet(!owner, 'owner should be set for a non-root element')
    !assert.equal(!owner.type, 'WORLD', 'a top-level zone owns under WORLD')

endmethod
```

`!ce.owner` is a property (no parentheses) returning a `DBREF`; `.members()` is the child side, returning an `ARRAY` of `DBREF`. Both are pure reads and safe in a test — unlike `memberArray()`, which does not exist.

**Bounded collection query inside a test**:

```pml
define method .testOnlyOneScratchZone(!assert is PmlAssert)

    !coll = object COLLECTION()
    !coll.type('ZONE')
    !coll.scope(object DBREF('/*'))
    !coll.filter(object EXPRESSION('NAME match |*PU*|'))
    !hits = !coll.results()

    !assert.lessThanOrEqual(!hits.size(), 1, 'leftover scratch zones: ' & !hits.size().string())

endmethod
```

`EXPRESSION` takes either a `|...|` literal or a quoted string; the delivered code mixes both (`equipenmodify.pmlfnc` uses `|PURP of OWNER eq 'HOLE' ...|`, `cblautoname.pmlfnc` uses `'NAME neq FULLNAME'`). Prefer the quoted form when the expression contains a `|`, and keep string literals inside it single-quoted.

## Reference Tables

| Need | Mechanism | Notes |
|---|---|---|
| group a change for the user's undo | `object UNDOABLE()` + `.add()` / `.endUndoable()` | no programmatic revert |
| create element | command form `NEW <TYPE> /<name> OWNER <ref>` via `$!cmd` | keep it portable |
| delete own element | `!ref.delete()` | wrap in `handle` in `tearDown` |
| find leftovers | `COLLECTION` + `EXPRESSION('NAME match ...')` | always scope |
| current element | `!!CE` (double bang) | snapshot once if used repeatedly |
| element metadata | `.type`, `.name`, `.refno` | pure reads |
| parent element | `.owner` (property) | returns a `DBREF` |
| child elements | `.members()` | returns an `ARRAY` of `DBREF` |
| dead reference test | `.badRef()` | 101 uses in delivered code |
| attribute read | `!ref.:BORE` / `!ref.attribute('BORE')` | may raise — trap |
| catalogue data | read-only assertions | never create/delete |
| drawing geometry | extract the function, test it | do not open drawings |

| Database root | Create in test? | Why |
|---|---|---|
| `/` (Design) | yes, with scratch prefix + `tearDown` sweep | isolated, deletable |
| `/CAT` (Catalogue) | no | shared by every project |
| `/DRA` (Draft) | no | SDI window, heavyweight |
| `/DICT` (Dictionary) | no | breaks the model's schema |

## Key Takeaways

1. PML Unit isolates objects, not the database — scratch prefix + `tearDown` sweep is the whole strategy.
2. `UNDOABLE` groups a change for the user's Undo command; it does not revert anything for you.
3. `!!CE` is ambient user state; pass elements in, never inherit them.
4. Single-bang `!ce` is an unset local — the classic false-green.
5. `COLLECTION` queries must be scoped and filtered or the suite hangs.
6. Catalogue and draft are read-only / out of scope.
7. Module-bound code needs its pure part extracted before it is testable.

## Connects To

- **Ch 2**: the assertions used here; `.isSet`/`.isUnset` on DBREFs.
- **Ch 4**: non-`(196,1)` error codes coming out of the CDB.
- **Ch 6**: naming and layout for DB-heavy suites.
- **`aveva-dev-pml` ch13**: `COLLECTION` and `EXPRESSION` in full.
- **`aveva-data-model`**: element legal-owner/legal-member rules — the reason "create under `!!CE`" fails.

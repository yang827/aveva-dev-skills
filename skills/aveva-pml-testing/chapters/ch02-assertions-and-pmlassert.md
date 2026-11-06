# Chapter 2 — Assertions & `PmlAssert`

## Core Idea

`PmlAssert` has exactly eleven assertion methods, and every one of them is a thin wrapper that turns a PML comparison operator into a raise. There is no matcher library, no custom-message formatting, no soft-assert accumulation. What you get is: compare, and if the comparison is false, raise `(196,1)` with your message. Knowing the exact operator behind each method is what tells you whether a surprise red is the code's fault or the assertion's fault.

## Frameworks Introduced

### The complete surface

| Method | Underlying test | Notes |
|---|---|---|
| `.equal(!l, !r)` | `!l eq !r` | type-strict; mismatched types **raise** `(2,779)`, not fail |
| `.notEqual(!l, !r)` | `!l ne !r` | same type strictness |
| `.lessThan(!l, !r)` | `!l lt !r` | numbers, strings, dates |
| `.lessThanOrEqual(!l, !r)` | `!l le !r` | |
| `.greaterThanOrEqual(!l, !r)` | `!l ge !r` | |
| `.greaterThan(!l, !r)` | `!l gt !r` | |
| `.isSet(!v)` | `!v.set()` | "has a value": an empty STRING is *set* |
| `.isUnset(!v)` | `!v.unset()` | unassigned object/DBREF/ARRAY, `object STRING()` |
| `.isTrue(!v)` | `!v` is exactly `true` | unset BOOLEAN is not false |
| `.isFalse(!v)` | `!v` is exactly `false` | unset BOOLEAN is not false either |
| `.instanceOf(!o, 'TYPE')` | `!o.objectType() eq 'TYPE'` | UPPERCASE |
| `.fail([!msg])` | always raises | default message `'Test Failed.'` |

Each has a message overload — the message is the **last** parameter and must be a `STRING`: `.equal(!l, !r, !msg)`, `.isTrue(!v, !msg)`, `.instanceOf(!o, !type, !msg)`, `.fail(!msg)`.

### How a failure is raised

`.fail(!message)` is:

```pml
define method .fail(!message is String)
    !!messageFile.error(196, 1, !message)
endmethod
```

So every failed assertion is an **error 196, column 1**, with your message as the error text. That single fact drives everything in [ch04](ch04-diagnostics-and-failure-triage.md): the message you pass is the only thing that will appear in the runner's detail pane, so a bare `!assert.equal(!a, !b)` fails with `Equality check failed.` and no values.

### Testing that something raises

Two shapes. Use the two-argument `.fail()`-style trap for "this must raise":

```pml
define method .testDivideByZeroRaises(!assert is PmlAssert)

    !value = 1 / 0
    handle (196, 1)
        !assert.isTrue(true, 'division by zero raised as documented')
    elsehandle NONE
        !assert.fail('division by zero should have raised')
    endhandle

endmethod
```

`handle` **post-attaches** to the preceding statement — it does not wrap a block. The raise must happen on the line immediately before `handle`, with nothing in between. Everything between `handle` and `endhandle` is *recovery code* that runs only on failure, which is why the `elsehandle NONE` branch (runs on success) is where you put "expected a raise, got none".

The narrow code `(196, 1)` is deliberate: it matches an assertion failure or a `messageFile.error`, and will not mask an unrelated `(2,779)` method-not-found. When you do not know the exact code, `handle ANY` is acceptable for a first pass but hides real errors — tighten it.

**Asserting on a raise you *caused* through production code** is the more valuable form:

```pml
define method .testParseRejectsMissingBore(!assert is PmlAssert)

    !parser = object PIPESPECPARSER()
    !result = !parser.parse('BORE')
    -- the parser reports through its own error code, not a raise
    !assert.isUnset(!result, 'a malformed spec must yield an unset result')
    !assert.equal(!!error.text, 'Expected a value after BORE', 'parser diagnostic text')

endmethod
```

Note `!!error.text` — the session error object survives the trap long enough to be read, which is exactly how upstream's own `PmlTestRunner.marshalError()` harvests it.

### The four comparison traps

**1. `eq` is type-strict and raises across types.**

```pml
!assert.equal(0, '0')          -- raises (2,779), does NOT fail cleanly
!assert.equal(0, object REAL('0'))   -- passes
```

Upstream's own `pmlasserttest.pmlobj` pins this behaviour down with explicit `handle (2,779)` traps and a comment explaining the intent: it *should* raise, because silently comparing `0` to `'0'` would hide a type bug. Do not "fix" such a test by coercing — the raise is the contract.

**2. `REAL` equality is exact.** `0.1 + 0.2 eq 0.3` is `false`. Two safe patterns:

```pml
-- (a) bracket the value: states the tolerance explicitly, works for anything
--     derived from pi, trigonometry or unit conversion
!assert.greaterThan(!actual, 3.1415, 'volume lower bound')
!assert.lessThan(!actual, 3.1420, 'volume upper bound')

-- (b) compare formatted strings — only when the number is exactly
--     representable in binary, e.g. 12.5 rather than pi
!fmt = object FORMAT()
!fmt.dp = 2
!assert.equal(12.5.string(!fmt), '12.50', 'two decimal places, no rounding drift')
```

`(a)` is the default habit. `(b)` is deterministic only for values with an exact binary form; applied to a computed value it can flake as the last digit shifts, so treat it as a formatting test rather than a numeric one.

**3. Empty STRING is set, not unset.**

```pml
!assert.isSet('')              -- PASSES: an empty string has a value
!assert.isUnset('')            -- FAILS
!assert.isUnset(object STRING())   -- passes: constructed-but-unassigned
```

So "no value" is `object STRING()` (or an unassigned variable), and "empty value" is `''`. Assert which one the code under test actually promises; conflating them is the most common wrong-pass in PML tests.

**4. Unset BOOLEAN is neither true nor false.**

```pml
!flag = object BOOLEAN()
!assert.isTrue(!flag)     -- fails
!assert.isFalse(!flag)    -- also fails
```

Both fail, which is correct: the value is not a decidable boolean. But note `if (!flag) then` takes the **false** branch for the same value, so a production `if` and an assertion disagree about unset. When the distinction matters, assert `.isUnset(!flag)` explicitly.

### `.instanceOf` and the object-type mangling

`objectType()` returns the object name upper-cased:

| Declared | `.objectType()` |
|---|---|
| `define object VesselData` | `VESSELDATA` |
| `define object VesselDataTest` | `VESSELDATATEST` |
| built-in `object REAL()` | `REAL` |
| `NULREF` | `DBREF` |

```pml
!assert.instanceOf(!this.vessel, 'VESSELDATA')
!assert.instanceOf(3, 'REAL')
!assert.instanceOf(NULREF, 'DBREF')
```

Passing the source spelling (`'VesselData'`) fails. There is no normalisation anywhere in the chain.

## Key Concepts

- **Assertions raise, they do not return.** One failure ends the test method; later assertions in the same method never run.
- **Error code `(196,1)`** is the assertion-failure code; `(2,779)` is method-not-found and usually a type bug.
- **Message is the only context** that reaches the UI — pass it, always.
- **`handle` post-attaches** to the preceding statement; the recovery block runs only on error.
- **`!!error.text`** is readable inside the trap.

## Mental Models

- **One assertion, one claim.** A test that makes six assertions reports only the first failure. If six facts matter independently, that is six tests.
- **The message is the failure report.** Write it as the sentence you want to read at 2 a.m.: include the expected value, the actual value, and what the input was.
- **Types are part of the contract.** A `.equal` that raises on mismatched types is telling you the code under test returned the wrong type — treat the raise as a finding, not an annoyance.

## Anti-patterns

- **Assertion without a message.** `!assert.equal(!result, 5)` → `Equality check failed.` and nothing else. You will add print statements to find the actual value. Pass `'BORE should be 5 for spec A1-S-2'`.
- **Asserting the production formula against itself.** `!assert.equal(!vessel.cylinderVolume(), 3.14159 * r * r * h)` only proves determinism. Use a hand-computed literal or a bracketing range.
- **`.equal` on two REALs.** Intermittent red. Use a range or a formatted string.
- **Soft-assert chains.** Six assertions in one test hide five failures. Split.
- **`handle ANY` around an assertion.** It swallows the assertion's own `(196,1)` and the test goes green while asserting nothing.
- **Asserting on alerts.** `!!alert` shows a dialog; it leaves nothing a test can read. Have the code return a flag.
- **`.instanceOf(!obj, 'VesselData')`.** Always uppercase.
- **Testing that an assertion passes.** `!assert.isTrue(true)` proves nothing. The upstream suite does this only to prove *the assertion* works — that is framework self-testing, not application testing.

## Code Examples

**Weak → strong rewrite**. The original test passes for the wrong reasons:

```pml
-- WEAK: proves the call does not raise, nothing more
define method .testAddNozzle(!assert is PmlAssert)
    !this.vessel.addNozzle(object DBREF('/*'))
    !assert.isTrue(true)
endmethod
```

```pml
-- STRONG: states the precondition, the action, and the observable delta
define method .testAddNozzleStoresRef(!assert is PmlAssert)

    !assert.equal(!this.vessel.nozzleRefs.size(), 0, 'precondition: empty nozzle list')

    !stored = !this.vessel.addNozzle(object DBREF('/*'))

    !assert.isTrue(!stored, 'a valid DBREF must be accepted')
    !assert.equal(!this.vessel.nozzleRefs.size(), 1, 'exactly one nozzle stored')

endmethod
```
**Failure path with a narrowed trap**:

```pml
define method .testRejectsUnsetRef(!assert is PmlAssert)

    !stored = !this.vessel.addNozzle(object DBREF())

    !assert.isFalse(!stored, 'an unset DBREF must be rejected')
    !assert.equal(!this.vessel.nozzleRefs.size(), 0, 'nothing may be stored')

endmethod
```

**Proving a guard raises rather than returns**, with the trap ordered correctly:

```pml
define method .testSpecWriteRejectsBadAttribute(!assert is PmlAssert)

    !elem = object DBREF('/*')
    !elem.:NO_SUCH_ATTR = 'not-a-number'
    handle (196, 1)
        !assert.isTrue(true, 'invalid attribute value raised as documented')
    elsehandle NONE
        !assert.fail('invalid attribute value should have raised')
    endhandle

endmethod
```

Note `object DBREF('/*')` rather than a bare `!!ce`: the test supplies its own target instead of inheriting whatever the user has selected ([ch05](ch05-testing-database-and-model-code.md)).

**Reading the session error text** after a trapped failure. Use `.matchWild('*...*')` for substring checks — PML `STRING` has no `.contains()`, and `.find()` is the ARRAY search, not a string search:

```pml
define method .testErrorMessageMentionsAttribute(!assert is PmlAssert)

    !elem = object DBREF('/*')
    !elem.:NO_SUCH_ATTR = 1
    handle ANY
        -- substring test on a STRING is matchWild, with explicit wildcards
        !assert.isTrue(!!error.text.matchWild('*NO_SUCH_ATTR*'), 'diagnostic should name the attribute')
    elsehandle NONE
        !assert.fail('writing an unknown attribute should have raised')
    endhandle

endmethod
```

## Reference Tables

| You want to assert | Method | Watch out |
|---|---|---|
| two values are equal | `.equal` | types must match exactly |
| two values differ | `.notEqual` | types must match exactly |
| ordering | `.lessThan` … `.greaterThan` | works on STRING too (lexicographic) |
| a value was returned | `.isSet` | `''` counts as set |
| a value was not returned | `.isUnset` | `object STRING()` / unassigned |
| a boolean is true | `.isTrue` | unset BOOLEAN fails both ways |
| a boolean is false | `.isFalse` | same |
| the returned type | `.instanceOf` | UPPERCASE name |
| this cannot happen | `.fail('reason')` | also used in `elsehandle NONE` branches |

| Message idiom | Example |
|---|---|
| expectation + input | `'formatted volume for d=2 h=1 should be 3.1416'` |
| precondition | `'precondition: nozzle list starts empty'` |
| guard intent | `'an unset DBREF must be rejected'` |
| unreachable branch | `'invalid attribute should have raised'` |

## Key Takeaways

1. Eleven methods, all wrappers over PML operators; a failure is `(196,1)` via `!!messageFile.error`.
2. `eq` is type-strict — cross-type comparison raises `(2,779)` on purpose.
3. REAL equality is exact; compare formatted strings or bracket a range.
4. `''` is set; `object STRING()` is unset; unset BOOLEAN is neither true nor false.
5. `.instanceOf` needs the UPPERCASE object name.
6. Always pass a message — it is the entire failure report.
7. To test a raise, put the risk on the line *before* `handle`, and use `elsehandle NONE` to catch the "did not raise" case.

## Connects To

- **Ch 1**: whether these tests are discovered at all.
- **Ch 4**: turning `(196,1)` and `!!error.*` into a readable failure.
- **Ch 5**: asserting on DB-backed behaviour without corrupting the model.
- **`aveva-dev-pml` ch04**: post-attached `handle` semantics in full.

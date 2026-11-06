# Patterns — seven reusable shapes for PML test suites

Each pattern answers "what do I do when…" with code, and names the failure it prevents. They are ordered by how often they come up.

---

## 1. Testable seam — extract the pure part

**Problem**: the function you want to test does a DB lookup, then a calculation, then writes an attribute. You cannot assert on it without a database and a valid element.

**Pattern**: split it into a pure function (values in, value out) and a thin DB wrapper. Test the pure function exhaustively; test the wrapper's happy path only.

```pml
-- pure: no DBREF, no !!CE, no alert
define function !!cylinderVolumeMm3(!diameter is REAL, !height is REAL) is REAL
    !radius = !diameter / 2.0
    return 3.14159265358979 * !radius * !radius * !height
endfunction

-- thin wrapper: the only part that needs a database
define method .volumeOf(!nozzle is DBREF) is REAL
    return !!cylinderVolumeMm3(!nozzle.:BORE, !nozzle.:HEIGHT)
endmethod
```

```pml
define method .testCylinderVolumeKnownPair(!assert is PmlAssert)
    -- d=2, h=1 -> r=1 -> pi
    !volume = !!cylinderVolumeMm3(2.0, 1.0)
    !assert.greaterThan(!volume, 3.1415, 'r=1 h=1 should be just above pi')
    !assert.lessThan(!volume, 3.1420, 'r=1 h=1 should be just below pi')
endmethod
```

**Prevents**: an untestable codebase where every assertion needs a project database, and the tests that do exist depend on whatever the user left selected.

---

## 2. Flag-returning guard

**Problem**: the guard calls `!!alert.warning(...)` and returns nothing. The alert is invisible to a test, so the guard cannot be asserted — only "it did not crash".

**Pattern**: return a status value, alert at the call site. The guard becomes assertable and the UI behaviour is unchanged.

```pml
-- before: untestable
define method .addNozzle(!nozzle is DBREF)
    if (!nozzle.badRef()) then
        !!alert.warning('Invalid nozzle reference.')
        return
    endif
    !this.nozzleRefs.append(!nozzle)
endmethod

-- after: assertable
define method .addNozzle(!nozzle is DBREF) is BOOLEAN
    if (!nozzle.unset() or !nozzle.badRef()) then
        return false
    endif
    !this.nozzleRefs.append(!nozzle)
    return true
endmethod
```

```pml
define method .testAddNozzleRejectsBadRef(!assert is PmlAssert)
    !stored = !this.vessel.addNozzle(object DBREF())
    !assert.isFalse(!stored, 'unset DBREF must be rejected')
    !assert.equal(!this.vessel.nozzleRefs.size(), 0, 'nothing stored')
endmethod
```

The alert (if still wanted) belongs in the caller: `if (!vessel.addNozzle(!n).not()) then !!alert.warning(...) endif`.

**Prevents**: guards that are only "tested" by a human noticing the dialog during a demo.

---

## 3. Scratch-prefix fixture

**Problem**: the test creates elements, the test fails halfway, the elements stay, and the next run asserts against a polluted database.

**Pattern**: every scratch element carries a known prefix, is created under a stable owner, and is swept in `tearDown` regardless of outcome.

```pml
define object ZoneHierarchyTest
    member .scratchName is STRING
endobject

-- A run-unique suffix keeps parallel/back-to-back runs from colliding.
-- DATETIME is a built-in; do not depend on a module-specific stamp function.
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
```

The empty `handle ANY / endhandle` around the delete is intentional: a cleanup failure must never replace the real failure.

**Prevents**: order-dependent suites, orphan elements, "works on my machine".

---

## 4. Transaction wrapper

**Problem**: the code under test writes to the database, and if the test fails halfway the model is left in a broken state that the *user's* next action inherits.

**Pattern**: open an `UNDOABLE` immediately before the mutating call and close it right after, so the whole change is one reversible step for the session's Undo command; then have `tearDown` perform the inverse operation. `UNDOABLE` itself has **no** `.undo()` — it groups changes, it does not revert them.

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
    -- cleanup is tearDown's job: it sweeps /<scratchName>

endmethod
```

The empty `handle ANY / endhandle` around the delete in `tearDown` is intentional: cleanup must never raise, or it replaces the real failure.

**Prevents**: a test that leaves the model in the state it was written to prove is wrong, and a user who cannot tell their own work apart from test residue.

---

## 5. Expected-raise sandwich

**Problem**: you need to assert that bad input raises, without either swallowing every error or asserting nothing.

**Pattern**: risky line, `handle` with the **specific** code, `elsehandle NONE` to catch "did not raise".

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

Narrow the code whenever you can. `handle ANY` is acceptable only when the production layer's code is genuinely unstable across versions — and then say so in a `--` comment so the next reader knows it was a choice.

**Prevents**: `handle ANY` sprawl, where every test passes because every error is expected.

---

## 6. Golden-line comparison

**Problem**: report/format/export code produces text, and asserting "it ran" says nothing.

**Pattern**: production returns an `ARRAY` of lines; the golden is read with `FILE.readFile()`; compare counts first, then lines.

```pml
define method .testSpecReportMatchesGolden(!assert is PmlAssert)

    !actual   = !!buildSpecReportLines('A1-S-2')
    !golden   = object FILE(!this.fixturePath('spec-a1-s-2.txt'))
    !expected = !golden.readFile()
    handle ANY
        !assert.fail('golden file missing: spec-a1-s-2.txt')
        return
    endhandle

    -- assert the length first: a truncated report then reports one clear
    -- failure instead of a hundred line diffs
    !assert.equal(!actual.size(), !expected.size(), 'line count drifted: actual ' & !actual.size().string() & ' expected ' & !expected.size().string())

    do !i index !expected
        !assert.equal(!actual[!i], !expected[!i], 'line ' & !i.string() & ' differs')
    enddo

endmethod
```

**Prevents**: indistinguishable diffs (a 2000-line wall), and generators that bless their own broken output.

---

## 7. Helper object for suite-level state

**Problem**: you need to test runner behaviour (did `setup` run? did an error marshal?) but that state has to live somewhere a test can read.

**Pattern**: a sibling `.pmlobj` that is **not** named `*Test`, holding counters and failure switches. Upstream's own `pmltestcyclehelper.pmlobj` is exactly this.

```pml
-- File: cyclehelper.pmlobj  (no "Test" suffix → never discovered as a case)
define object CycleHelper
endobject

define method .CycleHelper()
    !!helperConstructorCount = 0
endmethod

define method .setup()
    if (defined(!!helperFailSetup) and !!helperFailSetup) then
        !!helperFailSetup = false
        !this.noSuchMethod()
    endif
    !!helperSetupCount = !!helperSetupCount + 1
endmethod
```

```pml
-- File: cyclehelpertest.pmlobj
define method .testSetupRunsOnce(!assert is PmlAssert)
    !!helperSetupCount = 0
    !result = !this.runHelper(false)
    !assert.equal(!!helperSetupCount, 1, 'setup should run exactly once')
endmethod
```

**Prevents**: tests that assert on "nothing happened" because the state they needed was never observable.

---

## Migration: replacing hand-rolled checks

Existing PML often has ad-hoc validation with `$P` output. The rewrite is mechanical:

| Hand-rolled | Test |
|---|---|
| `if (!x ne 2) then $P FAIL x=$!x endif` | `!assert.equal(!x, 2, 'x should be 2, was ' & !x.string())` |
| `$P TEST 3 START` … `$P TEST 3 PASS` | one `.testXxx` method; the runner reports it |
| `!!failCount = !!failCount + 1` | delete; the runner counts |
| `if (!err.unset()) then $P err $!<err[1]> endif` | `!assert.isTrue(!err.empty(), 'unexpected error: ' & !err[1].string())` |
| `handle ANY` + `$P unexpected` | `handle (196,1) … elsehandle NONE !assert.fail('…')` |

Rewrite one behaviour at a time, run the gate after each file, and keep the old macro until the new test is green in the product for a release — the tests prove behaviour, the macro proves the tests exist.

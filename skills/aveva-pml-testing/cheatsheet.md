# Cheatsheet — PML Unit decisions, smells, and lookups

## "My test is not in the runner" — decision tree

```
Is the file listed in some pml.index under PMLLIB?
├─ no  → add it under a "/dir/" line, then `pml rehash all`
└─ yes → Does the file name end in "test.pmlobj"?
         ├─ no  → rename (ExampleTest.pmlobj), rehash
         └─ yes → Does it contain exactly one `define object` whose name == file base name?
                  ├─ no  → fix; the parser throws and the file is dropped silently (E002)
                  └─ yes → Do all .test* methods take exactly one PmlAssert?
                           ├─ no  → fix arity/type (E003)
                           └─ yes → Any `_` or punctuation in a test name?
                                    ├─ yes → rename; this can fail the whole load (E005)
                                    └─ no  → Is the addin even loaded? (ch03 variables)
```

Fast path: `.\tools\test-pml-tests.ps1 -Path <suite> -Index <suite>\pml.index -Recurse`.

## Which assertion do I want?

| Goal | Use | Not this |
|---|---|---|
| exact equality, same type | `.equal(!a, !b, !msg)` | `.isTrue(!a eq !b)` (loses the message) |
| numeric equality | `.greaterThan`/`.lessThan` bracket, or format to `.string(!fmt)` | `.equal` on two REALs |
| "returned nothing" | `.isUnset(!v)` | `.equal(!v, '')` |
| "returned an empty value" | `.equal(!v, '')` | `.isUnset(!v)` |
| boolean result | `.isTrue` / `.isFalse` | `if` + `.fail` |
| type check | `.instanceOf(!o, 'UPPERCASE')` | `.equal(!o.objectType(), 'VesselData')` |
| uncallable branch | `.fail('reason')` | `return` |
| expected raise | risky line, then `handle (196,1) … elsehandle NONE !assert.fail(…)` | `!assert.isTrue(true)` |

## Smells in a test file

| Smell | Why it matters |
|---|---|
| `.equal(!x, !y)` with no message | failure report is `Equality check failed.` |
| `.equal(0, '0')` | raises `(2,779)`; if that is unintended the test is wrong |
| `.isTrue(true)` | asserts nothing |
| six assertions in one method | five failures invisible |
| `handle ANY` around an assertion | assertion swallowed, test always green |
| `!!CE` read as the element under test | ambient state; passes only in one module |
| `!ce` (single bang) | unset local — silent false green (gate W006) |
| `NEW`/`.delete()` without `UNDOABLE` | mutates the live model irreversibly |
| test order dependency | order is unspecified |
| `$P` debugging left in | noise in the console, no value in CI |

## Error code → first hypothesis

| Code | First hypothesis |
|---|---|
| `(196,1)` | your assertion fired — expectation mismatch |
| `(2,779)` | method/member name wrong, or comparing across types |
| `(61,2)` | invalid PML construct in the `.pmlobj` |
| `(1000,0)` | marapi `import` re-run in a session that already loaded it |
| other `(196,n)` | production code raised — read *its* line, not the test's |

## Lifecycle in one table

| Moment | Runs | Notes |
|---|---|---|
| before each test | `object <TestName>()` | fresh instance, no args |
| then | `.setup()` | only if parsed as a hook; skip assertions here |
| then | `.testXxx(PmlAssert())` | the only place a failure is meaningful |
| after, both paths | `.tearDown()` | must not raise |
| across the suite | `!!globals` | your responsibility to clean |

## Naming

| Element | Rule | Good | Bad |
|---|---|---|---|
| file | `<name>test.pmlobj`, letters+digits | `vesseldataTest.pmlobj` | `Vessel_Data_Test.pmlobj` |
| object | same as file base, CamelCase | `VesselDataTest` | `VesselDataTests` |
| test | `test<Verb><Noun><Condition>` | `testAddNozzleRejectsUnsetRef` | `test_add_nozzle_2` |
| helper object | no `Test` suffix | `SuiteRunner` | `SuiteRunnerTest` (becomes an empty case) |

## Assertion message recipe

```
'<what> for <input> should be <expected> but was <actual>'
```

```pml
!assert.equal(!quantity.string(!fmt), '12.50', 'formatted quantity should be 12.50 but was ' & !quantity.string(!fmt))
```

## "Which layer am I testing?"

```
Pure calculation / string / array logic?
├─ yes → plain unit test, no DB, runs anywhere
└─ no  → Reads or writes CDB?
         ├─ reads → unit test if you can pass a DBREF in; otherwise integration
         └─ writes → integration: UNDOABLE + scratch prefix + tearDown
                    Opens a drawing/form/3D view?
                    └─ yes → out of scope; extract the logic instead
```

## Gate codes at a glance

| Code | Severity | One-line meaning |
|---|---|---|
| E001 | error | illegal test-case name |
| E002 | error | not one `define object`, or name ≠ file |
| E003 | error | `.test*` arity ≠ 1 or type ≠ `PmlAssert` |
| E004 | error | hook has parameters |
| E005 | error | illegal test name (can fail the whole load) |
| E006 | error | index lists a missing file |
| E007 | error | syntax ERROR nodes (`-Parse`) |
| E008 | error | `is ANY` on a member or local (only legal for a parameter/return) |
| E009 | error | `pml.index` has no `/dir/` line — every entry is discarded |
| E010 | error | index entry before the first `/dir/` line |
| E011 | error | suite root not reachable from `PMLLIB` (`-EnvCheck`) |
| E012 | error | comment line in `pml.index` (read as a file name) |
| W001 | warn | `*test.pmlobj` with no tests |
| W002 | warn | untyped parameter |
| W003 | warn | file not in the given index |
| W004 | warn | duplicate test name |
| W005 | warn | `null` token |
| W006 | warn | bare single-bang global read |
| W007 | warn | inline `--` comment |
| W008 | warn | duplicate test-case name |
| W009 | warn | looks like a test case but the name does not end in `test.pmlobj` |
| I002 | info | file name not lowercase |
| I002 | info | file name not lowercase |
| I003 | info | syntax gate not found |

## Thresholds worth remembering

| Thing | Value |
|---|---|
| Assertion failure code | `(196, 1)` |
| Types-mismatch code | `(2,779)` |
| Runner pass signal | `result.empty()` is true |
| Runner failure payload | slot 1 = message |
| Clean parse baseline (delivered PMLLIB) | ≈ 94.02% |
| Gate self-test assertions | 26 |

## Migration: hand-rolled check → assertion

| Before | After |
|---|---|
| `if (!x ne 2) then $P bad value $!x endif` | `!assert.equal(!x, 2, 'x should be 2, was ' & !x.string())` |
| `$P running test 3` | test name carries the meaning; delete the print |
| `if (!result.empty()) then $P failed endif` | `!assert.isTrue(!result.empty(), 'result should be non-empty')` |
| manual pass counter in a `!!global` | one test per case; the runner counts |
| `handle ANY` + swallow | `handle (196,1)` + `elsehandle NONE` + `.fail(...)` |

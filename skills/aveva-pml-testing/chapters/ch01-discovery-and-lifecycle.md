# Chapter 1 — Discovery & Lifecycle

## Core Idea

PML Unit does not scan directories for tests. It reads `pml.index` files, filters them down to `*test.pmlobj`, parses each one with a **line-oriented, whitespace-normalising regex pass**, and then runs whatever survived. Every "my test vanished" bug is a failure at one of those four stages. Knowing the exact stage narrows the fix to one line.

## The discovery pipeline

Four stages, each with its own failure mode:

| Stage | Implementation | What it silently drops |
|---|---|---|
| 1. Index scan | `FileIndex` walks every `<dir>/pml.index` in `PMLLIB` | `.pmlobj` with no index entry |
| 2. Name filter | `path.EndsWith("test.pmlobj", OrdinalIgnoreCase)` | `ExampleTest.pmlobj` is fine; `TestExample.pmlobj` is not |
| 3. File parse | `SimpleTestCaseParser` | any file that makes it throw `ParserException` |
| 4. Test registration | `Test.NameRegex` per method | **not silent** — see below: it can fail the whole load |

Stage 3 failures are genuinely silent: `FileIndexTestCaseProvider.GetTestCases` catches `ParserException` and `FileNotFoundException` and moves on. There is no log line, no partial entry, no placeholder row. The suite just has one fewer test than you wrote.

Stage 4 is worse than silent. An illegal *test* name throws `ArgumentException` from `Test.NameRegex`, and `GetTestCases` catches only `ParserException` / `FileNotFoundException` — so the exception escapes into `TestRunnerControl.LoadTests()` and then into the addin constructor, which logs to `Console.Error` and rethrows. One `.test_bad_name()` can mean **no test runner at all**, not one skipped test. Treat rule 5 below as critical.

## Frameworks Introduced

### The index file format

```
/pml-unit-tests/
pmlasserttest.pmlobj
pmltestcyclehelper.pmlobj
pmltestrunnertest.pmlobj
```

- Lines are trimmed; blank lines skipped.
- A line starting with `/` sets the **base directory** for subsequent file lines, resolved against the directory containing the index file. `/pml-unit-tests/` → `<that dir>/pml-unit-tests`.
- Anything before the first `/dir/` line is **discarded** — a common authoring mistake when copying a list of filenames into a new index.
- File lines are joined to the current base directory. The runner stores them keyed by bare file name (case-insensitive), so a later index in the `PMLLIB` search order overrides an earlier one for the same name.

Both `/` and `\` work in practice, because the parser replaces `/` with the platform separator and Windows `Path.Combine` tolerates the rest. Prefer `/dir/`: it is what upstream ships and it keeps the leading-slash semantics visible.

### Parser reality: what the file parse actually accepts

`SimpleTestCaseParser.Parse` is not a PML parser. It reads **line by line**, collapses all whitespace with `\s+` → single space, trims, and then:

- skips block comments delimited by `$(` and `$)`;
- `define object <rest>` → the test-case name is **everything after position 14**, so trailing spaces or a stray token become part of the name;
- `define method .<signature>` → the name is the text up to `(`, parameters split on `,`, each parameter's type taken as everything after ` is `;
- anything else is ignored.

Three consequences worth internalising:

1. **The signature must fit on one line.** A `.test` method whose parameter list wraps across lines is not recognised.
2. **`(` and `)` must be on the same line**, both present, and `(` before `)`. A default-value-free signature is the only safe form.
3. **Comments are only stripped between `$(` and `$)`.** A `--` comment is *not* skipped by this parser, so a commented-out `define method .testOld(...)` line is still parsed and still registered. Deleting beats commenting out.

That last one is genuinely surprising and is why the gate strips `--` lines before matching: keeping the two implementations aligned on what counts as a method.

### Name rules and why they are strict

- `TestCase.NameRegex = ^[a-z][a-z0-9]*$` (case-insensitive) — file base name.
- `Test.NameRegex = ^[a-z][a-z0-9]*$` (case-insensitive) — each test method name.

Letters and digits only. No `_`, no `$`, no `-`. The rationale is that these names are spliced into PML **dynamic invocation**:

```pml
!testCase = object $!<testCaseName>()
!testCase.$!<testName>(object PmlAssert())
```

`$!<...>` is PML's dynamic-name expansion. A name with punctuation either fails to expand or expands to something that is not a legal identifier, and the error surfaces far from the cause. The regex rejects those names up front — and because the throw happens during the *parse*, before any test runs, the rejection cost is asymmetric:

- a bad **file**/object name (`TestCase.NameRegex`) throws `ArgumentException` from the `TestCase` constructor, inside `Parse`;
- a bad **test** name (`Test.NameRegex`) throws `ArgumentException` from `TestCollection.Add`, also inside `Parse`.

Neither is a `ParserException`, so neither is caught by `GetTestCases` — both reach the addin constructor and can prevent the runner from loading at all. **One invalid name is a suite-level outage, not a single lost test.** That is why the gate rates E001 and E005 as errors while most other findings are warnings.

**Practical naming at scale**: `test<Verb><Noun><Condition>` in lowerCamel, e.g. `.testEqualWithUneqalValues()` (upstream's own spelling, typo included), `.testAddNozzleRejectsUnsetRef()`, `.testErrorInSetUp()`.

### Execution order, precisely

For each registered test method, in the order the runner happens to iterate:

```
!testCase = object <TestName>()       -- default constructor, no arguments
!testCase.setup()                     -- only when .setup() was found
!testCase.<testName>(object PmlAssert())
handle ANY                            -- attached AFTER the call
    !testCase.tearDown()              -- only when .tearDown() was found
    return error
elsehandle NONE
    !testCase.tearDown()
endhandle
```

Reading it as code tells you four things the README does not:

- **The instance is fresh per test.** Nothing survives in `!this` between tests. If your test needs isolation from a previous test, look at `!!globals`, the CDB, and files — those *do* survive.
- **`tearDown` runs on the failure path too**, from inside the trap. It must not raise; if it does, `return error` re-raises the original.
- **`setup` is outside the trap.** A raise there propagates, so the test is reported as failed with a `setup` stack frame and the test method never runs. Do not put assertions about the code under test in `setup`.
- **Test order is unspecified.** Upstream says so explicitly. A suite that only passes in one order is a suite with hidden shared state; the gate cannot see this, so review for it.

### Missing one-time setup (no `setupAll`)

There is no class-level initialiser. The two workable patterns, in order of preference:

**Lazy sentinel** — cheap, self-healing across runs:

```pml
define method .ensureFixture()
    if (not defined(!!vesselFixtureReady)) then
        !!vesselFixtureReady = false
    endif
    if (!!vesselFixtureReady) then
        return
    endif
    -- expensive one-time work: create the site, load the spec, whatever
    !!vesselFixture = !this.buildFixture()
    !!vesselFixtureReady = true
endmethod
```

Call `.ensureFixture()` at the top of `setup`. Note it uses `!!` globals, so a test run pollutes the session; `tearDown` should not clear the sentinel, or you lose the benefit.

**Sibling helper object** — what upstream's own runner test does: a second `.pmlobj` (`pmltestcyclehelper.pmlobj`, in [assets/pmllib-tests/](../assets/pmllib-tests/)) holds the counters and failure switches, the test case drives it, and the helper object is *not* the discovery unit — only files named `*test.pmlobj` are. This is the cleanest way to test runner-adjacent behaviour.

## Declaring the fixture's members

`!this.<name> = ...` only works for names declared in `define object`. Assigning to an undeclared member is a runtime error, and because `setup` runs **outside** the error trap, the failure is reported as "setup failed" with the test body never executing — every test in the file goes red for the same non-obvious reason.

```pml
define object ZoneHierarchyTest
    member .scratchName is STRING
    member .zone is DBREF
endobject
```

Two rules that follow:

- **Declare every field the test touches**, including ones assigned only inside a test method.
- **Do not reach for `ANY`.** `ANY` is a signature-position specifier (parameter or return type) only; `member .vessel is ANY` is not legal PML and the file will not compile. Pick the concrete type — `DBREF`, `STRING`, `ARRAY`, or the UDO's own type name (`member .vessel is VESSELDATA`, as the PML language allows and the delivered sources do). The gate reports this as E008.

```pml
-- WRONG: ANY in a member position
define object NozzlecheckTest
    member .vessel is ANY
endobject

-- RIGHT: name the real type
define object NozzlecheckTest
    member .vessel is VESSELDATA
endobject
```

## Key Concepts

- **Index or invisible**: registration is explicit, not directory-based.
- **Line-oriented parse**: one declaration per line, `(` and `)` on the same line.
- **Two regexes, two failure modes**: bad *file* name → throws, whole file dropped; bad *test* name → throws past the per-file catch and can stop the load.
- **`$(` / `$)` block comments** are stripped; `--` line comments are not, for parsing purposes.
- **Fresh instance, trap-attached teardown, unspecified order.**

## Mental Models

- **Think of `pml.index` as a linker script.** Files exist but are not linked until listed, and the order of `/dir/` directives decides which duplicate wins.
- **Think of the parser as `grep` with a signature splitter, not a compiler.** It succeeds on lots of things PML would reject, and fails on things PML would accept.
- **Every silently-missing test is a parse-time drop.** If the count is wrong, do not debug the test body; debug the declaration line.

## Anti-patterns

- **Listing files before the `/dir/` line.** The entries are discarded, so the suite is empty and the index looks correct.
- **Underscored test names** (`.test_empty_input`). Throws during the parse and can stop the runner loading — far worse than losing one test. Use `.testEmptyInput`.
- **A commented-out `define method .testOld(...)` left in the file.** Still registered by the parser; runs as a test and fails or passes inexplicably. Delete it.
- **Depending on `setup` raising the right error.** A raise in `setup` yields a "setup failed" frame with no assertion message; assert in the test instead.
- **Sharing state through `!this` between tests.** Impossible — fresh instance. Use a `!!global` deliberately, or you will write a test that passes for the wrong reason.
- **Putting the framework `pmlassert.pmlobj` in the same index as the tests.** One broken test file then takes the framework down with it. Separate `PMLLIB` roots.

## Code Examples

**Minimal conformant case** — the shape to memorise:

```pml
-- File: nozztableTest.pmlobj  (lowercase file, CamelCase object)
define object NozzTableTest
    member .table is ARRAY
endobject

define method .setup()
    !this.table = object ARRAY()
    !this.table.append('N1')
    !this.table.append('N2')
endmethod

define method .tearDown()
    !this.table = object ARRAY()
endmethod

define method .testCountAfterSetup(!assert is PmlAssert)
    !assert.equal(!this.table.size(), 2, 'setup should have added two entries')
endmethod

define method .testLookupMissReturnsUnset(!assert is PmlAssert)
    !hit = !this.table.findFirst('N9')
    !assert.isUnset(!hit, 'a miss must be unset, not an empty string')
endmethod
```

**Index for that suite**:

```
/nozztable/
nozztabletest.pmlobj
```

**Detecting an empty suite from the gate** — this is what a wrong index looks like:

```
$ .\test-pml-tests.ps1 -Path .\nozztable -Index .\nozztable\pml.index
test files: 1
WARN  W003  nozztabletest.pmlobj     not listed in pml.index -- PmlUnit only discovers
                                     files reachable from a pml.index under PMLLIB

ERROR 0  WARN 1
```

## Reference Tables

| Symptom | Stage | Cause | Fix |
|---|---|---|---|
| Test case absent from the runner tree | 1 | no `pml.index`, or entry before `/dir/` | list it under a `/dir/` line |
| Test case absent, index correct | 2 | file does not end in `test.pmlobj` | rename the file |
| Test case absent, name fine | 3 | two `define object`, or a wrapped signature | one object; one-line signatures |
| Runner shows nothing at all after adding one test | 4 | that test's name has `_` / punctuation | letters+digits only |
| Individual test absent | 4 | wrong parameter count or non-`PmlAssert` type | exactly one `PmlAssert` |
| `setup` never ran | 3 | `.setup` declared with parameters | zero parameters |

| Declaration | Parsed as | Registered as |
|---|---|---|
| `define method .testOne(!assert is PmlAssert)` | name `testOne`, 1 arg `PmlAssert` | test |
| `define method .test_one(!assert is PmlAssert)` | name `test_one` | **file dropped** |
| `define method .testOne(!assert)` | no ` is ` → parser raise | **file dropped** |
| `define method .testOne()` | 0 args | not a test (helper) |
| `define method .setup()` | name `setup`, 0 args | setup hook |
| `define method .setup(!x is STRING)` | name `setup`, 1 arg | not a hook; ordinary method |
| `-- define method .testOld(!assert is PmlAssert)` | still parsed | **test runs** |

## Key Takeaways

1. Registration is explicit: `pml.index`, `/dir/` first, one file per line.
2. The parser is line-oriented and whitespace-normalising; signatures must stay on one line.
3. Names are letters+digits only — a bad *test* name throws past the per-file catch and can stop the runner loading.
4. Instance is fresh per test; `tearDown` runs from inside the error trap; order is unspecified.
5. `setup` failures are not assertion failures — keep preconditions there, assertions in the test.

## Connects To

- **Ch 2**: what to assert once the test is discovered.
- **Ch 3**: getting the files into a real `PMLLIB` and making the runner see them.
- **Ch 4**: reading the failure output when a discovered test goes red.
- **`aveva-dev-pml` ch01**: `PMLLIB` resolution and `pml rehash all`, which governs how *production* code is found — same environment variable, different discovery rule.

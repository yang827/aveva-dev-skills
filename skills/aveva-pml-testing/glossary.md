# Glossary — PML Unit & testing vocabulary

Terms are grouped: PML Unit concepts, xUnit concepts applied to PML, and the PML constructs that matter when writing tests. Citations point at the chapter where the term is used in depth.

---

## PML Unit concepts

**PmlAssert**
The assertion object passed to every test method as its single parameter. Eleven methods; a failure raises `(196,1)` through `!!messageFile.error`. Passed as `object PmlAssert()`, constructed fresh for each test. → [ch02](chapters/ch02-assertions-and-pmlassert.md)

**PmlAssertTest**
Upstream's own test case that exercises `PmlAssert` itself, including the deliberate cross-type raises. Ships in [assets/pmllib-tests/](assets/pmllib-tests/). Use it as the reference for "how do I assert that something raises". → [ch02](chapters/ch02-assertions-and-pmlassert.md)

**PmlTestRunner**
The PML `.pmlobj` that performs execution: constructs the test case, calls the hook, calls the test, re-raises failures, marshals errors into an `ARRAY`. Not the C# class of the same name. → [ch03](chapters/ch03-running-tests-in-product.md)

**PmlTestCycleHelper**
Upstream's helper object (not a `*Test` file) that counts constructor/setup/test/tearDown invocations and can be made to raise on demand. The pattern for testing runner behaviour without a real failure. → [ch01](chapters/ch01-discovery-and-lifecycle.md)

**Test case**
A UDO in a `.pmlobj` whose file name ends in `test.pmlobj`. Holds one or more test methods plus optional `.setup()` / `.tearDown()`. → [ch01](chapters/ch01-discovery-and-lifecycle.md)

**Test method**
A method named `.test<letters/digits>(!assert is PmlAssert)`. The unit of execution and reporting. → [ch01](chapters/ch01-discovery-and-lifecycle.md)

**`.setup()` / `.tearDown()`**
Per-test hooks, zero parameters. `setup` runs before the test (outside the trap); `tearDown` runs after, from inside the trap, on both paths. → [ch01](chapters/ch01-discovery-and-lifecycle.md)

**`pml.index`**
The registration file. A `/dir/` line sets the base directory for the file lines that follow; entries before it are ignored. → [ch01](chapters/ch01-discovery-and-lifecycle.md), [ch03](chapters/ch03-running-tests-in-product.md)

**CAF addin**
The .NET half: `PmlUnit.dll` implementing `IAddin`, plus `PmlUnit.uic` and the `*Addins.xml` entries. Provides the runner window. → [ch03](chapters/ch03-running-tests-in-product.md)

**Runner window / test tree**
The UI. Groups tests by case name or by result; shows the failure detail and a stack trace with a `^^` caret. → [ch03](chapters/ch03-running-tests-in-product.md)

**`!!messageFile.error(code, column, text)`**
The delivered API used to raise a formatted error. `PmlAssert.fail` calls it with `(196, 1, message)`. → [ch04](chapters/ch04-diagnostics-and-failure-triage.md)

**Error 196**
The code every assertion failure uses, at column 1. Distinguishing it from other codes is the first triage step. → [ch04](chapters/ch04-diagnostics-and-failure-triage.md)

**Failure payload**
The `ARRAY` returned by `PmlTestRunner.run`: `[text, line, command, …callstack]`. Empty means pass. → [ch04](chapters/ch04-diagnostics-and-failure-triage.md), [references/advanced-harnesses.md](references/advanced-harnesses.md)

---

## xUnit concepts, in PML terms

**Assertion**
A comparison that raises on failure. No return value, no accumulated results — the first failure ends the test. → [ch02](chapters/ch02-assertions-and-pmlassert.md)

**Test fixture**
The preconditions a test needs: scratch elements, temporary files, spec strings. In PML, built in `setup` or by a helper method, and torn down explicitly. → [ch05](chapters/ch05-testing-database-and-model-code.md)

**Isolation**
Each test starting from a known state. PML Unit gives a fresh *object*; the database, `!!globals`, and files are shared. Isolation there is authored. → [ch05](chapters/ch05-testing-database-and-model-code.md)

**Golden file**
A checked-in expected output compared byte-for-byte (or line-by-line). Never regenerated in the same run that compares it. → [references/advanced-harnesses.md](references/advanced-harnesses.md)

**Property-based test**
Asserting an invariant over many inputs (sign, monotonicity, scaling) rather than one expected value. → [references/advanced-harnesses.md](references/advanced-harnesses.md)

**Silent drop**
A test file the runner discards without any diagnostic. Caused by `ParserException` at parse time; the dominant failure mode of this framework. → [ch01](chapters/ch01-discovery-and-lifecycle.md)

**Suite outage**
A single contract violation (typically an illegal test name) escalating past the per-file `catch` and preventing the runner from loading at all. → [ch01](chapters/ch01-discovery-and-lifecycle.md), [references/upstream-internals.md](references/upstream-internals.md)

**Headless run**
Driving `PmlTestRunner.run(...)` without the window, for batch/CI. → [references/advanced-harnesses.md](references/advanced-harnesses.md)

**Contract gate / conformance check**
The offline static check ([tools/test-pml-tests.ps1](tools/test-pml-tests.ps1)) that mirrors discovery rules, so silent drops become loud. → [ch06](chapters/ch06-suite-architecture-and-ci.md)

---

## PML constructs that matter in tests

**`eq` / `ne` / `lt` / `le` / `gt` / `ge`**
Typed comparison operators. Cross-type comparison raises `(2,779)` rather than returning false. → [ch02](chapters/ch02-assertions-and-pmlassert.md)

**`.set()` / `.unset()`**
"Has a value" / "has no value". `''` is set; `object STRING()` is unset. → [ch02](chapters/ch02-assertions-and-pmlassert.md)

**`.objectType()`**
Returns the object's type name in UPPERCASE, used by `.instanceOf`. → [ch02](chapters/ch02-assertions-and-pmlassert.md)

**`object Boolean()`**
A constructed-but-unset boolean: neither `true` nor `false`, so both `.isTrue` and `.isFalse` fail; `if (!b)` takes the false branch. → [ch02](chapters/ch02-assertions-and-pmlassert.md)

**`handle … endhandle`**
A **post-attached** error trap: it guards the statement immediately before it and contains recovery code, not guarded code. → [ch02](chapters/ch02-assertions-and-pmlassert.md), [ch04](chapters/ch04-diagnostics-and-failure-triage.md)

**`elsehandle NONE`**
The success branch of a trap. The place to assert "this should have raised". → [ch02](chapters/ch02-assertions-and-pmlassert.md)

**`return error`**
Re-raises the current error from inside a trap. What makes the failure survive the runner's marshalling. → [ch03](chapters/ch03-running-tests-in-product.md)

**`!!error.text` / `.line` / `.command` / `.callstack`**
Session error fields. Readable inside a trap; harvested by `marshalError`. → [ch04](chapters/ch04-diagnostics-and-failure-triage.md)

**`!!CE`**
Current element, a session global. Ambient user state; not a parameter. Single-bang `!ce` is an unrelated local. → [ch05](chapters/ch05-testing-database-and-model-code.md)

**`!!evarSplit('PMLLIB')`**
Returns the search path as an `ARRAY`. Used to resolve fixture roots. → [ch06](chapters/ch06-suite-architecture-and-ci.md)

**`UNDOABLE`**
The PML 2 transaction object (`.description()`, `.add()`, `.endUndoable()`), used 213 times in the delivered PMLLIB for destructive operations. The delivered idiom for reversible work. → [ch05](chapters/ch05-testing-database-and-model-code.md)

**`COLLECTION` / `EXPRESSION`**
The query engine. In tests: always `.scope()` and `.filter()`, or the suite hangs. → [ch05](chapters/ch05-testing-database-and-model-code.md)

**`.matchWild('*frag*')`**
Substring/pattern test on a `STRING`. PML `STRING` has no `.contains()`; `.find()` is the ARRAY search. → [ch02](chapters/ch02-assertions-and-pmlassert.md)

**`$!<name>` / `$!cmd`**
Dynamic expansion: `$!<x>` splices a value into an identifier position; `$!cmd` on its own line executes a string as a command. Both are why names must be identifier-safe. → [ch01](chapters/ch01-discovery-and-lifecycle.md), [ch05](chapters/ch05-testing-database-and-model-code.md)

**`$(` … `$)`**
Block comment delimiters. The only comment form the test parser skips. → [ch01](chapters/ch01-discovery-and-lifecycle.md)

**`pml rehash all` / `pml reload object <Name>` / `pml index`**
Rebuild the symbol table / recompile one object / re-read index files. Which one you need depends on whether you added, edited, or re-listed a file. → [ch03](chapters/ch03-running-tests-in-product.md)

**`$P`**
Print a line to the command window. Fine in a batch runner's report; a smell inside a test body. → [cheatsheet.md](cheatsheet.md)

---

## Test-case name → what it covers

| File | Covers |
|---|---|
| `pmlasserttest.pmlobj` | every `PmlAssert` method, including intended raises |
| `pmltestcyclehelper.pmlobj` | helper object, not a test case (no `.test*` discovery in the runner's sense — it has one) |
| `pmltestrunnertest.pmlobj` | runner semantics: hook invocation, error marshalling, empty-vs-nonempty result |

All three ship in [assets/pmllib-tests/](assets/pmllib-tests/) with the `pml.index` that registers them.

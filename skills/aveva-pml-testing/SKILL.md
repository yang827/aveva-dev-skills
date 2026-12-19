---
name: aveva-pml-testing
description: "Write, review, and run PML Unit (PmlUnit) test suites for AVEVA PML — test case (.pmlobj) authoring, PmlAssert assertions, setup/tearDown lifecycle, pml.index registration, and the offline conformance gate. Use this skill whenever the user wants to: write a PML test, add a test case, test PML code / a .pmlfnc / a .pmlobj / a form callback, assert PML behaviour, set up a regression suite in PDMS / E3D / Marine / Hull & Outfitting, wire a PML Unit runner, review existing *Test.pmlobj files, migrate hand-rolled PML checks into assertions, or asks 'how do I unit test PML'. Also use it for pure PML project scaffolding where the deliverable must be tested — even if the user never says the words 'unit test' or 'PmlUnit'."
metadata:
  suite: aveva-dev-skills
  version: "0.7.1"
  upstream: "https://github.com/PoByBolek/PmlUnit"
---

<!-- argument-hint: [topic, run-mode, or chapter number] -->

# PML Unit — Writing and Running AVEVA PML Tests

**Upstream**: [PoByBolek/PmlUnit](https://github.com/PoByBolek/PmlUnit) (MIT) | **Framework files**: [assets/pmllib-tests/](assets/pmllib-tests/) | **Gate**: [tools/test-pml-tests.ps1](tools/test-pml-tests.ps1)

PML Unit is an xUnit-shaped test framework for PML. The .NET half (the runner window, CAF addin, editor integration) is optional for authoring work: everything a test author needs is the two framework `.pmlobj` files plus the discovery contract, and both are replicated offline here. So this skill can **write, review and statically gate** a suite with no AVEVA host, and tells you exactly what to click when you do have one.

---

## How to Use This Skill

- **Writing a new test case** → read the contract below, copy [assets/templates/vesseldataTest.pmlobj](assets/templates/vesseldataTest.pmlobj), adapt. Run the gate before you hand anything over.
- **Reviewing existing `*Test.pmlobj` files** → run the gate first ([tools/test-pml-tests.ps1](tools/test-pml-tests.ps1)); it names the file and line for every contract violation. Then read [ch02](chapters/ch02-assertions-and-pmlassert.md) for weak-assertion smells.
- **"My tests don't show up in the runner"** → almost always one of the five discovery failures in [ch01](chapters/ch01-discovery-and-lifecycle.md). Run the gate; E001/E002/E003/E005 are exactly that failure.
- **Something runs in the runner but gives a useless message** → [ch04](chapters/ch04-diagnostics-and-failure-triage.md): what `!!messageFile.error(196,1,...)` produces and how it reaches the window.
- **Testing DB-backed code** → [ch05](chapters/ch05-testing-database-and-model-code.md) before writing a single assertion; it covers `UNDOABLE` scoping, scratch-element cleanup, and why `!!CE` in a test is a bug.
- **Running in the actual product** → [ch03](chapters/ch03-running-tests-in-product.md).
- **Property-based / console / headless harness** → [references/advanced-harnesses.md](references/advanced-harnesses.md).

---

## Core Frameworks & Mental Models

### 1. The Test Case Contract — five rules, all enforced mechanically

A test case is a UDO in a `.pmlobj` whose **file name ends with `test.pmlobj`**:

```pml
define object ExampleTest
endobject

define method .setup()
endmethod

define method .tearDown()
endmethod

define method .testSomething(!assert is PmlAssert)
    !assert.equal(1 + 1, 2)
endmethod
```

| # | Rule | Violation consequence | Gate code |
|---|---|---|---|
| 1 | File name ends with `test.pmlobj`, letters+digits only | never discovered (silent) | E001 |
| 2 | Exactly one `define object`, name = file base name | `ParserException`, file dropped **silently** | E002 |
| 3 | Test method: `.test*`, **exactly one** parameter typed `PmlAssert` | not discovered (silent) | E003 |
| 4 | `.setup()` / `.tearDown()` take **zero** parameters | treated as ordinary methods, never called | E004 |
| 5 | Test method name: letters+digits only — **no underscores** | `ArgumentException` escapes discovery — can break the whole test load | E005 |

Rules 1–4 fail *silently*: `FileIndexTestCaseProvider.GetTestCases` catches `ParserException` and moves on, so the suite simply has fewer tests than you wrote. Rule 5 is worse — `Test.NameRegex` throws an `ArgumentException` that is **not** caught there, so a single `.test_empty_name()` can stop the runner loading entirely. Write `.testEmptyName()`.

Rule 2 has the same shape: name and file are coupled. `vesseldataTest.pmlobj` must contain `define object VesselDataTest`. Keeping the file lowercase and the object CamelCase is fine — Windows is case-insensitive, and the check is case-insensitive too.

### 2. Lifecycle — and the one asymmetry that matters

For **every** test method, PML Unit does:

```
!testCase = object ExampleTest()      -- 1. fresh instance, default constructor
!testCase.setup()                     -- 2. only if .setup() exists
!testCase.testSomething(PmlAssert())  -- 3. the test
!testCase.tearDown()                  -- 4. only if .tearDown() exists
```

Points that follow from the actual implementation and change how you write fixtures:

- **Fresh instance per test.** Members do not leak between tests through `!this`. State that leaks does so through `!!globals`, the CDB, or files — clean those in `.tearDown()`.
- **`.setup()` is called *before* the test, `.tearDown()` inside an error trap *after* the call.** Upstream `PmlTestRunner.runInternal` issues the test call first and attaches `handle ANY ... endhandle` behind it, so `tearDown` runs on both paths. If `tearDown` itself raises, the original failure is what surfaces.
- **Order is not guaranteed.** Do not let test B depend on test A having run.
- **No class-level `setupAll`.** For expensive shared work, lazily initialise a `!!global` on first use and compare against a sentinel — see [ch01](chapters/ch01-discovery-and-lifecycle.md) §"Missing one-time setup".
- **A failing `setup` fails the test**, and the test method never runs. So keep `setup` free of assertions about the code under test; it is for building preconditions only.

### 3. Assertions — `PmlAssert` is the whole vocabulary

Every assertion is "pass → return; fail → raise `(196,1)` through `!!messageFile.error`". The runner catches that raise and turns it into a red test.

| Method | Passes when |
|---|---|
| `.equal(!l, !r)` | `!l eq !r` is `true` |
| `.notEqual(!l, !r)` | `!l ne !r` is `true` |
| `.lessThan` / `.lessThanOrEqual` / `.greaterThan` / `.greaterThanOrEqual` | `lt` / `le` / `gt` / `ge` is `true` |
| `.isSet(!v)` / `.isUnset(!v)` | `!v.set()` / `!v.unset()` |
| `.isTrue(!v)` / `.isFalse(!v)` | `!v` is exactly `true` / `false` |
| `.instanceOf(!o, 'TYPE')` | `!o.objectType()` equals `'TYPE'` |
| `.fail([!msg])` | never — unconditional failure |

Every method has a trailing-message overload: `.equal(1, 2, 'This should never work')`.

Four traps worth memorising:

1. **`object Boolean()` is neither `true` nor `false`.** The framework's own implementation is `if (!value.unset() or not !value) then !this.fail(...)` for `.isTrue` — so an unset BOOLEAN fails, and so does `false`. That is the behaviour you want, but it means an unset BOOLEAN is *not* equivalent to `false`: when the distinction matters, assert `.isUnset(!v)` explicitly instead of relying on either truthiness test.
2. **`.instanceOf` compares the UPPERCASE name.** `define object VesselData` → `.objectType()` returns `VESSELDATA`; `define object VesselDataTest` → `VESSELDATATEST`. Always pass the uppercase form, and never compare against the source spelling.
3. **`eq` is type-strict and raises on mismatched types.** `0 eq '0'` does not return false — it raises `(2,779) Method not found`. So `.equal(0, '0')` is a *test error*, not a red assertion. Good: it exposes sloppy types in the code under test.
4. **`REAL` equality is exact.** `0.1 + 0.2 eq 0.3` is `false`. Compare formatted strings via `object FORMAT()` (`!fmt.dp = 2` then `!value.string(!fmt)`) or bracket with `.greaterThan`/`.lessThan`. Never `.equal()` two floating-point results.

### 4. Registration — `pml.index` or nothing

PML Unit builds its file list from `pml.index` files found in each `PMLLIB` directory. A `.pmlobj` sitting in `PMLLIB` without an index entry is invisible to the runner, even though PML itself can load it.

```
/pml-unit-tests/
pmlasserttest.pmlobj
pmltestcyclehelper.pmlobj
pmltestrunnertest.pmlobj
```

- A line starting with `/` sets the directory for the **following** file lines, relative to the index file's own folder. Entries before the first `/dir/` line are discarded silently (gate: E010), and an index with no `/dir/` line at all yields an empty suite (gate: E009).
- **There is no comment syntax.** Every non-empty line that does not start with `/` is joined to the current directory as a file name, so a `-- note` line becomes a bogus path (gate: E012). Keep the index to bare paths.
- Entries are **file names with extensions** — `vesseldatatest.pmlobj`, not `vesseldatatest`. `IndexFile` does a plain `Path.Combine`, so a stem resolves to a nonexistent file (gate: E006).
- The shipped PMLLIB index uses `\aba\` style; both separators work on Windows because PmlUnit normalises them. Use `/dir/` — it matches the upstream test suites and survives the `/` → separator conversion.
- Keep the framework files (`pmlassert.pmlobj`, `pmltestrunner.pmlobj`) in **their own** `PMLLIB` root with their own index, and the tests in a *separate* root. Mixing them means a broken test file can break suite discovery.

### 5. The offline gate — run it before delivering anything

```powershell
# conformance only
.\tools\test-pml-tests.ps1 -Path .\pmllib-tests -Index .\pmllib-tests\pml.index -Recurse

# conformance + tree-sitter syntax gate in one pass
.\tools\test-pml-tests.ps1 -Path .\pmllib-tests -Recurse -Parse

# additionally verify the suite root is actually reachable from PMLLIB
.\tools\test-pml-tests.ps1 -Path .\pmllib-tests -EnvCheck
```

Exit 0 = clean, 2 = at least one error, 1 = usage problem. `-Json` gives machine-readable findings.

The gate re-implements `SimpleTestCaseParser`, `TestCase.NameRegex`, `Test.NameRegex` and `IndexFile.ParseFile`, so **an E-code means the runner will drop or miss something** — E009–E012 cover the index/environment failures that make the whole tree empty, which is the most common "it just doesn't work" report. W-codes are quality advisories: an inline `--` comment, a `null` token, a bare `!ce`, or a `.pmlobj` whose name *looks* like a test case but does not end in `test.pmlobj` (W009 — the runner skips it with no message at all). It also runs the bundled tree-sitter parser when `-Parse` is given and the `aveva-dev-pml` skill sits next to this one.

Do this before every handoff. A test file that is silently undiscovered is worse than no test file: the suite stays green and the bug ships.

### 6. What is worth asserting — and what cannot be

PML Unit observes **return values, member state, and raised errors**. It cannot observe an alert dialog, a form that got drawn, or a command that was typed into the command line.

So the design rule for PML that you intend to test:

- **Return a value.** A guard that only calls `!!alert.warning` and returns nothing is untestable. Have it return `BOOLEAN`/`STRING` (the flag) *and* alert at the call site. [assets/templates/vesseldata.pmlobj](assets/templates/vesseldata.pmlobj) shows the shape.
- **Test the error, not the dialog.** Drive the failure with a trailing `handle` trap around the assertion call, or assert on the returned flag. [ch02](chapters/ch02-assertions-and-pmlassert.md) §"Testing that something raises" has both forms.
- **Extract the pure part.** Calculation and formatting logic usually does not need a DBREF. Split it into a function that takes values, test that in isolation, and keep the DB-touching wrapper thin. [patterns.md](patterns.md) has the extraction recipe.

---

## Chapter Index

| # | Chapter | Focus |
|---|---|---|
| [ch01](chapters/ch01-discovery-and-lifecycle.md) | Discovery & Lifecycle | `pml.index`, the five contract rules and their failure modes, execution order, one-time setup |
| [ch02](chapters/ch02-assertions-and-pmlassert.md) | Assertions | Full `PmlAssert` catalogue, type strictness, REAL/string comparison, testing raises, weak-assertion smells |
| [ch03](chapters/ch03-running-tests-in-product.md) | Running in Product | Install layout, `CAF_ADDINS_PATH`/`CAF_UIC_PATH`/`PMLLIB`, PDMS/OH 12.1 absolute-path quirk, rehash, editor integration |
| [ch04](chapters/ch04-diagnostics-and-failure-triage.md) | Diagnostics & Triage | `!!messageFile.error(196,1,...)`, `!!error.*`, stack frame format, reading a red test, gate codes |
| [ch05](chapters/ch05-testing-database-and-model-code.md) | Database & Model Code | `UNDOABLE` scoping, scratch elements, `!!CE` traps, safe queries, catalogue vs design |
| [ch06](chapters/ch06-suite-architecture-and-ci.md) | Suite Architecture & CI | Directory layout, fixtures, test naming at scale, batch invocation, what CI can and cannot check offline |

## Topic Index

- **`pml.index` / registration** → Core Framework 4, [ch01](chapters/ch01-discovery-and-lifecycle.md), [ch03](chapters/ch03-running-tests-in-product.md)
- **"Runner window is empty / zero tests"** → [ch01](chapters/ch01-discovery-and-lifecycle.md) §"The discovery pipeline", [cheatsheet.md](cheatsheet.md) decision tree, then run the gate
- **`PmlAssert` methods** → Core Framework 3, [ch02](chapters/ch02-assertions-and-pmlassert.md)
- **`.setup()` / `.tearDown()`** → Core Framework 2, [ch01](chapters/ch01-discovery-and-lifecycle.md)
- **Error code 196 / `!!messageFile`** → [ch04](chapters/ch04-diagnostics-and-failure-triage.md)
- **`handle` in tests (post-attached trap)** → Core Framework 3, [ch02](chapters/ch02-assertions-and-pmlassert.md), [ch04](chapters/ch04-diagnostics-and-failure-triage.md)
- **Database write isolation (`UNDOABLE`, scratch elements)** → [ch05](chapters/ch05-testing-database-and-model-code.md)
- **`!!CE` in tests** → [ch05](chapters/ch05-testing-database-and-model-code.md)
- **Runner window / addin install** → [ch03](chapters/ch03-running-tests-in-product.md)
- **Headless / batch / console harness** → [references/advanced-harnesses.md](references/advanced-harnesses.md), [ch06](chapters/ch06-suite-architecture-and-ci.md)
- **Migrating hand-rolled `$P ... if error` checks** → [patterns.md](patterns.md) §"Migration"
- **Quick lookups / smells** → [cheatsheet.md](cheatsheet.md), [glossary.md](glossary.md)

---

## Supporting Files

- [assets/pmllib-tests/](assets/pmllib-tests/) — the reference suites from upstream (`PmlAssertTest`, `PmlTestCycleHelper`, `PmlTestRunnerTest`) plus the `pml.index` that registers them. Real, MIT-licensed examples of every assertion form.
- [assets/pmllib/pml-unit/](assets/pmllib/pml-unit/) — the two framework `.pmlobj` files (MIT) plus their index. Copy these into your PMLLIB root; do not reimplement `PmlAssert`.
- [assets/templates/](assets/templates/) — `vesseldataTest.pmlobj` (annotated test-case template) and `vesseldata.pmlobj` (the matching testable UDO).
- [tools/test-pml-tests.ps1](tools/test-pml-tests.ps1) — offline conformance gate, 23 rules (E001–E012, W001–W009, I002–I003). `-EnvCheck` additionally verifies the suite root is reachable from `PMLLIB`.
- [tools/tests/run-tests.ps1](tools/tests/run-tests.ps1) — 39-assertion self-test for the gate; must stay green after any rule change.
- [references/advanced-harnesses.md](references/advanced-harnesses.md) — property-based assertions, console REPL harness, driving tests without the CAF window.
- [references/upstream-internals.md](references/upstream-internals.md) — which C# class implements which contract rule, with line-level citations, for when behaviour and docs disagree.
- [cheatsheet.md](cheatsheet.md) — decision rules, failure→cause table, assertion choice matrix.
- [glossary.md](glossary.md) — PML Unit / xUnit / PML terms in one place.

---

## Scope & Limits

- **In scope**: authoring and reviewing `.pmlobj` test cases; `PmlAssert` semantics; discovery and registration; static conformance gating; suite layout; how the CAF runner behaves.
- **Out of scope**: rebuilding `PmlUnit.dll` (needs Visual Studio plus AVEVA's `Aveva.ApplicationFramework*.dll` and `PMLNet.dll`, per upstream `Building`), and GUI-automation testing of forms — PML Unit tests logic, not clicks. For forms, factor the callback body into a function and test that.
- **Version note**: verified against upstream `master` (2020-06, v0.4.0). The framework `.pmlobj` files bundled here are byte-identical to upstream; the discovery rules were read from `TestCaseParser.cs`, `TestCase.cs`, `Test.cs`, `IndexFile.cs`.
- **Companion skill**: `aveva-dev-pml` for the language itself — its [tools/pml-parse/](../aveva-dev-pml/tools/pml-parse/) syntax gate is what `-Parse` invokes, and its Core Frameworks 9/10/11 (post-attached `handle`, no `null`, bang arity) are baked into this skill's gate rules.

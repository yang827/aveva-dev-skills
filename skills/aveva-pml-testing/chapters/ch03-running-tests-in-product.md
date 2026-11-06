# Chapter 3 — Running Tests in Product

## Core Idea

PML Unit is two things in one repository: a set of **PML framework files** that do the actual test execution, and a **CAF addin** (`PmlUnit.dll` + `.uic` + `*Addins.xml`) that gives you a window to click. Authoring and reviewing need only the first. Running in the product needs both, wired into the instance through three environment variables that AVEVA reads at startup — and one historical quirk that still catches people on PDMS 12.1 / Hull & Outfitting 12.1.

## Frameworks Introduced

### Install layout

Upstream ships one release ZIP containing per-platform folders, each with the addin and the UIC, plus a shared `pmllib`:

```
D:\pml-unit
|-- e3d-1.1
|   |-- bin\PmlUnit.dll
|   `-- caf\AdminAddins.xml, DesignAddins.xml, ... , PmlUnit.uic
|-- e3d-2.1
|-- oh-12.1
|-- pdms-12.1
`-- pmllib
    |-- pml-unit
    |   |-- pmlassert.pmlobj
    |   `-- pmltestrunner.pmlobj
    `-- pml.index
```

Pick **one** platform folder (the one matching your product version) and point the three variables at it:

| Platform | `CAF_ADDINS_PATH` | `CAF_UIC_PATH` | `PMLLIB` (append) |
|---|---|---|---|
| OH 12.1 | `D:\pml-unit\oh-12.1\caf` | `D:\pml-unit\oh-12.1\caf` | `D:\pml-unit\pmllib` |
| PDMS 12.1 | `D:\pml-unit\pdms-12.1\caf` | `D:\pml-unit\pdms-12.1\caf` | `D:\pml-unit\pmllib` |
| E3D 1.1 | `D:\pml-unit\e3d-1.1\caf` | `D:\pml-unit\e3d-1.1\caf` | `D:\pml-unit\pmllib` |
| E3D 2.1 | `D:\pml-unit\e3d-2.1\caf` | `D:\pml-unit\e3d-2.1\caf` | `D:\pml-unit\pmllib` |

Put these in the project's `custom_evars.bat` so every session of that project gets them:

```bat
set CAF_ADDINS_PATH=D:\pml-unit\e3d-2.1\caf
set CAF_UIC_PATH=D:\pml-unit\e3d-2.1\caf
set PMLLIB=%PMLLIB%;D:\pml-unit\pmllib
```

`PMLLIB` must be **appended**, never overwritten — it carries the product's own directories, and clobbering it breaks the instance, not just the tests. The same variable carries your test root:

```bat
set PMLLIB=%PMLLIB%;D:\pml-unit\pmllib;D:\myproject\pmllib-tests
```

### The PDMS / OH 12.1 absolute-path quirk

PDMS 12.1 and OH 12.1 do **not** resolve addin and UIC paths relative to `CAF_ADDINS_PATH` / `CAF_UIC_PATH`. On those two platforms you must edit the shipped XML so the entries are absolute:

`pdms-12.1\caf\DesignAddins.xml` — append the full DLL path (without `.dll`) to the `<ArrayOfString>`:

```xml
<?xml version="1.0" encoding="utf-8"?>
<ArrayOfString xmlns:xsd="http://www.w3.org/2001/XMLSchema" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">
    <string>ExplorerAddin</string>
    <!-- ... the product's own entries, unchanged ... -->
    <string>D:\pml-unit\pdms-12.1\bin\PmlUnit</string>
</ArrayOfString>
```

`pdms-12.1\caf\DesignCustomization.xml` — add the UIC with an absolute path:

```xml
<?xml version="1.0" encoding="utf-8"?>
<UICustomizationSet xmlns:xsd="http://www.w3.org/2001/XMLSchema" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">
    <UICustomizationFiles>
        <CustomizationFile Name="Module" Path="design.uic" />
        <!-- ... the product's own entries, unchanged ... -->
        <CustomizationFile Name="PmlUnit" Path="D:\pml-unit\pdms-12.1\caf\PmlUnit.uic" />
    </UICustomizationFiles>
</UICustomizationSet>
```

Repeat per module you want the runner in (`AdminAddins.xml`, `DesignAddins.xml`, …). E3D 2.1 has no such requirement.

### First run checklist

1. Files in place, variables set in `custom_evars.bat`, product restarted (the variables are read at startup).
2. In the product's command line: `pml rehash all` — the index cache is built at startup and does not see new files until rehashed.
3. Open the runner (it is registered as a command in each module's UIC; the exact menu/ribbon location differs per platform).
4. Test cases should be listed. If the tree is empty, go to [ch01](ch01-discovery-and-lifecycle.md) — the product agrees with you that nothing is registered.
5. After editing a test file: `pml reload object <TestName>` recompiles that one object in place. Upstream's runner exposes this as a refresh action; the raw command is what it issues.

### What the runner does per test

It calls into `PmlTestRunner` (the `.pmlobj`, not the C# class) with four arguments:

```pml
!runner.run('VesselDataTest', 'testCylinderVolume', !hasSetup, !hasTearDown)
```

`run` wraps `runInternal` in a trap and marshals any error into an `ARRAY`:

```pml
define method .marshalError() is Array
    !result = object Array()
    !result.append(!!error.text)
    !result.append(!!error.line)
    !result.append(!!error.command)
    !result.appendArray(!!error.callstack)
    return !result
endmethod
```

Why an `ARRAY` and not a raise: PDMS 12.1 cannot propagate a PML raise into .NET, so the failure travels back as data. **Consequence for you**: the failure text you see in the window is exactly `!!error.text` — i.e. your assertion message — plus the call stack. Nothing else survives. This is why [ch02](ch02-assertions-and-pmlassert.md) insists on messages.

> Note on the shipped runner source — two details that bite during refactors:
>
> ```pml
> !testCase = object $!<testCaseName>()
> if (!hasSetup) then
>     !testCase.setup()
> endif
> ```
>
> **(a) The flags come from the file parse, not from the object.** `hasSetup` / `hasTearDown` are set by `SimpleTestCaseParser` while reading the file and passed straight through by the C# side. They are a snapshot. Add `.setup()` to a file, run without a refresh, and the flag is still `false`, so the hook is silently skipped — the test then fails for a reason that is not in the test.
>
> **(b) The spelling differs between the shipped code and the README.** The `.pmlobj` calls `.setup()`, the README says `.setUp()`. PML name resolution is case-insensitive, so both bind to the same method; this only matters when you grep for it.
>
> Practical rule: after adding or removing a hook, refresh the runner (or issue `pml reload object <Name>`) before trusting the result, and keep tests self-sufficient about anything that must happen:

```pml
define method .testSomething(!assert is PmlAssert)
    !this.resetFixture()        -- explicit, not hook-dependent
    !assert.equal(!this.vessel.name, 'V-201')
endmethod
```

### Editor integration

Double-clicking a test (or a stack-trace link) opens the file at the failing line. First time, the runner asks which editor. Built-in: Atom, Notepad++, Sublime Text 3, UltraEdit, Visual Studio Code. `Other` takes an executable plus a command line in which `!fileName` and `!lineNumber` are substituted, e.g.:

```
--open !fileName --at !lineNumber
```

Settings live in the registry under `HKEY_CURRENT_USER\Software\PML Unit`.

## Key Concepts

- **Two halves**: PML framework (execution) + CAF addin (UI). Tests run without the UI; humans do not.
- **Three variables**: `CAF_ADDINS_PATH`, `CAF_UIC_PATH`, `PMLLIB` — read at product startup.
- **`PMLLIB` is appended**, never replaced.
- **`pml rehash all`** after adding/renaming files; **`pml reload object <Name>`** after editing one.
- **Failures travel as data**, so only `!!error.text` + call stack reach the window.

## Mental Models

- **Think of the addin as a thin client over `PmlTestRunner`.** Everything you can click, you can also drive from the command line by calling the `.pmlobj` directly — useful for headless runs ([references/advanced-harnesses.md](../references/advanced-harnesses.md)).
- **Think of the variables as build configuration.** Wrong variables look like "the addin is broken"; right variables make a fresh checkout work.
- **Think of `rehash` as the linker.** New object, same session, no rehash → "object not found".

## Anti-patterns

- **`set PMLLIB=D:\pml-unit\pmllib`.** Replaces the product's own library path. Always `set PMLLIB=%PMLLIB%;...`.
- **Editing `*Addins.xml` on E3D 2.1 out of habit.** Only 12.1-class platforms need absolute paths; the edit is harmless but misleading during troubleshooting.
- **Expecting a code change to show up without reload.** The runner caches parsed test cases; use its refresh action or `pml reload object`.
- **Relying on `.setup()` for correctness-critical state.** See the guard note above — make the test self-sufficient.
- **Assuming the runner window present == suite discovered.** The window opens empty when the index is wrong.
- **Running the suite inside a live project database with no cleanup plan.** See [ch05](ch05-testing-database-and-model-code.md).

## Code Examples

**Batch-friendly env block** for a project that mixes product and test PMLLIB roots:

```bat
rem custom_evars.bat
set PMLLIB=%PMLLIB%;D:\pml-unit\pmllib;D:\myproject\pmllib;D:\myproject\pmllib-tests
set CAF_ADDINS_PATH=D:\pml-unit\e3d-2.1\caf
set CAF_UIC_PATH=D:\pml-unit\e3d-2.1\caf
```

**Verify the environment from inside PML** before blaming the addin:

```pml
-- run in the product command line
!roots = !!evarSplit('PMLLIB')
do !root values !roots
    $P PMLLIB root: $!root
enddo
```

If the test root is not in that list, the runner cannot see your files regardless of what the index says.

**Drive one test without the window** — the marshalled `ARRAY` is empty on pass:

```pml
!runner = object PMLTESTRUNNER()
!errors = !runner.run('VesselDataTest', 'testCylinderVolume', false, false)
if (!errors.empty()) then
    $P FAILED: $!<errors[1]>
endif
```

This is the smallest headless entry point and the basis for the batch harness in [references/advanced-harnesses.md](../references/advanced-harnesses.md).

## Reference Tables

| Action | Command / setting |
|---|---|
| Make new files visible | `pml rehash all` |
| Recompile one test object | `pml reload object VesselDataTest` |
| Add a PMLLIB root | `set PMLLIB=%PMLLIB%;<path>` in `custom_evars.bat` |
| Point at the addin | `CAF_ADDINS_PATH`, `CAF_UIC_PATH` → `<platform>\caf` |
| Absolute-path platforms | PDMS 12.1, OH 12.1 |
| Editor settings | `HKEY_CURRENT_USER\Software\PML Unit` |
| Failure payload fields | `!!error.text`, `.line`, `.command`, `.callstack` |

| Runner argument | Meaning |
|---|---|
| `testCaseName` | object name, e.g. `VesselDataTest` |
| `testName` | method name without the dot, e.g. `testCylinderVolume` |
| `hasSetup` | flag the C# side derives from the parsed file |
| `hasTearDown` | same |

## Key Takeaways

1. Two halves — knowing which half is failing halves the debugging.
2. `PMLLIB` gets *appended*; the addin and UIC paths are separate variables.
3. PDMS/OH 12.1 need absolute paths in the addin XML; E3D 2.1 does not.
4. `rehash` for new files, `reload object` for edited ones.
5. Failures reach the UI as `!!error.text` + call stack, so messages are the whole report.
6. `.setup()`/`.tearDown()` invocation is upstream-flag-dependent; make tests self-sufficient.

## Connects To

- **Ch 1**: discovery rules the runner applies.
- **Ch 4**: reading what arrives in the detail pane.
- **Ch 6**: making a whole suite run repeatably.
- **`aveva-dev-pml` ch01 / ch10**: PMLLIB resolution, `pml rehash all`, and `.pmladd`/CAF registration.
- **`aveva-dev-dotnet` ch01**: CAF addin/UIC fundamentals behind the runner window.

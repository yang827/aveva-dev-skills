# pml-studio — AVEVA PML Studio 1.1 syntax checker

Wraps the **official parser and AST checker** from AVEVA PML Studio 1.1
(`Aveva.Pml.dll` + `Irony.dll`) in a command-line tool the skill can run
after generating or editing PML.

The official `Aveva.Pml.dll` and `Irony.dll` (plus the interop dependency)
are **bundled in `bin\`**, so the checker is self-contained: no Studio
installation is required at runtime. It does **not** launch the IDE, open a
project, or execute PML. Unlike the offline tree-sitter gate in
[`../pml-parse/`](../pml-parse/), this reports Studio's own `AstReport`
messages (Errors, Warnings, Info), including syntax errors, naming-style
warnings, and deprecation notes.

## Requirements

| Requirement | Notes |
| --- | --- |
| Windows + .NET Framework 4.x | Already present on supported Windows |
| 32-bit process (x86) | Studio's `Aveva.Pml.dll` is x86; the compiled exe targets x86, do not rebuild as AnyCPU/x64 |
| `bin\Aveva.Pml.dll`, `bin\Irony.dll` | Bundled official Studio 1.1 runtime assemblies (see [Runtime provenance](#runtime-provenance)) |
| `bin\Microsoft.VisualStudio.TextManager.Interop.dll` | Bundled 7.1.40304.0 interop assembly required by `Aveva.Pml.dll` |
| AVEVA PML Studio 1.1 installation | **Optional.** Only needed if you want to override the bundled runtime via `-StudioPath` or `PML_STUDIO_HOME` |

## Usage

Run from the skill folder (or use the full path to the script):

```powershell
# single file — Studio parser + AST report
.\tools\pml-studio\check-pml.ps1 C:\work\myapp\myfunction.pmlfnc

# whole project folder
.\tools\pml-studio\check-pml.ps1 C:\work\myapp -Recurse -Out studio-report.txt

# CI-style gate: errors only, machine-readable JSON
.\tools\pml-studio\check-pml.ps1 C:\work\myapp -Recurse -ErrorsOnly -Json

# also fail on naming-style warnings
.\tools\pml-studio\check-pml.ps1 C:\work\myapp -Recurse -Strict

# override with another Studio 1.1 installation (optional)
.\tools\pml-studio\check-pml.ps1 C:\work\myapp -StudioPath 'E:\AVEVA PML Studio 1.1'
```

If script execution is blocked:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\pml-studio\check-pml.ps1 C:\work\myapp -Recurse
```

### Options

| Option | Meaning |
| --- | --- |
| `-Path <file-or-folder>` | Required. A single file (any extension) or a folder. Folder scans take `.pml .pmlobj .pmlfnc .pmlfrm .pmlcmd .pmlmac .mac .pmldat .pmldbg` |
| `-Recurse` | Recurse into subfolders |
| `-ErrorsOnly` | Print/count only `Error` diagnostics (same as `--min-level error`) |
| `-Info` | Also include `Info` diagnostics such as deprecation notes (default: Error + Warning) |
| `-Strict` | Exit 2 on warnings too (default: only errors fail the gate) |
| `-Json` | Emit JSON instead of text |
| `-StudioPath <dir>` | Optional override: Studio install root or its `Extensions\Application` directory whose `Aveva.Pml.dll` / `Irony.dll` should be used instead of the bundled runtime. `PML_STUDIO_HOME` is honored when `-StudioPath` is omitted; otherwise the bundled `bin\` runtime is used |
| `-PmlLib <dir>` | PMLLIB lookup root for AST global resolution; defaults to this skill's bundled `PMLLIB` |
| `-Out <file>` | Also write the report as UTF-8 to a file |

### Exit codes

| Code | Meaning |
| --- | --- |
| `0` | No errors (warnings/info may still be reported; use `-Strict` to fail on warnings) |
| `2` | At least one `Error` at the selected level (or a `Warning` when `-Strict` is set) |
| `1` | Tool/usage error (runtime DLLs missing, bad path, internal analyzer exception) |

### Output

Text mode prints one line per finding, then a summary:

```text
files: 1
ERROR    C:\work\myapp\badfnc.pmlfnc:6:1: Syntax error, expected: ...
WARNING  C:\work\myapp\badfnc.pmlfnc:9:10: Format: result should be camel case - result

TOTAL 1  FILES_WITH_FINDINGS 1  ERRORS 1  WARNINGS 1  INFO 0  CLEAN 0
```

JSON mode emits `engine`, `runtime` (`bundled` or `studio`), `studioPath`
(directory holding the active engine assemblies — `bin\` for the bundled
runtime, or the Studio install root/app directory for an override), `pmlLib`,
`minLevel`, `strict`, `files[]` (only files with findings or internal errors;
each has `path`, `internalError`,
`diagnostics[{severity,line,column,length,message}]`), `summary`, and
`exitCode`.

`line` and `column` are **1-based** in both text and JSON output. Studio's
`ReportMessage` / Irony `SourceLocation` values are 0-based; the checker adds
1 when collecting them so editors and `file:line:column` links land on the
right character.

## What is checked, and what is not

- **Grammar by extension** (same mapping as Studio's language service):
  `.pmlobj` → object grammar, `.pmlfnc` → function grammar, `.pmlfrm` → form
  grammar, `.pmlcmd` → command grammar; everything else uses the base PML
  grammar. An explicit file with an unknown extension is parsed with the base
  grammar.
- **Diagnostics** come from Studio's `Ast(tree, fileIndex)` → `AstReport`
  (`ErrorsCount`, `WarningsCount`, `InformationCount` and the individual
  `ReportMessage`s). If parsing yields no root node, the raw parser messages
  are reported instead.
- **Not a compiler or runtime test.** No PML is executed, no AVEVA session
  or database is opened, and unresolved external runtime symbols are not
  proven to exist. Use it as a syntax/semantic lint gate, not as a substitute
  for running the code in your AVEVA environment.
- **Warnings are Studio's own lint opinions.** Delivered PMLLIB is full of
  legacy style warnings (lowercase `real`/`string`, camelCase vs UPPER_CASE
  naming, deprecated statements). The default gate therefore fails on
  `Error` only; add `-Strict` if you want a zero-warning policy.
- **Studio 1.1's grammar has coverage gaps on legacy PML.** It is the
  program's own parser, but it is stricter than the tree-sitter grammar on
  several valid delivered constructs: `VAR !x EVAL NAME FOR ALL FROM !y`,
  `linklabel` gadgets, and `return` in some form contexts are flagged. A full
  scan of the bundled `PMLLIB` (6,082 files) produced 45,948 `Error`s across
  2,944 files, while tree-sitter passes the large majority of those files.
  Treat a Studio error as a strong signal to inspect the reported line, not
  as automatic proof the PML is invalid; when the construct is valid legacy
  PML, record the Studio limitation and rely on tree-sitter + runtime testing.
- **Deliberate difference from the IDE's message list:** Studio's
  `ReportIssues.OrderAndTidy()` removes `Error` messages on any line that
  also has a `Deprecated:` `Info` message (observed on delivered
  `abaloadsymbols.pmlfnc` line 22). This tool **does not call
  `OrderAndTidy`**; it sorts messages itself so real syntax errors are never
  hidden. That is why a file can show an error here that Studio's tidied
  report hides.
- **Global lookup** uses the `PmlFileIndex` rooted at the bundled `PMLLIB`.
  Files under that tree are indexed lazily; unresolved globals degrade
  quietly to built-ins/unknowns rather than aborting the check. To resolve
  against your own library, pass `-PmlLib <your-PMLLIB-root>`.

## Contents

| File | What |
| --- | --- |
| `check-pml.ps1` | PowerShell wrapper: `-Path`, `-Recurse`, `-ErrorsOnly`, `-Info`, `-Strict`, `-Json`, `-StudioPath`, `-PmlLib`, `-Out` |
| `bin/pml-studio-check.exe` | Compiled x86 checker (21 KB) |
| `bin/Aveva.Pml.dll` | Official AVEVA PML Studio 1.1 parser/AST engine, bundled (434 KB) |
| `bin/Irony.dll` | Irony parser framework used by `Aveva.Pml.dll`, bundled (153 KB) |
| `bin/Microsoft.VisualStudio.TextManager.Interop.dll` | Bundled interop dependency required by `Aveva.Pml.dll` (112 KB) |
| `bin/AVEVA-PML-Studio-Notice.txt` | AVEVA notice file copied from the Studio 1.1 installation root |
| `Program.cs` | C# 5 source (compiles with .NET Framework 4.x `csc`) |
| `build.ps1` | Rebuilds the exe against the bundled runtime (or `-StudioPath`) |
| `tests/` | Three fixture files + `run-tests.ps1` (21 assertions, exit 0 on success) |

### Runtime provenance

Copied from `D:\AVEVA PML Studio 1.1\Extensions\Application` (Studio 1.1):

| Assembly | Size | SHA-256 |
| --- | ---: | --- |
| `Aveva.Pml.dll` | 444,168 bytes | `645c651444ea343c19ad94be6d517049579ac11e4f5c0293f1739353fac689a7` |
| `Irony.dll` | 156,424 bytes | `66035e16775859c96567830b5ce48e29ccabf0f0cdce1e166ff4104fe3405d4a` |
| `Microsoft.VisualStudio.TextManager.Interop.dll` | 114,688 bytes | `b9ec0543f9b3f7a6b49020763984753c72dbe67d678c826389578a5097a6d765` |

`Aveva.Pml.dll` lists `NHunspell` as a reference for Studio's spell-checking
UI, but the parser/AST checker never touches that code path; an isolated
directory containing only the three DLLs above and the exe runs cleanly.
The notice file from the Studio installation root is included alongside the
bundled assemblies; use of the assemblies remains subject to AVEVA's terms.

## Rebuilding

```powershell
.\tools\pml-studio\build.ps1
# or compile against a different Studio install
.\tools\pml-studio\build.ps1 -StudioPath 'E:\AVEVA PML Studio 1.1'
```

`build.ps1` invokes the 32-bit .NET Framework C# compiler
(`%WINDIR%\Microsoft.NET\Framework\v4.0.30319\csc.exe /platform:x86`). The
interop DLL is **not** generated by the build; it is the NuGet package
`Microsoft.VisualStudio.TextManager.Interop` (version 7.1.40304.0, extracted
from `Microsoft.VisualStudio.TextManager.Interop.7.1.40304.0.nupkg`, package
license <https://aka.ms/AA43ofb>). `Aveva.Pml.dll` and `Irony.dll` are
bundled in `bin\`; the build references those copies by default. If you
delete `bin\`, restore all three DLLs before rebuilding.

## Tests

```powershell
.\tools\pml-studio\tests\run-tests.ps1
# optional explicit Studio path override
.\tools\pml-studio\tests\run-tests.ps1 -StudioPath 'E:\AVEVA PML Studio 1.1'
```

The suite needs no Studio installation. It checks: clean function → exit 0 / zero findings; missing `ENDIF`
→ exit 2 with the exact line; lowercase `REAL` → two warnings, exit 0
normally and exit 2 under `-Strict`; `-ErrorsOnly` suppresses warning-only
failures but keeps real errors; folder scan + JSON counts; missing path →
exit 1. The JSON test also confirms the default run reports
`"runtime": "bundled"`.

## Relationship to `pml-parse`

| | `tools/pml-parse/` | `tools/pml-studio/` (this tool) |
| --- | --- | --- |
| Engine | tree-sitter grammar (`pml.dll`) | Official AVEVA PML Studio 1.1 parser + AST |
| Dependencies | Zero (bundled) | Bundled Studio 1.1 runtime DLLs + x86 .NET Framework; no Studio install needed |
| Verdict | `FAIL` = tree-sitter ERROR/MISSING node; ~94% clean on delivered PMLLIB | Studio Errors (fail) / Warnings / Info (lint); noisy on legacy PML |
| Best for | Fast offline structural gate | Studio's own AST/lint verdict, self-contained in the skill |

Run **both**: tree-sitter is quick; Studio catches its own syntax and
semantic lint. If they disagree, treat the Studio `Error` as a prompt to
inspect the reported line and the tree-sitter `-Tree` output for the
construct; confirm whether it is a real mistake or a Studio 1.1 grammar
limitation before changing valid code.

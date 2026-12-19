# Changelog

All notable changes to the `aveva-dev-skills` suite will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

---

## [v0.7.1] - 2026-12-19

### Added
- **Self-Contained AVEVA PML Studio 1.1 AST Checker ([`tools/pml-studio/`](skills/aveva-dev-pml/tools/pml-studio/README.md))**:
  - Wraps the official Studio 1.1 parser and AST checker (`Aveva.Pml.dll` + `Irony.dll`) in [`check-pml.ps1`](skills/aveva-dev-pml/tools/pml-studio/check-pml.ps1) and an x86 executable (`bin/pml-studio-check.exe`, .NET Framework 4.x) — no Studio installation required at runtime.
  - Bundles `Aveva.Pml.dll`, `Irony.dll`, `Microsoft.VisualStudio.TextManager.Interop.dll` (7.1.40304.0), and `AVEVA-PML-Studio-Notice.txt` in `bin/`, with optional override via `-StudioPath` or `PML_STUDIO_HOME`.
  - Reports 1-based `line:column` `ERROR` / `WARNING` / `INFO` diagnostics with `-Recurse`, `-ErrorsOnly`, `-Info`, `-Strict`, `-Json`, `-PmlLib`, and `-Out` (exit codes: `0` no errors / warnings allowed unless `-Strict`, `2` errors or `-Strict` warnings, `1` tool/usage/internal error). JSON output reports `"runtime": "bundled"` or `"studio"`.
  - Deliberately skips Studio's `ReportIssues.OrderAndTidy()` so `Error` messages on lines carrying `Deprecated:` `Info` notes are never hidden.
  - Includes `Program.cs` (C# 5), `build.ps1` (x86 rebuild), `README.md`, and a fixture-based self-test suite ([`tests/run-tests.ps1`](skills/aveva-dev-pml/tools/pml-studio/tests/run-tests.ps1), 21 assertions).
- **`parse-pml.ps1 -Studio` Convenience Passthrough**:
  - Extended [`tools/pml-parse/parse-pml.ps1`](skills/aveva-dev-pml/tools/pml-parse/parse-pml.ps1) with `-Studio` to forward `-Recurse`, `-Strict`, `-ErrorsOnly`, `-Info`, `-Json`, `-Out`, `-StudioPath`, and `-PmlLib` directly to `pml-studio/check-pml.ps1`. `-Tree` remains tree-sitter-only.

### Changed
- **Dual Syntax Gate (Core Framework 2c in `aveva-dev-pml`)**:
  - Updated [`skills/aveva-dev-pml/SKILL.md`](skills/aveva-dev-pml/SKILL.md) Section 2c to pair the offline tree-sitter gate with the official PML Studio 1.1 AST gate, documenting runtime discovery, exit codes, and known legacy coverage limits.
- **Suite-Wide Metadata Bump**:
  - Synchronized metadata version to `0.7.1` across [`aveva-dev-pml`](skills/aveva-dev-pml/SKILL.md), [`aveva-dev-dotnet`](skills/aveva-dev-dotnet/SKILL.md), [`aveva-data-model`](skills/aveva-data-model/SKILL.md), and [`aveva-pml-testing`](skills/aveva-pml-testing/SKILL.md).
- **Documentation**:
  - Updated [`README.md`](README.md) and [`README_zh.md`](README_zh.md) with the `v0.7.1` release badge, dual syntax gate descriptions, example verification prompt, benchmark matrix row, `tools/` directory layout (including `pml-studio/` and `pml-graph/`), and third-party assembly notice.

### Notes
- **Studio 1.1 legacy grammar coverage gaps**: Studio's parser flags some valid delivered PML (e.g., `VAR !x EVAL NAME FOR ALL FROM !y`, `linklabel` gadgets, `return` in some form contexts). A full scan of the bundled `PMLLIB` (6,082 files) reports 45,948 `Error`s across 2,944 files, while tree-sitter passes most of them. Treat Studio errors as a prompt to inspect the line — do not rewrite valid legacy code solely to appease the parser.
- **Third-party notice**: Use of the bundled Studio 1.1 assemblies remains subject to AVEVA's terms; see [`AVEVA-PML-Studio-Notice.txt`](skills/aveva-dev-pml/tools/pml-studio/bin/AVEVA-PML-Studio-Notice.txt).
- **Tree-sitter baseline unchanged**: `parse-pml.ps1` (without `-Studio`) and `bench-pmllib.ps1` keep their existing CLI, exit codes, and ~94.02% baseline.

---

## [v0.6.0] - 2026-11-06

### Added
- **`aveva-pml-testing` — PML Unit test-suite skill (fourth skill in the suite)**:
  - [`SKILL.md`](skills/aveva-pml-testing/SKILL.md): the five-rule test-case contract, `PmlAssert` semantics with the traps that actually bite, the `pml.index` registration format, and the offline gate workflow. Sits alongside the existing three skills under `skills/`.
  - Six chapters: discovery/lifecycle, assertions, running in product, diagnostics/triage, database & model code, suite architecture & CI.
  - Offline conformance gate [`tools/test-pml-tests.ps1`](skills/aveva-pml-testing/tools/test-pml-tests.ps1): 23 rules (E001–E012, W001–W009, I002–I003) re-implementing upstream `SimpleTestCaseParser`, `TestCase.NameRegex`, `Test.NameRegex`, `IndexFile.ParseFile` and `FileIndexTestCaseProvider`. Catches the failure modes where the runner shows *nothing*: missing `/dir/` line, entries before it, extension-less entries, comment lines in the index, `ANY`-typed members, and a suite root outside `PMLLIB`.
  - 39-assertion regression self-test [`tools/tests/run-tests.ps1`](skills/aveva-pml-testing/tools/tests/run-tests.ps1).
  - MIT-licensed reference material: upstream's `PmlAssertTest` / `PmlTestCycleHelper` / `PmlTestRunnerTest` suites plus the `pmlassert.pmlobj` / `pmltestrunner.pmlobj` framework files, in [`assets/`](skills/aveva-pml-testing/assets/).
  - Annotated templates (`vesseldataTest.pmlobj` + its testable UDO) and 61 PML snippets that all pass the bundled tree-sitter parser.
- **Measured eval baseline** (3 tasks × with/without skill, programmatic grading, 24-assertion grader self-test): pass rate 1.00 with the skill vs 0.49 without; the largest gaps are on "runner shows zero tests" diagnosis (4/4 vs 1/4) and on producing a *compilable* test file (`member .x is ANY` and underscored test names are the recurring failure).
- **Harness Compatibility**:
  - Added official badge and setup instructions for **[DeepSeek Harness (dsh)](https://github.com/deepseek-ai/deepseek-harness)** (`~/.dsh/skills/` and project-local `.dsh/skills/`).

### Notes
- `aveva-dev-pml` is unchanged; the new skill reuses its parser via `-Parse` when both are installed side by side.

---

## [v0.5.0] - 2026-10-28

### Added
- **Queryable PML Code Graph (`tools/pml-graph/` + `graph/`)**:
  - New [`build-pml-graph.ps1`](skills/aveva-dev-pml/tools/pml-graph/build-pml-graph.ps1) extracts definitions, calls, callbacks, member ownership, CDB paths and interop from all 6,075 PMLLIB sources, reusing the existing tree-sitter CLI and `pml.dll` — still zero dependencies (no Node.js, compiler, network or Graphviz).
  - Committed artifact [`graph/pml-graph.tsv.gz`](skills/aveva-dev-pml/graph/pml-graph.tsv.gz): 69,459 nodes / 218,280 edges, ~3 MB gzipped, byte-deterministic across rebuilds.
  - New [`query-graph.ps1`](skills/aveva-dev-pml/tools/pml-graph/query-graph.ps1) with six modes: `-WhoCalls`, `-CallsOf`, `-CallbacksInto`, `-FilesForDbPath`, `-Module`, `-Find`.
  - Measured coverage on the delivered snapshot: **99.76%** of `!!global` calls resolve to a declaring file, **96.12%** of callback targets resolve; unresolved names are listed verbatim in `pml-graph.meta.json`.
  - `-Check` mode detects a stale graph via a source fingerprint (path + size of every scanned file), exiting 2 on drift.
  - Fixture-based regression suite [`tests/run-tests.ps1`](skills/aveva-dev-pml/tools/pml-graph/tests/run-tests.ps1): 34 assertions covering node kinds, overload handling, call/callback resolution, ownership, CDB paths, imports, metadata consistency, query modes and rebuild determinism.
- **Core Framework 2d (Code Graph)**:
  - Added Section 2d to [`skills/aveva-dev-pml/SKILL.md`](skills/aveva-dev-pml/SKILL.md) directing agents to query the graph before walking source files, with the documented scope limits (syntax-level, no local-variable method resolution).

### Notes
- Grammar and parser behaviour are unchanged; `parse-pml.ps1` and `bench-pmllib.ps1` keep their existing CLI, exit codes and ≈94.02% baseline.

---

## [v0.4.0] - 2026-10-27

### Added
- **Zero-Dependency Offline PML Syntax Checker (`tools/pml-parse/`)**:
  - Integrated standalone Tree-sitter CLI (`bin/tree-sitter.exe` v0.27.1) and precompiled PML grammar library (`bin/pml.dll`).
  - Complete offline execution with zero external prerequisites: no Node.js, npm, C/C++ compiler, or network connectivity required.
  - Added [`parse-pml.ps1`](skills/aveva-dev-pml/tools/pml-parse/parse-pml.ps1) for validating individual files, projects, or directories (`-Recurse`), with AST inspection support (`-Tree`).
- **Mandatory 0-FAIL Quality Gate (Core Framework 2c)**:
  - Added Core Framework 2c to [`skills/aveva-dev-pml/SKILL.md`](skills/aveva-dev-pml/SKILL.md), requiring all newly generated or edited PML code (`.pml`, `.pmlobj`, `.pmlfnc`, `.pmlfrm`, `.mac`) to achieve 0 FAIL prior to user delivery.
- **Industrial PMLLIB Baseline Benchmark (94.02%)**:
  - Added [`bench-pmllib.ps1`](skills/aveva-dev-pml/tools/pml-parse/bench-pmllib.ps1) as a continuous parser sanity gate.
  - Achieved a **94.02%** clean parse baseline across the 6,075 bundled official AVEVA PMLLIB files (5,712 OK), with 22/22 unit corpus tests passing.
- **Verified Engineering Idioms (Section 10)**:
  - Added Section 10 to [`skills/aveva-dev-pml/references/pmllib-idioms.md`](skills/aveva-dev-pml/references/pmllib-idioms.md) detailing officially verified patterns for console print (`$P`) and numeric input gadgets (`numericinput` vs `text ... is REAL`) with line citations to delivered PMLLIB files.

### Fixed
- **Grammar False Positives (25 Official Files Rescued, 0 Regressions)**:
  - Fixed `$P` free text output containing trailing dots or ellipses (`$P ... starts...`, `$p Working....`), aligning parser behavior with the runtime command processor.
  - Added complete keyword and clause stack support for `numericinput` gadgets (`label`, `tagwidth`, `anchor`, `at`, `callback`, `range`, `ndp`, `width`).
  - Rescued 25 previously failing delivered PMLLIB files with zero regressions.

### Changed
- **Suite-Wide Metadata Bump**: Synchronized metadata version to `0.4.0` across [`aveva-dev-pml`](skills/aveva-dev-pml/SKILL.md), [`aveva-dev-dotnet`](skills/aveva-dev-dotnet/SKILL.md), and [`aveva-data-model`](skills/aveva-data-model/SKILL.md).
- **Documentation**: Updated [`README.md`](README.md) and [`README_zh.md`](README_zh.md) with the `v0.4.0` release badge, `tools/pml-parse/` directory layout, and evaluation comparison matrices.

---

## [v0.3.1] - 2026-10-13

### Added
- **Anti-Hallucination Core Rules for PML (`aveva-dev-pml`)**:
  - **Core Framework 10 (Prohibition of `null` & Typed Empty Returns)**: Eliminated AI hallucinations from Java/C#/Python habits (`return null`, `!x.null()`, `!x eq null`). Clarified engine behaviors (`CP: Syntax error` and `Method <STRING>.NULL() not found`). Standardized typed empty return idioms (`return ''`, `return object DBREF()`, `return object ARRAY()`) and call-site checks (`.unset()`, `.eq('')`, `undefined()`, `.badRef()`).
  - **Core Framework 11 (Bang-Prefix Arity Discipline)**: Established that built-in session globals (`!!CE`, `!!ALERT`, `!!edgCntrl`, `!!evar`) strictly exist in double-bang form only; single-bang `!ce` is an unassigned local variable. Standardized direct access (`!!ce.xxx`) and entry snapshots (`!ce = !!ce`).
- **Cross-Reference Sync**: Updated `ch02-variables-data-types.md`, `ch05-pml2-functions-methods.md`, `cheatsheet.md`, and `glossary.md` with anti-pattern tables and rules.

### Changed
- **Suite Version Alignment**: Upgraded metadata version to `0.3.1` across all three skills (`aveva-data-model`, `aveva-dev-dotnet`, `aveva-dev-pml`).

---

## [v0.3.0] - 2026-10-12

### Added
- **`aveva-data-model` Skill**:
  - Added new dedicated skill covering the DABACON database hierarchy and architecture across 17 chapters.
  - Comprehensive coverage of Catalogue, Design, Draft, Manu, Global, Property, Schematic, Spooler, System, and Transaction databases.
  - Added pseudo-attributes (`ch15`) and keyword-to-attribute mapping references (`ch16`, `ch17`).
  - Added companion files: `cheatsheet.md`, `glossary.md`, and `patterns.md`.

### Changed
- **Comment Formatting Discipline**: Enforced strict comment formatting across code examples and chapters.
- **Suite Version Alignment**: Upgraded metadata version across all skills to `0.3.0`.
- **Documentation**: Documented `aveva-data-model` across bilingual READMEs.

---

## [v0.2.0] - 2026-10-10

### Added
- **Bundled Delivered PMLLIB Snapshot**: Bundled an offline snapshot of AVEVA-delivered PML source (~6,075 files: `.pmlfrm`, `.pmlfnc`, `.pmlobj`) under `skills/aveva-dev-pml/PMLLIB/` as authoritative syntax ground truth.
- **Verified PMLLIB Index & Idioms**:
  - Added `references/pmllib-index.md` indexing module, flags, lines, and descriptions for all bundled files.
  - Added `references/pmllib-idioms.md` with verified code patterns citing actual PMLLIB source files.
  - Added `tools/regen-pmllib-index.ps1` for automated index regeneration.

### Fixed
- **Strict PML Syntax Rules**:
  - **Post-attached `HANDLE`**: Enforced rule that `HANDLE ... ENDHANDLE` must follow the failing statement, never wrap it.
  - **`ANY` Type Restrictions**: Clarified `is ANY` is only valid as a signature-position parameter/return specifier, forbidden for standard variable declarations.
  - **Gadget `.dtext` Property**: Clarified that `.dtext` requires an `ARRAY of STRING` assignment; calling `.dtext.append()` is invalid.
  - **`PARAGRAPH` Ordering**: Enforced syntax order where `at x y` position specifiers must precede `text '...'`.

### Changed
- Upgraded `aveva-dev-dotnet` and `aveva-dev-pml` skills to `0.2.0`.

---

## [v0.1.0] - 2026-10-01

### Added
- **Initial Public Release of `aveva-dev-skills`**:
  - **`aveva-dev-dotnet`**: Comprehensive developer knowledge base for AVEVA Marine & PDMS .NET development across 10 chapters (CAF Addin framework, Dabacon `DbElement`, PMLNet interop, `GridControl`, MarAPI, and Planar structural modeling).
  - **`aveva-dev-pml`**: Comprehensive knowledge base for AVEVA PML development across 20 chapters (PML 1/2 paradigms, form layouts, gadget mechanics, Event Driven Graphics, and Marine Drafting automation).
  - Production-grade design patterns (`patterns.md`), diagnostic cheatsheets (`cheatsheet.md`), and system object glossaries (`glossary.md`).
  - Fully bilingual documentation in English and Simplified Chinese (`README.md`, `README_zh.md`, `EVALS.md`, `EVALS_zh.md`).
  - Open standard compatibility for Agent Skills across OpenCode, Claude Code, Antigravity IDE, Cursor, and Windsurf.

---

[v0.7.1]: https://github.com/yang827/aveva-dev-skills/compare/v0.6.0...v0.7.1
[v0.6.0]: https://github.com/yang827/aveva-dev-skills/compare/v0.5.0...v0.6.0
[v0.5.0]: https://github.com/yang827/aveva-dev-skills/compare/v0.4.0...v0.5.0
[v0.4.0]: https://github.com/yang827/aveva-dev-skills/compare/v0.3.1...v0.4.0
[v0.3.1]: https://github.com/yang827/aveva-dev-skills/compare/v0.3.0...v0.3.1
[v0.3.0]: https://github.com/yang827/aveva-dev-skills/compare/v0.2.0...v0.3.0
[v0.2.0]: https://github.com/yang827/aveva-dev-skills/compare/v0.1.0...v0.2.0
[v0.1.0]: https://github.com/yang827/aveva-dev-skills/releases/tag/v0.1.0

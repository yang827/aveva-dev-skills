# Advanced Harnesses

Upstream PML Unit gives you one execution model: a CAF window, one test at a time, results in a tree. That is fine for authoring and terrible for automation. This file collects the patterns that let a suite run without a human, plus the property-based assertions that make a PML test say more than `equal`.

Everything here is plain PML on top of `PmlTestRunner`; there is no extra dependency.

---

## 1. Headless result contract

`PmlTestRunner.run(case, method, hasSetup, hasTearDown)` returns an `ARRAY`:

| Return | Meaning |
|---|---|
| empty `ARRAY` | the test passed |
| non-empty `ARRAY` | the test failed; slot 1 is `!!error.text`, then line, command, and the flattened call stack |

So "did it pass" is `!result.empty()`. Never inspect a fixed slot count — the call-stack length varies with trap depth.

```pml
!runner = object PMLTESTRUNNER()
!result = !runner.run('VolumeDimTest', 'testCalculateVolume', false, false)
if (!result.empty()) then
    $P FAIL: $!<result[1]>
endif
```

---

## 2. Generated case list

The runner needs `(case, method)` pairs. Derive them from `pml.index` + a regex over each file, at build time, and emit a PML object the batch driver consumes. The offline gate already implements the parse half, so reuse its `-Json` output rather than writing a second parser:

```powershell
# generate-caselist.ps1 (excerpt)
$json = & .\test-pml-tests.ps1 -Path $suite -Index (Join-Path $suite 'pml.index') -Recurse -Json | ConvertFrom-Json
# findings[].file/.line give locations; pair with a regex over each *test.pmlobj
Get-ChildItem $suite -Recurse -Filter '*test.pmlobj' | ForEach-Object {
  $case = [System.IO.Path]::GetFileNameWithoutExtension($_.Name)
  Select-String -Path $_.FullName -Pattern '^\s*define method \.(test[A-Za-z0-9]*)\s*\(\s*!\w+\s+is\s+PmlAssert' |
    ForEach-Object { "$case|$($_.Matches[0].Groups[1].Value)" }
} | Set-Content caselist.txt
```

Then either embed the list in the driver, or read it at run time with `FILE`:

```pml
define method .loadCases(!path is STRING) is ARRAY
    !file = object FILE(!path)
    !lines = !file.readFile()
    handle ANY
        return object ARRAY()
    endhandle
    return !lines
endmethod
```

Reading files from PML is `object FILE(...)` + `.readFile()`; the risky call goes first with a trailing `handle` (see `aveva-dev-pml` ch04). A missing case list must fail loudly, not silently run zero tests.

---

## 3. Console REPL harness

When you cannot rebuild the CAF addin — or you are on a product version whose addin folder is unavailable — drive tests from the command line:

```pml
-- paste once per session
!runner = object PMLTESTRUNNER()
!runner.refreshIndex()
$P ready: $!<!!evarSplit('PMLLIB')[1]>

-- then, per test
!r = !runner.run('VolumeDimTest', 'testCalculateVolume', false, false)
if (!r.empty()) then
    $P FAIL $!<r[1]>
else
    $P PASS
endif
```

`refreshIndex()` issues `pml index`, which re-reads the index files — the same thing the runner window's refresh button does. Use it after editing a test file instead of restarting the product.

This harness is enough for a nightly job: launch the product in batch mode with a `.mac` that runs the driver, scrape the `PML-UNIT` prefixed lines, exit with the failure count.

---

## 4. Property-based assertions

PML has no quickcheck. What it does have is arrays, `DO`, and deterministic expression evaluation, so a small property harness fits in one object:

```pml
define object VesselPropertiesTest
    member .samples is ARRAY
endobject

-- ARRAY construction is append-only in practice: `object ARRAY()` then
-- .append(...). Build each probe as a two-element ARRAY of REAL.
define method .addSample(!diameter is REAL, !height is REAL)
    !pair = object ARRAY()
    !pair.append(!diameter)
    !pair.append(!height)
    !this.samples.append(!pair)
endmethod

define method .setup()
    !this.samples = object ARRAY()
    !this.addSample(100.0, 2000.0)
    !this.addSample(900.0, 5000.0)
    !this.addSample(0.001, 0.001)
    !this.addSample(1000000.0, 0.000001)
endmethod

define method .testVolumeAlwaysPositive(!assert is PmlAssert)

    do !pair values !this.samples
        !vessel = object VESSELDATA('probe', !pair[2].real(), !pair[1].real())
        !volume = !vessel.cylinderVolume()
        !assert.greaterThan(!volume, 0.0, 'non-positive volume for d=' & !pair[1].string() & ' h=' & !pair[2].string())
    enddo

endmethod

define method .testVolumeScalesWithHeight(!assert is PmlAssert)

    !small = object VESSELDATA('a', 1000.0, 100.0).cylinderVolume()
    !large = object VESSELDATA('b', 2000.0, 100.0).cylinderVolume()

    !ratio = !large / !small
    !fmt = object FORMAT()
    !fmt.dp = 3
    !assert.equal(!ratio.string(!fmt), '2.000', 'doubling height must double volume')

endmethod
```

Two properties worth having on almost any calculation: **invariants** (sign, bounds, monotonicity) and **scaling laws** (double one input, predict the ratio). Both catch formula errors that a single hand-computed value cannot.

---

## 5. Golden-file comparison

For formatting, report, and export logic — anything whose output is text — compare against a checked-in expected file:

```pml
define method .testSpecReportMatchesGolden(!assert is PmlAssert)

    -- the production side writes lines into an ARRAY; the golden is read back
    -- as an ARRAY of lines by FILE.readFile()
    !actual = !!buildSpecReportLines('A1-S-2')

    !goldenFile = object FILE(!this.fixturePath('spec-a1-s-2.txt'))
    !expected = !goldenFile.readFile()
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

Rules that keep golden tests useful:

- **Make the production function return lines, not write a file.** `!!buildSpecReportLines(...)` is assertable; a function that writes `C:\temp\...` and returns nothing is not.
- **Never regenerate the golden automatically** in the same run that compares it — a broken generator then blesses its own output.
- **Assert the line count first**, so a truncation reports one clear failure instead of a hundred line diffs.
- **Keep goldens small.** If the fixture is 4000 lines, assert on a digest or on selected lines; a wall of diffs will be skipped by reviewers.

---

## 6. Driving the C# runner from outside

If you want the *window*'s behaviour (grouping, timing, per-test events) without clicking, the C# side is a library too: `PmlTestRunner` implements `AsyncTestRunner` with `RunAsync(IEnumerable<Test>)`, `TestCompleted` and `RunCompleted` events, and `CancelAsync()`. That is only useful if you are writing your own addin — for a headless suite, the PML harness above is simpler and needs no AVEVA DLLs to build.

---

## What this cannot do

- **No parallel execution.** PML is single-threaded and the session is shared; tests run in sequence.
- **No fixtures built by UI.** Anything you would click must be constructed by code or read from data.
- **No isolation from `!!globals`.** They persist for the session; clean them in `tearDown` or design tests that tolerate them.
- **No assertion on dialogs.** Alerts, forms and 3D views are not observable ([ch02](../chapters/ch02-assertions-and-pmlassert.md)).

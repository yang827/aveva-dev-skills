<#
.SYNOPSIS
  Static conformance check for PML Unit test cases (.pmlobj). Offline, no AVEVA host needed.
.DESCRIPTION
  Mirrors the discovery pipeline PmlUnit actually applies at runtime, so contract
  violations surface here instead of as a silently-missing test case in the
  runner window.

  Pipeline being modelled (upstream v0.4.0):
    1. FileIndex      walks every <root>/pml.index under PMLLIB
    2. name filter    path.EndsWith("test.pmlobj", OrdinalIgnoreCase)
    3. SimpleTestCaseParser   line-oriented, throws ParserException (caught, silent)
    4. Test.NameRegex throws ArgumentException (NOT caught -> can break the load)

  Checks:
    E001  test case name must start with a letter, letters/digits only (TestCase.NameRegex)
    E002  exactly one "define object" per file, name equal to the file base name
    E003  every .test* method takes exactly one parameter typed PmlAssert
    E004  .setup / .tearDown take zero parameters
    E005  test method names letters/digits only (Test.NameRegex; the throw escapes discovery)
    E006  every file listed in pml.index exists on disk
    E007  tree-sitter reported ERROR nodes (-Parse)
    E008  ANY used in a member or local position (ANY is signature-position only)
    E009  pml.index has no "/dir/" line at all -- every file entry is discarded
    E010  index entry appears before the first "/dir/" line -- dropped silently
    E011  the suite root is not reachable from PMLLIB (runner will show an empty tree)
    E012  a comment line in pml.index -- the format has no comments, so it is
          read as a file name and joins the current directory
    W001  *.test.pmlobj file with no .test* method
    W002  .test* parameter without an "is <TYPE>" declaration
    W003  test file not reachable from the given pml.index
    W004  duplicate test method name inside one test case
    W005  "null" used as an executable token (PML has no null)
    W006  single-bang read of a built-in session global where the global is meant
    W007  trailing inline "--" comment after a statement (invalid PML syntax)
    W008  two test files declare the same object name
    W009  a file that looks like a test case but does not end in "test.pmlobj"
    I002  file name is not lowercase (only bites on case-sensitive PMLLIB hosts)
    I003  bundled tree-sitter syntax gate not found, -Parse skipped

  Rule sources: PmlUnit/TestCaseParser.cs, TestCase.cs, Test.cs, IndexFile.cs,
  FileIndex.cs, FileIndexTestCaseProvider.cs.
  Exit codes: 0 = clean (warnings allowed), 2 = at least one error, 1 = usage/tool error.
.EXAMPLE
  .\test-pml-tests.ps1 -Path .\pmllib-tests -Recurse
.EXAMPLE
  .\test-pml-tests.ps1 -Path .\pmllib-tests -Index .\pmllib-tests\pml.index -Json
.EXAMPLE
  .\test-pml-tests.ps1 -Path .\pmllib-tests -Recurse -Parse   # also run the syntax gate
.EXAMPLE
  .\test-pml-tests.ps1 -Path .\pmllib-tests -EnvCheck          # also verify PMLLIB reaches it
#>
[CmdletBinding()]
param(
  [Parameter(Mandatory, Position = 0)]
  [string]$Path,
  [string]$Index,
  [switch]$Recurse,
  [switch]$Parse,
  [switch]$EnvCheck,
  [switch]$Json
)

$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch { }

$findings = New-Object System.Collections.ArrayList
function Add-Finding {
  param(
    [string]$Severity,
    [string]$Code,
    [string]$File,
    [int]$Line,
    [string]$Message
  )
  [void]$findings.Add([pscustomobject]@{
    severity = $Severity; code = $Code; file = $File; line = $Line; message = $Message
  })
}

# --- discovery ---------------------------------------------------------------
if (-not (Test-Path -LiteralPath $Path)) { throw "path not found: $Path" }
$resolved = (Resolve-Path -LiteralPath $Path).Path
$isDir = (Get-Item -LiteralPath $resolved).PSIsContainer
if ($isDir) {
  $allObj = @(Get-ChildItem -LiteralPath $resolved -Recurse:$Recurse -File |
    Where-Object { $_.Extension.ToLower() -eq '.pmlobj' })
} else {
  $allObj = @(Get-Item -LiteralPath $resolved)
}

# A file is a test case only when its name ends with "test.pmlobj"
# (FileIndexTestCaseProvider.GetTestCases).
$testFiles = @($allObj | Where-Object { $_.Name.ToLower().EndsWith('test.pmlobj') })
$scannedFiles = $testFiles

# Files that look like test cases but will never be discovered because the
# suffix is wrong (PlantTests.pmlobj, TestPlant.pmlobj, PlantTest.txt...).
# The gate would otherwise stay silent while the runner shows nothing.
$lookalikes = @($allObj | Where-Object {
  $_.Name.ToLower().EndsWith('test.pmlobj') -eq $false -and
  ($_.BaseName.ToLower() -match '(^test|tests?$)' -or $_.BaseName.ToLower().EndsWith('tests'))
})
foreach ($lk in $lookalikes) {
  Add-Finding WARN 'W009' $lk.FullName 0 ("looks like a test case but does not end in 'test.pmlobj' -- FileIndexTestCaseProvider skips it, so the runner will not show it; rename to <name>Test.pmlobj")
}

# --- PMLLIB reachability (E011) ----------------------------------------------
# The runner resolves PMLLIB once, at addin startup. A suite root that is not on
# that path is invisible no matter how correct the files are.
# Opt-in: on a developer machine without the product installed PMLLIB is simply
# unset, which is not a defect in the suite.
if ($EnvCheck) {
  $pmllib = [Environment]::GetEnvironmentVariable('PMLLIB')
  if ([string]::IsNullOrWhiteSpace($pmllib)) {
    Add-Finding ERROR 'E011' $resolved 0 "PMLLIB is not set in this shell -- in the product, set PMLLIB=%PMLLIB%;<suite root> in custom_evars.bat and restart (the addin reads it once at startup)"
  } else {
    $rootDir = if ($isDir) { $resolved } else { (Split-Path -Parent $resolved) }
    $roots = @($pmllib -split ';')
    if ($roots.Count -le 1) { $roots = @($pmllib -split ' ') }
    $roots = @($roots | Where-Object { $_ -and $_.Trim() } | ForEach-Object { $_.Trim().TrimEnd('\') })
    $hit = $false
    foreach ($r in $roots) {
      if ([string]::IsNullOrWhiteSpace($r)) { continue }
      if (-not [System.IO.Path]::IsPathRooted($r)) { continue }
      try {
        $full = [System.IO.Path]::GetFullPath($r).TrimEnd('\')
        if ($rootDir.ToLower().StartsWith($full.ToLower())) { $hit = $true; break }
      } catch { }
    }
    if (-not $hit) {
      Add-Finding ERROR 'E011' $resolved 0 ("suite root is not under any PMLLIB entry -- append it: set PMLLIB=%PMLLIB%;" + $rootDir + " in custom_evars.bat, then restart. PMLLIB entries seen: " + ($roots -join ' | '))
    }
  }
}

# --- pml.index membership ----------------------------------------------------
if ($Index) {
  if (-not (Test-Path -LiteralPath $Index)) { throw "index not found: $Index" }
  $indexPath = (Resolve-Path -LiteralPath $Index).Path
  $indexDir = Split-Path -Parent $indexPath
  $indexEntries = New-Object System.Collections.ArrayList
  $currentDir = $null
  $lineNo = 0
  $sawDir = $false
  foreach ($raw in [System.IO.File]::ReadAllLines($indexPath)) {
    $lineNo++
    $line = $raw.Trim()
    if ($line -eq '') { continue }
    if ($line.StartsWith('/')) {
      # IndexFile.ParseFile: a "/dir/" line switches the base directory for the
      # file lines that follow it; anything before the first one is discarded.
      $sawDir = $true
      $sub = $line.Substring(1).Replace('/', [System.IO.Path]::DirectorySeparatorChar)
      $currentDir = [System.IO.Path]::GetFullPath((Join-Path $indexDir $sub))
      continue
    }
    if ($line.StartsWith('--') -or $line.StartsWith('$*')) {
      # IndexFile has no comment syntax: every non-empty line that does not start
      # with '/' is treated as a file name and joined to the current directory.
      Add-Finding ERROR 'E012' $indexPath $lineNo ("comment line '" + $line + "' is not supported by pml.index -- PmlUnit reads it as a file name; delete it")
      continue
    }
    if ($null -eq $currentDir) {
      Add-Finding ERROR 'E010' $indexPath $lineNo ("entry '" + $line + "' appears before any '/dir/' line and is discarded by PmlUnit -- add a '/' line at the top of the index")
      continue
    }
    [void]$indexEntries.Add([pscustomobject]@{
      name = $line; full = (Join-Path $currentDir $line); line = $lineNo
    })
  }
  if (-not $sawDir) {
    Add-Finding ERROR 'E009' $indexPath 1 "no line starts with '/' -- PmlUnit keeps its base directory null and discards every file entry, so the suite is empty"
  }
  $listed = @{}
  foreach ($e in $indexEntries) {
    $listed[$e.full.ToLower()] = $true
    if (-not (Test-Path -LiteralPath $e.full)) {
      Add-Finding ERROR 'E006' $indexPath $e.line ("listed file does not exist: " + $e.full)
    }
  }
  foreach ($f in $testFiles) {
    if (-not $listed.ContainsKey($f.FullName.ToLower())) {
      Add-Finding WARN 'W003' $f.FullName 0 ("not listed in " + (Split-Path -Leaf $indexPath) +
        " -- PmlUnit only discovers files reachable from a pml.index under PMLLIB")
    }
  }
}

# --- per-file rules ----------------------------------------------------------
$globalNames = @('ce','alert','edgcntrl','messagefile','error','evar','evarsplit','batchparam','gphdrawlists','fmsys')
$seenObjects = @{}   # lowercased object name -> file name

foreach ($f in $scannedFiles) {
  $base = [System.IO.Path]::GetFileNameWithoutExtension($f.Name)
  $lines = [System.IO.File]::ReadAllLines($f.FullName)

  if ($base -notmatch '^[A-Za-z][A-Za-z0-9]*$') {
    Add-Finding ERROR 'E001' $f.FullName 1 ("test case name '" + $base + "' must start with a letter and contain letters and digits only (TestCase.NameRegex)")
  }
  if ($base -cnotmatch '^[a-z]') {
    Add-Finding INFO 'I002' $f.FullName 1 ("file name is not lowercase ('" + $base + "') -- keep the file lowercase; the object inside carries the CamelCase name")
  }

  $objDecl = @()
  $methods = @()
  $inBlockComment = $false
  $locallyAssigned = @{}
  for ($i = 0; $i -lt $lines.Count; $i++) {
    $text = $lines[$i]
    $trim = ($text -replace '\s+', ' ').Trim()
    if ($inBlockComment) {
      if ($text.Contains('$)')) { $inBlockComment = $false }
      continue
    }
    if ($trim.StartsWith('$(')) { $inBlockComment = $true; continue }
    if ($trim.StartsWith('--')) { continue }

    if ($trim -imatch '^define object ') {
      $objDecl += [pscustomobject]@{ name = $trim.Substring(14).Trim(); line = $i + 1 }
    } elseif ($trim -imatch '^define method \.') {
      $sig = $trim.Substring(15)
      $po = $sig.IndexOf('(')
      $pc = $sig.IndexOf(')')
      $mName = if ($po -ge 0) { $sig.Substring(0, $po).Trim() } else { $sig.Trim() }
      $paramsRaw = if ($po -ge 0 -and $pc -gt $po) { $sig.Substring($po + 1, $pc - $po - 1).Trim() } else { '' }
      $paramList = @()
      if ($paramsRaw -ne '') { $paramList = @($paramsRaw -split ',') }
      $types = @()
      $typed = $true
      foreach ($p in $paramList) {
        if ($p -imatch '\sis\s+(.+)$') { $types += $Matches[1].Trim() } else { $typed = $false }
      }
      $methods += [pscustomobject]@{
        name = $mName; line = $i + 1; arity = $paramList.Count
        types = $types; allTyped = $typed; raw = $trim
      }
    }

    # Strip string and |literal| bodies so diagnostics text is never flagged.
    $stripped = ($text -replace "'[^']*'", "''") -replace '\|[^|]*\|', '||'

    if ($stripped -match '(?i)\bnull\b') {
      Add-Finding WARN 'W005' $f.FullName ($i + 1) "the token 'null' does not exist in PML -- use a typed empty value ('' / object DBREF() / object ARRAY())"
    }

    # A single-bang use is only wrong when the name is READ without having been
    # assigned earlier in the file. "!ce = ..." and the snapshot idiom
    # "!ce = !!ce" both make later reads legal.
    foreach ($g in $globalNames) {
      $pat = '(?i)(?<![!A-Za-z0-9_])!' + [regex]::Escape($g) + '(?![A-Za-z0-9_])'
      $assignPat = '(?i)(?<![!A-Za-z0-9_])!' + [regex]::Escape($g) + '\s*(=[^=]|is\s)'
      if ($stripped -match $assignPat) { $locallyAssigned[$g] = $true }
      if (($stripped -match $pat) -and (-not $locallyAssigned.ContainsKey($g))) {
        Add-Finding WARN 'W006' $f.FullName ($i + 1) ("single-bang '!" + $g + "' is a local variable, not the session global -- use '!!" + $g + "' or snapshot it first ('!v = !!v')")
      }
    }

    if ($stripped -match '\S\s+--\s') {
      Add-Finding WARN 'W007' $f.FullName ($i + 1) "inline '--' comment after a statement is invalid PML syntax -- move the note to its own '--' line above"
    }

    # ANY is a signature-position type specifier only: "member .x is ANY" or
    # "!x is ANY" declares a variable of type ANY, which PML rejects.
    if ($trim -imatch '^member\s+\.\w+\s+is\s+ANY$' -or $trim -imatch '^!\w+\s+is\s+ANY$') {
      Add-Finding ERROR 'E008' $f.FullName ($i + 1) ("ANY is legal only in a parameter or return declaration -- '" + $trim + "' will not compile; name a concrete type")
    }
  }

  if ($objDecl.Count -ne 1) {
    Add-Finding ERROR 'E002' $f.FullName 1 ("expected exactly one 'define object' (found " + $objDecl.Count + ") -- SimpleTestCaseParser throws and PmlUnit drops the file silently")
  } elseif ($objDecl[0].name -ine $base) {
    Add-Finding ERROR 'E002' $f.FullName $objDecl[0].line ("object name '" + $objDecl[0].name + "' must match the file name '" + $base + "'")
  }
  if ($objDecl.Count -eq 1) {
    $key = $objDecl[0].name.ToLower()
    if ($seenObjects.ContainsKey($key)) {
      Add-Finding WARN 'W008' $f.FullName $objDecl[0].line ("duplicate test case name '" + $objDecl[0].name + "' (also in " + $seenObjects[$key] + ")")
    } else { $seenObjects[$key] = $f.Name }
  }

  $testMethods = @($methods | Where-Object { $_.name -imatch '^test' })
  if ($testMethods.Count -eq 0) {
    Add-Finding WARN 'W001' $f.FullName 1 "no '.test*' method found -- this file is discovered as a test case but contributes zero tests"
  }
  $seenTests = @{}
  foreach ($m in $testMethods) {
    if ($m.name -cnotmatch '^[A-Za-z][A-Za-z0-9]*$') {
      Add-Finding ERROR 'E005' $f.FullName $m.line ("test name '." + $m.name + "' is invalid (Test.NameRegex = ^[a-z][a-z0-9]*$) -- the ArgumentException escapes discovery and can fail the whole load")
    }
    if ($seenTests.ContainsKey($m.name.ToLower())) {
      Add-Finding WARN 'W004' $f.FullName $m.line ("duplicate test method name '." + $m.name + "'")
    } else { $seenTests[$m.name.ToLower()] = $m.line }

    if ($m.arity -ne 1) {
      Add-Finding ERROR 'E003' $f.FullName $m.line ("test method must take exactly one parameter (found " + $m.arity + ") -- it will not be discovered")
    } elseif (-not $m.allTyped) {
      Add-Finding WARN 'W002' $f.FullName $m.line "test parameter has no 'is <TYPE>' declaration -- PML parameters must be typed"
    } elseif ($m.types[0] -ine 'PmlAssert') {
      Add-Finding ERROR 'E003' $f.FullName $m.line ("test parameter typed '" + $m.types[0] + "', expected 'PmlAssert'")
    }
  }
  foreach ($m in @($methods | Where-Object { $_.name -ieq 'setup' -or $_.name -ieq 'teardown' })) {
    if ($m.arity -ne 0) {
      Add-Finding ERROR 'E004' $f.FullName $m.line ("'." + $m.name + "' must take zero parameters (found " + $m.arity + ") -- PmlUnit treats it as an ordinary method and never calls it")
    }
  }
}

# --- optional syntax gate ----------------------------------------------------
if ($Parse) {
  $parseScript = Join-Path $PSScriptRoot '..\..\aveva-dev-pml\tools\pml-parse\parse-pml.ps1'
  if (Test-Path -LiteralPath $parseScript) {
    $target = if ($isDir) { $resolved } else { (Split-Path -Parent $resolved) }
    $psArgs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $parseScript, $target)
    if ($isDir) { $psArgs += '-Recurse' }
    $out = & powershell @psArgs 2>&1
    if ($LASTEXITCODE -ne 0) {
      Add-Finding ERROR 'E007' $resolved 0 "tree-sitter syntax gate reported ERROR nodes -- see parse-pml.ps1 output for file/line"
      foreach ($l in @($out)) {
        if ("$l" -match '^FAIL\s') { Add-Finding ERROR 'E007' $resolved 0 ("$l") }
      }
    }
  } else {
    Add-Finding INFO 'I003' $resolved 0 "syntax gate not found at $parseScript -- skipped (place the aveva-dev-pml skill next to this one)"
  }
}

# --- report ------------------------------------------------------------------
$errors = @($findings | Where-Object { $_.severity -eq 'ERROR' })
$warns = @($findings | Where-Object { $_.severity -eq 'WARN' })

if ($Json) {
  [pscustomobject]@{
    path = $resolved
    index = if ($Index) { (Resolve-Path -LiteralPath $Index).Path } else { $null }
    testFiles = @($scannedFiles | ForEach-Object { $_.Name })
    errors = $errors.Count
    warnings = $warns.Count
    findings = $findings
  } | ConvertTo-Json -Depth 5
} else {
  "test files: $($scannedFiles.Count)"
  foreach ($x in $findings) {
    $loc = if ($x.line -gt 0) { (Split-Path -Leaf $x.file) + ':' + $x.line } else { Split-Path -Leaf $x.file }
    "{0,-5} {1,-5} {2,-28} {3}" -f $x.severity, $x.code, $loc, $x.message
  }
  ''
  "ERROR $($errors.Count)  WARN $($warns.Count)"
}

exit $(if ($errors.Count -gt 0) { 2 } else { 0 })

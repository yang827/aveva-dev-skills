<#
.SYNOPSIS
  Regression test for tools/test-pml-tests.ps1 (the PML Unit conformance check).
.DESCRIPTION
  Builds throwaway fixture suites under the system temp directory, runs the
  checker against each, and asserts the exact finding codes it emits. Every
  fixture is generated in the test so the expectations stay next to the rule
  they pin down: if someone loosens a rule, the assertion that documents why
  the rule exists fails too.

  Runs offline. Needs only PowerShell.
.EXAMPLE
  .\run-tests.ps1
.OUTPUTS
  Exit 0 = all assertions passed, 1 = a failure, 2 = setup problem.
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch { }

$here    = $PSScriptRoot
$toolDir = Split-Path -Parent $here
$checker = Join-Path $toolDir 'test-pml-tests.ps1'
if (-not (Test-Path -LiteralPath $checker)) { throw "missing $checker" }

$checks = 0
$failures = New-Object System.Collections.Generic.List[string]

function Check([string]$what, [bool]$ok, [string]$detail) {
  $script:checks++
  if ($ok) {
    Write-Output ("  ok    {0}" -f $what)
  } else {
    Write-Output ("  FAIL  {0}{1}" -f $what, $(if ($detail) { " -- $detail" } else { '' }))
    $script:failures.Add($what)
  }
}

$utf8 = New-Object System.Text.UTF8Encoding($false)

function New-Suite {
  param([string]$Name)
  $dir = Join-Path ([System.IO.Path]::GetTempPath()) ("pmltestcheck-{0}-{1}" -f $Name, [guid]::NewGuid())
  New-Item -ItemType Directory -Force -Path $dir | Out-Null
  return $dir
}

function Write-Pml {
  param([string]$Dir, [string]$File, [string]$Text)
  $full = Join-Path $Dir $File
  $parent = Split-Path -Parent $full
  if (-not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Force -Path $parent | Out-Null }
  [System.IO.File]::WriteAllText($full, $Text.Replace("`r`n", "`n"), $utf8)
  return $full
}

function Write-Index {
  param([string]$Dir, [string[]]$Lines)
  [System.IO.File]::WriteAllText((Join-Path $Dir 'pml.index'), (($Lines -join "`r`n") + "`r`n"), $utf8)
}

# Runs the checker and returns a parsed result object.
function Invoke-Checker {
  param([string]$Target, [string]$Index, [switch]$Recurse, [string]$ParseSwitch)
  $psExe = (Get-Process -Id $PID).Path
  $psArgs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $checker, '-Path', $Target, '-Json')
  if ($Index) { $psArgs += @('-Index', $Index) }
  if ($Recurse) { $psArgs += '-Recurse' }
  if ($ParseSwitch) { $psArgs += '-Parse' }
  $raw = & $psExe @psArgs 2>&1
  $exit = $LASTEXITCODE
  $json = $null
  $text = ($raw | Out-String)
  $start = $text.IndexOf('{')
  if ($start -ge 0) {
    try { $json = $text.Substring($start) | ConvertFrom-Json } catch { $json = $null }
  }
  return [pscustomobject]@{ exit = $exit; json = $json; raw = $text }
}

function Has-Code($result, [string]$code) {
  if ($null -eq $result.json) { return $false }
  return @($result.json.findings | Where-Object { $_.code -eq $code }).Count -gt 0
}

function CodesOf($result) {
  if ($null -eq $result.json) { return @() }
  return @($result.json.findings | ForEach-Object { $_.code } | Sort-Object -Unique)
}

$work = New-Suite 'root'
try {
  Write-Output 'fixture suites...'

  # 1. A fully conformant suite must come out clean: zero errors, zero warnings.
  $ok = New-Suite 'ok'
  $null = Write-Pml $ok 'validtest.pmlobj' @'
define object ValidTest
    member .fixture is STRING
endobject

define method .setup()
    !this.fixture = 'ready'
endmethod

define method .tearDown()
    !this.fixture = ''
endmethod

define method .testSomething(!assert is PmlAssert)
    !assert.equal(1 + 1, 2, 'basic arithmetic')
endmethod
'@
  $null = Write-Pml $ok 'nottestlookalike.pmlobj' @'
define object NotTestLookalike
endobject

define method .testHelper(!assert is PmlAssert)
    !assert.fail()
endmethod
'@
  Write-Index $ok @('/', 'validtest.pmlobj')
  $r = Invoke-Checker -Target $ok -Index (Join-Path $ok 'pml.index')
  Check 'conformant suite: exit 0' ($r.exit -eq 0) ("exit " + $r.exit)
  Check 'conformant suite: no findings at all' (@($r.json.findings).Count -eq 0) (($r.raw | Select-Object -First 20) -join ' ')
  Check 'conformant suite: only *test.pmlobj files are scanned' (@($r.json.testFiles) -contains 'validtest.pmlobj' -and @($r.json.testFiles).Count -eq 1) (@($r.json.testFiles) -join ',')

  # 2. Underscores in a test method name. Test.NameRegex rejects them and the
  #    resulting ArgumentException escapes the per-file catch, so it can break
  #    the whole test load -- the worst silent-loss family.
  $u = New-Suite 'underscore'
  $null = Write-Pml $u 'sampletest.pmlobj' @'
define object SampleTest
endobject

define method .test_something(!assert is PmlAssert)
    !assert.equal(1, 1)
endmethod
'@
  $r = Invoke-Checker -Target $u
  Check 'underscore test name -> E005' (Has-Code $r 'E005') ((CodesOf $r) -join ',')
  Check 'underscore test name -> exit 2' ($r.exit -eq 2) ("exit " + $r.exit)

  # 2b. ANY in a variable/member position is a compile error in PML; it is only
  #     legal as a parameter or return type. A fixture written with
  #     "member .vessel is ANY" is a dead test that never runs.
  $any = New-Suite 'anyposition'
  $null = Write-Pml $any 'anytest.pmlobj' @'
define object AnyTest
    member .vessel is ANY
endobject

define method .testOne(!assert is PmlAssert)
    !assert.equal(1, 1)
endmethod
'@
  $r = Invoke-Checker -Target $any
  Check 'member is ANY -> E008' (Has-Code $r 'E008') ((CodesOf $r) -join ',')
  Check 'member is ANY -> exit 2' ($r.exit -eq 2) ("exit " + $r.exit)
  Check 'legal ANY parameter is not flagged' (-not (Has-Code $r 'W002')) ((CodesOf $r) -join ',')

  # 3. Missing / wrong PmlAssert parameter and non-zero-parameter setUp.
  $p = New-Suite 'params'
  $null = Write-Pml $p 'paramtest.pmlobj' @'
define object ParamTest
endobject

define method .setup(!context is STRING)
endmethod

define method .testNoArgs()
endmethod

define method .testWrongType(!assert is STRING)
endmethod

define method .testGood(!assert is PmlAssert)
    !assert.equal(2, 2)
endmethod
'@
  $r = Invoke-Checker -Target $p
  $e003 = @($r.json.findings | Where-Object { $_.code -eq 'E003' })
  Check 'wrong arity / wrong type -> two E003 findings' ($e003.Count -eq 2) ("found " + $e003.Count)
  Check 'setup with a parameter -> E004' (Has-Code $r 'E004') ((CodesOf $r) -join ',')
  Check 'one valid test survives alongside' (@($r.json.findings).Count -eq 3) ((CodesOf $r) -join ',')

  # 4. Object name must match the file name; a second define object is fatal.
  $n = New-Suite 'name'
  $null = Write-Pml $n 'mismatchtest.pmlobj' @'
define object SomethingElse
endobject

define object SecondObject
endobject

define method .testOne(!assert is PmlAssert)
    !assert.equal(1, 1)
endmethod
'@
  $r = Invoke-Checker -Target $n
  $e002 = @($r.json.findings | Where-Object { $_.code -eq 'E002' })
  Check 'two define object blocks -> E002' ($e002.Count -ge 1) ((CodesOf $r) -join ',')
  Check 'two define object blocks -> exit 2' ($r.exit -eq 2) ("exit " + $r.exit)

  # 5. pml.index: an entry before the first "/dir/" line is ignored, and a
  #    missing listed file is an error.
  $i = New-Suite 'index'
  $null = Write-Pml $i 'losttest.pmlobj' @'
define object LostTest
endobject

define method .testOne(!assert is PmlAssert)
    !assert.equal(1, 1)
endmethod
'@
  Write-Index $i @('orphan.pmlobj', '/', 'losttest.pmlobj', 'ghostfile.pmlobj')
  $r = Invoke-Checker -Target $i -Index (Join-Path $i 'pml.index')
  Check 'entry before /dir/ -> E010' (Has-Code $r 'E010') ((CodesOf $r) -join ',')
  Check 'missing indexed file -> E006' (Has-Code $r 'E006') ((CodesOf $r) -join ',')
  Check 'indexed + present file -> no W003' (-not (Has-Code $r 'W003')) ((CodesOf $r) -join ',')
  Check 'error-severity index faults exit 2' ($r.exit -eq 2) ("exit " + $r.exit)

  # 5b. An index with no "/dir/" line at all discards every entry; the runner
  #     then shows an empty tree even though the files are perfect.
  $nod = New-Suite 'nodirlLine'
  $null = Write-Pml $nod 'nodirtest.pmlobj' "define object NoDirTest`nendobject`n`ndefine method .testOne(!assert is PmlAssert)`n    !assert.equal(1, 1)`nendmethod`n"
  Write-Index $nod @('nodirtest.pmlobj')
  $r = Invoke-Checker -Target $nod -Index (Join-Path $nod 'pml.index')
  Check 'index without any /dir/ line -> E009' (Has-Code $r 'E009') ((CodesOf $r) -join ',')
  Check 'index without /dir/ -> entry also flagged E010' (Has-Code $r 'E010') ((CodesOf $r) -join ',')

  # 5c. pml.index has no comment syntax: a '--' line is joined to the directory
  #     as if it were a file name, so it must be an error, not a note.
  $cm = New-Suite 'indexcomment'
  $null = Write-Pml $cm 'cmtest.pmlobj' "define object CmTest`nendobject`n`ndefine method .testOne(!assert is PmlAssert)`n    !assert.equal(1, 1)`nendmethod`n"
  Write-Index $cm @('/', '-- my tests', 'cmtest.pmlobj')
  $r = Invoke-Checker -Target $cm -Index (Join-Path $cm 'pml.index')
  Check 'comment line in pml.index -> E012' (Has-Code $r 'E012') ((CodesOf $r) -join ',')
  Check 'comment line does not stop the real entry being found' (-not (Has-Code $r 'W003')) ((CodesOf $r) -join ',')

  # 5d. IndexFile joins the raw line, so an entry must carry the extension.
  $st = New-Suite 'stementry'
  $null = Write-Pml $st 'sttest.pmlobj' "define object StTest`nendobject`n`ndefine method .testOne(!assert is PmlAssert)`n    !assert.equal(1, 1)`nendmethod`n"
  Write-Index $st @('/', 'sttest')
  $r = Invoke-Checker -Target $st -Index (Join-Path $st 'pml.index')
  Check 'extension-less index entry -> E006' (Has-Code $r 'E006') ((CodesOf $r) -join ',')

  # 6. Files not reachable from the index are reported, not silently ignored.
  $m = New-Suite 'unlisted'
  $null = Write-Pml $m 'listedtest.pmlobj' "define object ListedTest`nendobject`n`ndefine method .testOne(!assert is PmlAssert)`n    !assert.equal(1, 1)`nendmethod`n"
  $null = Write-Pml $m 'unlistedtest.pmlobj' "define object UnlistedTest`nendobject`n`ndefine method .testOne(!assert is PmlAssert)`n    !assert.equal(1, 1)`nendmethod`n"
  Write-Index $m @('/', 'listedtest.pmlobj')
  $r = Invoke-Checker -Target $m -Index (Join-Path $m 'pml.index')
  Check 'unlisted test case -> W003' (Has-Code $r 'W003') ((CodesOf $r) -join ',')
  Check 'unlisted test case is only a warning' ($r.exit -eq 0) ("exit " + $r.exit)

  # 7. PML anti-patterns: null token, single-bang global read, inline comment.
  $a = New-Suite 'antipatterns'
  $null = Write-Pml $a 'antiptest.pmlobj' @'
define object AntipTest
    member .element is DBREF
endobject

define method .testNullLiteral(!assert is PmlAssert)
    !value = null
    !assert.equal(!value, 0)
endmethod

define method .testGlobalRead(!assert is PmlAssert)
    !name = !ce.name
    !assert.isSet(!name)
endmethod

define method .testSnapshotIsLegal(!assert is PmlAssert)
    !ce = !!ce
    !assert.isTrue(!ce.unset() or !ce.type.upcase().neq(''))
endmethod

define method .testInlineComment(!assert is PmlAssert)
    !x = 1 -- this comment breaks the parser
    !assert.equal(!x, 1)
endmethod

define method .testCommentTextIsNotFlagged(!assert is PmlAssert)
    -- a note about null handling must not trip the null rule
    !assert.fail('null appears in this string and must be ignored')
endmethod
'@
  $r = Invoke-Checker -Target $a
  $w005 = @($r.json.findings | Where-Object { $_.code -eq 'W005' })
  $w006 = @($r.json.findings | Where-Object { $_.code -eq 'W006' })
  $w007 = @($r.json.findings | Where-Object { $_.code -eq 'W007' })
  Check 'null literal -> exactly one W005' ($w005.Count -eq 1) ("found " + $w005.Count)
  Check 'null inside a comment/string is ignored' ($w005.Count -eq 1) ("found " + $w005.Count)
  Check 'bare !ce read -> one W006' ($w006.Count -eq 1) ("found " + $w006.Count)
  Check 'snapshot idiom !ce = !!ce is not flagged' ($w006.Count -eq 1) ("found " + $w006.Count)
  Check 'inline comment -> W007' ($w007.Count -ge 1) ("found " + $w007.Count)
  Check 'anti-patterns stay warnings, not errors' ($r.exit -eq 0) ("exit " + $r.exit)

  # 8. Trailing "Test" but no test methods still gets discovered by PmlUnit.
  $e = New-Suite 'emptytest'
  $null = Write-Pml $e 'emptytest.pmlobj' "define object EmptyTest`nendobject`n"
  $r = Invoke-Checker -Target $e
  Check 'test case with no test methods -> W001' (Has-Code $r 'W001') ((CodesOf $r) -join ',')

  # 8b. A file that is semantically a test suite but has the wrong name suffix is
  #     invisible to the runner; the gate must say so rather than stay silent.
  $suf = New-Suite 'suffixmisnamed'
  $null = Write-Pml $suf 'PlantTests.pmlobj' "define object PlantTests`nendobject`n`ndefine method .testOne(!assert is PmlAssert)`n    !assert.equal(1, 1)`nendmethod`n"
  $null = Write-Pml $suf 'TestPlant.pmlobj' "define object TestPlant`nendobject`n`ndefine method .testOne(!assert is PmlAssert)`n    !assert.equal(1, 1)`nendmethod`n"
  $r = Invoke-Checker -Target $suf
  $w009 = @($r.json.findings | Where-Object { $_.code -eq 'W009' })
  Check 'misnamed suffix -> W009 for both files' ($w009.Count -eq 2) ("found " + $w009.Count)
  Check 'misnamed suffix -> zero scanned test files' (@($r.json.testFiles).Count -eq 0) (@($r.json.testFiles) -join ',')

  # 9. Duplicate test-case names across files.
  $d = New-Suite 'dupes'
  $null = Write-Pml $d 'dupetest.pmlobj' "define object DupeTest`nendobject`n`ndefine method .testOne(!assert is PmlAssert)`n    !assert.equal(1, 1)`nendmethod`n"
  $dupDir = Join-Path $d 'nested'
  New-Item -ItemType Directory -Force -Path $dupDir | Out-Null
  $null = Write-Pml $dupDir 'dupetest.pmlobj' "define object DupeTest`nendobject`n`ndefine method .testOne(!assert is PmlAssert)`n    !assert.equal(1, 1)`nendmethod`n"
  $r = Invoke-Checker -Target $d -Recurse
  Check 'duplicate test case name -> W008' (Has-Code $r 'W008') ((CodesOf $r) -join ',')
  Check 'recurse finds both copies' ($r.json.testFiles.Count -eq 2) ($r.json.testFiles -join ',')

  # 10. The real reference suite shipped with the skill must be clean.
  $refSuite = Join-Path $toolDir '..\assets\pmllib-tests'
  $refIndex = Join-Path $refSuite 'pml.index'
  if (Test-Path -LiteralPath $refIndex) {
    $r = Invoke-Checker -Target $refSuite -Index $refIndex -Recurse
    Check 'bundled reference suite is conformant' ($r.exit -eq 0) (($r.raw | Select-Object -First 20) -join ' ')
    Check 'bundled reference suite scans both test cases' ($r.json.testFiles.Count -eq 2) ($r.json.testFiles -join ',')
  } else {
    Check 'bundled reference suite is conformant' $false ("missing " + $refIndex)
  }

  # 11. The shipped template must pass its own gate.
  $tpl = Join-Path $toolDir '..\assets\templates'
  if (Test-Path -LiteralPath $tpl) {
    $r = Invoke-Checker -Target $tpl
    Check 'template test case is conformant' ($r.exit -eq 0) (($r.raw | Select-Object -First 20) -join ' ')
    Check 'template has no findings at all' (@($r.json.findings).Count -eq 0) ((CodesOf $r) -join ',')
  } else {
    Check 'template test case is conformant' $false ("missing " + $tpl)
  }
}
finally {
  Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
  Get-ChildItem ([System.IO.Path]::GetTempPath()) -Directory -Filter 'pmltestcheck-*' -ErrorAction SilentlyContinue |
    Where-Object { $_.LastWriteTime -lt (Get-Date).AddMinutes(-5) } |
    Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Output ''
if ($failures.Count -eq 0) {
  Write-Output ("PASS  {0} assertions" -f $checks)
  exit 0
} else {
  Write-Output ("FAIL  {0} of {1} assertions failed" -f $failures.Count, $checks)
  foreach ($f in $failures) { Write-Output ("  - " + $f) }
  exit 1
}

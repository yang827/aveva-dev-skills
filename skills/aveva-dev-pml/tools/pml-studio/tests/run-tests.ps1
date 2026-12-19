<#
.SYNOPSIS
  Regression tests for the AVEVA PML Studio 1.1 checker.
.DESCRIPTION
  Runs against the runtime bundled in ..\bin by default; no Studio
  installation is required. Pass -StudioPath to test an installed Studio.
  Exits 0 when every assertion passes, 1 otherwise.
#>
[CmdletBinding()]
param(
  [string]$StudioPath
)

$ErrorActionPreference = 'Stop'
$checker = Join-Path $PSScriptRoot '..\check-pml.ps1'
$good = Join-Path $PSScriptRoot 'goodfnc.pmlfnc'
$warn = Join-Path $PSScriptRoot 'warnfnc.pmlfnc'
$bad = Join-Path $PSScriptRoot 'badfnc.pmlfnc'
$failures = New-Object System.Collections.Generic.List[string]

function Invoke-Check {
  param([string[]]$Arguments)
  # Windows PowerShell 5.1 turns native stderr into ErrorRecords; the
  # missing-path test expects stderr, so keep those non-terminating here.
  $old = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  try {
    $output = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $checker @Arguments 2>&1 | Out-String
  } finally {
    $ErrorActionPreference = $old
  }
  return [pscustomobject]@{ Code = $LASTEXITCODE; Output = $output }
}

function Assert-True {
  param([bool]$Condition, [string]$Name, [string]$Detail = '')
  if ($Condition) {
    Write-Host "PASS  $Name"
  } else {
    Write-Host "FAIL  $Name $Detail"
    $failures.Add($Name)
  }
}

$common = @()
if ($StudioPath) { $common = @('-StudioPath', $StudioPath) }

$r = Invoke-Check ($common + @($good))
Assert-True ($r.Code -eq 0) 'clean function exits 0' "exit=$($r.Code)"
Assert-True ($r.Output -match 'ERRORS 0\s+WARNINGS 0') 'clean function has no findings'

$r = Invoke-Check ($common + @($bad))
Assert-True ($r.Code -eq 2) 'missing ENDIF exits 2' "exit=$($r.Code)"
Assert-True ($r.Output -match 'ERROR\s+.*badfnc\.pmlfnc:6:1:') 'syntax error uses 1-based line:column'
Assert-True ($r.Output -match 'ERRORS 1') 'syntax error is counted'

$r = Invoke-Check ($common + @($warn))
Assert-True ($r.Code -eq 0) 'warning-only file exits 0 without -Strict' "exit=$($r.Code)"
Assert-True ($r.Output -match 'WARNINGS 2') 'lowercase REAL produces two warnings'
Assert-True ($r.Output -match 'warnfnc\.pmlfnc:2:37:') 'warnings use 1-based line:column'

$r = Invoke-Check ($common + @($warn, '-Strict'))
Assert-True ($r.Code -eq 2) 'warning-only file exits 2 with -Strict' "exit=$($r.Code)"

$r = Invoke-Check ($common + @($bad, '-ErrorsOnly'))
Assert-True ($r.Code -eq 2) 'errors-only still reports syntax error' "exit=$($r.Code)"
Assert-True ($r.Output -notmatch '^WARNING') 'errors-only suppresses warnings'

$r = Invoke-Check ($common + @($warn, '-ErrorsOnly'))
Assert-True ($r.Code -eq 0) 'errors-only suppresses warning-only failure' "exit=$($r.Code)"
Assert-True ($r.Output -match 'CLEAN 1') 'errors-only treats warning-only file as clean'

$r = Invoke-Check ($common + @($PSScriptRoot, '-Json'))
Assert-True ($r.Code -eq 2) 'folder scan finds badfnc' "exit=$($r.Code)"
$doc = $null
try { $doc = $r.Output | ConvertFrom-Json } catch { }
Assert-True ($null -ne $doc) 'JSON output is valid'
if ($null -ne $doc) {
  $expectedRuntime = if ($StudioPath) { 'studio' } else { 'bundled' }
  Assert-True ($doc.runtime -eq $expectedRuntime) "JSON reports active runtime '$expectedRuntime'" "runtime=$($doc.runtime)"
  Assert-True ($doc.summary.files -eq 3) 'folder scan checks three PML files'
  Assert-True ($doc.summary.errors -eq 1) 'JSON summary counts one error'
  Assert-True ($doc.summary.warnings -eq 2) 'JSON summary counts two warnings'
  Assert-True ($doc.summary.internalErrors -eq 0) 'no internal analyzer errors'
}

$r = Invoke-Check ($common + @((Join-Path $PSScriptRoot 'does-not-exist.pmlfnc')))
Assert-True ($r.Code -eq 1) 'missing path exits 1' "exit=$($r.Code)"

if ($failures.Count -gt 0) {
  Write-Host ""
  Write-Host "FAILED: $($failures.Count) assertion(s): $($failures -join ', ')"
  exit 1
}
Write-Host ""
Write-Host "ALL TESTS PASSED"
exit 0

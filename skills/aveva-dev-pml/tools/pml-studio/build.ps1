<#
.SYNOPSIS
  Rebuild bin\pml-studio-check.exe from Program.cs.
.DESCRIPTION
  Uses the 32-bit .NET Framework 4.x C# compiler because AVEVA PML Studio's
  assemblies are x86. By default compiles against the runtime bundled in
  bin\ (Aveva.Pml.dll, Irony.dll, Microsoft.VisualStudio.TextManager.Interop.dll),
  so no Studio installation is required. Pass -StudioPath to compile against
  another Studio 1.1 installation instead.
#>
[CmdletBinding()]
param(
  [string]$StudioPath
)

$ErrorActionPreference = 'Stop'

$bin = Join-Path $PSScriptRoot 'bin'
if (-not (Test-Path $bin)) { New-Item -ItemType Directory -Path $bin | Out-Null }
$interop = Join-Path $bin 'Microsoft.VisualStudio.TextManager.Interop.dll'
if (-not (Test-Path $interop)) {
  throw "missing $interop - restore the bundled runtime DLLs before building"
}

$refDir = $bin
if ($StudioPath) {
  $candidate = Join-Path $StudioPath 'Extensions\Application'
  if (Test-Path (Join-Path $candidate 'Aveva.Pml.dll')) { $refDir = $candidate }
  elseif (Test-Path (Join-Path $StudioPath 'Aveva.Pml.dll')) { $refDir = $StudioPath }
  else { throw "Aveva.Pml.dll not found under '$StudioPath' or '$candidate'" }
}

foreach ($name in @('Aveva.Pml.dll', 'Irony.dll')) {
  if (-not (Test-Path (Join-Path $refDir $name))) {
    throw "missing $name in '$refDir' - restore the bundled runtime DLLs in bin\ or pass -StudioPath"
  }
}

$csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework\v4.0.30319\csc.exe'
if (-not (Test-Path $csc)) { throw "missing 32-bit .NET Framework C# compiler: $csc" }

$outExe = Join-Path $bin 'pml-studio-check.exe'
& $csc /nologo /target:exe /platform:x86 /optimize+ `
  /r:System.dll /r:System.Core.dll `
  "/r:$refDir\Aveva.Pml.dll" "/r:$refDir\Irony.dll" `
  "/out:$outExe" (Join-Path $PSScriptRoot 'Program.cs')
if ($LASTEXITCODE -ne 0) { throw "csc failed with exit code $LASTEXITCODE" }

Write-Host "built: $outExe"

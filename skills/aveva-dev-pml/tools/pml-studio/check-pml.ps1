<#
.SYNOPSIS
  AVEVA PML Studio 1.1 syntax checker (Studio parser + AST report).
.DESCRIPTION
  Loads the official Aveva.Pml.dll / Irony.dll bundled in this tool's bin\
  folder (or, with -StudioPath, from an installed AVEVA PML Studio 1.1) and
  reports the same parser + AstReport diagnostics as the IDE. It does not
  launch Studio, does not need Studio installed, and does not execute PML.

  Runtime lookup: -StudioPath, else $env:PML_STUDIO_HOME, else bundled bin\.
  Default PMLLIB lookup root: the skill's bundled PMLLIB folder.
.EXAMPLE
  .\check-pml.ps1 ..\..\..\PMLLIB\aba\Functions\abaloadsymbols.pmlfnc
.EXAMPLE
  .\check-pml.ps1 C:\work\myapp -Recurse -Out studio-report.txt
.EXAMPLE
  .\check-pml.ps1 C:\work\myapp -Recurse -Json -ErrorsOnly
.EXAMPLE
  .\check-pml.ps1 C:\work\myapp -Strict -StudioPath 'E:\AVEVA PML Studio 1.1'
.OUTPUTS
  Exit code 0 = no errors (warnings allowed unless -Strict),
  2 = errors (or warnings with -Strict), 1 = tool/usage/internal error.
#>
[CmdletBinding()]
param(
  [Parameter(Mandatory, Position = 0)]
  [string]$Path,
  [switch]$Recurse,
  [switch]$Json,
  [switch]$Info,
  [switch]$ErrorsOnly,
  [switch]$Strict,
  [string]$StudioPath,
  [string]$PmlLib,
  [string]$Out
)

$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch { }

$exe = Join-Path $PSScriptRoot 'bin\pml-studio-check.exe'
if (-not (Test-Path $exe)) {
  throw "missing $exe - run build.ps1 to compile the checker"
}

$argList = New-Object System.Collections.Generic.List[string]
$argList.Add($Path)
if ($Recurse)    { $argList.Add('--recurse') }
if ($Json)       { $argList.Add('--json') }
if ($Info)       { $argList.Add('--info') }
if ($ErrorsOnly) { $argList.Add('--errors-only') }
if ($Strict)     { $argList.Add('--strict') }
if ($StudioPath) { $argList.Add('--studio'); $argList.Add($StudioPath) }
if ($PmlLib)     { $argList.Add('--pml-lib'); $argList.Add($PmlLib) }
if ($Out)        { $argList.Add('--out'); $argList.Add($Out) }

& $exe @argList
exit $LASTEXITCODE

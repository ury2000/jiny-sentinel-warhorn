<#
.SYNOPSIS
    Validates and packages SentinelWarhorn into a CurseForge-ready zip archive.

.DESCRIPTION
    Creates dist\SentinelWarhorn-<version>.zip with SentinelWarhorn\ at the archive root,
    excluding repo-only files (docs, tools, git metadata, AGENTS.md, README.md).
    Compatible with Windows PowerShell 5.1 and PowerShell 7+.
#>
[CmdletBinding()]
param(
    [switch]$SkipValidation
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoRoot = Split-Path -Parent $ScriptDir
$SourceDir = Join-Path $RepoRoot 'SentinelWarhorn'
$TocPath = Join-Path $SourceDir 'SentinelWarhorn.toc'
$Validator = Join-Path $ScriptDir 'check_addon.py'
$DistDir = Join-Path $RepoRoot 'dist'

if (-not (Test-Path -LiteralPath $SourceDir -PathType Container)) {
    throw "Source addon folder not found: $SourceDir"
}

if (-not $SkipValidation -and (Test-Path -LiteralPath $Validator -PathType Leaf)) {
    $python = Get-Command python -ErrorAction SilentlyContinue
    if ($null -ne $python) {
        Write-Host '[1/2] Running static validator...' -ForegroundColor Cyan
        & $python.Source $Validator
        if ($LASTEXITCODE -ne 0) {
            throw "Static validation failed with exit code $LASTEXITCODE. Packaging aborted."
        }
    } else {
        Write-Warning 'python not found in PATH; skipping static validation.'
    }
}

$version = '1.0.0'
$tocLines = Get-Content -LiteralPath $TocPath
foreach ($line in $tocLines) {
    if ($line -match '^##\s*Version:\s*(.+?)\s*$') {
        $version = $matches[1]
        break
    }
}

New-Item -ItemType Directory -Force -Path $DistDir | Out-Null
$ZipPath = Join-Path $DistDir ("SentinelWarhorn-{0}.zip" -f $version)
if (Test-Path -LiteralPath $ZipPath) {
    Remove-Item -LiteralPath $ZipPath -Force
}

Write-Host "[2/2] Creating CurseForge package: $ZipPath" -ForegroundColor Cyan
Compress-Archive -Path $SourceDir -DestinationPath $ZipPath -Force

Write-Host "Done! Ready to upload to CurseForge: $ZipPath" -ForegroundColor Green
exit 0

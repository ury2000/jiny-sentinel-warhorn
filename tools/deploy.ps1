<#
.SYNOPSIS
    Validates and copies the SentinelWarhorn addon into a World of Warcraft AddOns folder.

.DESCRIPTION
    Mirrors the local SentinelWarhorn folder to <WowRoot>\<Flavor>\Interface\AddOns\SentinelWarhorn
    so stale files from previous addon versions are cleanly removed.
    Compatible with Windows PowerShell 5.1 and PowerShell 7+.

.PARAMETER WowRoot
    Base World of Warcraft installation folder.

.PARAMETER Flavor
    Client flavor subfolder (e.g. _forever_, _classic_era_).

.PARAMETER SkipValidation
    Skip running tools\check_addon.py before copying.

.PARAMETER Backup
    Save a timestamped backup of the existing AddOns\SentinelWarhorn folder to tools\.backups\.

.PARAMETER DryRun
    Show what would be copied without modifying the target folder.
#>
[CmdletBinding()]
param(
    [string]$WowRoot = 'D:\Games\Bnet\World of Warcraft',
    [string]$Flavor = '_forever_',
    [switch]$SkipValidation,
    [switch]$Backup,
    [switch]$DryRun
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoRoot = Split-Path -Parent $ScriptDir
$SourceDir = Join-Path $RepoRoot 'SentinelWarhorn'
$AddOnsDir = Join-Path (Join-Path (Join-Path $WowRoot $Flavor) 'Interface') 'AddOns'
$TargetDir = Join-Path $AddOnsDir 'SentinelWarhorn'
$Validator = Join-Path $ScriptDir 'check_addon.py'

if (-not (Test-Path -LiteralPath $SourceDir -PathType Container)) {
    throw "Source addon folder not found: $SourceDir"
}

if (-not (Test-Path -LiteralPath $AddOnsDir -PathType Container)) {
    throw "WoW AddOns folder not found: $AddOnsDir"
}

if (-not $SkipValidation -and (Test-Path -LiteralPath $Validator -PathType Leaf)) {
    $python = Get-Command python -ErrorAction SilentlyContinue
    if ($null -ne $python) {
        Write-Host '[1/3] Running static validator...' -ForegroundColor Cyan
        & $python.Source $Validator
        if ($LASTEXITCODE -ne 0) {
            throw "Static validation failed with exit code $LASTEXITCODE. Deployment aborted."
        }
    } else {
        Write-Warning 'python not found in PATH; skipping static validation.'
    }
} else {
    Write-Host '[1/3] Static validation skipped.' -ForegroundColor Yellow
}

if ($Backup -and (Test-Path -LiteralPath $TargetDir -PathType Container)) {
    $stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
    $backupRoot = Join-Path $ScriptDir '.backups'
    $backupDir = Join-Path $backupRoot ("SentinelWarhorn_{0}_{1}" -f $Flavor.Trim('_'), $stamp)
    Write-Host "[2/3] Backing up existing addon to: $backupDir" -ForegroundColor Cyan
    if (-not $DryRun) {
        New-Item -ItemType Directory -Force -Path $backupDir | Out-Null
        robocopy $TargetDir $backupDir /E /NFL /NDL /NJH /NJS /NP | Out-Null
        if ($LASTEXITCODE -ge 8) {
            throw "Backup robocopy failed with exit code $LASTEXITCODE."
        }
    }
} else {
    Write-Host '[2/3] Backup not requested (use -Backup to keep the previous version).' -ForegroundColor DarkGray
}

Write-Host "[3/3] Mirroring '$SourceDir' -> '$TargetDir'..." -ForegroundColor Cyan

$robocopyArgs = @(
    $SourceDir,
    $TargetDir,
    '/MIR',
    '/R:2',
    '/W:1',
    '/NJH',
    '/NJS',
    '/NP',
    '/XF', '*.tmp', '*.bak', 'Thumbs.db', '.DS_Store'
)

if ($DryRun) {
    $robocopyArgs += '/L'
} else {
    New-Item -ItemType Directory -Force -Path $TargetDir | Out-Null
}

& robocopy @robocopyArgs
$rc = $LASTEXITCODE

if ($rc -ge 8) {
    throw "robocopy failed with exit code $rc."
}

if ($DryRun) {
    Write-Host "Dry run complete (robocopy exit code: $rc). No files were modified." -ForegroundColor Yellow
} else {
    Write-Host "Done! SentinelWarhorn deployed to $TargetDir (robocopy exit code: $rc)." -ForegroundColor Green
    Write-Host 'Remember to restart WoW when files in SentinelWarhorn.toc or Bindings.xml changed (otherwise /reload).' -ForegroundColor DarkGray
}

exit 0

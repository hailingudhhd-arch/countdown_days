[CmdletBinding()]
param(
    [switch]$SkipPrecache,
    [switch]$SkipPlatformGeneration
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
$fvmConfigPath = Join-Path $repoRoot '.fvmrc'
$sdkRoot = Join-Path $repoRoot 'work\toolchains\flutter'
$flutterCommand = Join-Path $sdkRoot 'bin\flutter.bat'

function Invoke-NativeCommand {
    param(
        [Parameter(Mandatory)] [string] $FilePath,
        [Parameter()] [string[]] $Arguments = @()
    )

    & $FilePath @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw "Command failed with exit code ${LASTEXITCODE}: $FilePath $($Arguments -join ' ')"
    }
}

if (-not (Test-Path -LiteralPath $fvmConfigPath)) {
    throw "Missing version file: $fvmConfigPath"
}

$flutterVersion = [string]((Get-Content -LiteralPath $fvmConfigPath -Raw | ConvertFrom-Json).flutter)
if ([string]::IsNullOrWhiteSpace($flutterVersion)) {
    throw 'The flutter field in .fvmrc is empty.'
}

if (-not (Test-Path -LiteralPath $flutterCommand)) {
    $git = Get-Command git -ErrorAction SilentlyContinue
    if ($null -eq $git) {
        throw 'Git is required. Install Git for Windows, reopen the terminal, and run this script again.'
    }

    $driveName = [System.IO.Path]::GetPathRoot($repoRoot).TrimEnd('\').TrimEnd(':')
    $freeGiB = [math]::Round((Get-PSDrive -Name $driveName).Free / 1GB, 1)
    if ($freeGiB -lt 8) {
        throw "Only $freeGiB GiB is free on drive ${driveName}:. Free at least 8 GiB before downloading Flutter."
    }

    $toolchainsRoot = Split-Path -Parent $sdkRoot
    New-Item -ItemType Directory -Force -Path $toolchainsRoot | Out-Null
    if (Test-Path -LiteralPath $sdkRoot) {
        throw "An incomplete SDK directory already exists: $sdkRoot. Move it aside and run this script again."
    }

    Write-Host "Downloading Flutter $flutterVersion into the workspace..."
    Invoke-NativeCommand -FilePath $git.Source -Arguments @(
        '-c', 'core.longpaths=true',
        'clone',
        '--branch', $flutterVersion,
        '--depth', '1',
        'https://github.com/flutter/flutter.git',
        $sdkRoot
    )
}

$versionOutput = & $flutterCommand '--version' '--machine'
if ($LASTEXITCODE -ne 0) {
    throw 'Flutter was found but could not start.'
}
$versionText = $versionOutput -join [Environment]::NewLine
$jsonStart = $versionText.IndexOf('{')
if ($jsonStart -lt 0) {
    throw 'Flutter did not return machine-readable version information.'
}
$installedVersion = [string](($versionText.Substring($jsonStart) | ConvertFrom-Json).frameworkVersion)
if ($installedVersion -ne $flutterVersion) {
    throw "Expected Flutter $flutterVersion but found $installedVersion at $sdkRoot."
}

Push-Location $repoRoot
try {
    Invoke-NativeCommand -FilePath $flutterCommand -Arguments @('config', '--no-analytics')
    Invoke-NativeCommand -FilePath $flutterCommand -Arguments @(
        'config',
        '--enable-android',
        '--enable-windows-desktop',
        '--enable-linux-desktop',
        '--enable-macos-desktop',
        '--enable-ios'
    )

    if (-not $SkipPrecache) {
        Invoke-NativeCommand -FilePath $flutterCommand -Arguments @('precache', '--android', '--windows')
    }

    if (-not $SkipPlatformGeneration) {
        $allPlatforms = @('android', 'ios', 'windows', 'macos', 'linux')
        $missingPlatforms = @($allPlatforms | Where-Object {
            -not (Test-Path -LiteralPath (Join-Path $repoRoot $_))
        })

        if ($missingPlatforms.Count -gt 0) {
            Write-Host "Generating native projects: $($missingPlatforms -join ', ')"
            Invoke-NativeCommand -FilePath $flutterCommand -Arguments @(
                'create',
                '--empty',
                "--platforms=$($missingPlatforms -join ',')",
                '--org', 'io.github.hailingudhhd',
                '--project-name', 'countdown_days',
                '.'
            )
        }
    }

    Invoke-NativeCommand -FilePath $flutterCommand -Arguments @('pub', 'get')

    Write-Host ''
    Write-Host 'Flutter is installed for this workspace. Host diagnostics follow:'
    & $flutterCommand 'doctor' '-v'
} finally {
    Pop-Location
}

Write-Host ''
Write-Host 'Bootstrap complete. Run .\scripts\check.ps1 before committing.'

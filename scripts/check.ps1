[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
$localFlutter = Join-Path $repoRoot 'work\toolchains\flutter\bin\flutter.bat'
$localDart = Join-Path $repoRoot 'work\toolchains\flutter\bin\dart.bat'

if (Test-Path -LiteralPath $localFlutter) {
    $flutter = $localFlutter
    $dart = $localDart
} else {
    $flutterCommand = Get-Command flutter -ErrorAction SilentlyContinue
    if ($null -eq $flutterCommand) {
        throw 'Flutter is not available. Run .\scripts\bootstrap.ps1 first.'
    }
    $flutter = $flutterCommand.Source
    $dartBesideFlutter = Join-Path (Split-Path -Parent $flutter) 'dart.bat'
    $dartCommand = Get-Command dart -ErrorAction SilentlyContinue
    if (Test-Path -LiteralPath $dartBesideFlutter) {
        $dart = $dartBesideFlutter
    } elseif ($null -ne $dartCommand) {
        $dart = $dartCommand.Source
    } else {
        throw 'Dart is not available beside Flutter or on PATH.'
    }
}

function Invoke-Checked {
    param(
        [Parameter(Mandatory)] [string] $FilePath,
        [Parameter()] [string[]] $Arguments = @()
    )

    & $FilePath @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw "Command failed with exit code ${LASTEXITCODE}: $FilePath $($Arguments -join ' ')"
    }
}

Push-Location $repoRoot
try {
    $expectedVersion = [string]((Get-Content -LiteralPath (Join-Path $repoRoot '.fvmrc') -Raw | ConvertFrom-Json).flutter)
    $versionOutput = & $flutter '--version' '--machine'
    if ($LASTEXITCODE -ne 0) {
        throw 'Flutter was found but could not report its version.'
    }
    $versionText = $versionOutput -join [Environment]::NewLine
    $jsonStart = $versionText.IndexOf('{')
    if ($jsonStart -lt 0) {
        throw 'Flutter did not return machine-readable version information.'
    }
    $installedVersion = [string](($versionText.Substring($jsonStart) | ConvertFrom-Json).frameworkVersion)
    if ($installedVersion -ne $expectedVersion) {
        throw "Expected Flutter $expectedVersion from .fvmrc, but found $installedVersion at $flutter."
    }

    Invoke-Checked -FilePath $dart -Arguments @(
        'format',
        '--output=none',
        '--set-exit-if-changed',
        'lib',
        'test'
    )
    Invoke-Checked -FilePath $flutter -Arguments @('analyze', '--fatal-infos', '--fatal-warnings')
    Invoke-Checked -FilePath $flutter -Arguments @('test')
} finally {
    Pop-Location
}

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
    Invoke-Checked -FilePath $dart -Arguments @(
        'tool/verify_toolchain.dart',
        '--flutter', $flutter,
        '--dart', $dart
    )
    Invoke-Checked -FilePath $dart -Arguments @(
        'format',
        '--output=none',
        '--set-exit-if-changed',
        'lib',
        'test',
        'tool'
    )
    Invoke-Checked -FilePath $flutter -Arguments @('analyze', '--fatal-infos', '--fatal-warnings')
    Invoke-Checked -FilePath $flutter -Arguments @('test', '--coverage', '--coverage-path=coverage/lcov.info')
    Invoke-Checked -FilePath $dart -Arguments @(
        'tool/coverage_report.dart',
        '--input', 'coverage/lcov.info',
        '--markdown', 'coverage/coverage-summary.md',
        '--json', 'coverage/coverage-summary.json',
        '--enforce'
    )
} finally {
    Pop-Location
}

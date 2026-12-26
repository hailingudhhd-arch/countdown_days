[CmdletBinding()]
param(
    [string] $DistDir,
    [switch] $SkipInstaller
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
if ([string]::IsNullOrWhiteSpace($DistDir)) {
    $DistDir = Join-Path $repoRoot 'dist'
}
$resolvedDist = [IO.Path]::GetFullPath($DistDir)
$releaseDir = Join-Path $repoRoot 'build\windows\x64\runner\Release'
$exePath = Join-Path $releaseDir 'countdown_days.exe'
if (-not (Test-Path -LiteralPath $exePath -PathType Leaf)) {
    throw "Windows release build not found at $exePath. Run 'flutter build windows --release' first."
}

$pubspec = Get-Content -LiteralPath (Join-Path $repoRoot 'pubspec.yaml') -Raw
$versionMatch = [regex]::Match($pubspec, '(?m)^version:\s*([^\s#]+)')
if (-not $versionMatch.Success) {
    throw 'pubspec.yaml is missing a top-level version field.'
}
$rawVersion = $versionMatch.Groups[1].Value.Trim()
$versionName = $rawVersion.Split('+')[0]
$slug = $rawVersion.Replace('+', '-')

New-Item -ItemType Directory -Force -Path $resolvedDist | Out-Null
$zipName = "countdown-days-$slug-windows-x64.zip"
$zipPath = Join-Path $resolvedDist $zipName
if (Test-Path -LiteralPath $zipPath) {
    Remove-Item -LiteralPath $zipPath -Force
}
Compress-Archive -Path (Join-Path $releaseDir '*') -DestinationPath $zipPath -CompressionLevel Optimal
$artifacts = [Collections.Generic.List[string]]::new()
$artifacts.Add($zipPath)

if (-not $SkipInstaller) {
    $isccCommand = Get-Command iscc -ErrorAction SilentlyContinue
    $isccPath = if ($null -ne $isccCommand) { $isccCommand.Source } else { $null }
    if ([string]::IsNullOrWhiteSpace($isccPath)) {
        $candidates = @(
            'C:\Program Files (x86)\Inno Setup 6\ISCC.exe',
            'C:\Program Files\Inno Setup 6\ISCC.exe'
        )
        $isccPath = $candidates | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
    }
    if ([string]::IsNullOrWhiteSpace($isccPath)) {
        throw 'Inno Setup 6 (iscc.exe) is required to build the Windows installer. Install Inno Setup 6 or pass -SkipInstaller.'
    }

    $installerBase = "countdown-days-$slug-windows-x64-setup"
    $installerPath = Join-Path $resolvedDist "$installerBase.exe"
    if (Test-Path -LiteralPath $installerPath) {
        Remove-Item -LiteralPath $installerPath -Force
    }
    & $isccPath "/DMyAppVersion=$versionName" "/O$resolvedDist" "/F$installerBase" (Join-Path $repoRoot 'installer\countdown_days.iss')
    if ($LASTEXITCODE -ne 0) {
        throw "Inno Setup failed with exit code $LASTEXITCODE."
    }
    if (-not (Test-Path -LiteralPath $installerPath -PathType Leaf)) {
        throw "Installer output missing: $installerPath"
    }
    $artifacts.Add($installerPath)
}

$checksumLines = foreach ($artifact in $artifacts) {
    $hash = (Get-FileHash -LiteralPath $artifact -Algorithm SHA256).Hash.ToLowerInvariant()
    "$hash  $([IO.Path]::GetFileName($artifact))"
}
$checksumPath = Join-Path $resolvedDist 'SHA256SUMS-windows.txt'
Set-Content -LiteralPath $checksumPath -Value $checksumLines -Encoding ascii
Write-Host "Packaged Windows artifacts into ${resolvedDist}:"
Get-ChildItem -LiteralPath $resolvedDist -File | Select-Object Name, Length | Format-Table -AutoSize
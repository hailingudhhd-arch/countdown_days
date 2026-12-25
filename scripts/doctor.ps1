[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot

function Write-Status {
    param(
        [Parameter(Mandatory)] [string] $Name,
        [Parameter(Mandatory)] [bool] $Available,
        [Parameter(Mandatory)] [string] $Detail
    )

    $label = if ($Available) { 'OK' } else { 'MISSING' }
    $color = if ($Available) { 'Green' } else { 'Yellow' }
    Write-Host ('[{0,-7}] {1}: {2}' -f $label, $Name, $Detail) -ForegroundColor $color
}

Write-Host 'Cross-platform development host audit'
Write-Host "Workspace: $repoRoot"
Write-Host ''

$git = Get-Command git -ErrorAction SilentlyContinue
Write-Status -Name 'Git' -Available ($null -ne $git) -Detail $(
    if ($null -ne $git) { $git.Source } else { 'Install Git for Windows.' }
)

$localFlutter = Join-Path $repoRoot 'work\toolchains\flutter\bin\flutter.bat'
$pathFlutter = Get-Command flutter -ErrorAction SilentlyContinue
$flutterPath = if (Test-Path -LiteralPath $localFlutter) {
    $localFlutter
} elseif ($null -ne $pathFlutter) {
    $pathFlutter.Source
} else {
    $null
}
Write-Status -Name 'Flutter' -Available ($null -ne $flutterPath) -Detail $(
    if ($null -ne $flutterPath) { $flutterPath } else { 'Run .\scripts\bootstrap.ps1.' }
)

$androidSdkCandidates = @(
    [Environment]::GetEnvironmentVariable('ANDROID_HOME'),
    [Environment]::GetEnvironmentVariable('ANDROID_SDK_ROOT'),
    (Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Android\Sdk')
) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
$androidSdk = $androidSdkCandidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
$androidReady = $false
$androidDetail = 'Install Android Studio and its SDK tools.'
if ($null -ne $androidSdk) {
    $adbExists = Test-Path -LiteralPath (Join-Path $androidSdk 'platform-tools\adb.exe')
    $sdkManagerExists = $null -ne (Get-ChildItem -LiteralPath (Join-Path $androidSdk 'cmdline-tools') -Filter 'sdkmanager.bat' -File -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1)
    $api36Exists = Test-Path -LiteralPath (Join-Path $androidSdk 'platforms\android-36')
    $androidReady = $adbExists -and $sdkManagerExists -and $api36Exists
    $missingAndroidParts = @()
    if (-not $adbExists) { $missingAndroidParts += 'Platform-Tools' }
    if (-not $sdkManagerExists) { $missingAndroidParts += 'Command-line Tools' }
    if (-not $api36Exists) { $missingAndroidParts += 'Android API 36' }
    $androidDetail = if ($androidReady) {
        [string]$androidSdk
    } else {
        "$androidSdk (missing: $($missingAndroidParts -join ', '))"
    }
}
Write-Status -Name 'Android SDK' -Available $androidReady -Detail $androidDetail

$java = Get-Command java -ErrorAction SilentlyContinue
$androidStudioJava = 'C:\Program Files\Android\Android Studio\jbr\bin\java.exe'
$javaPath = if ($null -ne $java) {
    $java.Source
} elseif (Test-Path -LiteralPath $androidStudioJava) {
    $androidStudioJava
} else {
    $null
}
$javaReady = $false
$javaDetail = 'Use Android Studio bundled JDK or install JDK 17+.'
if ($null -ne $javaPath) {
    $javaVersionText = (& $javaPath '-version' 2>&1 | Out-String)
    $javaVersionMatch = [regex]::Match($javaVersionText, '(?:version\s+"|openjdk\s+)(\d+)')
    if ($javaVersionMatch.Success) {
        $javaMajor = [int]$javaVersionMatch.Groups[1].Value
        $javaReady = $javaMajor -ge 17
        $javaDetail = "Java $javaMajor at $javaPath"
    } else {
        $javaDetail = "Could not determine the Java version at $javaPath"
    }
}
Write-Status -Name 'Java 17+' -Available $javaReady -Detail $javaDetail

$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
$visualStudioPath = $null
if (Test-Path -LiteralPath $vswhere) {
    $visualStudioPath = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Workload.NativeDesktop Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
}
Write-Status -Name 'Visual Studio C++' -Available (-not [string]::IsNullOrWhiteSpace($visualStudioPath)) -Detail $(
    if (-not [string]::IsNullOrWhiteSpace($visualStudioPath)) {
        [string]$visualStudioPath
    } else {
        'Install Visual Studio 2022 with Desktop development with C++.'
    }
)

$developerModeValue = try {
    Get-ItemPropertyValue -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\AppModelUnlock' -Name 'AllowDevelopmentWithoutDevLicense' -ErrorAction Stop
} catch {
    $null
}
Write-Status -Name 'Developer Mode' -Available ($developerModeValue -eq 1) -Detail $(
    if ($developerModeValue -eq 1) { 'Enabled' } else { 'Enable it in Windows Settings for symlink support.' }
)

$longPathsValue = try {
    Get-ItemPropertyValue -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\FileSystem' -Name 'LongPathsEnabled' -ErrorAction Stop
} catch {
    $null
}
Write-Status -Name 'Long paths' -Available ($longPathsValue -eq 1) -Detail $(
    if ($longPathsValue -eq 1) { 'Enabled' } else { 'Not enabled; deeply nested Android builds may fail.' }
)

$driveName = [System.IO.Path]::GetPathRoot($repoRoot).TrimEnd('\').TrimEnd(':')
$freeGiB = [math]::Round((Get-PSDrive -Name $driveName).Free / 1GB, 1)
Write-Status -Name 'Free disk' -Available ($freeGiB -ge 40) -Detail "$freeGiB GiB on drive ${driveName}: (40+ GiB recommended)"

Write-Host ''
Write-Host 'Build-host rule: Windows builds Windows and Android locally; use Linux for Linux desktop and macOS/Xcode for macOS and iOS.'

if ($null -ne $flutterPath) {
    Write-Host ''
    & $flutterPath 'doctor' '-v'
}

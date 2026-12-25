[CmdletBinding()]
param(
    [string] $OutputPath,
    [string] $CompareWith
)

# PHASE 00 只读审计：只写指定的 JSON 报告，不清理构建、不读取用户数据、
# 不升级依赖、不修改源码/测试。清单允许在运行验证前后检查文件是否变化。
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$auditRepo = [IO.Path]::GetFullPath((Split-Path -Parent $PSScriptRoot))
if ([string]::IsNullOrWhiteSpace($OutputPath)) {
    $OutputPath = Join-Path $auditRepo 'output\audit\phase00\inventory.json'
}
$auditOutput = [IO.Path]::GetFullPath($OutputPath)
$auditErrors = [Collections.Generic.List[string]]::new()
$auditWarnings = [Collections.Generic.List[string]]::new()
$auditFiles = [Collections.Generic.List[string]]::new()

$auditRequired = @('pubspec.yaml', 'pubspec.lock', '.fvmrc', 'lib\main.dart', 'test', 'shaders\liquid_glass.frag')
foreach ($relative in $auditRequired) {
    if (-not (Test-Path -LiteralPath (Join-Path $auditRepo $relative))) {
        $auditErrors.Add("Required project path missing: $relative")
    }
}

# 仅收集工程源码和配置；构建产物与本地 SDK 不属于源码基线。
$auditRootFiles = @('pubspec.yaml', 'pubspec.lock', '.fvmrc', 'analysis_options.yaml', '.metadata', '.gitignore')
foreach ($relative in $auditRootFiles) {
    $candidate = Join-Path $auditRepo $relative
    if (Test-Path -LiteralPath $candidate -PathType Leaf) { $auditFiles.Add($candidate) }
}
$auditDirectories = @('lib', 'test', 'shaders', 'scripts', 'tool', 'third_party', '.github', 'android', 'ios', 'windows', 'macos', 'linux')
foreach ($relative in $auditDirectories) {
    $candidate = Join-Path $auditRepo $relative
    if (-not (Test-Path -LiteralPath $candidate -PathType Container)) { continue }
    foreach ($item in Get-ChildItem -LiteralPath $candidate -File -Recurse -Force) {
        $local = [IO.Path]::GetRelativePath($auditRepo, $item.FullName).Replace('\', '/')
        if ($local -match '(^|/)(build|work|\.dart_tool|\.gradle|\.git|Pods|ephemeral|\.symlinks)/') { continue }
        $auditFiles.Add($item.FullName)
    }
}
$auditEntries = @(
    foreach ($file in ($auditFiles | Sort-Object -Unique)) {
        [ordered]@{
            path = [IO.Path]::GetRelativePath($auditRepo, $file).Replace('\', '/')
            sha256 = (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash
            bytes = (Get-Item -LiteralPath $file).Length
        }
    }
)

$auditExpectedFlutter = $null
$auditLocalFlutter = $null
$auditLocalDart = $null
$auditAppVersion = $null
if (Test-Path -LiteralPath (Join-Path $auditRepo '.fvmrc')) {
    $auditExpectedFlutter = (Get-Content -LiteralPath (Join-Path $auditRepo '.fvmrc') -Raw | ConvertFrom-Json).flutter
}
$auditSdkMetadata = Join-Path $auditRepo 'work\toolchains\flutter\bin\cache\flutter.version.json'
if (Test-Path -LiteralPath $auditSdkMetadata) {
    $sdk = Get-Content -LiteralPath $auditSdkMetadata -Raw | ConvertFrom-Json
    $auditLocalFlutter = $sdk.frameworkVersion
    $auditLocalDart = $sdk.dartSdkVersion
    if ($auditLocalFlutter -ne $auditExpectedFlutter) {
        $auditErrors.Add("Flutter SDK differs from .fvmrc: $auditLocalFlutter / $auditExpectedFlutter")
    }
} else {
    $auditWarnings.Add('Local SDK metadata unavailable; SDK execution must be verified separately.')
}
if (Test-Path -LiteralPath (Join-Path $auditRepo 'pubspec.yaml')) {
    $pubspecText = Get-Content -LiteralPath (Join-Path $auditRepo 'pubspec.yaml') -Raw
    $auditAppVersion = [regex]::Match($pubspecText, '(?m)^version:\s*([^\r\n#]+)').Groups[1].Value.Trim()
}

# Git 没有提交时不能假装有可回滚基线；报告警告并依赖本次文件哈希清单。
$auditHead = $null
$auditTracked = $null
if (Get-Command git -ErrorAction SilentlyContinue) {
    $headLines = & git -C $auditRepo rev-parse --verify HEAD 2>$null
    if ($LASTEXITCODE -eq 0) { $auditHead = [string]($headLines | Select-Object -First 1) }
    $trackedLines = @(& git -C $auditRepo ls-files)
    if ($LASTEXITCODE -eq 0) { $auditTracked = $trackedLines.Count }
}
if ([string]::IsNullOrWhiteSpace($auditHead)) {
    $auditWarnings.Add('No verified Git HEAD; do not use reset/clean as a recovery strategy.')
}

$auditDifferences = [Collections.Generic.List[string]]::new()
if (-not [string]::IsNullOrWhiteSpace($CompareWith)) {
    $baseline = Get-Content -LiteralPath $CompareWith -Raw | ConvertFrom-Json
    if ($baseline.schemaVersion -ne 1 -or $baseline.projectRoot -ne $auditRepo) {
        $auditErrors.Add('Comparison manifest schema or project root does not match.')
    } else {
        $previous = @{}
        foreach ($entry in $baseline.sourceFiles) { $previous[$entry.path] = $entry.sha256 }
        foreach ($entry in $auditEntries) {
            if (-not $previous.ContainsKey($entry.path)) {
                $auditDifferences.Add("ADDED: $($entry.path)")
            } elseif ($previous[$entry.path] -ne $entry.sha256) {
                $auditDifferences.Add("CHANGED: $($entry.path)")
            }
            $previous.Remove($entry.path)
        }
        foreach ($missing in $previous.Keys) { $auditDifferences.Add("MISSING: $missing") }
        if ($auditDifferences.Count -gt 0) { $auditErrors.Add('Source/configuration changed since comparison manifest.') }
    }
}

$auditReport = [ordered]@{
    schemaVersion = 1
    phase = '00'
    status = $(if ($auditErrors.Count -eq 0) { 'PASS' } else { 'FAIL' })
    generatedAtUtc = [DateTime]::UtcNow.ToString('o')
    projectRoot = $auditRepo
    host = [Runtime.InteropServices.RuntimeInformation]::OSDescription
    version = [ordered]@{ application = $auditAppVersion; expectedFlutter = $auditExpectedFlutter; localFlutterMetadata = $auditLocalFlutter; localDartMetadata = $auditLocalDart }
    git = [ordered]@{ head = $auditHead; trackedFiles = $auditTracked }
    sourceFileCount = $auditEntries.Count
    sourceFiles = $auditEntries
    warnings = @($auditWarnings)
    errors = @($auditErrors)
    differences = @($auditDifferences)
    # 该脚本只证明清单检查结果；不会把目录存在误报为平台/GPU验证成功。
    platformRuntimeVerification = [ordered]@{ windows = 'UNVERIFIED'; android = 'UNVERIFIED'; ios = 'UNVERIFIED'; macos = 'UNVERIFIED'; linux = 'UNVERIFIED'; web = 'UNVERIFIED' }
    userDataRead = $false
    userDataModified = $false
}
New-Item -ItemType Directory -Path (Split-Path -Parent $auditOutput) -Force | Out-Null
$auditReport | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $auditOutput -Encoding utf8NoBOM
Write-Output "PHASE 00 inventory: $($auditReport.status); files=$($auditEntries.Count); warnings=$($auditWarnings.Count); errors=$($auditErrors.Count)"
Write-Output $auditOutput
if ($auditErrors.Count -gt 0) { exit 1 }

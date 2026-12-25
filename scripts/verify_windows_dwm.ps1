[CmdletBinding()]
param(
    [Parameter()]
    [string] $ProcessName = 'countdown_days'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;

public static class CountdownDwmProbe
{
    [DllImport("dwmapi.dll")]
    public static extern int DwmIsCompositionEnabled(out int enabled);

    [DllImport("dwmapi.dll")]
    public static extern int DwmGetWindowAttribute(
        IntPtr hwnd,
        int attribute,
        out int value,
        int valueSize);

    [DllImport("user32.dll", EntryPoint = "GetWindowLongPtrW")]
    public static extern IntPtr GetWindowLongPtr(IntPtr hwnd, int index);

}
'@

function Format-HResult {
    param([Parameter(Mandatory)] [int] $Value)

    $unsigned = $Value -band 0xffffffff
    return '0x' + [Convert]::ToString($unsigned, 16).PadLeft(8, '0')
}

$process = Get-Process -Name $ProcessName -ErrorAction Stop |
    Where-Object { $_.MainWindowHandle -ne 0 } |
    Select-Object -First 1
if ($null -eq $process) {
    throw "No visible $ProcessName window was found. Open the app first."
}

$hwnd = [IntPtr] $process.MainWindowHandle
$compositionEnabled = 0
$compositionResult = [CountdownDwmProbe]::DwmIsCompositionEnabled(
    [ref] $compositionEnabled
)
$backdrop = 0
$backdropResult = [CountdownDwmProbe]::DwmGetWindowAttribute(
    $hwnd,
    38, # DWMWA_SYSTEMBACKDROP_TYPE
    [ref] $backdrop,
    4
)
$corner = 0
$cornerResult = [CountdownDwmProbe]::DwmGetWindowAttribute(
    $hwnd,
    33, # DWMWA_WINDOW_CORNER_PREFERENCE
    [ref] $corner,
    4
)

$style = [CountdownDwmProbe]::GetWindowLongPtr($hwnd, -16).ToInt64()
$hasCaption = ($style -band 0x00C00000) -ne 0
$result = [pscustomobject]@{
    VerificationScope            = 'Read-only DWM attributes and Win32 style'
    ProcessId                    = $process.Id
    Hwnd                         = $hwnd.ToInt64()
    CompositionEnabled           = $compositionEnabled -ne 0
    CompositionHResult           = Format-HResult $compositionResult
    Backdrop                     = $backdrop
    BackdropName                 = switch ($backdrop) {
        2 { 'Mica' }
        3 { 'Desktop Acrylic' }
        4 { 'Tabbed / Mica Alt' }
        default { 'None / Auto / unknown' }
    }
    BackdropHResult              = Format-HResult $backdropResult
    CornerPreference             = $corner
    CornerHResult                = Format-HResult $cornerResult
    RedirectionBitmapAlpha       = 'Not read; inspect the runner set-HRESULT log'
    EndToEndEglAlpha             = 'Not established by this probe'
    GwlStyleHex                  = '0x' + [Convert]::ToString(
        $style -band 0xffffffff,
        16
    ).PadLeft(8, '0')
    HasWin32Caption              = $hasCaption
    WorkingSetMB                 = [math]::Round($process.WorkingSet64 / 1MB, 1)
}
$result | Format-List

$valid =
    $compositionResult -eq 0 -and
    $compositionEnabled -ne 0 -and
    $backdropResult -eq 0 -and
    $backdrop -eq 3 -and
    $cornerResult -eq 0 -and
    $corner -eq 2 -and
    $hasCaption
if (-not $valid) {
    throw 'The window did not pass the read-only DWM policy/style verification.'
}

Write-Host 'PASS: DWM Desktop Acrylic, Windows 11 round corners, and the native caption are active.' -ForegroundColor Green
Write-Host 'NOTE: this does not read attribute 39, DwmExtendFrameIntoClientArea, Flutter EGL alpha, or live desktop sampling; perform the documented runner-log and visual checks separately.' -ForegroundColor Yellow

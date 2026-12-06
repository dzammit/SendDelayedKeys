# Version History: v1.0.0 (2026-12-06) opt-in local desktop end-to-end test using real Notepad window.
# Function Description: Launches Notepad, focuses it via KeySenderService, sends test strings using Typing and ClipboardPaste modes, reads back the actual text from Notepad, and closes Notepad.
# Usage Instructions: Run manually from an interactive unlocked Windows desktop: .\tests\Invoke-LiveNotepadE2E.ps1

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
$srcDir   = Join-Path $repoRoot 'src'
. (Join-Path $srcDir 'NativeApi.ps1')
. (Join-Path $srcDir 'NativeInterop.ps1')
. (Join-Path $srcDir 'TimeScheduleParser.ps1')
. (Join-Path $srcDir 'KeySenderService.ps1')

if (-not ('NotepadReaderNative' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Text;

public static class NotepadReaderNative {
    public delegate bool EnumChildProc(IntPtr hWnd, IntPtr lParam);

    [DllImport("user32.dll")]
    public static extern bool EnumChildWindows(IntPtr hWndParent, EnumChildProc lpEnumFunc, IntPtr lParam);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    public static extern int GetClassName(IntPtr hWnd, StringBuilder lpClassName, int nMaxCount);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    public static extern IntPtr SendMessage(IntPtr hWnd, uint Msg, IntPtr wParam, StringBuilder lParam);

    [DllImport("user32.dll")]
    public static extern IntPtr SendMessage(IntPtr hWnd, uint Msg, IntPtr wParam, IntPtr lParam);

    public static string ReadEditText(IntPtr topHwnd) {
        IntPtr editHwnd = IntPtr.Zero;
        EnumChildWindows(topHwnd, (child, lp) => {
            var cls = new StringBuilder(64);
            GetClassName(child, cls, cls.Capacity);
            string name = cls.ToString();
            if (name == "Edit" || name == "RichEditD2DPT") {
                editHwnd = child;
                return false;
            }
            return true;
        }, IntPtr.Zero);

        if (editHwnd == IntPtr.Zero) return null;
        int len = (int)SendMessage(editHwnd, 0x000E, IntPtr.Zero, IntPtr.Zero); // WM_GETTEXTLENGTH
        var sb = new StringBuilder(len + 2);
        SendMessage(editHwnd, 0x000D, (IntPtr)sb.Capacity, sb); // WM_GETTEXT
        return sb.ToString();
    }
}
'@
}

Write-Host 'Launching Notepad for live desktop E2E verification...' -ForegroundColor Cyan
$proc = Start-Process -FilePath 'notepad.exe' -PassThru
try {
    $deadline = (Get-Date).AddSeconds(10)
    while ($proc.MainWindowHandle -eq [IntPtr]::Zero -and (Get-Date) -lt $deadline) {
        Start-Sleep -Milliseconds 150
        $proc.Refresh()
    }
    if ($proc.MainWindowHandle -eq [IntPtr]::Zero) {
        throw 'Notepad window handle did not appear (are you running in an interactive desktop session?).'
    }

    $target    = [WindowTarget]::FromHandle($proc.MainWindowHandle)
    $keySender = [KeySenderService]::new()

    Write-Host "Target captured: $($target.GetDisplayLabel())"

    $r1 = $keySender.Send('typing-check+(1)', $true, [DeliveryMode]::Typing, $target, $true)
    if (-not $r1.Success) { throw "Typing send failed: $($r1.Message)" }
    Start-Sleep -Milliseconds 300

    $r2 = $keySender.Send('paste-check & symbols %^~', $true, [DeliveryMode]::ClipboardPaste, $target, $true)
    if (-not $r2.Success) { throw "ClipboardPaste send failed: $($r2.Message)" }
    Start-Sleep -Milliseconds 300

    $captured = [NotepadReaderNative]::ReadEditText($proc.MainWindowHandle)
    Write-Host "Read back from Notepad:`n$captured" -ForegroundColor Gray

    if ($null -eq $captured) {
        Write-Warning 'Could not read text from Windows 11 modern Notepad RichEdit control; visually confirm the two lines appeared in Notepad.'
    } elseif ($captured -match 'typing-check\+\(1\)' -and $captured -match 'paste-check & symbols %\^~') {
        Write-Host 'LIVE E2E PASSED: Both Typing and ClipboardPaste lines verified in Notepad!' -ForegroundColor Green
    } else {
        throw "Live E2E mismatch! Got: $captured"
    }
}
finally {
    if ($null -ne $proc -and -not $proc.HasExited) {
        Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue
    }
}

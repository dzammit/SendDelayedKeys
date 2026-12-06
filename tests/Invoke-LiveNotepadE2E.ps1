# Version History: v1.1.0 (2026-12-06) replaced Windows 11 Store Notepad stub with a dedicated visible WinForms target process for reliable HWND capture and exact text readback; v1.0.0 (2026-12-06) initial version.
# Function Description: Spawns a visible separate target window, focuses it via KeySenderService, sends test strings using Typing and ClipboardPaste modes, reads back the exact received text, and verifies 100% match.
# Usage Instructions: Double-click tests\Run-LiveNotepadE2E.bat (or run .\tests\Invoke-LiveNotepadE2E.ps1) on an unlocked Windows desktop.

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
$srcDir   = Join-Path $repoRoot 'src'
. (Join-Path $srcDir 'NativeApi.ps1')
. (Join-Path $srcDir 'NativeInterop.ps1')
. (Join-Path $srcDir 'TimeScheduleParser.ps1')
. (Join-Path $srcDir 'KeySenderService.ps1')

$outFile    = Join-Path ([System.IO.Path]::GetTempPath()) ("sdk_e2e_out_{0}.txt" -f [guid]::NewGuid().ToString('N'))
$targetCode = @"
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
`$f = New-Object System.Windows.Forms.Form
`$f.Text = 'SendDelayedKeys Live E2E Target'
`$f.Size = New-Object System.Drawing.Size(520, 260)
`$f.StartPosition = 'CenterScreen'
`$f.BackColor = [System.Drawing.Color]::FromArgb(24, 26, 32)
`$tb = New-Object System.Windows.Forms.TextBox
`$tb.Multiline = `$true
`$tb.Dock = 'Fill'
`$tb.BackColor = [System.Drawing.Color]::FromArgb(34, 38, 46)
`$tb.ForeColor = [System.Drawing.Color]::FromArgb(236, 240, 245)
`$tb.Font = New-Object System.Drawing.Font('Consolas', 12)
`$tb.Add_TextChanged({ [System.IO.File]::WriteAllText('$outFile', `$tb.Text) })
`$f.Controls.Add(`$tb)
`$f.Add_Shown({ `$f.Activate(); `$tb.Focus() })
[void]`$f.ShowDialog()
"@

$psExe = if (Get-Command pwsh.exe -ErrorAction SilentlyContinue) { 'pwsh.exe' } else { 'powershell.exe' }
$encoded = [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($targetCode))

Write-Host 'Launching visible E2E target window...' -ForegroundColor Cyan
$proc = Start-Process -FilePath $psExe -ArgumentList @('-NoProfile', '-WindowStyle', 'Hidden', '-EncodedCommand', $encoded) -PassThru

try {
    $deadline = (Get-Date).AddSeconds(12)
    while ($proc.MainWindowHandle -eq [IntPtr]::Zero -and (Get-Date) -lt $deadline) {
        Start-Sleep -Milliseconds 150
        $proc.Refresh()
    }
    if ($proc.MainWindowHandle -eq [IntPtr]::Zero) {
        throw 'Target window handle did not appear (must be run on an unlocked interactive Windows desktop).'
    }

    Start-Sleep -Milliseconds 400
    $target    = [WindowTarget]::FromHandle($proc.MainWindowHandle)
    $keySender = [KeySenderService]::new()

    Write-Host "Target captured : $($target.GetDisplayLabel()) (HWND 0x$($target.Hwnd.ToInt64().ToString('X')))"

    Write-Host '1/2 Testing Typing mode...' -ForegroundColor Yellow
    $r1 = $keySender.Send('typing-check+(1)', $true, [DeliveryMode]::Typing, $target, $true)
    if (-not $r1.Success) { throw "Typing send failed: $($r1.Message)" }
    Start-Sleep -Milliseconds 400

    Write-Host '2/2 Testing ClipboardPaste mode...' -ForegroundColor Yellow
    $r2 = $keySender.Send('paste-check & symbols %^~', $true, [DeliveryMode]::ClipboardPaste, $target, $true)
    if (-not $r2.Success) { throw "ClipboardPaste send failed: $($r2.Message)" }
    Start-Sleep -Milliseconds 600

    if (-not (Test-Path -LiteralPath $outFile)) {
        throw 'No text was received by the target window.'
    }

    $captured = Get-Content -LiteralPath $outFile -Raw
    Write-Host "Received text:`n$captured" -ForegroundColor Gray

    if ($captured -match 'typing-check\+\(1\)' -and $captured -match 'paste-check & symbols %\^~') {
        Write-Host 'LIVE E2E PASSED: Both Typing and ClipboardPaste delivered accurately!' -ForegroundColor Green
        Start-Sleep -Milliseconds 1000
    } else {
        throw "Live E2E text mismatch! Got: $captured"
    }
}
finally {
    if ($null -ne $proc -and -not $proc.HasExited) {
        Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue
    }
    if (Test-Path -LiteralPath $outFile) {
        Remove-Item -LiteralPath $outFile -Force -ErrorAction SilentlyContinue
    }
}

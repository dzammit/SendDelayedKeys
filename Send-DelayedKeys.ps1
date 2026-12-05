# Version History: v1.0.0 (2026-12-06) thin OOP entrypoint for SendDelayedKeys (GUI + CLI).
# Function Description: Entrypoint script for SendDelayedKeys; loads OOP modules from src\ and launches either the WinForms GUI or headless CLI runner.
# Usage Instructions: Double-click Send-DelayedKeys.bat for the GUI, or run .\Send-DelayedKeys.ps1 [-When "00:20:30" | "12"] [-Text "continue"] [-Mode Typing|ClipboardPaste] [-NoEnter] [-NoGui] [-DryRun] [-Help].

[CmdletBinding()]
param(
    [string]$When,
    [string]$Text = '',
    [ValidateSet('Typing', 'ClipboardPaste')]
    [string]$Mode = 'Typing',
    [switch]$NoEnter,
    [switch]$NoGui,
    [switch]$DryRun,
    [switch]$Help
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# Load modular OOP components from src\ in dependency order.
$srcDir = Join-Path $PSScriptRoot 'src'
. (Join-Path $srcDir 'NativeApi.ps1')
. (Join-Path $srcDir 'NativeInterop.ps1')
. (Join-Path $srcDir 'TimeScheduleParser.ps1')
. (Join-Path $srcDir 'KeySenderService.ps1')
. (Join-Path $srcDir 'PresetStore.ps1')
. (Join-Path $srcDir 'ScheduleQueue.ps1')

function Show-Usage {
    @"
SendDelayedKeys - Schedule keystrokes or Enter for any Windows app with stay-awake protection

Usage:
  Send-DelayedKeys.bat                                       (opens desktop GUI)
  Send-DelayedKeys.bat -When "00:20:30" -NoGui               (press Enter at 12:20:30 AM)
  Send-DelayedKeys.bat -When "12" -Text "continue" -NoGui    (type 'continue' + Enter in 12 mins)
  Send-DelayedKeys.bat -When "12:20 AM" -DryRun              (validate parsing without sending keys)

Parameters:
  -When     Target clock time (e.g. 00:20, 00:20:30, 12:20 AM) or minutes from now (e.g. 12).
  -Text     Optional text to send before pressing Enter. Leave blank to press Enter only.
  -Mode     Delivery mode: Typing (default) or ClipboardPaste.
  -NoEnter  Do not press Enter after sending -Text.
  -NoGui    Run in console mode instead of opening the desktop GUI.
  -DryRun   Parse and print the resolved schedule and escaped payload, then exit.
  -Help     Show this help message.
"@
}

if ($Help) {
    Show-Usage
    exit 0
}

if ($DryRun) {
    $spec = if ([string]::IsNullOrWhiteSpace($When)) { '10' } else { $When }
    $target = [TimeScheduleParser]::ResolveTargetTime($spec)
    $escaped = [TimeScheduleParser]::EscapeSendKeys($Text)
    $action = if ([string]::IsNullOrEmpty($Text)) {
        if ($NoEnter) { '(nothing to send)' } else { 'Press {ENTER}' }
    } elseif ($NoEnter) {
        "Send '$Text' via $Mode (no Enter)"
    } else {
        "Send '$Text' via $Mode + {ENTER}"
    }
    Write-Host "DryRun OK | Now: $((Get-Date).ToString('yyyy-MM-dd HH:mm:ss')) | Target: $($target.ToString('yyyy-MM-dd HH:mm:ss')) | Action: $action | Escaped: '$escaped'"
    exit 0
}

# Launch WinForms GUI by default when no headless flags are passed.
if (-not $NoGui -and [string]::IsNullOrWhiteSpace($When)) {
    . (Join-Path $srcDir 'AppIconBuilder.ps1')
    . (Join-Path $srcDir 'MainWindow.ps1')

    $window = [SendDelayedKeysWindow]::new(
        [KeySenderService]::new(),
        [PresetStore]::new(),
        [ScheduleQueue]::new()
    )
    $window.Show($When, $Text, (-not $NoEnter))
    exit 0
}

# Headless / CLI countdown mode
if ([string]::IsNullOrWhiteSpace($When)) {
    $When = Read-Host 'When to send (time like 00:20:30 or minutes like 12) [default: 10]'
    if ([string]::IsNullOrWhiteSpace($When)) { $When = '10' }
}

if ([string]::IsNullOrEmpty($Text) -and $NoEnter) {
    Write-Host 'Error: -Text is empty and -NoEnter was set; nothing to send.' -ForegroundColor Red
    exit 1
}

$targetTime = [TimeScheduleParser]::ResolveTargetTime($When)
$keySender  = [KeySenderService]::new()
$modeEnum   = [DeliveryMode]::Parse([DeliveryMode], $Mode)

Write-Host "Target time : $($targetTime.ToString('yyyy-MM-dd HH:mm:ss'))" -ForegroundColor Green
Write-Host '>>> CLICK INTO YOUR TARGET WINDOW NOW AND LEAVE IT FOCUSED <<<' -ForegroundColor Cyan

try {
    [void][DelayedKeysNative]::KeepAwake($true)
    while ($true) {
        $remaining = $targetTime - (Get-Date)
        if ($remaining.TotalSeconds -le 0) { break }
        $display = '{0:00}:{1:00}:{2:00}' -f [math]::Floor($remaining.TotalHours), $remaining.Minutes, $remaining.Seconds
        Write-Host "`rRemaining: $display  (Ctrl+C to cancel)   " -NoNewline
        $sleepMs = [int][math]::Min(1000, [math]::Max(100, $remaining.TotalMilliseconds))
        Start-Sleep -Milliseconds $sleepMs
    }
    Write-Host "`rRemaining: 00:00:00  Sending now...          "
    $result = $keySender.Send($Text, (-not $NoEnter), $modeEnum, $null, $false)
    if ($result.Success) {
        Write-Host "Done! $($result.Message) ($($result.Timestamp.ToString('HH:mm:ss')))" -ForegroundColor Green
    } else {
        Write-Host "Failed: $($result.Message)" -ForegroundColor Red
        exit 1
    }
}
finally {
    [void][DelayedKeysNative]::KeepAwake($false)
}

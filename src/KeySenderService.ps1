# Version History: v1.0.0 (2026-12-06) implemented KeySenderService with focus verification, abort-on-focus-failure, typing vs clipboard paste, and chime notification.
# Function Description: Delivers scheduled text/Enter input to the active or picked target window with safety checks.
# Usage Instructions: Dot-source after NativeInterop.ps1 and TimeScheduleParser.ps1.

Set-StrictMode -Version Latest

enum DeliveryMode {
    Typing
    ClipboardPaste
}

class SendResult {
    [bool]$Success
    [string]$Message
    [datetime]$Timestamp

    SendResult([bool]$success, [string]$message) {
        $this.Success   = $success
        $this.Message   = $message
        $this.Timestamp = Get-Date
    }
}

class KeySenderService {
    [int]$FocusSettleMs = 300
    [int]$PostTextDelayMs = 150

    <#
    .SYNOPSIS
        Attempts to focus a picked WindowTarget and returns whether it became the foreground window.
    #>
    [bool] TryFocusTarget([WindowTarget]$target) {
        if ($null -eq $target) {
            return $true
        }
        if (-not $target.IsAlive()) {
            return $false
        }

        [void][DelayedKeysNative]::FocusWindow($target.Hwnd)
        Start-Sleep -Milliseconds $this.FocusSettleMs

        if ([DelayedKeysNative]::GetForegroundWindow() -eq $target.Hwnd) {
            return $true
        }

        # Fallback: WScript.Shell AppActivate by process ID for stubborn elevated/modern hosts.
        if ($target.ProcessId -gt 0) {
            $ws = New-Object -ComObject WScript.Shell
            [void]$ws.AppActivate([int]$target.ProcessId)
            Start-Sleep -Milliseconds 250
        }

        return ([DelayedKeysNative]::GetForegroundWindow() -eq $target.Hwnd)
    }

    <#
    .SYNOPSIS
        Sends text and/or Enter to either a picked WindowTarget or the currently active window.
    #>
    [SendResult] Send(
        [string]$rawText,
        [bool]$sendEnter,
        [DeliveryMode]$mode,
        [WindowTarget]$target,
        [bool]$abortIfFocusFails
    ) {
        if ([string]::IsNullOrEmpty($rawText) -and -not $sendEnter) {
            return [SendResult]::new($false, 'Nothing to send: text is empty and Press Enter is disabled.')
        }

        if ($null -ne $target) {
            if (-not $target.IsAlive()) {
                return [SendResult]::new($false, "Aborted: target window '$($target.GetDisplayLabel())' was closed.")
            }

            $focused = $this.TryFocusTarget($target)
            if (-not $focused -and $abortIfFocusFails) {
                return [SendResult]::new($false, "Aborted: could not focus '$($target.GetDisplayLabel())' (screen locked or window blocked focus).")
            }
        }

        $wshell = New-Object -ComObject WScript.Shell

        if (-not [string]::IsNullOrEmpty($rawText)) {
            if ($mode -eq [DeliveryMode]::ClipboardPaste) {
                $this.PasteViaClipboard($rawText, $wshell)
            } else {
                $escaped = [TimeScheduleParser]::EscapeSendKeys($rawText)
                $wshell.SendKeys($escaped)
            }
            Start-Sleep -Milliseconds $this.PostTextDelayMs
        }

        if ($sendEnter) {
            $wshell.SendKeys('{ENTER}')
        }

        $dest = if ($null -ne $target) { $target.GetDisplayLabel() } else { 'active window' }
        return [SendResult]::new($true, "Sent via $mode to $dest.")
    }

    <#
    .SYNOPSIS
        Copies text to the clipboard, sends Ctrl+V, and restores the user's previous clipboard text.
    #>
    hidden [void] PasteViaClipboard([string]$rawText, [object]$wshell) {
        Add-Type -AssemblyName System.Windows.Forms
        $hadText = $false
        $previousText = $null
        try {
            if ([System.Windows.Forms.Clipboard]::ContainsText()) {
                $hadText = $true
                $previousText = [System.Windows.Forms.Clipboard]::GetText()
            }
        }
        catch {
            # Clipboard may be temporarily locked by another app; proceed safely.
            $hadText = $false
        }

        try {
            [System.Windows.Forms.Clipboard]::SetText($rawText)
            Start-Sleep -Milliseconds 60
            $wshell.SendKeys('^v')
            Start-Sleep -Milliseconds 120
        }
        finally {
            if ($hadText -and $null -ne $previousText) {
                try {
                    [System.Windows.Forms.Clipboard]::SetText($previousText)
                }
                catch {
                    Write-Verbose "Clipboard restore skipped: $($_.Exception.Message)"
                }
            }
        }
    }

    static [void] PlayNotificationSound([bool]$isError) {
        try {
            if ($isError) {
                [System.Media.SystemSounds]::Hand.Play()
            } else {
                [System.Media.SystemSounds]::Asterisk.Play()
            }
        }
        catch {
            Write-Verbose "Notification sound skipped: $($_.Exception.Message)"
        }
    }
}

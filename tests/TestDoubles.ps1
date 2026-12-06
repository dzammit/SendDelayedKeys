# Version History: v1.0.0 (2026-12-06) OOP test doubles for SendDelayedKeys Pester regression tests.
# Function Description: Provides StubKeySenderService, FocusFailingKeySenderService, and FakeAliveWindowTarget for deterministic headless UI and safety-guard tests.
# Usage Instructions: Dot-source from tests\SendDelayedKeys.Tests.ps1 BeforeAll after loading src\*.ps1.

Set-StrictMode -Version Latest

class StubKeySenderService : KeySenderService {
    [bool]$FocusResult = $true
    [bool]$SendShouldSucceed = $true
    [string]$SendFailureMessage = 'Simulated send failure'
    [System.Collections.Generic.List[hashtable]]$Calls

    StubKeySenderService() {
        $this.Calls = New-Object 'System.Collections.Generic.List[hashtable]'
    }

    [bool] TryFocusTarget([WindowTarget]$target) {
        return $this.FocusResult
    }

    [SendResult] Send(
        [string]$rawText,
        [bool]$sendEnter,
        [DeliveryMode]$mode,
        [WindowTarget]$target,
        [bool]$abortIfFocusFails
    ) {
        $this.Calls.Add(@{
            Text              = $rawText
            SendEnter         = $sendEnter
            Mode              = $mode
            Target            = $target
            AbortIfFocusFails = $abortIfFocusFails
        })
        if (-not $this.SendShouldSucceed) {
            return [SendResult]::new($false, $this.SendFailureMessage)
        }
        return [SendResult]::new($true, "Stub sent '$rawText' via $mode.")
    }
}

class FocusFailingKeySenderService : KeySenderService {
    [bool] TryFocusTarget([WindowTarget]$target) {
        return $false
    }
}

class FakeAliveWindowTarget : WindowTarget {
    FakeAliveWindowTarget() : base([IntPtr]::new(12345), 'Fake Terminal', 'WindowsTerminal', 4242) {}
    [bool] IsAlive() { return $true }
}

class FakeDeadWindowTarget : WindowTarget {
    FakeDeadWindowTarget() : base([IntPtr]::new(99999), 'Closed Terminal', 'WindowsTerminal', 9999) {}
    [bool] IsAlive() { return $false }
}

# Subclass of SendDelayedKeysWindow that captures alerts and prompt responses without modal popups.
class TestableMainWindow : SendDelayedKeysWindow {
    [System.Collections.Generic.List[hashtable]]$Alerts
    [string]$NextPromptResponse = ''
    [WindowTarget]$NextResolvedWindow = $null
    [int]$FocusRestoreCount = 0

    TestableMainWindow([KeySenderService]$keySender, [PresetStore]$presetStore, [ScheduleQueue]$queue)
        : base($keySender, $presetStore, $queue) {
        $this.Alerts = New-Object 'System.Collections.Generic.List[hashtable]'
    }

    [WindowTarget] ResolveSavedWindow([string]$processName, [string]$title) {
        return $this.NextResolvedWindow
    }

    [void] ShowAlert([string]$message, [string]$title, [string]$iconName) {
        $this.Alerts.Add(@{
            Message = $message
            Title   = $title
            Icon    = $iconName
        })
    }

    [string] PromptForText([string]$title, [string]$prompt, [string]$defaultVal) {
        return $this.NextPromptResponse
    }

    [void] RestoreFormFocus() {
        $this.FocusRestoreCount++
    }

    [void] RestoreFormFocusAfterPreview() {
        $this.FocusRestoreCount++
    }
}

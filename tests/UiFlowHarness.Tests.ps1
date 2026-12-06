# Version History: v1.0.0 (2026-12-06) comprehensive UI & Flow Test Harness exercising every control, button, dialog, tray action, and multi-step lifecycle in SendDelayedKeysWindow.
# Function Description: Exhaustive headless WinForms regression harness covering all UI buttons, presets, window targeting, quick-add buttons, repeat/queue, Start/Cancel, CountdownTick, tray, and error alerts.
# Usage Instructions: Invoke-Pester -Path .\tests\UiFlowHarness.Tests.ps1 -Output Detailed

BeforeAll {
    $script:RepoRoot = Split-Path -Parent $PSScriptRoot
    $srcDir = Join-Path $script:RepoRoot 'src'
    . (Join-Path $srcDir 'NativeApi.ps1')
    . (Join-Path $srcDir 'NativeInterop.ps1')
    . (Join-Path $srcDir 'TimeScheduleParser.ps1')
    . (Join-Path $srcDir 'KeySenderService.ps1')
    . (Join-Path $srcDir 'PresetStore.ps1')
    . (Join-Path $srcDir 'ScheduleQueue.ps1')
    . (Join-Path $srcDir 'AppIconBuilder.ps1')
    . (Join-Path $srcDir 'MainWindow.ps1')
    . (Join-Path $PSScriptRoot 'TestDoubles.ps1')

    function script:Invoke-UiButton {
        param([System.Windows.Forms.Button]$Button)
        $mi = [System.Windows.Forms.Button].GetMethod('OnClick', [System.Reflection.BindingFlags]'Instance,NonPublic')
        $mi.Invoke($Button, [object[]]@([System.EventArgs]::Empty))
    }

    function script:Invoke-TrayMenuItem {
        param([System.Windows.Forms.ToolStripItem]$Item)
        $mi = [System.Windows.Forms.ToolStripItem].GetMethod('OnClick', [System.Reflection.BindingFlags]'Instance,NonPublic')
        $mi.Invoke($Item, [object[]]@([System.EventArgs]::Empty))
    }

    function script:Close-UiForm {
        param([System.Windows.Forms.Form]$Form)
        $mi = [System.Windows.Forms.Form].GetMethod('OnFormClosing', [System.Reflection.BindingFlags]'Instance,NonPublic')
        $argsObj = [System.Windows.Forms.FormClosingEventArgs]::new([System.Windows.Forms.CloseReason]::UserClosing, $false)
        $mi.Invoke($Form, [object[]]@($argsObj))
    }
}

Describe 'SendDelayedKeys Full UI & Flow Harness' {
    BeforeEach {
        $script:TempPresets = Join-Path ([System.IO.Path]::GetTempPath()) ("sdk_harness_{0}.json" -f [guid]::NewGuid().ToString('N'))
        $script:StubSender  = [StubKeySenderService]::new()
        $script:Queue       = [ScheduleQueue]::new()
        $script:Win         = [TestableMainWindow]::new(
            $script:StubSender,
            [PresetStore]::new($script:TempPresets),
            $script:Queue
        )
        $script:Win.InitializeUi('', '', $true)
        $script:Win._chkNotify.Checked = $false
    }

    AfterEach {
        if ($null -ne $script:Win) {
            $script:Win.HandleFormClosing()
            if ($null -ne $script:Win._form) { $script:Win._form.Dispose() }
        }
        if (Test-Path -LiteralPath $script:TempPresets) {
            Remove-Item -LiteralPath $script:TempPresets -Force
        }
    }

    Context 'Presets Bar (Select, Save, Overwrite, Delete)' {
        It 'loads every default preset cleanly on selection' {
            $count = $script:Win._cmbPresets.Items.Count
            $count | Should -BeGreaterOrEqual 3
            for ($i = 0; $i -lt $count; $i++) {
                $script:Win._cmbPresets.SelectedIndex = $i
                $script:Win._txtWhen.Text | Should -Not -BeNullOrEmpty
            }
            $script:Win.Alerts.Count | Should -Be 0
        }

        It 'saves a new preset, overwrites it, and deletes it' {
            $script:Win._txtWhen.Text = '25'
            $script:Win._txtPayload.Text = 'resume work'
            $script:Win._chkEnter.Checked = $true
            $script:Win._cmbMode.SelectedIndex = 1 # ClipboardPaste
            $script:Win.NextPromptResponse = 'Overnight Build'

            Invoke-UiButton $script:Win._form.Controls['btnSavePreset']
            $script:Win._cmbPresets.SelectedItem | Should -Be 'Overnight Build'

            # Overwrite same preset with updated text
            $script:Win._txtPayload.Text = 'resume v2'
            $script:Win.NextPromptResponse = 'Overnight Build'
            Invoke-UiButton $script:Win._form.Controls['btnSavePreset']
            @($script:Win._loadedPresets | Where-Object { $_.Name -eq 'Overnight Build' }).Count | Should -Be 1
            ($script:Win._loadedPresets | Where-Object { $_.Name -eq 'Overnight Build' }).Text | Should -Be 'resume v2'

            # Delete it
            Invoke-UiButton $script:Win._form.Controls['btnDelPreset']
            @($script:Win._loadedPresets | Where-Object { $_.Name -eq 'Overnight Build' }).Count | Should -Be 0
        }

        It 'shows a friendly alert when Delete is clicked with no preset selected' {
            $script:Win._cmbPresets.SelectedIndex = -1
            Invoke-UiButton $script:Win._form.Controls['btnDelPreset']
            $script:Win.Alerts.Count | Should -Be 1
            $script:Win.Alerts[0].Title | Should -Be 'No Preset Selected'
        }

        It 'saves and restores a picked target window in a preset (both open and not-open states)' {
            $liveTarget = [FakeAliveWindowTarget]::new()
            $script:Win.ApplyPickedWindow($liveTarget)
            $script:Win._txtWhen.Text = '15'
            $script:Win._txtPayload.Text = 'continue'
            $script:Win.NextPromptResponse = 'Codex Window Preset'

            Invoke-UiButton $script:Win._form.Controls['btnSavePreset']
            $saved = $script:Win._loadedPresets | Where-Object { $_.Name -eq 'Codex Window Preset' }
            $saved.TargetProcessName | Should -Be 'WindowsTerminal'
            $saved.TargetWindowTitle | Should -Be 'Fake Terminal'

            # Switch to a different preset (clears target window), then back when window is open
            $script:Win._cmbPresets.SelectedIndex = 0
            $script:Win._targetWindow | Should -BeNullOrEmpty

            $script:Win.NextResolvedWindow = $liveTarget
            $idx = $script:Win._cmbPresets.Items.IndexOf('Codex Window Preset')
            $script:Win._cmbPresets.SelectedIndex = $idx
            $script:Win._targetWindow | Should -Not -BeNullOrEmpty
            $script:Win._txtTargetWin.Text | Should -Be '[WindowsTerminal] Fake Terminal'

            # Re-select when saved window is NOT open
            $script:Win._cmbPresets.SelectedIndex = 0
            $script:Win.NextResolvedWindow = $null
            $script:Win._cmbPresets.SelectedIndex = $idx
            $script:Win._targetWindow | Should -BeNullOrEmpty
            $script:Win._txtTargetWin.Text | Should -Match 'Not open: \[WindowsTerminal\] Fake Terminal'
        }

        It 'blanks out the preset dropdown as soon as the user modifies any field' {
            $script:Win._cmbPresets.SelectedIndex = 1
            $script:Win._cmbPresets.SelectedIndex | Should -Be 1

            # Editing text blanks preset dropdown
            $script:Win._txtPayload.Text = 'modified command'
            $script:Win._cmbPresets.SelectedIndex | Should -Be -1

            # Re-select preset, then click +5m quick button -> blanks preset dropdown
            $script:Win._cmbPresets.SelectedIndex = 1
            Invoke-UiButton $script:Win._form.Controls['btnQuick_5']
            $script:Win._cmbPresets.SelectedIndex | Should -Be -1

            # Re-select preset, then toggle Press Enter -> blanks preset dropdown
            $script:Win._cmbPresets.SelectedIndex = 1
            $script:Win._chkEnter.Checked = $false
            $script:Win._cmbPresets.SelectedIndex | Should -Be -1

            # Re-select preset, then pick a window -> blanks preset dropdown
            $script:Win._cmbPresets.SelectedIndex = 1
            $script:Win.ApplyPickedWindow([FakeAliveWindowTarget]::new())
            $script:Win._cmbPresets.SelectedIndex | Should -Be -1
        }
    }

    Context 'Target Window Controls (Pick, Test Focus, Clear, Abort-On-Fail)' {
        It 'alerts when Test Focus is clicked with no window picked' {
            Invoke-UiButton $script:Win._btnTestFocus
            $script:Win.Alerts.Count | Should -Be 1
            $script:Win.Alerts[0].Title | Should -Be 'No Window Picked'
        }

        It 'applies a picked window, succeeds and fails Test Focus, and clears cleanly' {
            $target = [FakeAliveWindowTarget]::new()
            $script:Win.ApplyPickedWindow($target)
            $script:Win._txtTargetWin.Text | Should -Be '[WindowsTerminal] Fake Terminal'

            # Test Focus success
            $script:StubSender.FocusResult = $true
            Invoke-UiButton $script:Win._btnTestFocus
            $script:Win._lblStatus.Text | Should -Match 'succeeded'
            $script:Win.FocusRestoreCount | Should -Be 1

            # Test Focus failure
            $script:StubSender.FocusResult = $false
            Invoke-UiButton $script:Win._btnTestFocus
            $script:Win._lblStatus.Text | Should -Match 'failed'

            # Clear window
            Invoke-UiButton $script:Win._btnClearWin
            $script:Win._targetWindow | Should -BeNullOrEmpty
            $script:Win._txtTargetWin.Text | Should -Be '(Active window at fire time)'
        }

        It 'blocks Start Countdown with an alert if the picked window was closed' {
            $script:Win.ApplyPickedWindow([FakeDeadWindowTarget]::new())
            Invoke-UiButton $script:Win._btnStart
            $script:Win._isRunning | Should -BeFalse
            $script:Win.Alerts.Count | Should -Be 1
            $script:Win.Alerts[0].Title | Should -Be 'Window Closed'
        }
    }

    Context 'Quick Time Buttons (+5m, +10m, +15m, +30m)' {
        It 'adds cumulatively in duration mode without converting to clock time' {
            $script:Win._txtWhen.Text = '5'
            Invoke-UiButton $script:Win._form.Controls['btnQuick_5']
            $script:Win._txtWhen.Text | Should -Be '10'
            Invoke-UiButton $script:Win._form.Controls['btnQuick_10']
            $script:Win._txtWhen.Text | Should -Be '20'
            Invoke-UiButton $script:Win._form.Controls['btnQuick_15']
            $script:Win._txtWhen.Text | Should -Be '35'
            Invoke-UiButton $script:Win._form.Controls['btnQuick_30']
            $script:Win._txtWhen.Text | Should -Be '65'
        }

        It 'adds cumulatively in 24h and 12h clock modes without changing format' {
            $script:Win._rbClockTime.Checked = $true
            $script:Win._txtWhen.Text = '16:40:00'
            Invoke-UiButton $script:Win._form.Controls['btnQuick_5']
            $script:Win._txtWhen.Text | Should -Be '16:45:00'
            Invoke-UiButton $script:Win._form.Controls['btnQuick_30']
            $script:Win._txtWhen.Text | Should -Be '17:15:00'

            # Typing AM/PM while in Duration mode must auto-switch to Clock Time mode
            $script:Win._rbDuration.Checked = $true
            $script:Win._txtWhen.Text = '12:20 AM'
            $script:Win._rbClockTime.Checked | Should -BeTrue
            Invoke-UiButton $script:Win._form.Controls['btnQuick_10']
            $script:Win._txtWhen.Text | Should -Be '12:30 AM'
        }

        It 'queues sequential Duration jobs (1m abc, 1m def) starting from when Start Countdown is clicked' {
            $script:Win._rbDuration.Checked = $true
            $script:Win._txtWhen.Text = '00:01:00'
            $script:Win._txtPayload.Text = 'abc'
            Invoke-UiButton $script:Win._btnAddQueue

            $script:Win._txtWhen.Text = '1m'
            $script:Win._txtPayload.Text = 'def'
            Invoke-UiButton $script:Win._btnAddQueue

            # Before Start, both show relative +00:01:00 offsets
            $script:Win._lstQueue.Items[0] | Should -Match '^\+00:01:00'
            $script:Win._lstQueue.Items[1] | Should -Match '^\+00:01:00'

            $beforeStart = Get-Date
            Invoke-UiButton $script:Win._btnStart

            $jobs = $script:Queue.GetAllJobs()
            ($jobs[0].FireAt - $beforeStart).TotalSeconds | Should -BeGreaterOrEqual 58
            ($jobs[1].FireAt - $jobs[0].FireAt).TotalSeconds | Should -BeGreaterOrEqual 59
            ($jobs[1].FireAt - $jobs[0].FireAt).TotalSeconds | Should -BeLessOrEqual 61
        }
    }

    Context 'Validation, Repeat, Queue, Start/Cancel, and Re-Run Lifecycle' {
        It 'blocks empty payload when Press Enter is unchecked' {
            $script:Win._txtPayload.Text = ''
            $script:Win._chkEnter.Checked = $false
            Invoke-UiButton $script:Win._btnStart
            $script:Win._isRunning | Should -BeFalse
            $script:Win.Alerts.Count | Should -Be 1
            $script:Win.Alerts[0].Title | Should -Be 'Nothing to Send'
        }

        It 'blocks invalid schedule text with a warning alert' {
            $script:Win._txtWhen.Text = 'not-a-valid-time'
            Invoke-UiButton $script:Win._btnAddQueue
            $script:Win._lstQueue.Items.Count | Should -Be 0
            $script:Win.Alerts.Count | Should -Be 1
            $script:Win.Alerts[0].Title | Should -Be 'Invalid Schedule'
        }

        It 'expands Repeat Count x Interval into the queue, runs, clears history, and supports a second run' {
            $script:Win._txtWhen.Text = '5'
            $script:Win._txtPayload.Text = 'continue'
            $script:Win._numRepeat.Value = 3
            $script:Win._numInterval.Value = 10
            $script:Win._cmbMode.SelectedIndex = 1 # ClipboardPaste
            $script:Win._chkAbortOnFocusFail.Checked = $false

            Invoke-UiButton $script:Win._btnAddQueue
            $script:Win._lstQueue.Items.Count | Should -Be 3

            Invoke-UiButton $script:Win._btnStart
            $script:Win._isRunning | Should -BeTrue
            $script:Win._lblCountdown.Text | Should -Not -Be '00:00:00'

            # Fast-forward all 3 jobs and fire ticks
            foreach ($j in $script:Queue.GetAllJobs()) { $j.FireAt = (Get-Date).AddSeconds(-1) }
            $script:Win.HandleCountdownTick()
            $script:Win.HandleCountdownTick()
            $script:Win.HandleCountdownTick()

            $script:StubSender.Calls.Count | Should -Be 3
            $script:StubSender.Calls[0].AbortIfFocusFails | Should -BeFalse
            $script:StubSender.Calls[0].Mode | Should -Be ([DeliveryMode]::ClipboardPaste)
            $script:Win._isRunning | Should -BeFalse
            $script:Win._awakeActive | Should -BeFalse

            # Clear Queue after completion must clear finished history too
            Invoke-UiButton $script:Win._btnClearQueue
            $script:Win._lstQueue.Items.Count | Should -Be 0

            # Second run immediately after must arm cleanly
            $script:Win._numRepeat.Value = 1
            Invoke-UiButton $script:Win._btnStart
            $script:Win._isRunning | Should -BeTrue
            Invoke-UiButton $script:Win._btnCancel
            $script:Win._isRunning | Should -BeFalse
            $script:Win._trayIcon.Text | Should -Be 'Send Delayed Keys'
        }
    }

    Context 'Tray Controls & Clean Shutdown' {
        It 'handles Hide to Tray, Restore, and FormClosing cleanly' {
            Invoke-UiButton $script:Win._btnTray
            $script:Win._form.Visible | Should -BeFalse

            Invoke-TrayMenuItem $script:Win._trayIcon.ContextMenuStrip.Items['miShow']
            $script:Win._form.Visible | Should -BeTrue

            Close-UiForm $script:Win._form
            $script:Win._trayIcon | Should -BeNullOrEmpty
        }
    }
}

# Version History: v1.1.0 (2026-12-06) expanded regression coverage for KeySenderService guards, full MainWindow lifecycle/handlers via StubKeySenderService, and Send-DelayedKeys.bat CLI contracts; v1.0.1 (2026-12-06) added WinForms event-binding test; v1.0.0 (2026-12-06) initial suite.
# Function Description: Pester 5 regression test suite for SendDelayedKeys OOP core classes, WinForms UI handlers, and CLI launcher.
# Usage Instructions: Invoke-Pester -Path .\tests\SendDelayedKeys.Tests.ps1 -Output Detailed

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

    function script:Invoke-WinFormsClick {
        param([System.Windows.Forms.Button]$Button)
        $mi = [System.Windows.Forms.Button].GetMethod('OnClick', [System.Reflection.BindingFlags]'Instance,NonPublic')
        $mi.Invoke($Button, [object[]]@([System.EventArgs]::Empty))
    }

    function script:Invoke-WinFormsClosing {
        param([System.Windows.Forms.Form]$Form)
        $mi = [System.Windows.Forms.Form].GetMethod('OnFormClosing', [System.Reflection.BindingFlags]'Instance,NonPublic')
        $argsObj = [System.Windows.Forms.FormClosingEventArgs]::new([System.Windows.Forms.CloseReason]::UserClosing, $false)
        $mi.Invoke($Form, [object[]]@($argsObj))
    }
}

Describe 'TimeScheduleParser' {
    It 'parses relative integer and decimal minutes' {
        $now = [datetime]::new(2026, 12, 6, 0, 10, 0)
        [TimeScheduleParser]::ResolveTargetTime('12', $now)  | Should -Be ([datetime]::new(2026, 12, 6, 0, 22, 0))
        [TimeScheduleParser]::ResolveTargetTime('1.5', $now) | Should -Be ([datetime]::new(2026, 12, 6, 0, 11, 30))
    }

    It 'parses 24-hour and 12-hour clock times in the future today' {
        $now = [datetime]::new(2026, 12, 6, 0, 10, 0)
        [TimeScheduleParser]::ResolveTargetTime('00:20:30', $now) | Should -Be ([datetime]::new(2026, 12, 6, 0, 20, 30))
        [TimeScheduleParser]::ResolveTargetTime('12:20 AM', $now) | Should -Be ([datetime]::new(2026, 12, 6, 0, 20, 0))
        [TimeScheduleParser]::ResolveTargetTime('12:20am',  $now) | Should -Be ([datetime]::new(2026, 12, 6, 0, 20, 0))
        [TimeScheduleParser]::ResolveTargetTime('2:15 PM',  $now) | Should -Be ([datetime]::new(2026, 12, 6, 14, 15, 0))
    }

    It 'rolls past clock times forward to tomorrow (midnight rollover)' {
        $now = [datetime]::new(2026, 12, 5, 23, 55, 0)
        [TimeScheduleParser]::ResolveTargetTime('00:19', $now) | Should -Be ([datetime]::new(2026, 12, 6, 0, 19, 0))
        [TimeScheduleParser]::ResolveTargetTime('23:55', $now) | Should -Be ([datetime]::new(2026, 12, 6, 23, 55, 0))
    }

    It 'rejects empty, zero, and unparseable specs' {
        $now = [datetime]::new(2026, 12, 6, 9, 0, 0)
        { [TimeScheduleParser]::ResolveTargetTime('', $now) }           | Should -Throw
        { [TimeScheduleParser]::ResolveTargetTime('0', $now) }          | Should -Throw
        { [TimeScheduleParser]::ResolveTargetTime('not-a-time', $now) } | Should -Throw
    }

    It 'escapes all WScript.Shell SendKeys special characters' {
        [TimeScheduleParser]::EscapeSendKeys('')                    | Should -Be ''
        [TimeScheduleParser]::EscapeSendKeys('continue')            | Should -Be 'continue'
        [TimeScheduleParser]::EscapeSendKeys('a+b^c%d~e(f){g}[h]')  | Should -Be 'a{+}b{^}c{%}d{~}e{(}f{)}{{}g{}}{[}h{]}'
    }

    It 'parses durations with seconds (30s, 1m30s, mm:ss, hh:mm:ss)' {
        [TimeScheduleParser]::ResolveDuration('30s')      | Should -Be ([timespan]::FromSeconds(30))
        [TimeScheduleParser]::ResolveDuration('1m30s')    | Should -Be ([timespan]::FromSeconds(90))
        [TimeScheduleParser]::ResolveDuration('01:30')    | Should -Be ([timespan]::FromSeconds(90))
        [TimeScheduleParser]::ResolveDuration('00:01:30') | Should -Be ([timespan]::FromSeconds(90))
        [TimeScheduleParser]::ResolveDuration('1:02:03')  | Should -Be (New-TimeSpan -Hours 1 -Minutes 2 -Seconds 3)
        { [TimeScheduleParser]::ResolveDuration('00:00:00') } | Should -Throw
        { [TimeScheduleParser]::ResolveDuration('00:75:00') } | Should -Throw
    }

    It 'adds minutes to numeric and hh:mm:ss durations without converting to clock time' {
        $now = [datetime]::new(2026, 12, 6, 16, 36, 0)
        [TimeScheduleParser]::AddMinutesToSpec('10',       5, [ScheduleMode]::Duration, $now) | Should -Be '15'
        [TimeScheduleParser]::AddMinutesToSpec('15',      10, [ScheduleMode]::Duration, $now) | Should -Be '25'
        [TimeScheduleParser]::AddMinutesToSpec('1.5',      5, [ScheduleMode]::Duration, $now) | Should -Be '6.5'
        [TimeScheduleParser]::AddMinutesToSpec('00:01:30', 5, [ScheduleMode]::Duration, $now) | Should -Be '00:06:30'
        [TimeScheduleParser]::AddMinutesToSpec('',         5, [ScheduleMode]::Duration, $now) | Should -Be '5'
    }

    It 'adds minutes to 24h and 12h clock times without changing format and handles midnight rollover' {
        $now = [datetime]::new(2026, 12, 6, 16, 36, 0)
        [TimeScheduleParser]::AddMinutesToSpec('16:46:00',  5, $now) | Should -Be '16:51:00'
        [TimeScheduleParser]::AddMinutesToSpec('16:51:00', 10, $now) | Should -Be '17:01:00'
        [TimeScheduleParser]::AddMinutesToSpec('23:55',    10, $now) | Should -Be '00:05'
        [TimeScheduleParser]::AddMinutesToSpec('12:20 AM',  5, $now) | Should -Be '12:25 AM'
        [TimeScheduleParser]::AddMinutesToSpec('11:55 PM', 10, $now) | Should -Be '12:05 AM'
    }
}

Describe 'PresetStore' {
    BeforeEach {
        $script:tempFile = Join-Path ([System.IO.Path]::GetTempPath()) ("sdk_presets_{0}.json" -f [guid]::NewGuid().ToString('N'))
        $script:store = [PresetStore]::new($script:tempFile)
    }

    AfterEach {
        if (Test-Path -LiteralPath $script:tempFile) {
            Remove-Item -LiteralPath $script:tempFile -Force
        }
    }

    It 'returns default presets when file does not exist' {
        $presets = $script:store.Load()
        $presets.Count | Should -BeGreaterOrEqual 3
    }

    It 'upserts, updates in place, and deletes presets cleanly' {
        $p1 = [KeyPreset]::new('Nightly Resume', '00:20:30', 'continue', $true, 'ClipboardPaste')
        $afterAdd = $script:store.Upsert($p1)
        ($afterAdd | Where-Object { $_.Name -eq 'Nightly Resume' }).DeliveryMode | Should -Be 'ClipboardPaste'

        $p1Updated = [KeyPreset]::new('Nightly Resume', '00:25:00', 'resume', $true, 'Typing')
        $afterUpdate = $script:store.Upsert($p1Updated)
        @($afterUpdate | Where-Object { $_.Name -eq 'Nightly Resume' }).Count | Should -Be 1
        ($afterUpdate | Where-Object { $_.Name -eq 'Nightly Resume' }).WhenSpec | Should -Be '00:25:00'

        $afterDel = $script:store.Delete('Nightly Resume')
        @($afterDel | Where-Object { $_.Name -eq 'Nightly Resume' }).Count | Should -Be 0
    }
}

Describe 'ScheduleQueue' {
    It 'expands repeated jobs in chronological order' {
        $q = [ScheduleQueue]::new()
        $t0 = [datetime]::new(2026, 12, 6, 10, 0, 0)
        $added = $q.AddJob($t0, 'continue', $true, 'Typing', 3, 15)
        $added.Count | Should -Be 3
        $q.GetPendingJobs().Count | Should -Be 3
        $q.GetNextPending().FireAt | Should -Be $t0
        $q.GetAllJobs()[2].FireAt | Should -Be ([datetime]::new(2026, 12, 6, 10, 30, 0))
    }

    It 'sorts newly added earlier jobs ahead of later ones' {
        $q = [ScheduleQueue]::new()
        $late  = [datetime]::new(2026, 12, 6, 12, 0, 0)
        $early = [datetime]::new(2026, 12, 6, 11, 0, 0)
        [void]$q.AddJob($late, 'second', $true, 'Typing', 1, 10)
        [void]$q.AddJob($early, 'first', $true, 'Typing', 1, 10)
        $q.GetNextPending().Text | Should -Be 'first'
    }

    It 'chains Duration jobs sequentially starting from ArmPendingJobs($startTime)' {
        $q = [ScheduleQueue]::new()
        [void]$q.AddDurationJob([timespan]::FromMinutes(1), 'abc', $true, 'Typing', 1, 10)
        [void]$q.AddDurationJob([timespan]::FromMinutes(1), 'def', $true, 'Typing', 1, 10)

        # Before Start is clicked, jobs are unarmed relative delays
        $q.GetAllJobs()[0].IsArmed | Should -BeFalse
        $q.GetAllJobs()[0].GetSummary() | Should -Match '^\+00:01:00'

        # Arming at 17:20:00 sets abc -> 17:21:00 and def -> 17:22:00
        $startAt = [datetime]::new(2026, 12, 6, 17, 20, 0)
        $q.ArmPendingJobs($startAt)
        $q.GetAllJobs()[0].FireAt | Should -Be ([datetime]::new(2026, 12, 6, 17, 21, 0))
        $q.GetAllJobs()[1].FireAt | Should -Be ([datetime]::new(2026, 12, 6, 17, 22, 0))
    }

    It 'validates invalid repeat parameters' {
        $q = [ScheduleQueue]::new()
        $t0 = [datetime]::new(2026, 12, 6, 10, 0, 0)
        { $q.AddJob($t0, '', $true, 'Typing', 0, 10) } | Should -Throw
        { $q.AddJob($t0, '', $true, 'Typing', 2, 0) }  | Should -Throw
    }
}

Describe 'KeySenderService Safety Guards' {
    It 'fails cleanly when text is empty and SendEnter is false' {
        $svc = [KeySenderService]::new()
        $res = $svc.Send('', $false, [DeliveryMode]::Typing, $null, $true)
        $res.Success | Should -BeFalse
        $res.Message | Should -Match 'Nothing to send'
    }

    It 'aborts when the picked WindowTarget handle is no longer alive' {
        $svc = [KeySenderService]::new()
        $deadTarget = [WindowTarget]::new([IntPtr]::new(99999999), 'Closed App', 'deadproc', 999999)
        $res = $svc.Send('continue', $true, [DeliveryMode]::Typing, $deadTarget, $true)
        $res.Success | Should -BeFalse
        $res.Message | Should -Match 'was closed'
    }

    It 'aborts when TryFocusTarget fails and abortIfFocusFails is true' {
        $svc = [FocusFailingKeySenderService]::new()
        $target = [FakeAliveWindowTarget]::new()
        $res = $svc.Send('continue', $true, [DeliveryMode]::Typing, $target, $true)
        $res.Success | Should -BeFalse
        $res.Message | Should -Match 'could not focus'
    }
}

Describe 'NativeInterop' {
    It 'compiles DelayedKeysNative and toggles KeepAwake without UInt32 overflow' {
        $on  = [DelayedKeysNative]::KeepAwake($true)
        $off = [DelayedKeysNative]::KeepAwake($false)
        $on  | Should -BeGreaterThan 0
        $off | Should -BeGreaterThan 0
    }
}

Describe 'SendDelayedKeysWindow UI Lifecycle & Event Bindings' {
    BeforeEach {
        $script:uiPresetsFile = Join-Path ([System.IO.Path]::GetTempPath()) ("sdk_ui_{0}.json" -f [guid]::NewGuid().ToString('N'))
        $script:stubSender = [StubKeySenderService]::new()
        $script:uiQueue    = [ScheduleQueue]::new()
        $script:uiWin      = [SendDelayedKeysWindow]::new(
            $script:stubSender,
            [PresetStore]::new($script:uiPresetsFile),
            $script:uiQueue
        )
        $script:uiWin.InitializeUi('', '', $true)
        # Keep notifications silent during automated tests.
        $script:uiWin._chkNotify.Checked = $false
    }

    AfterEach {
        if ($null -ne $script:uiWin) {
            $script:uiWin.HandleFormClosing()
            if ($null -ne $script:uiWin._form) { $script:uiWin._form.Dispose() }
        }
        if (Test-Path -LiteralPath $script:uiPresetsFile) {
            Remove-Item -LiteralPath $script:uiPresetsFile -Force
        }
    }

    It 'fires preset selection, quick preset, queue, and FormClosing handlers without closure errors' {
        $script:uiWin._cmbPresets.SelectedIndex = 1
        $script:uiWin._txtPayload.Text | Should -Be 'continue'
        $script:uiWin._txtWhen.Text    | Should -Be '15'

        # Preset #1 sets duration '15'; clicking +15m must stay a duration and become '30'.
        Invoke-WinFormsClick -Button $script:uiWin._form.Controls['btnQuick_15']
        $script:uiWin._txtWhen.Text | Should -Be '30'

        # In clock mode, clicking +5m must add 5 minutes to the existing clock time.
        $script:uiWin._rbClockTime.Checked = $true
        $script:uiWin._txtWhen.Text = '16:40:00'
        Invoke-WinFormsClick -Button $script:uiWin._form.Controls['btnQuick_5']
        $script:uiWin._txtWhen.Text | Should -Be '16:45:00'

        Invoke-WinFormsClick -Button $script:uiWin._btnAddQueue
        $script:uiWin._lstQueue.Items.Count | Should -Be 1
        Invoke-WinFormsClick -Button $script:uiWin._btnClearQueue
        $script:uiWin._lstQueue.Items.Count | Should -Be 0

        Invoke-WinFormsClosing -Form $script:uiWin._form
        $script:uiWin._trayIcon | Should -BeNullOrEmpty
    }

    It 'deletes the selected preset via Delete button without errors' {
        $before = $script:uiWin._cmbPresets.Items.Count
        $script:uiWin._cmbPresets.SelectedIndex = 0
        Invoke-WinFormsClick -Button $script:uiWin._form.Controls['btnDelPreset']
        $script:uiWin._cmbPresets.Items.Count | Should -Be ($before - 1)
    }

    It 'toggles Pick Window on/off, handles 15s timeout, and clears target window' {
        Invoke-WinFormsClick -Button $script:uiWin._btnPickWin
        $script:uiWin._isPicking | Should -BeTrue

        # Clicking Pick Window a second time cancels picking.
        Invoke-WinFormsClick -Button $script:uiWin._btnPickWin
        $script:uiWin._isPicking | Should -BeFalse

        # Simulate expired pick deadline and verify HandlePickTick resets cleanly.
        $script:uiWin._isPicking = $true
        $script:uiWin._pickDeadline = (Get-Date).AddSeconds(-5)
        $script:uiWin.HandlePickTick()
        $script:uiWin._isPicking | Should -BeFalse

        # Clear button resets target window label cleanly.
        $script:uiWin._targetWindow = [FakeAliveWindowTarget]::new()
        Invoke-WinFormsClick -Button $script:uiWin._btnClearWin
        $script:uiWin._targetWindow | Should -BeNullOrEmpty
        $script:uiWin._txtTargetWin.Text | Should -Be '(Active window at fire time)'
    }

    It 'arms on Start Countdown and cleanly resets on Cancel' {
        $script:uiWin._txtWhen.Text = '15'
        $script:uiWin._txtPayload.Text = 'continue'

        Invoke-WinFormsClick -Button $script:uiWin._btnStart
        $script:uiWin._isRunning | Should -BeTrue
        $script:uiWin._btnStart.Enabled | Should -BeFalse
        $script:uiWin._btnCancel.Enabled | Should -BeTrue
        $script:uiQueue.GetPendingJobs().Count | Should -Be 1

        Invoke-WinFormsClick -Button $script:uiWin._btnCancel
        $script:uiWin._isRunning | Should -BeFalse
        $script:uiWin._awakeActive | Should -BeFalse
        $script:uiWin._btnStart.Enabled | Should -BeTrue
        $script:uiQueue.GetPendingJobs().Count | Should -Be 0
        $script:uiQueue.GetAllJobs()[0].Status | Should -Be 'Cancelled'
    }

    It 'dispatches a due job on CountdownTick and continues to the next queued job' {
        $due    = (Get-Date).AddSeconds(-1)
        $future = (Get-Date).AddMinutes(10)
        [void]$script:uiQueue.AddJob($due, 'first-cmd', $true, 'ClipboardPaste', 1, 10)
        [void]$script:uiQueue.AddJob($future, 'second-cmd', $true, 'Typing', 1, 10)

        $script:uiWin._isRunning = $true
        $script:uiWin.HandleCountdownTick()

        $script:stubSender.Calls.Count | Should -Be 1
        $script:stubSender.Calls[0].Text | Should -Be 'first-cmd'
        $script:stubSender.Calls[0].Mode | Should -Be ([DeliveryMode]::ClipboardPaste)
        $script:uiQueue.GetAllJobs()[0].Status | Should -Be 'Sent'
        $script:uiQueue.GetAllJobs()[1].Status | Should -Be 'Pending'
        $script:uiWin._isRunning | Should -BeTrue
    }

    It 'marks a job Failed and stops when the final due job fails to send' {
        $script:stubSender.SendShouldSucceed = $false
        $script:stubSender.SendFailureMessage = 'Aborted: target window closed'
        [void]$script:uiQueue.AddJob((Get-Date).AddSeconds(-1), 'continue', $true, 'Typing', 1, 10)

        $script:uiWin._isRunning = $true
        $script:uiWin.HandleCountdownTick()

        $script:uiQueue.GetAllJobs()[0].Status | Should -Be 'Failed'
        $script:uiWin._isRunning | Should -BeFalse
        $script:uiWin._txtLog.Text | Should -Match 'FAILED: Aborted: target window closed'
    }
}

Describe 'Send-DelayedKeys.bat CLI Contract' {
    BeforeAll {
        $script:BatPath = Join-Path $script:RepoRoot 'Send-DelayedKeys.bat'
    }

    It 'prints usage and exits 0 for /? and --help' {
        $out1 = & $script:BatPath '/?' 2>&1
        $LASTEXITCODE | Should -Be 0
        ($out1 -join "`n") | Should -Match 'SendDelayedKeys'

        $out2 = & $script:BatPath '--help' 2>&1
        $LASTEXITCODE | Should -Be 0
        ($out2 -join "`n") | Should -Match 'Parameters:'
    }

    It 'handles spaces and SendKeys special characters in -DryRun' {
        $out = & $script:BatPath -When '00:20:30' -Text 'hello world+(1)' -Mode ClipboardPaste -DryRun 2>&1
        $LASTEXITCODE | Should -Be 0
        ($out -join "`n") | Should -Match "DryRun OK .* ClipboardPaste .* Escaped: 'hello world\{\+\}\{\(\}1\{\)\}'"
    }

    It 'exits non-zero when -NoGui has empty text and -NoEnter' {
        $out = & $script:BatPath -When '1' -NoEnter -NoGui 2>&1
        $LASTEXITCODE | Should -Be 1
        ($out -join "`n") | Should -Match 'nothing to send'
    }
}

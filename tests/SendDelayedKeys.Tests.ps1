# Version History: v1.0.0 (2026-12-06) Pester 5 unit test suite for SendDelayedKeys OOP core classes.
# Function Description: Verifies TimeScheduleParser, SendKeys escaping, PresetStore persistence, ScheduleQueue ordering/repeat expansion, and NativeInterop compilation.
# Usage Instructions: Invoke-Pester -Path .\tests\SendDelayedKeys.Tests.ps1 -Output Detailed

BeforeAll {
    $repoRoot = Split-Path -Parent $PSScriptRoot
    $srcDir   = Join-Path $repoRoot 'src'
    . (Join-Path $srcDir 'NativeApi.ps1')
    . (Join-Path $srcDir 'NativeInterop.ps1')
    . (Join-Path $srcDir 'TimeScheduleParser.ps1')
    . (Join-Path $srcDir 'KeySenderService.ps1')
    . (Join-Path $srcDir 'PresetStore.ps1')
    . (Join-Path $srcDir 'ScheduleQueue.ps1')
    . (Join-Path $srcDir 'AppIconBuilder.ps1')
    . (Join-Path $srcDir 'MainWindow.ps1')
}

Describe 'TimeScheduleParser' {
    It 'parses relative integer and decimal minutes' {
        $now = [datetime]::new(2026, 12, 6, 0, 10, 0)
        [TimeScheduleParser]::ResolveTargetTime('12', $now) | Should -Be ([datetime]::new(2026, 12, 6, 0, 22, 0))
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
        { [TimeScheduleParser]::ResolveTargetTime('', $now) }        | Should -Throw
        { [TimeScheduleParser]::ResolveTargetTime('0', $now) }       | Should -Throw
        { [TimeScheduleParser]::ResolveTargetTime('not-a-time', $now) } | Should -Throw
    }

    It 'escapes all WScript.Shell SendKeys special characters' {
        [TimeScheduleParser]::EscapeSendKeys('')                | Should -Be ''
        [TimeScheduleParser]::EscapeSendKeys('continue')        | Should -Be 'continue'
        [TimeScheduleParser]::EscapeSendKeys('a+b^c%d~e(f){g}[h]') | Should -Be 'a{+}b{^}c{%}d{~}e{(}f{)}{{}g{}}{[}h{]}'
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

    It 'validates invalid repeat parameters' {
        $q = [ScheduleQueue]::new()
        $t0 = [datetime]::new(2026, 12, 6, 10, 0, 0)
        { $q.AddJob($t0, '', $true, 'Typing', 0, 10) } | Should -Throw
        { $q.AddJob($t0, '', $true, 'Typing', 2, 0) }  | Should -Throw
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

Describe 'SendDelayedKeysWindow Event Bindings' {
    It 'fires preset selection, quick preset, queue, and FormClosing handlers without closure errors' {
        $tempPresets = Join-Path ([System.IO.Path]::GetTempPath()) ("sdk_ui_{0}.json" -f [guid]::NewGuid().ToString('N'))
        $win = [SendDelayedKeysWindow]::new(
            [KeySenderService]::new(),
            [PresetStore]::new($tempPresets),
            [ScheduleQueue]::new()
        )
        $win.InitializeUi('', '', $true)
        try {
            # Selecting preset #1 ('Resume AI CLI ("continue")') must fire SelectedIndexChanged cleanly.
            $win._cmbPresets.SelectedIndex = 1
            $win._txtPayload.Text | Should -Be 'continue'
            $win._txtWhen.Text    | Should -Be '15'

            # Helper to invoke the actual WinForms OnClick event handler on an unshown form.
            $fireClick = {
                param([System.Windows.Forms.Button]$button)
                $mi = [System.Windows.Forms.Button].GetMethod('OnClick', [System.Reflection.BindingFlags]'Instance,NonPublic')
                $mi.Invoke($button, @([System.EventArgs]::Empty))
            }

            # Clicking quick +15m button must invoke its bound closure and update _txtWhen cleanly.
            & $fireClick $win._form.Controls['btnQuick_15']
            $win._txtWhen.Text | Should -Match '^\d{2}:\d{2}:\d{2}$'

            # Clicking + Queue and Clear Queue must invoke their bound closures cleanly.
            & $fireClick $win._btnAddQueue
            $win._lstQueue.Items.Count | Should -Be 1
            & $fireClick $win._btnClearQueue
            $win._lstQueue.Items.Count | Should -Be 0

            # Firing FormClosing must invoke the bound closure cleanly and dispose the tray icon.
            $onClosing = [System.Windows.Forms.Form].GetMethod('OnFormClosing', [System.Reflection.BindingFlags]'Instance,NonPublic')
            $closingArgs = [System.Windows.Forms.FormClosingEventArgs]::new([System.Windows.Forms.CloseReason]::UserClosing, $false)
            $onClosing.Invoke($win._form, [object[]]@($closingArgs))
            $win._trayIcon | Should -BeNullOrEmpty
        }
        finally {
            if ($null -ne $win._form) { $win._form.Dispose() }
            if (Test-Path -LiteralPath $tempPresets) { Remove-Item -LiteralPath $tempPresets -Force }
        }
    }
}

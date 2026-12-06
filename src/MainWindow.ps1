# Version History: v1.0.0 (2026-12-06) OOP dark-themed WinForms UI with Pick Window, Test Focus, Abort-on-focus-fail, Typing/Paste modes, Presets, Queue/Repeat, Tray minimise, and Toast/Chime notifications.
# Function Description: Provides the SendDelayedKeysWindow desktop GUI class.
# Usage Instructions: Dot-source after NativeInterop.ps1, TimeScheduleParser.ps1, KeySenderService.ps1, PresetStore.ps1, ScheduleQueue.ps1, and AppIconBuilder.ps1.

Set-StrictMode -Version Latest

class SendDelayedKeysWindow {
    # Collaborating services (injected/owned)
    hidden [KeySenderService]$_sender
    hidden [PresetStore]$_presetStore
    hidden [ScheduleQueue]$_queue

    # Runtime state
    hidden [WindowTarget]$_targetWindow = $null
    hidden [bool]$_isRunning = $false
    hidden [bool]$_isPicking = $false
    hidden [bool]$_isApplyingPreset = $false
    hidden [datetime]$_pickDeadline = [datetime]::MinValue
    hidden [bool]$_awakeActive = $false
    hidden [KeyPreset[]]$_loadedPresets = @()

    # WinForms controls
    hidden [System.Windows.Forms.Form]$_form
    hidden [System.Windows.Forms.NotifyIcon]$_trayIcon
    hidden [System.Windows.Forms.Timer]$_tickTimer
    hidden [System.Windows.Forms.Timer]$_pickTimer

    hidden [System.Windows.Forms.ComboBox]$_cmbPresets
    hidden [System.Windows.Forms.TextBox]$_txtTargetWin
    hidden [System.Windows.Forms.Button]$_btnPickWin
    hidden [System.Windows.Forms.Button]$_btnTestFocus
    hidden [System.Windows.Forms.Button]$_btnClearWin
    hidden [System.Windows.Forms.CheckBox]$_chkAbortOnFocusFail

    hidden [System.Windows.Forms.RadioButton]$_rbDuration
    hidden [System.Windows.Forms.RadioButton]$_rbClockTime
    hidden [System.Windows.Forms.TextBox]$_txtWhen
    hidden [System.Windows.Forms.NumericUpDown]$_numRepeat
    hidden [System.Windows.Forms.NumericUpDown]$_numInterval
    hidden [System.Windows.Forms.TextBox]$_txtPayload
    hidden [System.Windows.Forms.CheckBox]$_chkEnter
    hidden [System.Windows.Forms.ComboBox]$_cmbMode
    hidden [System.Windows.Forms.CheckBox]$_chkAwake
    hidden [System.Windows.Forms.CheckBox]$_chkNotify

    hidden [System.Windows.Forms.Label]$_lblCountdown
    hidden [System.Windows.Forms.Label]$_lblStatus
    hidden [System.Windows.Forms.Button]$_btnAddQueue
    hidden [System.Windows.Forms.Button]$_btnStart
    hidden [System.Windows.Forms.Button]$_btnCancel
    hidden [System.Windows.Forms.Button]$_btnTray
    hidden [System.Windows.Forms.ListBox]$_lstQueue
    hidden [System.Windows.Forms.Button]$_btnClearQueue
    hidden [System.Windows.Forms.TextBox]$_txtLog
    hidden [System.Windows.Forms.Control[]]$_editableControls = @()

    # Theme colours
    hidden [System.Drawing.Color]$_bgForm   = [System.Drawing.Color]::FromArgb(24, 26, 32)
    hidden [System.Drawing.Color]$_bgPanel  = [System.Drawing.Color]::FromArgb(34, 38, 46)
    hidden [System.Drawing.Color]$_bgInput  = [System.Drawing.Color]::FromArgb(44, 49, 60)
    hidden [System.Drawing.Color]$_fgText   = [System.Drawing.Color]::FromArgb(236, 240, 245)
    hidden [System.Drawing.Color]$_fgMuted  = [System.Drawing.Color]::FromArgb(165, 175, 190)
    hidden [System.Drawing.Color]$_accent   = [System.Drawing.Color]::FromArgb(56, 139, 253)
    hidden [System.Drawing.Color]$_accentOk = [System.Drawing.Color]::FromArgb(46, 160, 67)
    hidden [System.Drawing.Color]$_accentNo = [System.Drawing.Color]::FromArgb(218, 54, 51)
    hidden [System.Drawing.Color]$_accentWr = [System.Drawing.Color]::FromArgb(210, 153, 34)
    hidden [System.Drawing.Color]$_border   = [System.Drawing.Color]::FromArgb(72, 80, 96)

    SendDelayedKeysWindow([KeySenderService]$keySender, [PresetStore]$presetStore, [ScheduleQueue]$queue) {
        $this._sender      = $keySender
        $this._presetStore = $presetStore
        $this._queue       = $queue
    }

    [void] Show([string]$initialWhen, [string]$initialText, [bool]$initialSendEnter) {
        $this.InitializeUi($initialWhen, $initialText, $initialSendEnter)
        [void]$this._form.ShowDialog()
    }

    # Separated from Show() so automated tests can build controls, bind events, and fire handlers headlessly.
    [void] InitializeUi([string]$initialWhen, [string]$initialText, [bool]$initialSendEnter) {
        Add-Type -AssemblyName System.Windows.Forms
        Add-Type -AssemblyName System.Drawing
        [System.Windows.Forms.Application]::EnableVisualStyles()

        $this.BuildForm($initialWhen, $initialText, $initialSendEnter)
        $this.BindEvents()
        $this.RefreshPresetList()
        $this.AddLog('Ready. Pick a target window (optional), choose a time, and click Start.')
    }

    hidden [void] BuildForm([string]$initialWhen, [string]$initialText, [bool]$initialSendEnter) {
        $fontUi    = New-Object System.Drawing.Font('Segoe UI', 9.25)
        $fontBold  = New-Object System.Drawing.Font('Segoe UI', 9.25, [System.Drawing.FontStyle]::Bold)
        $fontTitle = New-Object System.Drawing.Font('Segoe UI', 13, [System.Drawing.FontStyle]::Bold)
        $fontClock = New-Object System.Drawing.Font('Consolas', 24, [System.Drawing.FontStyle]::Bold)
        $fontMono  = New-Object System.Drawing.Font('Consolas', 9.5)
        $fontLog   = New-Object System.Drawing.Font('Consolas', 8.5)

        $appIcon = [AppIconBuilder]::CreateAppIcon()

        $f = New-Object System.Windows.Forms.Form
        $f.Text = 'Send Delayed Keys'
        $f.ClientSize = New-Object System.Drawing.Size(540, 700)
        $f.MinimumSize = New-Object System.Drawing.Size(556, 738)
        $f.StartPosition = 'CenterScreen'
        $f.AutoScaleMode = [System.Windows.Forms.AutoScaleMode]::Dpi
        $f.BackColor = $this._bgForm
        $f.ForeColor = $this._fgText
        $f.Font = $fontUi
        $f.FormBorderStyle = 'FixedDialog'
        $f.MaximizeBox = $false
        $f.Icon = $appIcon
        $this._form = $f

        # --- Header ---
        $lblTitle = $this.NewLabel('Send Delayed Keys', 18, 12, $fontTitle, $this._fgText)
        $lblSub   = $this.NewLabel('Schedule keystrokes or Enter for a picked window while keeping Windows awake.', 18, 38, $fontUi, $this._fgMuted)
        $f.Controls.AddRange(@($lblTitle, $lblSub))

        # --- Presets bar ---
        $lblPreset = $this.NewLabel('Preset:', 18, 69, $fontUi, $this._fgText)
        $f.Controls.Add($lblPreset)

        $cmbP = New-Object System.Windows.Forms.ComboBox
        $cmbP.DropDownStyle = 'DropDownList'
        $cmbP.Location = New-Object System.Drawing.Point(72, 65)
        $cmbP.Size = New-Object System.Drawing.Size(316, 25)
        $cmbP.BackColor = $this._bgInput
        $cmbP.ForeColor = $this._fgText
        $cmbP.FlatStyle = 'Flat'
        $this._cmbPresets = $cmbP
        $f.Controls.Add($cmbP)

        $btnSaveP = $this.NewButton('Save', 396, 64, 60, 26, $this._bgPanel, $this._fgText, $fontUi)
        $btnSaveP.Name = 'btnSavePreset'
        $btnDelP  = $this.NewButton('Delete', 462, 64, 60, 26, $this._bgPanel, $this._fgMuted, $fontUi)
        $btnDelP.Name = 'btnDelPreset'
        $f.Controls.AddRange(@($btnSaveP, $btnDelP))

        # --- Target Window section ---
        $f.Controls.Add($this.NewLabel('Target window (auto-focused right before sending):', 18, 102, $fontUi, $this._fgText))

        $txtWin = New-Object System.Windows.Forms.TextBox
        $txtWin.Text = '(Active window at fire time)'
        $txtWin.ReadOnly = $true
        $txtWin.Location = New-Object System.Drawing.Point(18, 124)
        $txtWin.Size = New-Object System.Drawing.Size(270, 26)
        $txtWin.BackColor = $this._bgPanel
        $txtWin.ForeColor = $this._fgMuted
        $txtWin.BorderStyle = 'FixedSingle'
        $this._txtTargetWin = $txtWin
        $f.Controls.Add($txtWin)

        $this._btnPickWin   = $this.NewButton('Pick Window', 294, 123, 94, 27, $this._accent, [System.Drawing.Color]::White, $fontBold)
        $this._btnTestFocus = $this.NewButton('Test Focus',  394, 123, 74, 27, $this._bgPanel, $this._fgText, $fontUi)
        $this._btnClearWin  = $this.NewButton('Clear',       474, 123, 48, 27, $this._bgPanel, $this._fgMuted, $fontUi)
        $f.Controls.AddRange(@($this._btnPickWin, $this._btnTestFocus, $this._btnClearWin))

        $chkAbort = New-Object System.Windows.Forms.CheckBox
        $chkAbort.Text = 'Abort send if picked window cannot be focused (safer)'
        $chkAbort.Checked = $true
        $chkAbort.Location = New-Object System.Drawing.Point(18, 155)
        $chkAbort.AutoSize = $true
        $this._chkAbortOnFocusFail = $chkAbort
        $f.Controls.Add($chkAbort)

        # --- Schedule Mode (Duration vs Clock Time) + Quick Presets ---
        $f.Controls.Add($this.NewLabel('Schedule as:', 18, 184, $fontUi, $this._fgText))

        $rbDur = New-Object System.Windows.Forms.RadioButton
        $rbDur.Text = 'Duration (e.g. 10, 30s, 00:01:30)'
        $rbDur.Checked = $true
        $rbDur.Location = New-Object System.Drawing.Point(102, 182)
        $rbDur.AutoSize = $true
        $this._rbDuration = $rbDur

        $rbClk = New-Object System.Windows.Forms.RadioButton
        $rbClk.Text = 'Clock Time (e.g. 00:20:30, 12:20 AM)'
        $rbClk.Checked = $false
        $rbClk.Location = New-Object System.Drawing.Point(312, 182)
        $rbClk.AutoSize = $true
        $this._rbClockTime = $rbClk
        $f.Controls.AddRange(@($rbDur, $rbClk))

        $defaultWhen = if (-not [string]::IsNullOrWhiteSpace($initialWhen)) {
            if ([TimeScheduleParser]::ContainsAmPm($initialWhen) -or $initialWhen -match '^\d{1,2}:\d{2}') {
                $rbClk.Checked = $true
            }
            $initialWhen
        } else {
            '10'
        }

        $txtW = New-Object System.Windows.Forms.TextBox
        $txtW.Text = $defaultWhen
        $txtW.Location = New-Object System.Drawing.Point(18, 206)
        $txtW.Size = New-Object System.Drawing.Size(172, 26)
        $txtW.BackColor = $this._bgInput
        $txtW.ForeColor = $this._fgText
        $txtW.BorderStyle = 'FixedSingle'
        $txtW.Font = $fontMono
        $this._txtWhen = $txtW
        $f.Controls.Add($txtW)

        $presetBtns = New-Object 'System.Collections.Generic.List[System.Windows.Forms.Control]'
        $px = 198
        foreach ($mins in @(5, 10, 15, 30)) {
            $bp = $this.NewButton("+${mins}m", $px, 205, 52, 27, $this._bgPanel, $this._fgText, $fontUi)
            $bp.Tag = $mins
            $bp.Name = "btnQuick_$mins"
            $f.Controls.Add($bp)
            $presetBtns.Add($bp)
            $px += 57
        }

        $this._btnAddQueue = $this.NewButton('+ Queue', 430, 205, 92, 27, $this._bgPanel, $this._accent, $fontBold)
        $f.Controls.Add($this._btnAddQueue)

        # Repeat row
        $f.Controls.Add($this.NewLabel('Repeat count:', 18, 244, $fontUi, $this._fgMuted))
        $numRep = New-Object System.Windows.Forms.NumericUpDown
        $numRep.Minimum = 1; $numRep.Maximum = 50; $numRep.Value = 1
        $numRep.Location = New-Object System.Drawing.Point(108, 241)
        $numRep.Size = New-Object System.Drawing.Size(58, 24)
        $numRep.BackColor = $this._bgInput; $numRep.ForeColor = $this._fgText
        $this._numRepeat = $numRep
        $f.Controls.Add($numRep)

        $f.Controls.Add($this.NewLabel('Every (mins):', 180, 244, $fontUi, $this._fgMuted))
        $numInt = New-Object System.Windows.Forms.NumericUpDown
        $numInt.Minimum = 1; $numInt.Maximum = 1440; $numInt.Value = 10
        $numInt.Location = New-Object System.Drawing.Point(268, 241)
        $numInt.Size = New-Object System.Drawing.Size(66, 24)
        $numInt.BackColor = $this._bgInput; $numInt.ForeColor = $this._fgText
        $this._numInterval = $numInt
        $f.Controls.Add($numInt)

        $f.Controls.Add($this.NewLabel('Mode:', 352, 244, $fontUi, $this._fgMuted))
        $cmbM = New-Object System.Windows.Forms.ComboBox
        $cmbM.DropDownStyle = 'DropDownList'
        $cmbM.Location = New-Object System.Drawing.Point(398, 240)
        $cmbM.Size = New-Object System.Drawing.Size(124, 24)
        $cmbM.BackColor = $this._bgInput; $cmbM.ForeColor = $this._fgText; $cmbM.FlatStyle = 'Flat'
        [void]$cmbM.Items.AddRange(@('Typing', 'ClipboardPaste'))
        $cmbM.SelectedIndex = 0
        $this._cmbMode = $cmbM
        $f.Controls.Add($cmbM)

        # --- Text payload ---
        $f.Controls.Add($this.NewLabel('Optional text to send before Enter (leave blank to press Enter only):', 18, 276, $fontUi, $this._fgText))
        $txtPay = New-Object System.Windows.Forms.TextBox
        $txtPay.Text = if ($null -ne $initialText) { $initialText } else { '' }
        $txtPay.Location = New-Object System.Drawing.Point(18, 298)
        $txtPay.Size = New-Object System.Drawing.Size(504, 26)
        $txtPay.BackColor = $this._bgInput
        $txtPay.ForeColor = $this._fgText
        $txtPay.BorderStyle = 'FixedSingle'
        $txtPay.Font = $fontMono
        $this._txtPayload = $txtPay
        $f.Controls.Add($txtPay)

        # --- Checkboxes ---
        $chkE = New-Object System.Windows.Forms.CheckBox
        $chkE.Text = 'Press Enter'; $chkE.Checked = $initialSendEnter
        $chkE.Location = New-Object System.Drawing.Point(18, 332); $chkE.AutoSize = $true
        $this._chkEnter = $chkE

        $chkA = New-Object System.Windows.Forms.CheckBox
        $chkA.Text = 'Keep PC awake while waiting'; $chkA.Checked = $true
        $chkA.Location = New-Object System.Drawing.Point(124, 332); $chkA.AutoSize = $true
        $this._chkAwake = $chkA

        $chkN = New-Object System.Windows.Forms.CheckBox
        $chkN.Text = 'Chime & tray toast'; $chkN.Checked = $true
        $chkN.Location = New-Object System.Drawing.Point(340, 332); $chkN.AutoSize = $true
        $this._chkNotify = $chkN
        $f.Controls.AddRange(@($chkE, $chkA, $chkN))

        # --- Countdown Panel ---
        $pnl = New-Object System.Windows.Forms.Panel
        $pnl.Location = New-Object System.Drawing.Point(18, 362)
        $pnl.Size = New-Object System.Drawing.Size(504, 86)
        $pnl.BackColor = $this._bgPanel
        $f.Controls.Add($pnl)

        $lblC = New-Object System.Windows.Forms.Label
        $lblC.Text = '00:00:00'; $lblC.Font = $fontClock; $lblC.ForeColor = $this._accent
        $lblC.Location = New-Object System.Drawing.Point(10, 6); $lblC.Size = New-Object System.Drawing.Size(484, 42)
        $lblC.TextAlign = 'MiddleCenter'
        $this._lblCountdown = $lblC

        $lblS = New-Object System.Windows.Forms.Label
        $lblS.Text = 'Ready.'; $lblS.ForeColor = $this._fgMuted
        $lblS.Location = New-Object System.Drawing.Point(10, 52); $lblS.Size = New-Object System.Drawing.Size(484, 24)
        $lblS.TextAlign = 'MiddleCenter'
        $this._lblStatus = $lblS
        $pnl.Controls.AddRange(@($lblC, $lblS))

        # --- Main Action Buttons ---
        $this._btnStart  = $this.NewButton('Start Countdown', 18, 458, 198, 36, $this._accentOk, [System.Drawing.Color]::White, $fontBold)
        $this._btnCancel = $this.NewButton('Cancel',          224, 458, 146, 36, [System.Drawing.Color]::FromArgb(52, 57, 68), $this._fgMuted, $fontBold)
        $this._btnCancel.Enabled = $false
        $this._btnTray   = $this.NewButton('Hide to Tray',    378, 458, 144, 36, $this._bgPanel, $this._fgText, $fontUi)
        $f.Controls.AddRange(@($this._btnStart, $this._btnCancel, $this._btnTray))

        # --- Queue List ---
        $f.Controls.Add($this.NewLabel('Scheduled queue:', 18, 504, $fontUi, $this._fgMuted))
        $this._btnClearQueue = $this.NewButton('Clear Queue', 432, 500, 90, 22, $this._bgPanel, $this._fgMuted, $fontUi)
        $f.Controls.Add($this._btnClearQueue)

        $lst = New-Object System.Windows.Forms.ListBox
        $lst.Location = New-Object System.Drawing.Point(18, 526)
        $lst.Size = New-Object System.Drawing.Size(504, 62)
        $lst.BackColor = [System.Drawing.Color]::FromArgb(18, 20, 25)
        $lst.ForeColor = $this._fgText
        $lst.BorderStyle = 'FixedSingle'
        $lst.Font = $fontLog
        $this._lstQueue = $lst
        $f.Controls.Add($lst)

        # --- Activity Log ---
        $f.Controls.Add($this.NewLabel('Activity log:', 18, 594, $fontUi, $this._fgMuted))
        $log = New-Object System.Windows.Forms.TextBox
        $log.Multiline = $true; $log.ReadOnly = $true; $log.ScrollBars = 'Vertical'
        $log.Location = New-Object System.Drawing.Point(18, 614)
        $log.Size = New-Object System.Drawing.Size(504, 74)
        $log.BackColor = [System.Drawing.Color]::FromArgb(18, 20, 25)
        $log.ForeColor = $this._fgMuted
        $log.BorderStyle = 'FixedSingle'
        $log.Font = $fontLog
        $this._txtLog = $log
        $f.Controls.Add($log)

        # --- System Tray NotifyIcon ---
        $tray = New-Object System.Windows.Forms.NotifyIcon
        $tray.Icon = $appIcon
        $tray.Text = 'Send Delayed Keys'
        $tray.Visible = $true

        $trayMenu = New-Object System.Windows.Forms.ContextMenuStrip
        $miShow   = $trayMenu.Items.Add('Show Window')
        $miShow.Name = 'miShow'
        $miExit   = $trayMenu.Items.Add('Exit')
        $miExit.Name = 'miExit'
        $tray.ContextMenuStrip = $trayMenu
        $this._trayIcon = $tray

        # --- Timers ---
        $this._tickTimer = New-Object System.Windows.Forms.Timer
        $this._tickTimer.Interval = 250
        $this._pickTimer = New-Object System.Windows.Forms.Timer
        $this._pickTimer.Interval = 120

        # Track controls toggled during countdown
        $editList = New-Object 'System.Collections.Generic.List[System.Windows.Forms.Control]'
        foreach ($c in @($cmbP, $btnSaveP, $btnDelP, $this._btnPickWin, $this._btnTestFocus, $this._btnClearWin,
                         $chkAbort, $rbDur, $rbClk, $txtW, $numRep, $numInt, $cmbM, $txtPay, $chkE, $chkA, $chkN,
                         $this._btnAddQueue, $this._btnClearQueue)) {
            $editList.Add($c)
        }
        foreach ($b in $presetBtns) { $editList.Add($b) }
        $this._editableControls = $editList.ToArray()
    }

    hidden [void] BindEvents() {
        # Capture $win via GetNewClosure() on every WinForms event handler so callbacks retain
        # the window instance after BindEvents() returns (PowerShell does not auto-capture locals).
        $win = $this

        # Quick +Nm buttons
        foreach ($ctrl in $this._form.Controls) {
            if ($ctrl.Name -like 'btnQuick_*') {
                $mins = [int]$ctrl.Tag
                $ctrl.Add_Click(({ $win.HandleQuickPreset($mins) }).GetNewClosure())
            }
        }

        # Presets dropdown + Save / Delete
        $this._cmbPresets.Add_SelectedIndexChanged(({ $win.HandlePresetSelected() }).GetNewClosure())

        $btnSave = $this._form.Controls['btnSavePreset']
        $btnSave.Add_Click(({ $win.HandleSavePreset() }).GetNewClosure())

        $btnDel = $this._form.Controls['btnDelPreset']
        $btnDel.Add_Click(({ $win.HandleDeletePreset() }).GetNewClosure())

        # Target Window actions
        $this._btnPickWin.Add_Click(({ $win.HandlePickWindow() }).GetNewClosure())
        $this._btnTestFocus.Add_Click(({ $win.HandleTestFocus() }).GetNewClosure())
        $this._btnClearWin.Add_Click(({ $win.HandleClearWindow() }).GetNewClosure())

        # Queue / Start / Cancel / Tray
        $this._btnAddQueue.Add_Click(({ $win.HandleAddToQueue() }).GetNewClosure())
        $this._btnClearQueue.Add_Click(({ $win.HandleClearQueue() }).GetNewClosure())
        $this._btnStart.Add_Click(({ $win.HandleStart() }).GetNewClosure())
        $this._btnCancel.Add_Click(({ $win.HandleCancel() }).GetNewClosure())
        $this._btnTray.Add_Click(({ $win.HandleHideToTray() }).GetNewClosure())

        # Tray restore / exit
        $this._trayIcon.Add_DoubleClick(({ $win.HandleRestoreFromTray() }).GetNewClosure())
        $this._trayIcon.ContextMenuStrip.Items['miShow'].Add_Click(({ $win.HandleRestoreFromTray() }).GetNewClosure())
        $this._trayIcon.ContextMenuStrip.Items['miExit'].Add_Click(({ $win.HandleTrayExit() }).GetNewClosure())

        # Timers
        $this._pickTimer.Add_Tick(({ $win.HandlePickTick() }).GetNewClosure())
        $this._tickTimer.Add_Tick(({ $win.HandleCountdownTick() }).GetNewClosure())

        # Cleanup on close
        $this._form.Add_FormClosing(({ $win.HandleFormClosing() }).GetNewClosure())

        # Blank out the Preset dropdown if the user edits any preset-controlled input;
        # also auto-switch to Clock Time if the user types 'am' or 'pm'.
        $this._txtWhen.Add_TextChanged(({ $win.HandleWhenTextChanged() }).GetNewClosure())
        $this._rbDuration.Add_CheckedChanged(({ $win.HandleInputModified() }).GetNewClosure())
        $this._rbClockTime.Add_CheckedChanged(({ $win.HandleInputModified() }).GetNewClosure())
        $this._txtPayload.Add_TextChanged(({ $win.HandleInputModified() }).GetNewClosure())
        $this._chkEnter.Add_CheckedChanged(({ $win.HandleInputModified() }).GetNewClosure())
        $this._cmbMode.Add_SelectedIndexChanged(({ $win.HandleInputModified() }).GetNewClosure())
    }

    [ScheduleMode] GetCurrentScheduleMode() {
        if ($this._rbClockTime.Checked) { return [ScheduleMode]::ClockTime }
        return [ScheduleMode]::Duration
    }

    [void] HandleWhenTextChanged() {
        if (-not $this._isApplyingPreset -and [TimeScheduleParser]::ContainsAmPm($this._txtWhen.Text) -and -not $this._rbClockTime.Checked) {
            $this._rbClockTime.Checked = $true
        }
        $this.HandleInputModified()
    }

    [void] HandleInputModified() {
        if (-not $this._isApplyingPreset -and $this._cmbPresets.SelectedIndex -ge 0) {
            $this._cmbPresets.SelectedIndex = -1
        }
    }

    # Overridable lookup hook so tests can resolve saved preset windows deterministically.
    [WindowTarget] ResolveSavedWindow([string]$processName, [string]$title) {
        return [WindowTarget]::FindByMatch($processName, $title)
    }

    [void] HandleQuickPreset([int]$minutes) {
        $mode = $this.GetCurrentScheduleMode()
        $this._txtWhen.Text = [TimeScheduleParser]::AddMinutesToSpec($this._txtWhen.Text, $minutes, $mode, (Get-Date))
    }

    [void] HandlePresetSelected() {
        $idx = $this._cmbPresets.SelectedIndex
        if ($idx -lt 0 -or $idx -ge $this._loadedPresets.Count) { return }

        $p = $this._loadedPresets[$idx]
        $this._isApplyingPreset = $true
        try {
            if ($p.ScheduleMode -ieq 'ClockTime' -or [TimeScheduleParser]::ContainsAmPm($p.WhenSpec)) {
                $this._rbClockTime.Checked = $true
            } else {
                $this._rbDuration.Checked = $true
            }
            $this._txtWhen.Text = $p.WhenSpec
            $this._txtPayload.Text = $p.Text
            $this._chkEnter.Checked = $p.SendEnter
            $modeIdx = $this._cmbMode.Items.IndexOf($p.DeliveryMode)
            if ($modeIdx -ge 0) { $this._cmbMode.SelectedIndex = $modeIdx }

            if (-not [string]::IsNullOrWhiteSpace($p.TargetProcessName) -or -not [string]::IsNullOrWhiteSpace($p.TargetWindowTitle)) {
                $matched = $this.ResolveSavedWindow($p.TargetProcessName, $p.TargetWindowTitle)
                if ($null -ne $matched) {
                    $this._targetWindow = $matched
                    $this._txtTargetWin.Text = $matched.GetDisplayLabel()
                    $this._txtTargetWin.ForeColor = $this._fgText
                    $this.SetStatus("Loaded preset '$($p.Name)' (matched live window).", $this._accentOk)
                } else {
                    $this._targetWindow = $null
                    $savedLabel = "[$($p.TargetProcessName)] $($p.TargetWindowTitle)".Trim()
                    $this._txtTargetWin.Text = "(Not open: $savedLabel)"
                    $this._txtTargetWin.ForeColor = $this._accentWr
                    $this.SetStatus("Preset loaded; saved window not currently open.", $this._accentWr)
                }
            } else {
                $this._targetWindow = $null
                $this._txtTargetWin.Text = '(Active window at fire time)'
                $this._txtTargetWin.ForeColor = $this._fgMuted
            }

            $this.AddLog("Loaded preset '$($p.Name)'.")
        }
        finally {
            $this._isApplyingPreset = $false
        }
    }

    [void] HandleSavePreset() {
        $this.OnSavePresetClick()
    }

    [void] HandleDeletePreset() {
        $this.OnDeletePresetClick()
    }

    [void] HandlePickWindow() {
        $this.OnPickWindowClick()
    }

    [void] HandleTestFocus() {
        $this.OnTestFocusClick()
    }

    [void] HandleClearWindow() {
        $this.OnClearWindowClick()
    }

    [void] HandleAddToQueue() {
        $this.OnAddToQueueClick()
    }

    [void] HandleClearQueue() {
        if ($this._isRunning) {
            $this._queue.ClearPending()
            $this.AddLog('Cleared pending queue.')
        } else {
            $this._queue.ClearAll()
            $this.AddLog('Cleared queue.')
        }
        $this.RefreshQueueView()
    }

    [void] HandleStart() {
        $this.OnStartClick()
    }

    [void] HandleCancel() {
        $this.OnCancelClick()
    }

    [void] HandleHideToTray() {
        $this.HideToTray()
    }

    [void] HandleRestoreFromTray() {
        $this.RestoreFromTray()
    }

    [void] HandleTrayExit() {
        $this._form.Close()
    }

    [void] HandlePickTick() {
        $this.OnPickTick()
    }

    [void] HandleCountdownTick() {
        $this.OnCountdownTick()
    }

    [void] HandleFormClosing() {
        try {
            if ($null -ne $this._tickTimer) { $this._tickTimer.Stop() }
            if ($null -ne $this._pickTimer) { $this._pickTimer.Stop() }
            $this.SetAwakeState($false)
            if ($null -ne $this._trayIcon) {
                $this._trayIcon.Visible = $false
                $this._trayIcon.Dispose()
                $this._trayIcon = $null
            }
        }
        catch {
            Write-Verbose "Cleanup on close ignored error: $($_.Exception.Message)"
        }
    }

    hidden [void] OnSavePresetClick() {
        $defaultName = if ($this._cmbPresets.SelectedIndex -ge 0) { [string]$this._cmbPresets.SelectedItem } else { 'My Preset' }
        $name = $this.PromptForText('Save Preset', 'Enter a name for this preset:', $defaultName)
        if ([string]::IsNullOrWhiteSpace($name)) { return }
        $tProc  = if ($null -ne $this._targetWindow) { $this._targetWindow.ProcessName } else { '' }
        $tTitle = if ($null -ne $this._targetWindow) { $this._targetWindow.Title } else { '' }
        $preset = [KeyPreset]::new(
            $name.Trim(),
            $this._txtWhen.Text.Trim(),
            $this._txtPayload.Text,
            $this._chkEnter.Checked,
            [string]$this._cmbMode.SelectedItem,
            $tProc,
            $tTitle,
            $this.GetCurrentScheduleMode().ToString()
        )
        $this._loadedPresets = $this._presetStore.Upsert($preset)
        $this._isApplyingPreset = $true
        try {
            $this.RefreshPresetList($preset.Name)
        }
        finally {
            $this._isApplyingPreset = $false
        }
        $this.AddLog("Saved preset '$($preset.Name)' to $($this._presetStore.FilePath).")
    }

    hidden [void] OnDeletePresetClick() {
        $idx = $this._cmbPresets.SelectedIndex
        if ($idx -lt 0 -or $idx -ge $this._loadedPresets.Count) {
            $this.ShowAlert('Select a preset from the dropdown first.', 'No Preset Selected', 'Information')
            return
        }
        $name = $this._loadedPresets[$idx].Name
        $this._loadedPresets = $this._presetStore.Delete($name)
        $this.RefreshPresetList('')
        $this.AddLog("Deleted preset '$name'.")
    }

    hidden [void] OnPickWindowClick() {
        if ($this._isPicking) {
            $this._pickTimer.Stop()
            $this._isPicking = $false
            $this._btnPickWin.Text = 'Pick Window'
            $this._btnPickWin.BackColor = $this._accent
            $this.SetStatus('Window pick cancelled.', $this._fgMuted)
            return
        }
        $this._isPicking = $true
        $this._pickDeadline = (Get-Date).AddSeconds(15)
        $this._btnPickWin.Text = 'Click now...'
        $this._btnPickWin.BackColor = $this._accentWr
        $this.SetStatus('Click on your target window now (15s timeout)...', $this._accentWr)
        $this.AddLog('Waiting for you to click the target window...')
        $this._pickTimer.Start()
    }

    hidden [void] OnPickTick() {
        if (-not $this._isPicking) { $this._pickTimer.Stop(); return }
        $fg = [DelayedKeysNative]::GetForegroundWindow()
        if ($fg -ne [IntPtr]::Zero -and $fg -ne $this._form.Handle) {
            $this.ApplyPickedWindow([WindowTarget]::FromHandle($fg))
            $this.RestoreFormFocus()
            return
        }
        if ((Get-Date) -gt $this._pickDeadline) {
            $this._pickTimer.Stop()
            $this._isPicking = $false
            $this._btnPickWin.Text = 'Pick Window'
            $this._btnPickWin.BackColor = $this._accent
            $this.SetStatus('Window pick timed out. Try again.', $this._fgMuted)
            $this.AddLog('Window pick timed out (15s).')
        }
    }

    [void] ApplyPickedWindow([WindowTarget]$target) {
        $this._pickTimer.Stop()
        $this._isPicking = $false
        $this._btnPickWin.Text = 'Pick Window'
        $this._btnPickWin.BackColor = $this._accent

        $this._targetWindow = $target
        $this._txtTargetWin.Text = $target.GetDisplayLabel()
        $this._txtTargetWin.ForeColor = $this._fgText
        $this.SetStatus("Captured: $($target.GetDisplayLabel())", $this._accentOk)
        $this.AddLog("Target window: $($target.GetDisplayLabel()) (HWND 0x$($target.Hwnd.ToInt64().ToString('X')))")
        $this.HandleInputModified()
    }

    hidden [void] OnTestFocusClick() {
        if ($null -eq $this._targetWindow) {
            $this.ShowAlert('Pick a target window first, then click Test Focus.', 'No Window Picked', 'Information')
            return
        }
        $ok = $this._sender.TryFocusTarget($this._targetWindow)
        if ($ok) {
            $this.AddLog("Test Focus OK: '$($this._targetWindow.GetDisplayLabel())' came to foreground.")
            $this.RestoreFormFocusAfterPreview()
            $this.SetStatus('Test Focus succeeded!', $this._accentOk)
        } else {
            $this.AddLog("Test Focus FAILED for '$($this._targetWindow.GetDisplayLabel())'.")
            $this.SetStatus('Test Focus failed (window closed or elevated).', $this._accentNo)
        }
    }

    hidden [void] OnClearWindowClick() {
        $this._targetWindow = $null
        $this._txtTargetWin.Text = '(Active window at fire time)'
        $this._txtTargetWin.ForeColor = $this._fgMuted
        $this.SetStatus('Target window cleared (will use active window).', $this._fgMuted)
        $this.AddLog('Target window cleared.')
        $this.HandleInputModified()
    }

    hidden [bool] TryEnqueueCurrentInputs() {
        if ([string]::IsNullOrEmpty($this._txtPayload.Text) -and -not $this._chkEnter.Checked) {
            $this.ShowAlert('Enter text or tick "Press Enter" so there is something to send.', 'Nothing to Send', 'Warning')
            return $false
        }
        try {
            $mode = $this.GetCurrentScheduleMode()
            if ($mode -eq [ScheduleMode]::Duration) {
                $delay = [TimeScheduleParser]::ResolveDuration($this._txtWhen.Text)
                $jobs = $this._queue.AddDurationJob(
                    $delay,
                    $this._txtPayload.Text,
                    $this._chkEnter.Checked,
                    [string]$this._cmbMode.SelectedItem,
                    [int]$this._numRepeat.Value,
                    [double]$this._numInterval.Value
                )
                $this.RefreshQueueView()
                $this.AddLog("Queued $($jobs.Count) duration job(s) (+$([TimeScheduleParser]::FormatTimeSpan($delay))); timer begins on Start.")
            } else {
                $firstTime = [TimeScheduleParser]::ResolveClockTime($this._txtWhen.Text, (Get-Date))
                $jobs = $this._queue.AddJob(
                    $firstTime,
                    $this._txtPayload.Text,
                    $this._chkEnter.Checked,
                    [string]$this._cmbMode.SelectedItem,
                    [int]$this._numRepeat.Value,
                    [double]$this._numInterval.Value
                )
                $this.RefreshQueueView()
                $this.AddLog("Queued $($jobs.Count) clock job(s), first at $($firstTime.ToString('yyyy-MM-dd HH:mm:ss')).")
            }
            return $true
        }
        catch {
            $this.ShowAlert($_.Exception.Message, 'Invalid Schedule', 'Warning')
            return $false
        }
    }

    hidden [void] OnAddToQueueClick() {
        [void]$this.TryEnqueueCurrentInputs()
    }

    hidden [void] OnStartClick() {
        if ($this._isPicking) { $this.OnPickWindowClick() }
        if ($null -ne $this._targetWindow -and -not $this._targetWindow.IsAlive()) {
            $this.ShowAlert('The picked window was closed. Pick it again or click Clear.', 'Window Closed', 'Warning')
            return
        }

        # If the queue is empty, automatically enqueue the current form inputs.
        if (-not $this._queue.HasPending()) {
            if (-not $this.TryEnqueueCurrentInputs()) { return }
        }

        # Arm all pending Duration jobs relative to NOW (when Start Countdown is clicked!).
        $this._queue.ArmPendingJobs((Get-Date))
        $this.RefreshQueueView()

        $this._isRunning = $true
        if ($this._chkAwake.Checked) { $this.SetAwakeState($true) }
        $this.SetRunningUiState($true)

        $next = $this._queue.GetNextPending()
        $rem = $next.FireAt - (Get-Date)
        if ($rem.TotalSeconds -gt 0) {
            $this._lblCountdown.Text = '{0:00}:{1:00}:{2:00}' -f [math]::Floor($rem.TotalHours), $rem.Minutes, $rem.Seconds
        }
        $msg = if ($null -ne $this._targetWindow) {
            "Armed ($($this._queue.GetPendingJobs().Count) queued) -> next at $($next.FireAt.ToString('HH:mm:ss'))"
        } else {
            "Firing at $($next.FireAt.ToString('HH:mm:ss')) - CLICK TARGET WINDOW NOW!"
        }
        $this.SetStatus($msg, $this._accentWr)
        $this._tickTimer.Start()
    }

    hidden [void] OnCancelClick() {
        $this._tickTimer.Stop()
        $this._isRunning = $false
        $this.SetAwakeState($false)
        foreach ($job in $this._queue.GetPendingJobs()) { $job.Status = 'Cancelled' }
        $this.RefreshQueueView()
        $this._lblCountdown.Text = '00:00:00'
        if ($null -ne $this._trayIcon) { $this._trayIcon.Text = 'Send Delayed Keys' }
        $this.SetRunningUiState($false)
        $this.SetStatus('Cancelled. Ready.', $this._fgMuted)
        $this.AddLog('Countdown cancelled by user.')
    }

    hidden [void] OnCountdownTick() {
        if (-not $this._isRunning) { return }
        $next = $this._queue.GetNextPending()
        if ($null -eq $next) {
            $this.FinishRun('All scheduled jobs completed.', $this._accentOk)
            return
        }

        $remaining = $next.FireAt - (Get-Date)
        if ($remaining.TotalSeconds -le 0) {
            $this._tickTimer.Stop()
            $this._lblCountdown.Text = '00:00:00'
            $modeEnum = [DeliveryMode]::Parse([DeliveryMode], $next.DeliveryMode)
            $res = $this._sender.Send(
                $next.Text,
                $next.SendEnter,
                $modeEnum,
                $this._targetWindow,
                $this._chkAbortOnFocusFail.Checked
            )
            $next.Status = if ($res.Success) { 'Sent' } else { 'Failed' }
            $this.RefreshQueueView()
            $this.AddLog("$($next.Status.ToUpper()): $($res.Message)")

            if ($this._chkNotify.Checked) {
                [KeySenderService]::PlayNotificationSound(-not $res.Success)
                $tipIcon = if ($res.Success) { [System.Windows.Forms.ToolTipIcon]::Info } else { [System.Windows.Forms.ToolTipIcon]::Error }
                $this._trayIcon.ShowBalloonTip(4000, 'Send Delayed Keys', $res.Message, $tipIcon)
            }

            if ($this._queue.HasPending()) {
                $upcoming = $this._queue.GetNextPending()
                $this.SetStatus("Next queued job at $($upcoming.FireAt.ToString('HH:mm:ss'))...", $this._accentWr)
                $this._tickTimer.Start()
            } else {
                $statusColor = if ($res.Success) { $this._accentOk } else { $this._accentNo }
                $this.FinishRun($res.Message, $statusColor)
            }
            return
        }

        $txt = '{0:00}:{1:00}:{2:00}' -f [math]::Floor($remaining.TotalHours), $remaining.Minutes, $remaining.Seconds
        $this._lblCountdown.Text = $txt
        $this._trayIcon.Text = "Send Delayed Keys ($txt left)"
    }

    hidden [void] FinishRun([string]$reason, [System.Drawing.Color]$color) {
        $this._tickTimer.Stop()
        $this._isRunning = $false
        $this.SetAwakeState($false)
        $this.SetRunningUiState($false)
        $this._trayIcon.Text = 'Send Delayed Keys'
        $this.SetStatus($reason, $color)
    }

    hidden [void] SetAwakeState([bool]$enable) {
        if ($enable -and -not $this._awakeActive) {
            [void][DelayedKeysNative]::KeepAwake($true)
            $this._awakeActive = $true
        } elseif (-not $enable -and $this._awakeActive) {
            [void][DelayedKeysNative]::KeepAwake($false)
            $this._awakeActive = $false
        }
    }

    hidden [void] SetRunningUiState([bool]$running) {
        foreach ($c in $this._editableControls) { $c.Enabled = -not $running }
        $this._btnStart.Enabled  = -not $running
        $this._btnCancel.Enabled = $running
        $this._btnStart.BackColor  = if ($running) { [System.Drawing.Color]::FromArgb(52, 57, 68) } else { $this._accentOk }
        $this._btnStart.ForeColor  = if ($running) { $this._fgMuted } else { [System.Drawing.Color]::White }
        $this._btnCancel.BackColor = if ($running) { $this._accentNo } else { [System.Drawing.Color]::FromArgb(52, 57, 68) }
        $this._btnCancel.ForeColor = if ($running) { [System.Drawing.Color]::White } else { $this._fgMuted }
    }

    hidden [void] HideToTray() {
        $this._form.Hide()
        if ($this._chkNotify.Checked) {
            $this._trayIcon.ShowBalloonTip(3000, 'Send Delayed Keys', 'Still running in the system tray. Double-click the icon to restore.', [System.Windows.Forms.ToolTipIcon]::Info)
        }
    }

    hidden [void] RestoreFromTray() {
        $this._form.Show()
        $this._form.WindowState = 'Normal'
        $this._form.Activate()
    }

    hidden [void] RefreshPresetList([string]$selectName) {
        $this._loadedPresets = $this._presetStore.Load()
        $this._cmbPresets.Items.Clear()
        $targetIdx = -1
        for ($i = 0; $i -lt $this._loadedPresets.Count; $i++) {
            [void]$this._cmbPresets.Items.Add($this._loadedPresets[$i].Name)
            if (-not [string]::IsNullOrEmpty($selectName) -and $this._loadedPresets[$i].Name -ieq $selectName) {
                $targetIdx = $i
            }
        }
        if ($targetIdx -ge 0) { $this._cmbPresets.SelectedIndex = $targetIdx }
    }

    hidden [void] RefreshPresetList() {
        $this.RefreshPresetList('')
    }

    hidden [void] RefreshQueueView() {
        $this._lstQueue.Items.Clear()
        foreach ($job in $this._queue.GetAllJobs()) {
            [void]$this._lstQueue.Items.Add($job.GetSummary())
        }
    }

    hidden [void] SetStatus([string]$text, [System.Drawing.Color]$color) {
        $this._lblStatus.Text = $text
        $this._lblStatus.ForeColor = $color
    }

    hidden [void] AddLog([string]$message) {
        $stamp = (Get-Date).ToString('HH:mm:ss')
        $this._txtLog.AppendText("[$stamp] $message`r`n")
    }

    hidden [System.Windows.Forms.Label] NewLabel([string]$text, [int]$x, [int]$y, [System.Drawing.Font]$font, [System.Drawing.Color]$color) {
        $l = New-Object System.Windows.Forms.Label
        $l.Text = $text; $l.Location = New-Object System.Drawing.Point($x, $y)
        $l.Font = $font; $l.ForeColor = $color; $l.AutoSize = $true
        return $l
    }

    hidden [System.Windows.Forms.Button] NewButton([string]$text, [int]$x, [int]$y, [int]$w, [int]$h, [System.Drawing.Color]$bg, [System.Drawing.Color]$fg, [System.Drawing.Font]$font) {
        $b = New-Object System.Windows.Forms.Button
        $b.Text = $text; $b.Location = New-Object System.Drawing.Point($x, $y); $b.Size = New-Object System.Drawing.Size($w, $h)
        $b.FlatStyle = 'Flat'; $b.BackColor = $bg; $b.ForeColor = $fg; $b.Font = $font
        $b.FlatAppearance.BorderColor = $this._border
        return $b
    }

    # Overridable UI dialog/focus hooks so automated test harnesses can intercept modal popups cleanly.
    [void] ShowAlert([string]$message, [string]$title, [string]$iconName) {
        $icon = [System.Windows.Forms.MessageBoxIcon]::Parse([System.Windows.Forms.MessageBoxIcon], $iconName)
        [System.Windows.Forms.MessageBox]::Show($message, $title, [System.Windows.Forms.MessageBoxButtons]::OK, $icon) | Out-Null
    }

    [void] RestoreFormFocus() {
        if ($null -ne $this._form -and $this._form.IsHandleCreated) {
            [void][DelayedKeysNative]::FocusWindow($this._form.Handle)
        }
    }

    [void] RestoreFormFocusAfterPreview() {
        Start-Sleep -Milliseconds 700
        $this.RestoreFormFocus()
    }

    [string] PromptForText([string]$title, [string]$prompt, [string]$defaultVal) {
        $dlg = New-Object System.Windows.Forms.Form
        $dlg.Text = $title; $dlg.ClientSize = New-Object System.Drawing.Size(340, 120)
        $dlg.StartPosition = 'CenterParent'; $dlg.FormBorderStyle = 'FixedDialog'
        $dlg.MaximizeBox = $false; $dlg.MinimizeBox = $false
        $dlg.BackColor = $this._bgForm; $dlg.ForeColor = $this._fgText

        $lbl = New-Object System.Windows.Forms.Label
        $lbl.Text = $prompt; $lbl.Location = New-Object System.Drawing.Point(14, 14); $lbl.AutoSize = $true
        $tb = New-Object System.Windows.Forms.TextBox
        $tb.Text = $defaultVal; $tb.Location = New-Object System.Drawing.Point(14, 38); $tb.Size = New-Object System.Drawing.Size(312, 24)
        $tb.BackColor = $this._bgInput; $tb.ForeColor = $this._fgText; $tb.BorderStyle = 'FixedSingle'

        $ok = New-Object System.Windows.Forms.Button
        $ok.Text = 'OK'; $ok.DialogResult = [System.Windows.Forms.DialogResult]::OK
        $ok.Location = New-Object System.Drawing.Point(166, 78); $ok.Size = New-Object System.Drawing.Size(76, 28)
        $ok.FlatStyle = 'Flat'; $ok.BackColor = $this._accentOk; $ok.ForeColor = [System.Drawing.Color]::White

        $cn = New-Object System.Windows.Forms.Button
        $cn.Text = 'Cancel'; $cn.DialogResult = [System.Windows.Forms.DialogResult]::Cancel
        $cn.Location = New-Object System.Drawing.Point(250, 78); $cn.Size = New-Object System.Drawing.Size(76, 28)
        $cn.FlatStyle = 'Flat'; $cn.BackColor = $this._bgPanel; $cn.ForeColor = $this._fgText

        $dlg.Controls.AddRange(@($lbl, $tb, $ok, $cn))
        $dlg.AcceptButton = $ok; $dlg.CancelButton = $cn
        if ($dlg.ShowDialog($this._form) -eq [System.Windows.Forms.DialogResult]::OK) {
            return $tb.Text
        }
        return ''
    }
}

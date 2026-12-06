# Changelog

All notable changes to **SendDelayedKeys** are documented in this file.

## [1.1.0] - 2026-12-06

### Added
- Explicit **Duration vs. Clock Time** radio toggle (`Duration` supports minutes, `30s`, `1m30s`, `mm:ss`, and `hh:mm:ss`; `Clock Time` supports 24h and 12h AM/PM).
- Automatic switch from `Duration` to `Clock Time` whenever `am` or `pm` is typed.
- **Presets now save and restore the picked target window** (`TargetProcessName` + `TargetWindowTitle` matched against live open windows via `WindowTarget::FindByMatch`) and `ScheduleMode`.
- Preset dropdown automatically clears (`SelectedIndex = -1`) when the user edits any preset-controlled field, signalling a modified entry.
- Full headless UI & Flow Test Harness (`tests\UiFlowHarness.Tests.ps1`), opt-in visual desktop E2E runner (`tests\Invoke-LiveNotepadE2E.ps1`), and double-clickable `.bat` test runners (`tests\Run-AllTests.bat`, `tests\Run-LiveNotepadE2E.bat`) — **42 Pester tests** total.

### Fixed
- Queued `Duration` actions now chain sequentially starting when **Start Countdown** is clicked instead of freezing wall-clock timestamps when `+ Queue` is clicked.
- `Clear Queue` when idle now clears completed/cancelled/failed history as well as pending jobs.
- `Cancel` now resets the system tray hover tooltip, and `Delete` preset shows a clear alert if no preset is selected.

## [1.0.2] - 2026-12-06

### Fixed
- Quick `+5m` / `+10m` / `+15m` / `+30m` buttons now add minutes to whatever duration or clock time is already in the field via `TimeScheduleParser::AddMinutesToSpec` instead of overwriting it with `Now + N` as a clock string. Durations stay durations (`15` → `30`), 24-hour clocks stay 24-hour (`16:40:00` → `16:45:00`), and 12-hour clocks stay 12-hour (`12:20 AM` → `12:25 AM`).

## [1.0.1] - 2026-12-06

### Fixed
- Captured the window instance via `.GetNewClosure()` across all WinForms event handlers (`BindEvents`) and routed callbacks through public `Handle*` methods, fixing the `$self` variable-not-set error on preset selection and window close.
- Improved disabled-button contrast for `Cancel` / `Start Countdown`.
- Added Pester runtime event-binding tests verifying preset selection, quick time buttons, queue controls, and `FormClosing` cleanup on both PowerShell 7 and Windows PowerShell 5.1.

## [1.0.0] - 2026-12-06

### Added
- Modular OOP PowerShell architecture (`src\NativeInterop.ps1`, `TimeScheduleParser.ps1`, `KeySenderService.ps1`, `PresetStore.ps1`, `ScheduleQueue.ps1`, `AppIconBuilder.ps1`, `MainWindow.ps1`).
- Dark-themed, DPI-aware WinForms GUI with programmatic clock icon and system tray support (`Hide to Tray`, double-click restore, context menu, balloon toast notifications, and chime).
- **Pick Window** capture, **Test Focus** button, and **Abort if window cannot be focused** safety check.
- Flexible time parsing (`24h`, `12h`, compact `am/pm`, relative minutes, midnight rollover) and `+5m`/`+10m`/`+15m`/`+30m` quick buttons.
- **Typing** (with automatic `SendKeys` escaping) and **ClipboardPaste** (`Ctrl+V` with clipboard preservation) delivery modes.
- Multi-step **Schedule Queue** and **Repeat count / interval** support.
- JSON-backed **Presets** stored in `%APPDATA%\SendDelayedKeys\presets.json`.
- Win32 `SetThreadExecutionState` stay-awake protection with guaranteed cleanup on send, cancel, or exit.
- Smart zero-install launcher (`Send-DelayedKeys.bat`) supporting PowerShell 7 and Windows PowerShell 5.1.
- Pester 5 unit tests and GitHub Actions CI (`PSScriptAnalyzer` + `Pester`).

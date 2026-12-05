# Changelog

All notable changes to **SendDelayedKeys** are documented in this file.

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

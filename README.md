# SendDelayedKeys

A lightweight, zero-install Windows utility that waits until a scheduled time (or delay), keeps your PC awake, focuses your chosen window, and sends text and/or **Enter** automatically.

Built for real-world moments like **resuming a rate-limited AI CLI (Codex, Claude Code, etc.) overnight**, confirming a long-running terminal prompt after a cooldown, or queueing simple repeated keystrokes — with a clean dark-themed UI and full CLI support.

## Features

- **Pick Target Window** — Click **Pick Window**, then click any window on your desktop to capture its Win32 handle (`HWND`), process name, and title.
- **Test Focus & Safety Abort** — Verify focus before walking away, and optionally **abort instead of typing** if the target window cannot be brought to the foreground.
- **Flexible Scheduling (`Duration` vs `Clock Time`)** — Switch explicitly between relative durations (`10`, `30s`, `01:30`, `00:01:30`) and clock times (`00:20:30`, `12:20 AM`), with automatic `Clock Time` switch when `am`/`pm` is typed and `+5m` / `+10m` / `+15m` / `+30m` quick-add buttons.
- **Multi-Step Queue & Repeat Intervals** — Queue multiple timed actions (relative `Duration` jobs chain sequentially starting when you click **Start Countdown**) or repeat a job every *N* minutes.
- **Typing or Clipboard Paste** — Send keystrokes character-by-character (with automatic `SendKeys` special-character escaping) or paste via `Ctrl+V` while preserving your existing clipboard text.
- **Stay-Awake Protection** — Uses Win32 `SetThreadExecutionState` to prevent display sleep and idle lock while counting down, then restores normal power settings on send, cancel, or close.
- **Saved Presets (including Target Window)** — Save and reuse payloads, schedule modes, and target windows in `%APPDATA%\SendDelayedKeys\presets.json`; editing any field blanks the preset selector to show it has been customised.
- **System Tray & Notifications** — Hide to the system tray while counting down and receive an optional chime + tray balloon toast when keys are sent.
- **Zero Dependencies** — Runs on stock Windows 10/11 (Windows PowerShell 5.1) and PowerShell 7+.

## Quick Start

**Option 1 — Download Release ZIP (no Git required):**
1. Download `SendDelayedKeys-vX.Y.Z.zip` from [Releases](https://github.com/dzammit/SendDelayedKeys/releases/latest) and extract it.
2. Double-click **`Send-DelayedKeys.bat`**.

**Option 2 — Clone with Git:**
1. Clone this repository:
   ```powershell
   git clone https://github.com/dzammit/SendDelayedKeys.git
   ```
2. Double-click **`Send-DelayedKeys.bat`**.

**Using the app:**
3. Click **Pick Window** and click your target terminal or app window.
4. Set a clock time (e.g. `00:20:30`) or delay (e.g. `12`), enter optional text (or leave blank to press Enter only), and click **Start Countdown**.

## CLI Usage

`Send-DelayedKeys.bat` automatically prefers PowerShell 7 (`pwsh.exe`) when installed and falls back to Windows PowerShell 5.1 (`powershell.exe`).

```powershell
# Open the desktop GUI (no console window)
Send-DelayedKeys.bat

# Press Enter at 12:20:30 AM in headless console mode
Send-DelayedKeys.bat -When "00:20:30" -NoGui

# Type "continue" + Enter in 12 minutes
Send-DelayedKeys.bat -When "12" -Text "continue" -NoGui

# Paste a longer command via ClipboardPaste mode
Send-DelayedKeys.bat -When "12:20 AM" -Text "npm run build && npm test" -Mode ClipboardPaste -NoGui

# Validate time parsing and escaping without waiting or sending keys
Send-DelayedKeys.bat -When "12:20 AM" -Text "continue+(1)" -DryRun

# Show help
Send-DelayedKeys.bat --help
```

## Architecture

The codebase uses a modular, object-oriented PowerShell layout:

```text
SendDelayedKeys/
├── Send-DelayedKeys.bat          # Smart zero-install launcher (pwsh / powershell.exe)
├── Send-DelayedKeys.ps1          # Thin CLI + GUI entrypoint
├── src/
│   ├── NativeApi.ps1             # Compiled Win32 P/Invoke (KeepAwake, FocusWindow)
│   ├── NativeInterop.ps1         # WindowTarget OOP wrapper around Win32 handles
│   ├── TimeScheduleParser.ps1    # Clock/minutes parsing + SendKeys escaping
│   ├── KeySenderService.ps1      # Focus verification, Typing/ClipboardPaste delivery, chime
│   ├── PresetStore.ps1           # %APPDATA%\SendDelayedKeys\presets.json persistence
│   ├── ScheduleQueue.ps1         # Chronological queue + repeat-interval expansion
│   ├── AppIconBuilder.ps1        # Programmatic dark/blue clock icon for window & tray
│   └── MainWindow.ps1            # DPI-aware dark-themed WinForms UI + system tray
└── tests/
    └── SendDelayedKeys.Tests.ps1 # Pester 5 unit tests
```

## Running Tests

```powershell
Invoke-Pester -Path .\tests\SendDelayedKeys.Tests.ps1 -Output Detailed
```

## Known Limitations

- **Locked screen (`Win+L`):** Windows blocks `SendKeys` / `SendInput` behind the lock screen. Keep the screen unlocked while waiting (the built-in stay-awake toggle prevents idle lock automatically).
- **Multi-tab terminals (Windows Terminal):** Tabs inside a single Windows Terminal window share one Win32 `HWND`. Keep the intended tab active inside that window.
- **Elevated (Administrator) target windows:** Due to Windows UIPI, a non-elevated `SendDelayedKeys` process cannot send keystrokes into an elevated window. Run `Send-DelayedKeys.bat` as Administrator if targeting an elevated console.

## License

MIT License — see [LICENSE](LICENSE).

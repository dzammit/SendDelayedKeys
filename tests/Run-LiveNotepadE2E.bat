:: Version History: v1.0.0 (2026-12-06) double-click runner for the visual live Notepad end-to-end test.
:: Function Description: Runs tests\Invoke-LiveNotepadE2E.ps1 on the unlocked desktop and pauses so the verification output stays visible.
:: Usage Instructions: Double-click tests\Run-LiveNotepadE2E.bat from an unlocked Windows desktop (pass --no-pause for non-interactive runs).
@echo off
setlocal

set "PS_EXE=powershell.exe"
where pwsh.exe >nul 2>&1
if %ERRORLEVEL%==0 set "PS_EXE=pwsh.exe"

"%PS_EXE%" -NoProfile -ExecutionPolicy Bypass -File "%~dp0Invoke-LiveNotepadE2E.ps1"
set "EXIT_CODE=%ERRORLEVEL%"

echo.
if not "%~1"=="--no-pause" pause
exit /b %EXIT_CODE%

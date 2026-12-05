:: Version History: v1.0.0 (2026-12-06) zero-install launcher preferring PowerShell 7 (pwsh) with automatic Windows PowerShell 5.1 fallback.
:: Function Description: Double-click launcher for Send-DelayedKeys.ps1 (opens GUI cleanly with no console window, or forwards CLI arguments).
:: Usage Instructions: Double-click directly for the GUI, or invoke from a terminal with flags (-When, -Text, -Mode, -NoGui, -DryRun, /?).
@echo off
setlocal

set "PS_EXE=powershell.exe"
where pwsh.exe >nul 2>&1
if %ERRORLEVEL%==0 set "PS_EXE=pwsh.exe"

if "%~1"=="" goto :launchgui
if "%~1"=="/?" goto :showhelp
if "%~1"=="--help" goto :showhelp
if "%~1"=="-h" goto :showhelp

"%PS_EXE%" -NoProfile -ExecutionPolicy Bypass -File "%~dp0Send-DelayedKeys.ps1" %*
exit /b %ERRORLEVEL%

:launchgui
start "" "%PS_EXE%" -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0Send-DelayedKeys.ps1"
exit /b 0

:showhelp
"%PS_EXE%" -NoProfile -ExecutionPolicy Bypass -File "%~dp0Send-DelayedKeys.ps1" -Help
exit /b %ERRORLEVEL%

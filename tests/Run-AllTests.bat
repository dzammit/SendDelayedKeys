:: Version History: v1.0.0 (2026-12-06) double-click runner for the SendDelayedKeys Pester test harness and PSScriptAnalyzer lint.
:: Function Description: Runs PSScriptAnalyzer (when installed) and all Pester 5 regression tests in tests\, then pauses so results stay visible.
:: Usage Instructions: Double-click tests\Run-AllTests.bat (pass --no-pause for non-interactive runs).
@echo off
setlocal

set "PS_EXE=powershell.exe"
where pwsh.exe >nul 2>&1
if %ERRORLEVEL%==0 set "PS_EXE=pwsh.exe"

set "REPO_ROOT=%~dp0.."
"%PS_EXE%" -NoProfile -ExecutionPolicy Bypass -Command "Set-Location '%REPO_ROOT%'; if (Get-Module -ListAvailable PSScriptAnalyzer) { $lint = Invoke-ScriptAnalyzer -Path . -Recurse -Severity Error,Warning -ExcludeRule PSAvoidUsingWriteHost | Where-Object { $_.Severity -ne 'Information' }; if ($lint) { $lint | Format-Table -AutoSize; exit 1 } else { Write-Host 'PSScriptAnalyzer: 0 warnings/errors' -ForegroundColor Green } }; Import-Module Pester -MinimumVersion 5.0.0 -Force; $cfg = New-PesterConfiguration; $cfg.Run.Path = './tests'; $cfg.Run.Exit = $true; $cfg.Output.Verbosity = 'Detailed'; Invoke-Pester -Configuration $cfg"
set "EXIT_CODE=%ERRORLEVEL%"

echo.
if not "%~1"=="--no-pause" pause
exit /b %EXIT_CODE%

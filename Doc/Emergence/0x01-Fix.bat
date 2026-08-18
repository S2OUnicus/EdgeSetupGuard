@echo off
setlocal EnableExtensions
title Edge Setup Guard - Emergency 0x01 Recovery

rem ==============================================================
rem Emergency 0x01 automatic recovery
rem - Removes legacy watchdog tasks
rem - Disables the saved watchdog configuration
rem - Restores the pre-project AppLocker baseline when available
rem - Falls back to an empty local AppLocker policy when no baseline
rem - Refreshes computer policy
rem ==============================================================

rem Check elevation. fltmc returns access denied without elevation.
fltmc >nul 2>&1
if errorlevel 1 goto :ELEVATE
goto :ADMIN

:ELEVATE
echo Requesting administrator privileges...
set "ELEVATE_VBS=%TEMP%\S2O_EdgeGuard_Elevate_%RANDOM%_%RANDOM%.vbs"
> "%ELEVATE_VBS%" echo Set UAC = CreateObject("Shell.Application")
>>"%ELEVATE_VBS%" echo UAC.ShellExecute "%~f0", "", "", "runas", 1
cscript //nologo "%ELEVATE_VBS%" >nul 2>&1
del /f /q "%ELEVATE_VBS%" >nul 2>&1
exit /b

:ADMIN
echo.
echo ==============================================================
echo Edge Setup Guard - Emergency 0x01 Recovery
echo ==============================================================
echo.

set "DATA_ROOT=%ProgramData%\S2O\EdgeInstallBlocker"
set "BASELINE_XML=%DATA_ROOT%\applocker-baseline.xml"
set "BASELINE_JSON=%DATA_ROOT%\baseline.json"
set "CONFIG_JSON=%DATA_ROOT%\config.json"
set "TEMP_XML=%TEMP%\S2O_clear_applocker_%RANDOM%_%RANDOM%.xml"
set "PS_EXE=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"

echo [1/6] Removing legacy watchdog tasks...
schtasks /Delete /TN "S2O Edge Blocker Startup" /F >nul 2>&1
schtasks /Delete /TN "S2O Edge Blocker Hourly" /F >nul 2>&1

echo [2/6] Disabling saved watchdog configuration...
if exist "%CONFIG_JSON%" del /f /q "%CONFIG_JSON%" >nul 2>&1

echo [3/6] Preparing AppLocker recovery policy...
if exist "%BASELINE_XML%" (
    set "RECOVERY_XML=%BASELINE_XML%"
    echo Using saved pre-project AppLocker baseline.
) else (
    > "%TEMP_XML%" echo ^<AppLockerPolicy Version="1" /^>
    set "RECOVERY_XML=%TEMP_XML%"
    echo Saved baseline not found. Using an empty local AppLocker policy.
)

if not exist "%PS_EXE%" (
    echo.
    echo ERROR: Classic Windows PowerShell executable was not found.
    echo See the manual Emergency 0x01 documentation.
    goto :FAIL
)

echo [4/6] Restoring AppLocker policy...
"%PS_EXE%" -NoProfile -ExecutionPolicy Bypass -Command "Import-Module AppLocker -ErrorAction Stop; Set-AppLockerPolicy -XMLPolicy '%RECOVERY_XML%' -ErrorAction Stop" >nul 2>&1
if errorlevel 1 (
    echo.
    echo ERROR: AppLocker policy recovery failed.
    echo Try the manual recovery procedure in Doc\Emergence\0x01.md.
    goto :FAIL
)

echo [5/6] Restoring saved AppIDSvc startup mode when available...
if exist "%BASELINE_JSON%" (
    "%PS_EXE%" -NoProfile -ExecutionPolicy Bypass -Command "$p='%BASELINE_JSON%'; try { $b=Get-Content -LiteralPath $p -Raw | ConvertFrom-Json; foreach($s in @($b.AppIDSvc)){ if([string]$s.StartMode -eq 'Auto'){Set-Service AppIDSvc -StartupType Automatic -ErrorAction SilentlyContinue} elseif([string]$s.StartMode -eq 'Manual'){Set-Service AppIDSvc -StartupType Manual -ErrorAction SilentlyContinue} elseif([string]$s.StartMode -eq 'Disabled'){Set-Service AppIDSvc -StartupType Disabled -ErrorAction SilentlyContinue} } } catch {}" >nul 2>&1
)

echo [6/6] Refreshing computer policy...
gpupdate /target:computer /force >nul 2>&1

if exist "%TEMP_XML%" del /f /q "%TEMP_XML%" >nul 2>&1

echo.
echo Recovery completed.
echo Test Notepad, Calculator, Store, and PowerShell.
echo A Windows restart is recommended.
echo.
pause
exit /b 0

:FAIL
if exist "%TEMP_XML%" del /f /q "%TEMP_XML%" >nul 2>&1
echo.
echo Recovery did not complete automatically.
echo No Edge installation was performed.
echo.
pause
exit /b 1

@echo off
setlocal
cd /d "%~dp0"

set "CONFIG=%~dp0config.json"

:: Relaunch as administrator if not already elevated
net session >nul 2>&1
if %errorlevel% neq 0 (
    powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    exit /b
)

if not exist "%CONFIG%" (
    echo config.json not found next to this script: %CONFIG%
    pause
    exit /b 1
)

:: Look for sing-box
call :find_singbox
if defined SB_EXE goto :found

echo sing-box not found. Installing with winget...
where winget >nul 2>&1
if %errorlevel% neq 0 (
    echo winget is not available. Install sing-box manually from:
    echo https://github.com/SagerNet/sing-box/releases
    pause
    exit /b 1
)

winget install sing-box --accept-source-agreements --accept-package-agreements
call :find_singbox
if defined SB_EXE goto :found

echo.
echo Installation finished but sing-box.exe could not be located.
echo Close this window, open a new one and run the script again.
pause
exit /b 1

:found
echo Using: %SB_EXE%
echo.

"%SB_EXE%" check -c "%CONFIG%"
if %errorlevel% neq 0 (
    echo.
    echo Config check failed. Fix config.json and try again.
    pause
    exit /b 1
)

echo Starting sing-box... close this window or press Ctrl+C to stop.
"%SB_EXE%" run -c "%CONFIG%"

echo.
echo sing-box has stopped.
pause
exit /b

:find_singbox
set "SB_EXE="
:: 1) On PATH
for /f "delims=" %%F in ('where sing-box.exe 2^>nul') do if not defined SB_EXE set "SB_EXE=%%F"
if defined SB_EXE exit /b
:: 2) winget links folder (PATH may not be refreshed right after install)
if exist "%LOCALAPPDATA%\Microsoft\WinGet\Links\sing-box.exe" (
    set "SB_EXE=%LOCALAPPDATA%\Microsoft\WinGet\Links\sing-box.exe"
    exit /b
)
:: 3) winget package folder
for /d %%D in ("%LOCALAPPDATA%\Microsoft\WinGet\Packages\SagerNet.sing-box*") do (
    for /r "%%D" %%F in (sing-box.exe) do if exist "%%F" set "SB_EXE=%%F"
)
exit /b
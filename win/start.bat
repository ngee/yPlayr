@echo off
cd /d "%~dp0"

rem ---- 1. Is Node.js installed? ----
where node >nul 2>nul
if not errorlevel 1 goto have_node

echo.
echo  Node.js is not installed. It is needed to run yPlayr from source.
echo  ^(The ready-made installer from the Releases page does not need it.^)
echo.
set /p ANSWER= Install Node.js LTS automatically now? [Y/N]: 
if /i not "%ANSWER%"=="Y" goto manual

where winget >nul 2>nul
if errorlevel 1 goto manual
echo.
echo  Installing Node.js LTS with winget, this takes a minute...
winget install --id OpenJS.NodeJS.LTS -e --silent --accept-package-agreements --accept-source-agreements
if errorlevel 1 goto manual

rem winget updates PATH for new windows only: look in the default location for this one
if exist "%ProgramFiles%\nodejs\node.exe" set "PATH=%ProgramFiles%\nodejs;%PATH%"
where node >nul 2>nul
if errorlevel 1 (
  echo.
  echo  Node.js is installed. Please close this window and double-click start.bat again.
  pause
  exit /b 0
)
goto have_node

:manual
echo.
echo  Opening the Node.js download page. Install the LTS version ^(just click Next^),
echo  then double-click start.bat again.
start "" https://nodejs.org/en/download
pause
exit /b 1

rem ---- 2. Dependencies, then start ----
:have_node
if not exist node_modules (
  echo First run: installing dependencies, this takes a minute...
  call npm install --no-audit --no-fund --silent
  if errorlevel 1 (
    echo npm install failed. Check your internet connection.
    pause
    exit /b 1
  )
)
rem ---- 3. Start the app with no console window ----
wscript //nologo "%~dp0run-hidden.vbs"
exit /b 0

@echo off
cd /d "%~dp0"
where node >nul 2>nul
if errorlevel 1 (
  echo.
  echo  Node.js is not installed, and it is needed to run yPlayr from source.
  echo.
  echo  The easy way: download the ready-made installer from the Releases page of this
  echo  repository ^(yPlayr-Setup-x.y.z.exe^) - it needs no Node.js at all.
  echo.
  echo  Or install Node.js LTS from https://nodejs.org and run this file again.
  echo.
  pause
  exit /b 1
)
if not exist node_modules (
  echo First run: installing dependencies, this takes a minute...
  call npm install --no-audit --no-fund || (echo npm install failed. Check your internet connection. & pause & exit /b 1)
)
start "" /b npm start

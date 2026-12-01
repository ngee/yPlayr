@echo off
cd /d "%~dp0"
if not exist node_modules (
  echo First run: installing dependencies, this takes a minute...
  call npm install --no-audit --no-fund || (echo npm install failed. Is Node.js installed? & pause & exit /b 1)
)
start "" /b npm start

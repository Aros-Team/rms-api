@echo off
rem build-harness.bat — Windows shim for the bash bootstrap.
setlocal
where bash >nul 2>nul
if errorlevel 1 (
  echo [FAIL] bash not found. Install Git Bash or WSL, then rerun.
  exit /b 1
)
bash "%~dp0build-harness.sh" %*
exit /b %errorlevel%

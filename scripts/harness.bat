@echo off
rem harness.bat — Windows shim for the bash harness.
rem The engine is scripts/harness.sh; Git Bash (or WSL) provides bash.
setlocal
where bash >nul 2>nul
if errorlevel 1 (
  echo [FAIL] bash not found. Install Git Bash or WSL, then rerun.
  exit /b 1
)
bash "%~dp0harness.sh" %*
exit /b %errorlevel%

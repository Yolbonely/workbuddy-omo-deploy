@echo off
rem ===========================================================================
rem  start-bridge.cmd - Start the WorkBuddy local bridge (background resident)
rem  Run this before using workbuddy/* models in opencode.
rem ===========================================================================
setlocal

set "BRIDGE_DIR=%USERPROFILE%\workbuddy-to-dsh"

if not exist "%BRIDGE_DIR%\bridge\launch.mjs" (
    echo [XX] Bridge not found: %BRIDGE_DIR%
    echo      Run setup.ps1 first.
    exit /b 1
)

where node >nul 2>nul
if errorlevel 1 (
    echo [XX] Node.js not found. Install Node.js 18+ first.
    exit /b 1
)

powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$dir='%BRIDGE_DIR%';" ^
  "$listening=$false;" ^
  "$c=New-Object System.Net.Sockets.TcpClient;" ^
  "try{$c.Connect('127.0.0.1',8790);$listening=$true}catch{}finally{$c.Close()};" ^
  "if($listening){Write-Host '[OK] Bridge already running.'}else{Write-Host '[==] Starting bridge...';Start-Process -FilePath 'node' -ArgumentList 'bridge\launch.mjs' -WorkingDirectory $dir -WindowStyle Hidden;Start-Sleep -Seconds 5;Write-Host '[OK] Bridge started.'}"

exit /b 0

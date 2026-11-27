# Restart the LiveKit Cloud voice agent and wait for it to register.
# Run from F:\voicehire:  powershell -ExecutionPolicy Bypass -File scripts\restart-agent.ps1

$ErrorActionPreference = 'SilentlyContinue'
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

Write-Host 'Stopping voice agent...' -ForegroundColor Cyan
Get-CimInstance Win32_Process -Filter "Name='node.exe'" |
  Where-Object { $_.CommandLine -match 'voice-agent|src/index\.ts|inference_proc_lazy_main' } |
  ForEach-Object {
    Stop-Process -Id $_.ProcessId -Force
    Write-Host "  stopped pid $($_.ProcessId)"
  }
Start-Sleep -Seconds 2

if (Test-Path 'agent.log') {
  $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
  Move-Item 'agent.log' "agent-$stamp.log" -Force
  Write-Host "  rotated previous log to agent-$stamp.log"
}

Write-Host 'Starting voice agent...' -ForegroundColor Cyan
Start-Process -FilePath 'cmd.exe' `
  -ArgumentList '/c', 'npm run dev -w @proctor/voice-agent > agent.log 2>&1' `
  -WorkingDirectory $root -WindowStyle Hidden

$deadline = (Get-Date).AddSeconds(75)
$registered = $false
while ((Get-Date) -lt $deadline) {
  if (Test-Path 'agent.log') {
    if (Select-String -Path 'agent.log' -Pattern 'registered worker' -Quiet) {
      $registered = $true
      break
    }
  }
  Start-Sleep -Seconds 2
}

if ($registered) {
  Write-Host ''
  Write-Host '[OK] voice agent registered with LiveKit Cloud' -ForegroundColor Green
  Get-Content 'agent.log' -Tail 16 | ForEach-Object { Write-Host "  $_" }
} else {
  Write-Host ''
  Write-Host '[X] agent did not register within 75s - see agent.log' -ForegroundColor Red
  Get-Content 'agent.log' -Tail 25 | ForEach-Object { Write-Host "  $_" }
  exit 1
}

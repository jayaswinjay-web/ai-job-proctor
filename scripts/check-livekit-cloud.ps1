# AI Job Proctor - LiveKit Cloud health check
# Run from F:\voicehire:  powershell -ExecutionPolicy Bypass -File scripts\check-livekit-cloud.ps1

$ErrorActionPreference = 'SilentlyContinue'
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

function Port-Up([int]$Port) {
  $c = Get-NetTCPConnection -State Listen | Where-Object { $_.LocalPort -eq $Port }
  return [bool]$c
}

Write-Host ''
Write-Host '=== AI Job Proctor - LiveKit Cloud ===' -ForegroundColor Cyan
Write-Host ''

# 1. .env sanity (never print the secret)
$envPath = Join-Path $root '.env'
if (-not (Test-Path $envPath)) {
  Write-Host '[X] .env is missing' -ForegroundColor Red
} else {
  $lines = Get-Content $envPath
  $url = ($lines | Where-Object { $_ -match '^LIVEKIT_URL=' } | Select-Object -First 1) -replace '^LIVEKIT_URL=', ''
  $key = ($lines | Where-Object { $_ -match '^LIVEKIT_API_KEY=' } | Select-Object -First 1) -replace '^LIVEKIT_API_KEY=', ''
  $secret = ($lines | Where-Object { $_ -match '^LIVEKIT_API_SECRET=' } | Select-Object -First 1) -replace '^LIVEKIT_API_SECRET=', ''
  $agentKey = ($lines | Where-Object { $_ -match '^AGENT_API_KEY=' } | Select-Object -First 1) -replace '^AGENT_API_KEY=', ''
  $agentName = ($lines | Where-Object { $_ -match '^LIVEKIT_AGENT_NAME_OVERRIDE=' } | Select-Object -First 1) -replace '^LIVEKIT_AGENT_NAME_OVERRIDE=', ''
  if ($url) { Write-Host "[OK] LIVEKIT_URL = $url" -ForegroundColor Green } else { Write-Host '[X] LIVEKIT_URL is empty' -ForegroundColor Red }
  if ($key) { Write-Host '[OK] LIVEKIT_API_KEY is set' -ForegroundColor Green } else { Write-Host '[X] LIVEKIT_API_KEY is empty' -ForegroundColor Red }
  if ($secret) { Write-Host '[OK] LIVEKIT_API_SECRET is set' -ForegroundColor Green } else { Write-Host '[X] LIVEKIT_API_SECRET is empty' -ForegroundColor Red }
  if ($agentKey) { Write-Host '[OK] AGENT_API_KEY is set' -ForegroundColor Green } else { Write-Host '[X] AGENT_API_KEY is empty' -ForegroundColor Red }
  if ($agentName -eq 'voicehire-interview') { Write-Host '[OK] agent name is voicehire-interview' -ForegroundColor Green } else { Write-Host "[!] LIVEKIT_AGENT_NAME_OVERRIDE = '$agentName' (expected voicehire-interview)" -ForegroundColor Yellow }
}

# 2. local services
Write-Host ''
foreach ($p in @(4000, 5173, 5174, 8090)) {
  if (Port-Up $p) { Write-Host "[OK] port $p is listening" -ForegroundColor Green }
  else { Write-Host "[X] port $p is down" -ForegroundColor Red }
}

# 3. API health
try {
  $h = Invoke-RestMethod -Uri 'http://localhost:4000/healthz' -TimeoutSec 5
  Write-Host "[OK] API health: $($h.status)" -ForegroundColor Green
} catch {
  Write-Host '[X] API /healthz did not answer' -ForegroundColor Red
}

# 4. agent registration
$agentLog = Join-Path $root 'agent.log'
if (Test-Path $agentLog) {
  $registered = Select-String -Path $agentLog -Pattern 'registered worker' | Select-Object -Last 1
  if ($registered) { Write-Host "[OK] agent.log shows: registered worker (line $($registered.LineNumber))" -ForegroundColor Green }
  else { Write-Host '[!] agent.log has no "registered worker" line yet - check agent.log' -ForegroundColor Yellow }
  $job = Select-String -Path $agentLog -Pattern 'received job request' | Select-Object -Last 1
  if ($job) { Write-Host "[OK] agent has received a job (last at line $($job.LineNumber))" -ForegroundColor Green }
  $tail = Get-Content $agentLog -Tail 120
  $err = $tail | Where-Object { $_ -match 'error in entry|Unauthorized|401|403|quota|credit' } | Select-Object -Last 3
  if ($err) { Write-Host '[!] recent agent errors:' -ForegroundColor Yellow; $err | ForEach-Object { Write-Host "    $_" } }
} else {
  Write-Host '[!] agent.log not found - the voice agent has not been started' -ForegroundColor Yellow
}
$agentProc = Get-CimInstance Win32_Process -Filter "Name='node.exe'" |
  Where-Object { $_.CommandLine -match 'voice-agent|src/index\.ts' } | Select-Object -First 1
if ($agentProc) { Write-Host "[OK] voice agent process is running (pid $($agentProc.ProcessId))" -ForegroundColor Green }
else { Write-Host '[X] no voice agent process found' -ForegroundColor Red }

# 5. LiveKit CLI
Write-Host ''
if (Get-Command lk -ErrorAction SilentlyContinue) {
  Write-Host '--- LiveKit rooms (project from ~/.livekit/cli-config.yaml) ---'
  lk room list 2>&1 | Select-Object -Last 12
} else {
  Write-Host '[!] lk CLI not on PATH' -ForegroundColor Yellow
}

Write-Host ''
Write-Host 'Kiosk:  http://localhost:5173' -ForegroundColor Cyan
Write-Host 'Admin:  http://localhost:5174' -ForegroundColor Cyan
Write-Host 'Logs:   api.log  kiosk.log  admin.log  agent.log' -ForegroundColor Cyan
Write-Host ''

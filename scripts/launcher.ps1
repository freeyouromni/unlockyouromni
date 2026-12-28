# Free Your Omni — @@TITLE@@
# Runs on your Windows PC. It finds your Omni on the network and sets it up over
# SSH. Nothing is installed on your own PC.
#   irm https://freeyouromni.com/@@FILE@@ | iex
param([string]$DeviceHost = "")

$ErrorActionPreference = "Stop"
$ACTION   = "@@ACTION@@"
$DevUser  = "targetdarts"
$DevPass  = "target_omni"

function Line($t, $c = "Gray") { Write-Host $t -ForegroundColor $c }
function Head($t) { Write-Host ""; Write-Host $t -ForegroundColor Cyan }
function Good($t) { Write-Host "  $([char]0x2713) " -ForegroundColor Green -NoNewline; Write-Host $t }
function Bad($t)  { Write-Host "  x $t" -ForegroundColor Red }

Write-Host "Free Your Omni " -ForegroundColor Cyan -NoNewline
Write-Host "- @@TITLE@@" -ForegroundColor DarkGray

if (-not (Get-Command ssh -ErrorAction SilentlyContinue)) {
  Bad "This needs Windows OpenSSH (ssh). Turn it on in Settings > Apps > Optional features."
  return
}

function Probe([string]$ip) {
  foreach ($p in @(@(8080, "/api/state", '"mode"'), @(8070, "/version", '"version"'), @(3180, "/", ""))) {
    try {
      $r = Invoke-WebRequest -Uri "http://$ip`:$($p[0])$($p[1])" -TimeoutSec 2 -UseBasicParsing
      if ($p[2] -eq "" -or $r.Content -match [regex]::Escape($p[2])) { return $true }
    } catch {}
  }
  return $false
}

function LocalPrefix {
  try {
    $cfg = Get-NetIPConfiguration | Where-Object { $_.IPv4DefaultGateway -and $_.IPv4Address } | Select-Object -First 1
    $ip = $cfg.IPv4Address.IPAddress
    if ($ip) { return @{ self = $ip; base = ($ip -replace '\.\d+$', '') } }
  } catch {}
  return $null
}

function Sweep([string]$base, [string]$self) {
  $live = New-Object System.Collections.ArrayList
  $tasks = @()
  foreach ($i in 1..254) {
    $ip = "$base.$i"
    if ($ip -eq $self) { continue }
    foreach ($port in 8080, 8070) {
      $c = New-Object System.Net.Sockets.TcpClient
      $tasks += [pscustomobject]@{ ip = $ip; client = $c; async = $c.BeginConnect($ip, $port, $null, $null) }
    }
  }
  Start-Sleep -Milliseconds 700
  foreach ($t in $tasks) {
    try {
      if ($t.async.IsCompleted -and $t.client.Connected) { [void]$live.Add($t.ip) }
    } catch {}
    try { $t.client.Close() } catch {}
  }
  $hits = New-Object System.Collections.ArrayList
  foreach ($ip in ($live | Select-Object -Unique)) {
    if (Probe $ip) { [void]$hits.Add($ip) }
  }
  return ($hits | Select-Object -Unique)
}

function FindDevice {
  if ($DeviceHost) {
    if (Probe $DeviceHost) { return $DeviceHost }
    Bad "Nothing that looks like an Omni answered at $DeviceHost."; return $null
  }
  $n = LocalPrefix
  if (-not $n) { Bad "Could not work out your network. Re-run with -DeviceHost <your Omni's IP>."; return $null }
  Line "Looking for your Omni on $($n.base).0 ..." DarkGray
  $hits = @(Sweep $n.base $n.self)
  if ($hits.Count -eq 0) {
    Bad "No Omni found on your network."
    Line "  Make sure it is plugged in and on the same Wi-Fi, then try again," DarkGray
    Line "  or re-run with -DeviceHost <your Omni's IP>." DarkGray
    return $null
  }
  if ($hits.Count -gt 1) {
    Bad "Found more than one Omni:"
    $hits | ForEach-Object { Line "   $_" DarkGray }
    Line "  Re-run with -DeviceHost <the one you want>." DarkGray
    return $null
  }
  return $hits[0]
}

$EngineB64 = "@@ENGINE_B64@@"

Head "Finding your Omni"
$ip = FindDevice
if (-not $ip) { return }
Good "Found your Omni at $ip"

Head "Connecting"
$work = Join-Path $env:TEMP ("fyo_" + [guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $work -Force | Out-Null
try {
  $engine = Join-Path $work "omni-apply.sh"
  $bytes = [Convert]::FromBase64String($EngineB64)
  [IO.File]::WriteAllBytes($engine, $bytes)       # bytes verbatim: keeps LF line endings
  $askpass = Join-Path $work "askpass.cmd"
  Set-Content -Path $askpass -Value "@echo off`r`necho $DevPass" -Encoding ASCII

  $env:SSH_ASKPASS = $askpass
  $env:SSH_ASKPASS_REQUIRE = "force"
  $env:DISPLAY = "localhost:0"

  $color = "color"
  $remote = "bash -s -- $ACTION $color"
  $args = @(
    "-o", "StrictHostKeyChecking=accept-new",
    "-o", "UserKnownHostsFile=$([IO.Path]::Combine($work,'known'))",
    "-o", "PubkeyAuthentication=no",
    "-o", "NumberOfPasswordPrompts=1",
    "-o", "ConnectTimeout=10",
    "$DevUser@$ip", $remote
  )
  $p = Start-Process -FilePath "ssh" -ArgumentList $args -RedirectStandardInput $engine -NoNewWindow -Wait -PassThru
  if ($p.ExitCode -ne 0) {
    Bad "Something went wrong talking to the Omni."
    Line "  It is safe to run this again." DarkGray
    return
  }
} finally {
  Remove-Item -Recurse -Force $work -ErrorAction SilentlyContinue
  Remove-Item Env:\SSH_ASKPASS, Env:\SSH_ASKPASS_REQUIRE, Env:\DISPLAY -ErrorAction SilentlyContinue
}

if ($ACTION -eq "install") {
  Head "Done"
  Good "Autodarts is on."
  Write-Host "  Finish Autodarts setup: " -NoNewline; Write-Host "http://$ip`:3180" -ForegroundColor Cyan
  Write-Host "  Switch app any time:    " -NoNewline; Write-Host "http://$ip`:8080" -ForegroundColor Cyan
  Line "  Bookmark the switch page - no need to run this again." DarkGray
} else {
  Head "Done"
  Good "Your Omni is back to normal. DartCounter is on."
}

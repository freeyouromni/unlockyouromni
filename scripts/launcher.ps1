# Free Your Omni — @@TITLE@@
# Runs on your Windows PC. It finds your Omni on the network and sets it up over
# SSH. Nothing is installed on your own PC.
#   irm https://freeyouromni.com/@@FILE@@ | iex
param([string]$DeviceHost = "")

$ErrorActionPreference = "Stop"
try { [Console]::OutputEncoding = [Text.UTF8Encoding]::new() } catch {}  # so the ✓ renders on Win 10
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
    $cfgs = @(Get-NetIPConfiguration | Where-Object { $_.IPv4DefaultGateway -and $_.IPv4Address })
    # Prefer a home-network adapter (private range) over a VPN / virtual one.
    $priv = $cfgs | Where-Object { $_.IPv4Address.IPAddress -match '^(10\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.)' } | Select-Object -First 1
    $cfg = if ($priv) { $priv } else { $cfgs | Select-Object -First 1 }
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

  # Automatic sign-in needs OpenSSH >= 8.4 (for SSH_ASKPASS_REQUIRE). Older
  # Windows ignores it and would sit on a password prompt, so stop with advice.
  try { $sshVer = (& ssh -V 2>&1) -join '' } catch { $sshVer = '' }
  if ($sshVer -match 'OpenSSH[_ ](?:for_Windows_)?(\d+)\.(\d+)') {
    if ([int]$Matches[1] -lt 8 -or ([int]$Matches[1] -eq 8 -and [int]$Matches[2] -lt 4)) {
      Bad "Your Windows SSH is too old to sign in automatically."
      Line "  Update Windows (Settings > Windows Update), then run this again." DarkGray
      return
    }
  }

  # Windows OpenSSH launches SSH_ASKPASS with CreateProcess, which won't run a
  # .cmd/.bat — it must be a real .exe. Build a tiny one with the in-box C#
  # compiler (ships with every Win10/11); fall back to Add-Type if the path moves.
  $askpass = Join-Path $work "askpass.exe"
  $csSrc = "public class A{public static void Main(){System.Console.Out.Write(""$DevPass\n"");}}"
  $src = Join-Path $work "ap.cs"
  Set-Content -Path $src -Value $csSrc -Encoding ASCII
  $csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
  if (-not (Test-Path $csc)) { $csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework\v4.0.30319\csc.exe' }
  if (Test-Path $csc) { & $csc /nologo /target:exe "/out:$askpass" "$src" 2>$null | Out-Null }
  if (-not (Test-Path $askpass)) {
    try { Add-Type -OutputType ConsoleApplication -OutputAssembly $askpass -TypeDefinition $csSrc } catch {}
  }
  if (-not (Test-Path $askpass)) {
    Bad "Couldn't set up the secure sign-in helper on this PC."
    Line "  Update Windows and try again, or ask for help." DarkGray
    return
  }

  $env:SSH_ASKPASS = $askpass
  $env:SSH_ASKPASS_REQUIRE = "force"
  $env:DISPLAY = "localhost:0"

  $color = "color"
  $remote = "bash -s -- $ACTION $color"
  $sshArgs = @(
    "-o", "StrictHostKeyChecking=accept-new",
    "-o", "UserKnownHostsFile=$([IO.Path]::Combine($work,'known'))",
    "-o", "PubkeyAuthentication=no",
    "-o", "NumberOfPasswordPrompts=1",
    "-o", "ConnectTimeout=10",
    "$DevUser@$ip", $remote
  )
  $p = Start-Process -FilePath "ssh" -ArgumentList $sshArgs -RedirectStandardInput $engine -NoNewWindow -Wait -PassThru
  if ($p.ExitCode -ne 0) {
    Bad "The setup didn't finish."
    Line "  If there's a message just above, that explains why. It is always safe to run this again." DarkGray
    return
  }
} finally {
  Remove-Item -Recurse -Force $work -ErrorAction SilentlyContinue
  Remove-Item Env:\SSH_ASKPASS, Env:\SSH_ASKPASS_REQUIRE, Env:\DISPLAY -ErrorAction SilentlyContinue
}

if ($ACTION -eq "install") {
  Head "Done"
  Good "Autodarts is on. Your Omni is ready to play."
  Write-Host ""
  Write-Host "  Switch app any time     " -NoNewline; Write-Host "http://$ip`:8080" -ForegroundColor Cyan
  Write-Host "  Finish Autodarts setup  " -NoNewline; Write-Host "http://$ip`:3180" -ForegroundColor Cyan
  Write-Host ""
  Line "  Bookmark the switch page. That one link lets anyone in the house flip" DarkGray
  Line "  between Autodarts and DartCounter - no computer needed." DarkGray
  Line "" DarkGray
  Line "  Heads up: this address can change when your router restarts. To keep it" DarkGray
  Line "  the same, reserve your Omni's address in your router (look for ""DHCP" DarkGray
  Line "  reservation""). If a link ever stops working, just run this again and" DarkGray
  Line "  it'll find your Omni's new address." DarkGray
} else {
  Head "Done"
  Good "Your Omni is back to normal. DartCounter is on, and updates are re-enabled."
}

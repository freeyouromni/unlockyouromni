#!/usr/bin/env bash
#
# Free Your Omni — device engine.
#
# This runs ON the Omni, as the device user, driven over SSH by the installer on
# the person's own computer. It is never fetched or run on its own.
#
#   omni-apply.sh install  [color|nocolor]   set up Autodarts + the switch
#   omni-apply.sh restore  [color|nocolor]   put the Omni back to stock
#   omni-apply.sh status   [color|nocolor]   print one STATE line
#
# Two scorers want the one camera, so only ever one runs:
#   DartCounter  — the stock app, a PM2 process (OmniScoringServer)
#   Autodarts    — a user systemd service (autodarts)
# A tiny on-device web page (the switch) flips between them with no computer.

set -u

ACTION="${1:-status}"
[ "${2:-}" = "color" ] && COLOR=1 || COLOR=0

SWITCH_PORT=8080
APP="OmniScoringServer"                         # the stock DartCounter PM2 app

USER_NAME="$(id -un)"
USER_HOME="$(eval echo "~${USER_NAME}")"
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"

NODE="$(command -v node || echo /usr/bin/node)"
PM2="$(command -v pm2 || echo /usr/local/bin/pm2)"

SHARE="${USER_HOME}/.local/share/freeyouromni"  # the switch app lives here
UNITS="${USER_HOME}/.config/systemd/user"
AD_BIN="${USER_HOME}/.local/share/autodarts/autodarts"
AD_DROPIN="${UNITS}/autodarts.service.d"
AVAHI="/etc/avahi/services/freeyouromni.service"

# ── pretty output ───────────────────────────────────────────────────────────
if [ "$COLOR" = 1 ]; then
  BOLD=$'\033[1m'; DIM=$'\033[2m'; GREEN=$'\033[32m'; YEL=$'\033[33m'; RED=$'\033[31m'; OFF=$'\033[0m'
else
  BOLD=''; DIM=''; GREEN=''; YEL=''; RED=''; OFF=''
fi
step() { printf '\n%s\n' "${BOLD}› $*${OFF}"; }
ok()   { printf '%s\n' "  ${GREEN}✓${OFF} $*"; }
warn() { printf '%s\n' "  ${YEL}!${OFF} $*"; }
die()  { printf '%s\n' "  ${RED}✗ $*${OFF}" >&2; exit 1; }

# ── health probes ───────────────────────────────────────────────────────────
dartcounter_up() { curl -fsS -m 3 -o /dev/null "http://127.0.0.1:8070/status" 2>/dev/null; }
autodarts_up()   { curl -fsS -m 3 -o /dev/null "http://127.0.0.1:3180/"       2>/dev/null; }

# Wait up to N seconds (default 15) for a probe to start answering.
wait_for() { _n="${2:-15}"; while [ "$_n" -gt 0 ]; do "$1" && return 0; sleep 1; _n=$((_n - 1)); done; return 1; }

# ── scorer control (exactly one at a time) ──────────────────────────────────
to_dartcounter() {
  systemctl --user disable --now autodarts >/dev/null 2>&1 || true
  "$PM2" start "$APP"  >/dev/null 2>&1 || "$PM2" restart "$APP" >/dev/null 2>&1 || true
  "$PM2" save          >/dev/null 2>&1 || true
}
to_autodarts() {
  "$PM2" stop "$APP" >/dev/null 2>&1 || true
  "$PM2" save        >/dev/null 2>&1 || true
  systemctl --user enable --now autodarts >/dev/null 2>&1 || true
}

# ── firmware updates (Mender OTA + remote management) ────────────────────────
# Paused so a Target update can't remove access or re-lock from afar. Fully
# reversible: restore turns them back on.
pause_updates()  { sudo -n systemctl disable --now mender-client mender-connect >/dev/null 2>&1 || true; }
resume_updates() { sudo -n systemctl enable  --now mender-client mender-connect >/dev/null 2>&1 || true; }

# ── keep Autodarts alive no matter what ─────────────────────────────────────
# A drop-in (survives an Autodarts reinstall) removes the restart-storm limit,
# so the board always keeps retrying instead of giving up.
harden_autodarts() {
  mkdir -p "$AD_DROPIN"
  cat > "${AD_DROPIN}/freeyouromni.conf" <<'CONF'
[Unit]
StartLimitIntervalSec=0

[Service]
Restart=always
RestartSec=5
CONF
  systemctl --user daemon-reload >/dev/null 2>&1 || true
}
unharden_autodarts() { rm -rf "$AD_DROPIN"; systemctl --user daemon-reload >/dev/null 2>&1 || true; }

report_state() {
  local dc=no ad=no sw=no up=on
  dartcounter_up && dc=yes
  autodarts_up && ad=yes
  [ -f "${UNITS}/freeyouromni-switch.service" ] && sw=yes
  systemctl is-enabled mender-client >/dev/null 2>&1 || up=off
  printf 'STATE dartcounter=%s autodarts=%s switch=%s updates=%s\n' "$dc" "$ad" "$sw" "$up"
}

# ── the switch: an on-device web page to flip scorers ────────────────────────
install_switch() {
  mkdir -p "$SHARE" "$UNITS"
  write_switch_page
  write_switch_server
  cat > "${UNITS}/freeyouromni-switch.service" <<UNIT
[Unit]
Description=Free Your Omni switch
After=network.target

[Service]
Type=simple
Environment=SWITCH_PORT=${SWITCH_PORT}
Environment=PM2_BIN=${PM2}
Environment=PM2_HOME=${USER_HOME}/.pm2
ExecStart=${NODE} ${SHARE}/switch.js
Restart=always
RestartSec=3

[Install]
WantedBy=default.target
UNIT
  systemctl --user daemon-reload >/dev/null 2>&1 || true
  systemctl --user enable freeyouromni-switch >/dev/null 2>&1 || true
  systemctl --user restart freeyouromni-switch >/dev/null 2>&1 || true
}
remove_switch() {
  systemctl --user disable --now freeyouromni-switch >/dev/null 2>&1 || true
  rm -f "${SHARE}/switch.js" "${SHARE}/switch.html" "${UNITS}/freeyouromni-switch.service"
  rmdir "$SHARE" >/dev/null 2>&1 || true
  systemctl --user daemon-reload >/dev/null 2>&1 || true
}

write_switch_server() {
  cat > "${SHARE}/switch.js" <<'SERVER'
'use strict';
// Free Your Omni switch — Node built-ins only, no dependencies.
const http = require('http');
const fs = require('fs');
const path = require('path');
const { execFile } = require('child_process');

const PORT = Number(process.env.SWITCH_PORT) || 8080;
const PM2 = process.env.PM2_BIN || 'pm2';
const APP = 'OmniScoringServer';
let busy = false;

const run = (cmd, args) =>
  new Promise((resolve) => execFile(cmd, args, { timeout: 20000 }, (err) => resolve(!err)));

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const waitUp = async (port, path_, tries) => {
  for (let i = 0; i < tries; i++) { if (await probe(port, path_)) return true; await sleep(1000); }
  return false;
};

const probe = (port, path_) =>
  new Promise((resolve) => {
    const req = http.get({ host: '127.0.0.1', port, path: path_, timeout: 2500 }, (res) => {
      res.resume();
      resolve(res.statusCode > 0 && res.statusCode < 500);
    });
    req.on('error', () => resolve(false));
    req.on('timeout', () => { req.destroy(); resolve(false); });
  });

async function state() {
  const [dc, ad] = await Promise.all([probe(8070, '/status'), probe(3180, '/')]);
  return { mode: ad ? 'autodarts' : dc ? 'dartcounter' : 'none', dartcounter: dc, autodarts: ad, busy };
}
async function toDartcounter() {
  await run('systemctl', ['--user', 'disable', '--now', 'autodarts']);
  await run(PM2, ['start', APP]);
  await run(PM2, ['restart', APP]);
  await run(PM2, ['save']);
  await waitUp(8070, '/status', 20);
}
async function toAutodarts() {
  await run(PM2, ['stop', APP]);
  await run(PM2, ['save']);
  await run('systemctl', ['--user', 'enable', '--now', 'autodarts']);
  // Make sure it really started. If not, put DartCounter back so the board is
  // never left with no scorer, and tell the page what happened.
  if (await waitUp(3180, '/', 25)) return;
  await toDartcounter();
  throw new Error('Autodarts could not start — DartCounter is still running. Give it a moment and try again.');
}

function sendJSON(res, code, obj) {
  res.writeHead(code, { 'content-type': 'application/json', 'cache-control': 'no-store', 'access-control-allow-origin': '*' });
  res.end(JSON.stringify(obj));
}

function page() {
  try { return fs.readFileSync(path.join(__dirname, 'switch.html'), 'utf8'); }
  catch (e) { return '<!doctype html><title>Free Your Omni</title><p>Loading…</p>'; }
}

http.createServer(async (req, res) => {
  try {
    if (req.method === 'GET' && (req.url === '/' || req.url.startsWith('/?'))) {
      res.writeHead(200, { 'content-type': 'text/html; charset=utf-8', 'cache-control': 'no-store' });
      return res.end(page());
    }
    if (req.method === 'GET' && req.url === '/api/state') return sendJSON(res, 200, await state());
    if (req.method === 'POST' && (req.url === '/api/use/dartcounter' || req.url === '/api/use/autodarts')) {
      if (busy) return sendJSON(res, 409, { error: 'busy' });
      busy = true;
      try {
        if (req.url.endsWith('autodarts')) await toAutodarts(); else await toDartcounter();
      } finally { busy = false; }
      return sendJSON(res, 200, await state());
    }
    sendJSON(res, 404, { error: 'not found' });
  } catch (e) {
    sendJSON(res, 500, { error: String((e && e.message) || e) });
  }
}).listen(PORT, '0.0.0.0', () => console.log('freeyouromni switch on :' + PORT));
SERVER
}

write_switch_page() {
  cat > "${SHARE}/switch.html" <<'PAGE'
<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Free Your Omni</title>
<style>
  @font-face { font-family:"Host Grotesk"; src:url("https://freeyouromni.com/fonts/host-grotesk.woff2") format("woff2"); font-weight:300 800; font-display:swap; }
  @font-face { font-family:"Geist"; src:url("https://freeyouromni.com/fonts/geist.woff2") format("woff2"); font-weight:100 900; font-display:swap; }
  :root {
    color-scheme: light dark;
    --page:   light-dark(#fff, #070716);
    --text:   light-dark(#070716, #eef0fa);
    --muted:  light-dark(#4f5370, #a9adc9);
    --line:   light-dark(#e3e5f0, #272945);
    --wash:   light-dark(#f5f6fc, #12132a);
    --raised: light-dark(#fff, #1a1b34);
    --accent: light-dark(#1738e6, #93a5ff);
    --cobalt: #1738e6;
    --coral:  #f9666a;
    --display: "Host Grotesk", system-ui, sans-serif;
    --sans: "Geist", system-ui, sans-serif;
    --out: cubic-bezier(0.19, 1, 0.22, 1);
  }
  * { box-sizing: border-box; }
  body { margin:0; min-height:100dvh; display:grid; place-items:center; padding:24px;
         background:var(--page); color:var(--muted);
         font:400 16px/1.5 var(--sans); -webkit-font-smoothing:antialiased; }
  main { width:100%; max-width:400px; }
  .brand { display:flex; align-items:center; gap:10px; margin-bottom:22px; }
  .brand svg { width:30px; height:30px; flex:none; }
  .brand svg .ring { fill:var(--text); }
  .brand svg .key { fill:var(--coral); }
  .brand b { font:600 18px/1 var(--display); color:var(--text); letter-spacing:-0.01em; }
  h1 { font:600 24px/1.25 var(--display); color:var(--text); letter-spacing:-0.02em; margin:0 0 6px; }
  p.sub { margin:0 0 22px; font-size:14.5px; }
  .now { display:flex; align-items:center; gap:10px; margin-bottom:18px; padding:11px 14px;
         border:1px solid var(--line); border-radius:12px; background:var(--wash); font-size:14px; }
  .dot { width:9px; height:9px; border-radius:50%; background:var(--muted); flex:none; transition:background .3s; }
  .dot.live { background:#35c66b; box-shadow:0 0 0 4px rgba(53,198,107,.16); }
  .now b { color:var(--text); font-weight:600; }
  .grid { display:grid; gap:12px; }
  .card { appearance:none; width:100%; cursor:pointer; text-align:left; display:flex; align-items:center; gap:14px;
          padding:16px; border:1px solid var(--line); border-radius:16px; background:var(--raised); color:var(--text);
          font:inherit; transition:border-color .15s var(--out), transform .08s var(--out); }
  .card:hover { border-color:color-mix(in oklab, var(--accent) 50%, var(--line)); }
  .card:active { transform:scale(.99); }
  .card[aria-current="true"] { border-color:var(--cobalt); box-shadow:inset 0 0 0 1px var(--cobalt); }
  .card:disabled { opacity:.6; cursor:default; }
  .mark { width:40px; height:40px; border-radius:11px; flex:none; overflow:hidden; display:grid; place-items:center; }
  .mark.ad { background:#fff; }
  .mark svg { display:block; }
  .mark.dc svg { width:40px; height:40px; }
  .mark.ad svg { width:28px; height:28px; }
  .txt { display:flex; flex-direction:column; gap:2px; }
  .txt b { font-weight:600; font-size:15.5px; }
  .txt span { color:var(--muted); font-size:13px; }
  .tick { margin-left:auto; width:20px; height:20px; flex:none; color:var(--cobalt); opacity:0; transition:opacity .15s; }
  .card[aria-current="true"] .tick { opacity:1; }
  .err { margin-top:14px; min-height:18px; color:var(--coral); font-size:13px; }
  footer { margin-top:22px; text-align:center; font-size:12px; color:var(--muted); }
</style>
</head>
<body>
<main>
  <div class="brand">
    <svg viewBox="4 -6 192 192" aria-hidden="true">
      <path class="ring" d="M39.64 169.43A92 92 0 1 1 160.36 169.43L141.99 148.3A64 64 0 1 0 58.01 148.3Z"></path>
      <path class="key" d="M88.5 116.2A25 25 0 1 1 111.5 116.2L124 169.5H76Z"></path>
    </svg>
    <b>Free Your Omni</b>
  </div>
  <h1>Pick your scorer</h1>
  <p class="sub">Choose the app that scores your darts. Switching takes a few seconds.</p>
  <div class="now"><span class="dot" id="dot"></span><span>Now running: <b id="mode">checking…</b></span></div>
  <div class="grid">
    <button class="card" id="dartcounter" onclick="use('dartcounter')">
      <span class="mark dc"><svg viewBox="0 0 512 512" aria-hidden="true"><path fill="#ff5a36" d="M0 0h512v512H0z"/><g fill="#18211c" transform="translate(-8 38)"><path d="M129 76H265C333 76 391 124 404 188L345 199Q336 201 333 208V228Q336 235 345 237L404 247C391 311 333 359 265 359H129Q125 359 125 355V80Q125 76 129 76Z"/><circle cx="265" cy="217.5" r="69" fill="#ff5a36"/><path d="M264 215 334 207.5V227.5L264 220Q261 217.5 264 215Z"/></g></svg></span>
      <span class="txt"><b>DartCounter</b><span>The app it came with</span></span>
      <svg class="tick" viewBox="0 0 20 20" fill="none" aria-hidden="true"><path d="M4 10.5 8.5 15 16 5.5" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/></svg>
    </button>
    <button class="card" id="autodarts" onclick="use('autodarts')">
      <span class="mark ad"><svg viewBox="0 0 512 512" aria-hidden="true"><defs><linearGradient id="ad" x1="0" y1="347" x2="400" y2="0" gradientUnits="userSpaceOnUse"><stop stop-color="#0075C9"/><stop offset="0.4" stop-color="#00B8F0"/><stop offset="0.8" stop-color="#28E685"/></linearGradient></defs><g transform="translate(66.56 92.07) scale(0.94484)"><path fill="url(#ad)" d="M150.952 235.572C157.442 229.082 184.368 228.487 199.833 228.714C209.372 228.855 241.012 229.759 246.827 235.572H246.832V235.6L247.086 235.854L338.501 345.278C339.064 345.928 338.587 346.913 337.738 346.913H277.905C277.596 346.913 277.309 346.772 277.114 346.545L203.732 256.711C203.45 256.457 201.441 255.58 198.199 255.58C194.956 255.58 192.954 256.457 192.613 256.766L121.687 346.518C121.487 346.772 121.205 346.913 120.897 346.913H62.558C61.7135 346.913 61.232 345.928 61.7679 345.278L150.952 235.572ZM260.679 0.75989C260.961 -0.0575191 262.064 -0.144288 262.487 0.591921L292.406 52.4083C292.546 52.6626 292.574 52.9707 292.46 53.2521L251.341 161.719C251.287 162.114 251.541 164.263 253.149 167.083C254.756 169.903 256.51 171.203 256.959 171.344L370.162 187.881C370.476 187.913 370.758 188.109 370.899 188.363L400.082 238.886C400.51 239.617 399.914 240.521 399.07 240.38L259.477 217.995C250.615 215.597 236.617 192.591 229.081 179.074C224.435 170.738 209.442 143.002 211.513 134.982L211.623 134.652L260.679 0.75989ZM137.721 0.505007C138.149 -0.230797 139.22 -0.144249 139.529 0.645632L189.938 132.731C192.309 141.592 179.355 165.216 171.424 178.511C166.542 186.721 149.951 213.636 141.992 215.79V215.765L141.651 215.852L1.18103 240.32C0.331408 240.461 -0.285614 239.562 0.136108 238.826L30.056 187.01C30.1967 186.756 30.4508 186.583 30.7592 186.528L145.235 167.901C145.571 167.786 147.325 166.488 148.959 163.668C150.594 160.848 150.821 158.671 150.735 158.222L108.484 51.9044C108.37 51.623 108.397 51.2819 108.537 51.0275L137.721 0.505007ZM141.992 215.792H141.987C141.988 215.792 141.99 215.791 141.992 215.79V215.792ZM211.513 134.982L211.51 134.993V134.94L211.526 134.934C211.521 134.95 211.517 134.966 211.513 134.982Z"/></g></svg></span>
      <span class="txt"><b>Autodarts</b><span>Play people online, free</span></span>
      <svg class="tick" viewBox="0 0 20 20" fill="none" aria-hidden="true"><path d="M4 10.5 8.5 15 16 5.5" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/></svg>
    </button>
  </div>
  <div class="err" id="err"></div>
  <footer>Open your chosen app on your phone or computer as usual.</footer>
</main>
<script>
  const $ = (id) => document.getElementById(id);
  const names = { dartcounter: "DartCounter", autodarts: "Autodarts", none: "nothing yet" };
  let working = false;
  function paint(s) {
    $("mode").textContent = names[s.mode] || s.mode;
    $("dot").classList.toggle("live", s.mode === "dartcounter" || s.mode === "autodarts");
    for (const id of ["dartcounter", "autodarts"]) $(id).setAttribute("aria-current", String(s.mode === id));
  }
  async function refresh() { try { paint(await (await fetch("/api/state")).json()); } catch (e) {} }
  async function use(which) {
    if (working) return;
    working = true; $("err").textContent = "";
    for (const id of ["dartcounter", "autodarts"]) $(id).disabled = true;
    $("mode").textContent = "switching to " + names[which] + "…";
    try {
      const res = await fetch("/api/use/" + which, { method: "POST" });
      if (!res.ok) throw new Error("Switch failed (" + res.status + ")");
      paint(await res.json());
    } catch (e) {
      $("err").textContent = e.message + " — give it a moment and try again.";
      refresh();
    } finally {
      working = false;
      for (const id of ["dartcounter", "autodarts"]) $(id).disabled = false;
    }
  }
  refresh();
  setInterval(() => { if (!working) refresh(); }, 5000);
</script>
</body>
</html>
PAGE
}

# ── let the Omni announce itself, so later visits are instant ────────────────
announce_on()  {
  local tmp; tmp="$(mktemp)"
  cat > "$tmp" <<AVAHI
<?xml version="1.0" standalone='no'?>
<!DOCTYPE service-group SYSTEM "avahi-service.dtd">
<service-group>
  <name replace-wildcards="yes">Free Your Omni on %h</name>
  <service><type>_freeyouromni._tcp</type><port>${SWITCH_PORT}</port><txt-record>path=/</txt-record></service>
  <service><type>_http._tcp</type><port>${SWITCH_PORT}</port><txt-record>path=/</txt-record></service>
</service-group>
AVAHI
  sudo -n install -m 0644 "$tmp" "$AVAHI" 2>/dev/null; local rc=$?; rm -f "$tmp"; return $rc
}
announce_off() { sudo -n rm -f "$AVAHI" >/dev/null 2>&1 || true; }

# ── actions ─────────────────────────────────────────────────────────────────
case "$ACTION" in
  status)
    report_state
    ;;

  install)
    step "Checking the device"
    command -v curl >/dev/null 2>&1 || die "curl is missing on the device"
    [ -x "$NODE" ] || die "Node.js was not found on the device"
    ok "Device looks healthy"

    step "Installing Autodarts"
    if [ -x "$AD_BIN" ]; then
      ok "Autodarts already installed"
    elif curl -fsSL https://autodarts.sh | bash -s -- --headless; then
      ok "Autodarts installed"
    else
      die "The Autodarts installer failed"
    fi
    [ -x "$AD_BIN" ] || die "Autodarts binary missing after install"
    sudo -n loginctl enable-linger "$USER_NAME" >/dev/null 2>&1 || true
    harden_autodarts
    ok "Autodarts set to restart on its own"

    step "Installing the switch"
    install_switch
    sleep 1
    if curl -fsS -m 4 -o /dev/null "http://127.0.0.1:${SWITCH_PORT}/api/state"; then
      ok "Switch running on port ${SWITCH_PORT}"
    else
      warn "Switch did not answer yet (it may still be starting)"
    fi
    announce_on && ok "Device now announces itself on the network" || warn "Could not set up network announce (not essential)"

    step "Pausing firmware updates"
    pause_updates
    ok "Target can't change or re-lock the Omni from afar (restore turns this back on)"

    step "Turning on Autodarts"
    to_autodarts
    if wait_for autodarts_up 25; then
      ok "Autodarts is live"
    else
      warn "Autodarts didn't come up — putting DartCounter back so your board still works"
      to_dartcounter
      wait_for dartcounter_up 15 || true
      die "Autodarts could not start. Your Omni is safe and still scoring on DartCounter. It's fine to try again."
    fi
    ;;

  restore)
    step "Switching back to DartCounter"
    to_dartcounter
    if wait_for dartcounter_up 20; then
      ok "DartCounter scorer is back"
    else
      warn "DartCounter hasn't answered yet; it should come up on its own shortly"
    fi

    step "Turning firmware updates back on"
    resume_updates
    ok "Updates re-enabled"

    step "Removing Free Your Omni"
    systemctl --user disable --now autodarts >/dev/null 2>&1 || true
    unharden_autodarts
    remove_switch
    announce_off
    ok "Switch removed, Autodarts left dormant"
    ;;

  *)
    die "Unknown action: ${ACTION}"
    ;;
esac

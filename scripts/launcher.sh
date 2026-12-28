#!/bin/sh
# Free Your Omni — @@TITLE@@
# Runs on your Mac or Linux computer. It finds your Omni on the network and
# sets it up over SSH. Nothing is installed on your own computer.
#   curl -fsSL https://freeyouromni.com/@@FILE@@ | sh
#   curl -fsSL https://freeyouromni.com/@@FILE@@ | sh -s -- --host 192.168.1.50
set -u

ACTION="@@ACTION@@"
DEV_USER="targetdarts"
DEV_PASS="target_omni"

HOST=""
while [ $# -gt 0 ]; do
  case "$1" in
    --host) HOST="${2:-}"; shift 2 ;;
    --host=*) HOST="${1#--host=}"; shift ;;
    -h|--help) printf 'Usage: ... | sh -s -- [--host <ip>]\n'; exit 0 ;;
    *) shift ;;
  esac
done

if [ -t 1 ]; then
  B="$(printf '\033[1m')"; D="$(printf '\033[2m')"; G="$(printf '\033[32m')"
  Y="$(printf '\033[33m')"; R="$(printf '\033[31m')"; A="$(printf '\033[38;5;33m')"; Z="$(printf '\033[0m')"
else B=''; D=''; G=''; Y=''; R=''; A=''; Z=''; fi
say()  { printf '%s\n' "$*"; }
head_() { printf '\n%s\n' "${B}${A}$*${Z}"; }
good() { printf '%s\n' "${G}✓${Z} $*"; }
bad()  { printf '%s\n' "${R}✗ $*${Z}" >&2; }
info() { printf '%s\n' "${D}$*${Z}"; }

TMP="$(mktemp -d 2>/dev/null || echo /tmp/fyo.$$)"; mkdir -p "$TMP"
cleanup() { rm -rf "$TMP"; }
trap cleanup EXIT INT TERM

command -v curl >/dev/null 2>&1 || { bad "This needs 'curl', which is missing."; exit 1; }
command -v ssh  >/dev/null 2>&1 || { bad "This needs 'ssh', which is missing."; exit 1; }

# Is this IP an Omni we can work with? Prints a tag on match.
probe() {
  _ip="$1"
  if curl -fsS -m 2 "http://$_ip:8080/api/state" 2>/dev/null | grep -q '"mode"'; then echo "ready"; return 0; fi
  if curl -fsS -m 2 "http://$_ip:8070/version" 2>/dev/null | grep -q '"version"'; then echo "stock"; return 0; fi
  if curl -fsS -m 2 "http://$_ip:3180/" >/dev/null 2>&1; then echo "autodarts"; return 0; fi
  return 1
}

my_ip() {
  _m=""
  if command -v ip >/dev/null 2>&1; then
    _m="$(ip -4 route get 1.1.1.1 2>/dev/null | sed -n 's/.*src \([0-9.]*\).*/\1/p' | head -1)"
  fi
  if [ -z "$_m" ] && command -v route >/dev/null 2>&1 && command -v ipconfig >/dev/null 2>&1; then
    _if="$(route -n get default 2>/dev/null | sed -n 's/.*interface: *//p' | head -1)"
    [ -n "$_if" ] && _m="$(ipconfig getifaddr "$_if" 2>/dev/null)"
  fi
  if [ -z "$_m" ] && command -v hostname >/dev/null 2>&1; then
    _m="$(hostname -I 2>/dev/null | tr ' ' '\n' | grep -E '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$' | grep -v '^127\.' | head -1)"
  fi
  echo "$_m"
}

sweep() {
  _base="$1"; _self="$2"; _out="$TMP/hits"; : > "$_out"
  _i=1
  while [ "$_i" -le 254 ]; do
    _ip="$_base.$_i"
    if [ "$_ip" != "$_self" ]; then
      ( probe "$_ip" >/dev/null 2>&1 && printf '%s\n' "$_ip" >> "$_out" ) &
    fi
    _i=$((_i + 1))
    [ $((_i % 48)) -eq 0 ] && wait
  done
  wait
  sort -t. -k4 -n "$_out" 2>/dev/null | awk '!seen[$0]++'
}

find_device() {
  if [ -n "$HOST" ]; then
    if probe "$HOST" >/dev/null 2>&1; then printf '%s\n' "$HOST"; return 0
    else bad "Nothing that looks like an Omni answered at $HOST."; return 1; fi
  fi
  _self="$(my_ip)"
  if [ -z "$_self" ]; then
    bad "Could not work out your network. Re-run with --host <your Omni's IP>."; return 1
  fi
  _base="${_self%.*}"
  info "Looking for your Omni on ${_base}.0 …" >&2
  _hits="$(sweep "$_base" "$_self")"
  _n="$(printf '%s\n' "$_hits" | grep -c . 2>/dev/null)"
  if [ "${_n:-0}" -eq 0 ]; then
    bad "No Omni found on your network."
    info "Make sure it is plugged in and on the same Wi-Fi, then try again," >&2
    info "or re-run with --host <your Omni's IP>." >&2
    return 1
  fi
  if [ "${_n:-0}" -gt 1 ]; then
    bad "Found more than one Omni:"
    printf '%s\n' "$_hits" | while read -r h; do [ -n "$h" ] && info "   $h"; done >&2
    info "Re-run with --host <the one you want>." >&2
    return 1
  fi
  printf '%s\n' "$_hits" | head -1
}

run_remote() {
  _ip="$1"
  printf '#!/bin/sh\necho "%s"\n' "$DEV_PASS" > "$TMP/askpass"
  chmod +x "$TMP/askpass"
  _color=nocolor; [ -t 1 ] && _color=color
  SSH_ASKPASS="$TMP/askpass" SSH_ASKPASS_REQUIRE=force DISPLAY="${DISPLAY:-:0}" \
  ssh -o StrictHostKeyChecking=accept-new \
      -o UserKnownHostsFile="$TMP/known" \
      -o PubkeyAuthentication=no \
      -o NumberOfPasswordPrompts=1 \
      -o ConnectTimeout=10 \
      "$DEV_USER@$_ip" "bash -s -- $ACTION $_color" \
      < "$TMP/engine.sh"
}

ENGINE_B64="@@ENGINE_B64@@"

main() {
  printf '%s\n' "${B}${A}Free Your Omni${Z} ${D}· @@TITLE@@${Z}"
  printf '%s' "$ENGINE_B64" | base64 -d > "$TMP/engine.sh" 2>/dev/null || {
    bad "Could not unpack the installer."; exit 1; }

  head_ "Finding your Omni"
  IP="$(find_device)" || exit 1
  good "Found your Omni at ${B}$IP${Z}"

  head_ "Connecting"
  if ! run_remote "$IP"; then
    bad "The setup didn't finish."
    info "If there's a message just above, that explains why. It is always safe to run this again."
    exit 1
  fi

  if [ "$ACTION" = install ]; then
    head_ "Done"
    good "Autodarts is on. Your Omni is ready to play."
    say  ""
    say  "  ${B}Switch app any time${Z}     ${A}http://$IP:8080${Z}"
    say  "  ${B}Finish Autodarts setup${Z}  ${A}http://$IP:3180${Z}"
    say  ""
    info "  Bookmark the switch page. That one link lets anyone in the house flip"
    info "  between Autodarts and DartCounter — no computer needed."
    info ""
    info "  Heads up: this address can change when your router restarts. To keep it"
    info "  the same, reserve your Omni's address in your router (look for \"DHCP"
    info "  reservation\"). If a link ever stops working, just run this again and"
    info "  it'll find your Omni's new address."
  else
    head_ "Done"
    good "Your Omni is back to normal. DartCounter is on, and updates are re-enabled."
  fi
}
main

#!/usr/bin/env bash
# Assembles the four public installer files from the one device engine and the
# two launcher templates. Run this after editing anything in scripts/.
#   scripts/build-installers.sh
set -euo pipefail

cd "$(dirname "$0")/.."
ENGINE="scripts/omni-apply.sh"
B64="$(base64 < "$ENGINE" | tr -d '\n')"

emit() { # <template> <action> <title> <outfile>
  B64="$B64" python3 - "$1" "$2" "$3" "public/$4" "$4" <<'PY'
import os, sys
tmpl, action, title, out, fname = sys.argv[1:6]
s = open(tmpl).read()
s = s.replace("@@ACTION@@", action).replace("@@TITLE@@", title)
s = s.replace("@@FILE@@", fname).replace("@@ENGINE_B64@@", os.environ["B64"])
open(out, "w").write(s)
PY
  chmod +x "public/$4"
  echo "  wrote public/$4"
}

emit scripts/launcher.sh  install Unlock go.sh
emit scripts/launcher.sh  restore Undo   undo.sh
emit scripts/launcher.ps1 install Unlock go.ps1
emit scripts/launcher.ps1 restore Undo   undo.ps1
echo "done."

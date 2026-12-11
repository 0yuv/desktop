#!/usr/bin/env bash
# Validate the desktop repo without building the system: evaluate the flake and
# lint the shell scripts that are actually shell (not the python-in-shebang ones).
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

echo "== flake evaluation"
nix flake check --no-build

echo "== shell scripts"
status=0
shopt -s nullglob
for f in scripts/*.sh; do
  first="$(head -1 "$f")"
  case "$first" in
    '#!'*bash* | '#!'*'/sh'*) shellcheck -S error "$f" || status=1 ;;
    *) echo "skip (not shell): $f" ;;
  esac
done
echo "== done (status $status)"
exit "$status"

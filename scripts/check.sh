#!/usr/bin/env bash
# Validate the desktop repo without building the system: evaluate the flake and
# lint the shell scripts that are actually shell (not the python-in-shebang ones).
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

echo "== flake evaluation"
nix flake check --no-build

echo "== shell scripts"
status=0
if ! command -v shellcheck >/dev/null 2>&1; then
  echo "shellcheck not installed locally; CI installs and runs it"
  shopt -s nullglob
  for f in scripts/*.sh; do
    first="$(head -1 "$f")"
    case "$first" in
      '#!'*bash* | '#!'*'/sh'*) bash -n "$f" || status=1 ;;
    esac
  done
  shellcheck_done=1
fi
shopt -s nullglob
for f in scripts/*.sh; do
  [ "${shellcheck_done:-0}" = "1" ] && break
  first="$(head -1 "$f")"
  case "$first" in
    '#!'*bash* | '#!'*'/sh'*) shellcheck -S error "$f" || status=1 ;;
    *) echo "skip (not shell): $f" ;;
  esac
done
echo "== python scripts"
python3 -m py_compile scripts/*.py
if [ -d tests ]; then
  python3 -m unittest discover -s tests -q || status=1
fi
echo "== done (status $status)"
exit "$status"

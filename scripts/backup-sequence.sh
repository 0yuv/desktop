#!/usr/bin/env bash
# Daily backup sequence: snapshot configs, commit/push the repos that have
# remotes. Never touches ~/syncthing or ~/dev/commits (standing user rules).
set -uo pipefail

export PATH="$HOME/.nix-profile/bin:/run/current-system/sw/bin:/usr/bin:/bin"
LOG_DIR="$HOME/.local/share/backup-sequence"
LOG="$LOG_DIR/last-run.log"
mkdir -p "$LOG_DIR"

ts() { date '+%Y-%m-%d %H:%M:%S'; }

fail() {
  local reason="$1"
  echo "[$(ts)] FAIL: $reason" >> "$LOG"
  notify-send -u critical "backup failed" "$reason" 2>/dev/null || true
  exit 1
}

echo "=== $(ts) backup-sequence ===" >> "$LOG"

# 0. Mirror Command Code sessions to local Markdown so transcripts never live
#    only inside the vendor directory. Incremental; failures never block backup.
python3 "$HOME/dev/portfolio/scripts/export-sessions.py" >> "$LOG" 2>&1 || true

# 1. Local snapshot (no sudo; excludes vault plaintext / live secrets).
"$HOME/dev/sysbackup/backup.sh" >> "$LOG" 2>&1 || fail "snapshot (backup.sh)"

# 2. Commit + push a repo if it is dirty or ahead of its upstream.
#    `git add -A` is safe here because PII and secrets are gitignored.
commit_push() {
  local repo="$1"
  local name
  name="$(basename "$repo")"
  [ -d "$repo/.git" ] || return 0

  if [ -n "$(git -C "$repo" status --porcelain 2>/dev/null)" ]; then
    git -C "$repo" add -A >> "$LOG" 2>&1 || { echo "[$(ts)] add failed: $name" >> "$LOG"; return 1; }
    git -C "$repo" commit -m "Auto-backup: $(ts)" >> "$LOG" 2>&1 \
      || { echo "[$(ts)] commit failed: $name" >> "$LOG"; return 1; }
  fi

  if git -C "$repo" rev-parse --abbrev-ref '@{u}' >/dev/null 2>&1; then
    if [ -n "$(git -C "$repo" log '@{u}..' --oneline 2>/dev/null)" ]; then
      git -C "$repo" push >> "$LOG" 2>&1 \
        || { echo "[$(ts)] push failed: $name" >> "$LOG"; return 1; }
    fi
  elif git -C "$repo" remote get-url origin >/dev/null 2>&1; then
    git -C "$repo" push -u origin "$(git -C "$repo" branch --show-current)" >> "$LOG" 2>&1 \
      || { echo "[$(ts)] push -u failed: $name" >> "$LOG"; return 1; }
  fi
}

commit_push "$HOME/.config/home-manager" || fail "git: home-manager"
commit_push "$HOME/dev/sysbackup" || fail "git: sysbackup"

# Repos the backup may commit and push. Everything else is left alone, so a repo
# bound to a live domain (a real site URL) is never pushed by a scheduled run;
# those ship only on an explicit, named go-ahead.
push_allow=(
  "$HOME/dev/portfolio"
  "$HOME/dev/yore"
  "$HOME/dev/yana"
)
for repo in "${push_allow[@]}"; do
  [ -d "$repo/.git" ] || continue
  commit_push "$repo" || fail "git: $(basename "$repo")"
done

echo "[$(ts)] OK" >> "$LOG"

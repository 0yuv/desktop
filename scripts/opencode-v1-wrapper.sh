#!/usr/bin/env bash
export OPENCODE_DB="$HOME/.opencode-v1/recovery-20260925-session-repair/opencode-rebuilt-v8.db"
exec $HOME/.opencode-v1/node_modules/.bin/opencode "$@"

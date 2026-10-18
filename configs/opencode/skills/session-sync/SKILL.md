---
name: session-sync
description: Reconcile a session with ground-truth state before acting, so the AI is never surprised by external changes (manual edits or other forked sessions). Use at session start and before any action touching shared state after a gap.
---

# session-sync

## When to use
- At the start of a session, after a compaction / fork / resume, or before acting on shared state
  (home docs, /tmp/configuration.nix, system config, running services) when the session may be stale.
- Pairs with memory.md rule #6 (zero context loss) and ideas.md §4 (cross-session no-surprise).

## Method
1. Declare what the session currently believes the state is (its working assumptions).
2. Read the ground truth — do NOT assume the session's memory is current:
   - Home docs: memory.md, info.md, log.md, tasks.md, projects.md, ai.md, ideas.md.
   - Staged system config: /tmp/configuration.nix (and /etc/nixos/configuration.nix if reachable).
   - System state: `swapon --show`, mounts (`findmnt` / `ls /run/media`), running services
     (`systemctl --user status` / `systemctl status`), relevant `git status`.
3. Diff belief vs ground truth; list deltas explicitly (added / changed / removed / unexpected).
4. Report the deltas concisely and flag anything that changes the planned action.
5. Proceed only after the deltas are accounted for. Do not silently overwrite state another
   session or the user just changed.

## Output shape
- Believed: <summary>
- Ground truth: <summary>
- Deltas: + added / ~ changed / - removed / ! conflict
- Action impact: <what changes because of the deltas>

## Rules
- Read-only reconnaissance; this skill never modifies state — it only reports.
- Single source of truth: record genuine changes in log.md; do not duplicate facts across docs
  (memory.md rule #5).
- This is the near-term fix for the cross-session no-surprise problem (ideas.md §4); the long-term
  cure is a shared external state store baked into the custom harness/inference service.

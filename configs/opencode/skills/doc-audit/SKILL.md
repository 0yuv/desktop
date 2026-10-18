---
name: doc-audit
description: Audit the home documentation system for alignment with observed system state and the behavioral rules (single-source-of-truth, dash separators, dated logging). Use at session start, after forks/resume, or on request — especially per memory.md rule #6 (zero context loss).
---

# doc-audit

## When to use
- At session start, after a compaction / fork / resume, or when asked to "audit the docs".
- Pairs with memory.md rule #6 (zero context loss) and ideas.md §4 (no-surprise reconciliation).

## Method (read-only)
1. Enumerate + read every home `.md` (memory.md, info.md, log.md, tasks.md, projects.md, ai.md,
   ideas.md, brain.md, and any others present — do NOT assume the list; `ls ~/`). Read every skill
   under `~/.config/opencode/skills/` and the `journal/` dir.
2. Capture live ground truth (read-only commands only): `swapon --show`, mounts (`ls /run/media`,
   `findmnt`), `lsblk`, relevant config (`/tmp/configuration.nix`), `git status` where present.
3. Check each rule in memory.md:
   - #1: markdown docs use `---------` separators; config files use `#` titles only (no separators).
   - #3 / #4: every change and manual edit has a dated log.md entry.
   - #5: no duplicated facts across docs; each fact in exactly one place (see the role list in rule #5).
     Flag orphans (files referenced nowhere / claimed as single-source but living elsewhere) and
     staleness (doc claim vs live system state).
4. Report a severity-tagged table: Finding | Severity | Location | Issue | Suggested fix.
5. Never edit — return the report; fixes are applied separately (by the user or agent).

## Output shape
- Consistent: what matches reality (no action).
- Findings: severity (substantive / minor), location, issue, suggested fix.
- Suggested next actions.

## Rules
- Read-only: never modify state. This skill only reports.
- Single source of truth: once a finding is fixed, record it in log.md; do not duplicate facts (rule #5).

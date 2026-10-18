---
name: context-extract
description: Periodically (or on demand, before compaction/fork/session-end) extract the FULL session context + memory into the home .md docs with date/time stamps, to prevent context loss and information loss. Use when the user says "extract context", "update memory", "consolidate the docs", or before a compaction/fork/resume.
---

# context-extract

## When to use
- Proactively: before a compaction, fork, or session end; or when the user asks to "update memory",
  "extract context", "consolidate the docs", or after a long session of changes.
- Pairs with memory.md rule #6 (zero context loss), rule #14 (never lose information), rule #5
  (single source of truth), and the doc-audit skill.

## Goal
Produce a self-contained snapshot of ALL current state + memory so a fresh/empty session can resume with
ZERO lost context and ZERO lost information. This is the "total context and memory extract" the user wants
run periodically ("every once in a while") for the sake of no-context-loss and no-info-loss.

## Method
1. Read every home `.md` (do NOT assume the list — `ls ~/*.md`): memory, info, log, tasks, projects,
   ideas, ai, brain, and any others. Read every skill under `~/.config/opencode/skills/` (this one,
   doc-audit, idea-refiner, session-sync).
2. Capture live ground truth (read-only): `swapon --show`, `findmnt`, `lsblk`, relevant configs
   (`/home/yuv/configuration.nix.new` after syncing from live per rule #11), `git status` where present,
   and the actual state of key configs (waybar/hypr/etc.) if recently changed.
3. Build the extraction output:
   a. A **self-contained continuation prompt** (like the one at the top of a resumed session): environment,
      persistent rules (incl. #1–#14), what was done, what's in progress, files modified, next steps. MUST
      include the date/time of extraction.
   b. **Update each doc** to reflect current truth, applying the conventions below.
4. Conventions (MANDATORY):
   - **Single source of truth (rule #5):** each fact in exactly ONE doc role. memory = rules + snapshot;
     info = static ref; log = dated history; tasks = tracker; projects = vision; ideas = proposals;
     brain = self-model; ai = orientation.
   - **Dash separators (rule #1):** markdown docs use `---------`; config files use `#` only.
   - **Dated logging (rule #3):** every change gets a `log.md` entry with FULL timestamp `YYYY-MM-DD HH:MM`.
   - **Timestamps on major info (user requirement):** every major piece of information carries when it was
     recorded — `Recorded: YYYY-MM-DD` (and `HH:MM` when moment-specific) — on tasks items, project/idea
     sections, brain observations, and memory decisions.
   - **No deletion (rule #13):** never delete files; flag-and-ask instead.
   - **No information loss (rule #14):** when replacing content, MERGE (newString keeps every fact from
     oldString); if something must be dropped/superseded, LOG the old text in log.md BEFORE replacing.
     Raw input (e.g. temp.md) is extracted/transcribed, never dropped.
   - **Root-cause / config-native (rule #12):** verify version-specific option names from manpage/source
     before changing.
5. After updating, optionally run the **doc-audit** skill to verify alignment, and record the extraction
   in `log.md`.

## Output shape
- The continuation prompt (for resuming a future empty session).
- Confirmation of which docs were updated and any findings surfaced.
- A `log.md` entry: `## YYYY-MM-DD HH:MM — context-extract run` summarizing what was captured/updated.

## Rules
- This skill UPDATES state (unlike doc-audit, which is read-only). It must still honor rule #13/#14 —
  preserve, never destroy.
- Never invent timestamps for historical facts you don't know; use the known date, and mark unknowns as
  `Recorded: YYYY-MM-DD (approx)` or leave the known date only.

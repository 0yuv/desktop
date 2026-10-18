---
name: vision-deconstruct
description: Turn a user's illustration / drawing / screenshot / mockup into precise technical descriptive words for reconstruction fidelity. Use when the user shares a visual (sketch, diagram, UI mockup, whiteboard photo) and wants it decomposed into a build-ready spec rather than prose.
---

# vision-deconstruct

## When to use
The user shares a visual artifact (hand-drawn sketch, iPad illustration, screenshot, wireframe, whiteboard
photo) and wants it turned into **precise technical descriptive words** — a reconstruction-faithful spec,
not interpretation or prose. Triggers: "deconstruct this drawing", "turn my illustration into technical
words", "spec this mockup", or any visual shared as the basis for a build.

## Method (decomposition pipeline)
1. If the active model cannot see images (text-only), do NOT guess — hand the user a prompt for a
   multimodal web AI (ChatGPT / Claude / Gemini) that encodes the axes below, have them paste the result
   back. (Confirm the model's vision capability first; sub-agents inherit the same model.)
2. Decompose the visual STRICTLY along these fixed axes and output a structured spec:
   - **Geometry / anchoring:** orientation, screen-edge anchoring, width behavior, fixed height, layer
     (above wallpaper / below windows), shape language (flat/rounded, corner radius), motion (duration +
     easing if inferable).
   - **Regions + proportions:** left→right (or top→bottom) zones; each zone's purpose + contents.
   - **Components + states:** every distinct element; each with its states (idle/hover/active/collapsed/
     expanded/empty/filled) and any label text.
   - **Interactions / transitions:** behavior on click/hover/swipe/typing; open/close semantics; animation.
   - **Styling tokens:** color palette (hex if inferable), typography hints, borders/dividers, spacing.
   - **Integration points:** what each region/component would connect to.
   - **Excluded / future:** anything in the visual that is a SEPARATE aside idea — list separately and mark
     OUT OF SCOPE.
3. Be literal and measurable. Where ambiguous, state the ambiguity rather than guessing. The goal: a
   developer could rebuild the artifact from the spec alone.
4. Reconcile with any earlier VERBAL intent the user stated — the drawing may be a rough sketch that the
   user's stated intent overrides. Record the faithful deconstruction AND the reconciled build spec; do not
   silently drop either.
5. Preserve prior data (rule #14): append to the target doc; do not overwrite existing related content.

## Output template
```
SHELL / GEOMETRY: ...
REGIONS + PROPORTIONS: ...
COMPONENTS + STATES: ...
INTERACTIONS / TRANSITIONS: ...
STYLING TOKENS: ...
INTEGRATION POINTS: ...
EXCLUDED / FUTURE: ...
```

## Rules
- Single source of truth (memory.md rule #5): do not duplicate the spec across docs; record it in the
  relevant proposal (e.g. ideas.md §) and point from elsewhere.
- Research / output only until the user says build. Confirm the deconstruction with the user before
  recording if vision was delegated to an external AI.
- After any compaction / fork / resume, re-verify against persisted docs first (memory.md rule #6).

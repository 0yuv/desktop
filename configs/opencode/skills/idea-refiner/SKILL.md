---
name: idea-refiner
description: Turn a raw, vague idea into a validated, decision-ready proposal. Use when the user shares an unpolished concept, a "we should fix X" hunch, or asks to refine/validate an idea.
---

# idea-refiner

## When to use
The user gives a rough idea (feature, fix, or process) and wants it refined, validated, and polished
— not implemented yet. Triggers: "refine this", "validate this", "polish this idea", or an unprompted
vague proposal you are asked to develop.

## Method (pipeline)
1. Capture the idea verbatim; never silently reinterpret or add scope.
2. Clarify intent, constraints, stakeholders, and success criteria — ask, don't assume.
3. Validate against reality: read the actual code/docs/system; confirm the problem exists; find what
   already exists (don't reinvent). State explicitly what you verified.
4. Distill to a one-line problem + one-line change.
5. Refine: where it should live, feasibility, tradeoffs, alternatives, risks.
6. Polish into the proposal template below.
7. Confirm understanding (concise) with the user before returning — do not implement.

## Proposal template
- Problem (validated? how) / Proposed change / Validation (evidence) / Tradeoffs & alternatives /
  Risks / Next steps / Open questions

## Rules
- Single source of truth: do not duplicate info across docs (memory.md rule #5).
- Research-only until the user says implement. Confirm before acting.
- Be thorough: after any compaction / fork / resume, re-verify against persisted docs first
  (memory.md rule #6) — never proceed on lost context.

---
name: autopilot
description: Run an idea to verified code in one pass by chaining existing skills (grilling, to-spec, implement, code-review). Use for "autopilot", "build it end to end", "handle it all". Flags set where it stops or what it adds.
argument-hint: "[--plan-only] [--ralph] [--qa] [--no-review] <idea or task>"
effort: high
---

# Autopilot

A driver, not a new method. It chains skills already installed, pushes the human checkpoint as late as it can, and stops where the flags say.

Not for a small fix (use `/tdd` or `/ralph`) or open-ended exploration (use `/grilling`).

## Flags

- `--plan-only`: stop after the plan; write no code.
- `--ralph`: after building, run `/ralph` on the finish condition.
- `--qa`: after building, run the full test, lint and typecheck suite; up to 5 rounds, stop if the same error repeats 3 times.
- `--no-review`: skip the final `/code-review`.

No flags = Frame, Plan, Build, Review.

## Phases (each finishes before the next)

1. **Frame.** Write the done predicate (falsifiable), scope, and rigor (more for one-way doors or wide blast radius). If the input is vague, run `/grilling` first (`/grill-with-docs` inside a repo). If a spec or plan already exists, reuse it and skip ahead.
2. **Plan.** Turn the thread into a spec and tickets with `/to-spec` and `/to-tickets`, or one small plan for a single-session task. `--plan-only` stops here: reply with the plan.
3. **Build.** One session: `/implement` (drives `/tdd`). Many tickets: `/implement-spec`. Parallel work needs its own worktree per ticket (see the repo's AGENTS.md).
4. **Harden** (only with flags): `--qa`, then `--ralph`.
5. **Review.** `/code-review` on the diff and fix its findings, unless `--no-review`. Then `/verification-before-completion`.
6. **Close.** Offer `/create-pr`; never merge.

## Rules

- Log one row per phase to the decision trail (`/show-me-your-work`, else `autopilot-log.tsv`, uncommitted).
- Never block on the human for reversible choices: pick, log, continue. Stop only for one-way doors, missing access or keys, or scope that grew.
- Inside URBN repos, use the urbn-harness flow from the repo's AGENTS.md instead of this chain.
- To cancel, stop it; the log shows where it was.

## Reply

Phases done, predicate state (VERIFIED / NOT VERIFIED / INCONCLUSIVE), log path, what is open.

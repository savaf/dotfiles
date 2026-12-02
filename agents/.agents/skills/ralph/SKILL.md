---
name: ralph
description: Loop on one task until a checkable finish condition passes and an independent verifier confirms it. Use for "ralph", "don't stop until X passes", or a task that must end verified, not just attempted.
argument-hint: "[--max=N] [--verify=<command>] <task>"
effort: medium
---

# Ralph

Keep working until the finish condition is true on the real artifact. A self-report never counts.

## Frame (before iteration 1)

1. State the **done predicate**: one falsifiable check, ideally a command that exits 0 (`--verify`). If none exists, write the smallest one first (a failing test, a script).
2. Capture the baseline: run it now and keep the output, so each result reads as old vs new.
3. Set the cap: `--max` iterations (default 8). Open the decision log with `/show-me-your-work` (one row per iteration) if installed; otherwise `ralph-log.tsv` in the work dir, uncommitted.

## Each iteration

1. Hypothesis: what is the smallest change that should move the predicate?
2. Make it. Run the predicate. Inspect the output yourself.
3. Verdict: `VERIFIED`, `NOT VERIFIED` or `INCONCLUSIVE`. Inconclusive is not a pass.
4. Keep the change only if it advanced the predicate; otherwise revert it.
5. Log one row: change, why, evidence (command or file:line), result.

## Stop rules

- Predicate passes: go to Verify below.
- Same failure 3 times in a row: stop and report the root problem. Do not keep looping.
- Cap reached: stop and report state and what is left.
- Needs a human decision: stop and ask. Do not guess.
- If the predicate passes too easily, suspect the check, not the code.

## Verify (once, at the end)

Spawn a fresh subagent that gets only the task, the predicate and the diff. It reruns the predicate and attacks the diff (skipped cases, weakened tests, hard-coded results). Fix what it finds and re-verify once. Run `/verification-before-completion` before claiming done.

## Reply

Verdict, iterations used, evidence, log path, what is still open.

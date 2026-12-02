---
name: ask-skill
description: Ask which skill fits the situation across the whole setup. Covers super-board, pstack and my own skills; defers Matt Pocock's flow to /ask-matt. A router; it picks and hands off, it does not do the work.
disable-model-invocation: true
effort: low
argument-hint: "What you are trying to do"
---

# Ask Skill

You don't remember every skill, so ask. Pick one skill (at most a short chain), say why, and give the command to type. Do not start the work.

Before recommending, read the chosen skill's SKILL.md. The table is for orientation only. If the skill is not installed, say so and name the closest one that is.

## Matt's flow

Anything on idea → grill → spec → tickets → implement → review → retro, bugs, triage, wayfinder or codebase design: tell the user to run `/ask-matt`. Do not restate that flow here.

## Everything else

| Situation | Skill |
|---|---|
| Whole thing hands-off, idea to PR | `/autopilot` (flags: `--plan-only`, `--ralph`, `--qa`, `--no-review`) |
| Must finish verified, loop until a check passes | `/ralph`; for long unattended runs add `/show-me-your-work` (pstack) |
| Nothing fits, large or cross-cutting | `/figure-it-out` (pstack) |
| Design several shapes before coding | `/architect` or `/arena` (pstack) |
| Parallel independent slices | `/swarm` (pstack); `/horde` for one worktree per ticket |
| Multi-model attack on a diff | `/interrogate` (pstack) |
| Review a branch for merge-readiness | `/super-review` (super-board) |
| Drain a GitHub Project board | `/super-board`; bug-bash `/super-qa`; find tickets `/super-collect` |
| Small diff that might break something | `/blast-radius` |
| Over-engineering | `/ponytail-review` |
| Open a PR / shepherd it to merge | `/create-pr`; `/steward` or `/babysit`; CI red `/fix-ci` |
| Merge conflicts | `/fix-merge-conflicts` |
| Look back at a session | `/session-retro` (or `/retro` via `/ask-matt`) |

Only a few pstack skills are installed locally; check before recommending one. Where a skill exists in several families (blast-radius, fix-merge-conflicts, tdd), prefer the copy in `~/.claude/skills`.

## Reply

The one skill, why in a sentence, the exact command, and what it will ask you. If two fit, give the main one and mention the other in a line.

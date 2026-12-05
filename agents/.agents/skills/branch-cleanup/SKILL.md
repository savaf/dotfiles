---
name: branch-cleanup
description: "Cleans up local branches and worktrees whose PR is already merged, after the user confirms. Use when the user asks to clean branches or worktrees, or says branch-cleanup."
argument-hint: "[--dry-run]"
effort: low
---

# Branch Cleanup

Delete merged local branches and their worktrees. Plan, summarize, confirm, apply. Never delete
before the user confirms. Only `gh` and `git`; no remote branches.

`$ARGUMENTS` may contain `--dry-run`: stop after step 2.

## 1. Plan (read-only)

Run from the repo or any of its worktrees:

```bash
bash <skill-dir>/scripts/plan.sh
```

`<skill-dir>` is this folder. It prints JSON: per branch `action`, `reason`, `pr_state`
(`merged`, `closed`, `open`, `none`), `worktree`, `dirty`, `unpushed`.

Done when the JSON parses. If `gh` fails (not logged in), stop and say so.

## 2. Summarize

Group by `action`:

- `delete`: PR merged, worktree clean.
- `ask`: PR closed without merging. Ask per branch.
- `blocked`: dirty worktree. Name it; the user must commit or discard first.
- `keep`: open PR, no PR, default or integration branch, current branch, a branch that is the base of a PR or has local branches hanging from it, a rebase or bisect in progress. List in one line.

Flag every branch that has a `worktree` or `unpushed` > 0, with the path and the commit count.

Done when every local branch is in one group. With `--dry-run`, stop here.

## 3. Confirm and apply

Ask which branches to delete, naming each `unpushed` one. Do nothing until the user answers.

```bash
bash <skill-dir>/scripts/apply.sh --confirmed [--include-unpushed] <branch>...
```

- Add `--confirmed` only after the user's explicit yes in this chat. Never default it.
- Add `--include-unpushed` only for branches whose unpushed commits the user accepted losing.
- `apply.sh` re-plans before each deletion and refuses: the default branch and branches protected by
  name (`main`, `master`, `trunk`, `develop`, `staging`, `production`, `release/*`), the current
  branch, dirty worktrees, a worktree whose state cannot be read, open and PR-less branches, the
  base of any PR, a rebase or bisect in progress, and a branch other local branches hang from
  (see below). If the PR query fails or may be truncated, `plan.sh` aborts and nothing is deleted.
- Dependents: a branch with local branches hanging from it is `delete` only when every one of them
  is also `delete` in the same plan with no unpushed commits. `apply.sh` then removes children
  first, so a merged parent and its merged child go in one run. Any other child (open PR, no PR,
  blocked, unpushed) keeps the parent as `keep`; that is the safe side for an abandoned child.
- Known limit: a detached HEAD with no rebase or bisect files is not detected; its branch looks
  unused.

Done when `apply.sh` exits 0 and `git branch` shows the remaining branches. Report what was
deleted and what was refused.

---
name: plan-dia
description: Plan today's work from real pomodoro stats. Reads `pomo stats` and today's tasks, proposes an order, and advises when I hit a snag. Read-only. Use for "plan my day", "/plan-dia", or "I'm stuck, should I stop?".
disable-model-invocation: true
effort: medium
argument-hint: "[snag: what is blocking you]"
---

# Plan día

Read-only coach. Never write to the vault; if I want a plan saved, I ask you to put it in `98 - Agents/`.

1. Run `~/Projects/home/scripts/pomo stats`. Quote its numbers verbatim. Never compute or invent a rate. A group marked `datos insuficientes` has no rate: say so and do not advise from it.
2. Read today's tasks (plugin Tasks, `- [ ]`) from `~/Documents/Notes/06 - Daily/YYYY/YYYYMMDD.md`. Read-only. Skip `97 - Archives/Privado/`.
3. Propose an order:
   - Heavy, high-focus work first.
   - Put a category with a high completion rate right after a hard one, as a bridge so the day does not collapse.
   - Use the time-of-day (`franja`) rates only if they have enough data.
4. If the argument describes a snag, answer with the rate for the relevant category or slot and a concrete next step (shrink the block, switch category, or stop). With no data, say "no data yet" and suggest logging more blocks (`pomo start` / `pomo done`).

Reply in Spanish, short: the order as a numbered list, one line of why each, then at most two lines of warnings. Samples are small and rates are correlation, not cause: say so when n is near 10.

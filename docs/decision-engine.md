# Decision engine (Clef-Flash in shadow mode)

Claude Code hands closed-ended decisions to a cheap model instead of spending them on the
big model. Vocabulary in [`GLOSSARY.md`](../GLOSSARY.md): Decision, Decision engine, Fail open,
Shadow mode.

- **Engine**: [Clef-Flash](https://huggingface.co/Cloudflare/clef-flash) (Cloudflare, 9B,
  Apache-2.0) through 9router: `POST /v1/systemone`, model `cf/@cf/cloudflare/clef-flash`.
- **Privacy**: prompts leave the machine, except in work sessions, which never decide. See
  [Privacy](#privacy).
- **Shadow mode**: every Decision is made and logged; none is applied yet.
- Identifiers in code and logs stay in Spanish (`motor` = engine, `ninguna` = none).
- The engine's answer is the Decision. The hook never runs `claude`.

## What gets decided

| Decision | When | Options |
|---|---|---|
| `modelo-hilo` (main-thread model) | Every user prompt | haiku / sonnet / opus / ninguna |
| `skill` | Every user prompt | 13 curated skills / ninguna |
| `modelo-skill` (skill model) | When `skill` ≠ ninguna | haiku / sonnet / opus / ninguna |
| `modelo-subagente` (subagent model) | Every `PreToolUse` on `Agent` | haiku / sonnet / opus / ninguna |
| `agent` | Every user prompt | researcher / builder / test-runner / docs-reviewer / pr-reviewer / none |

`agent` is the one Decision with English identifiers (`agent`, `none`); the others keep Spanish.

- Questions and criteria: [`claude/.claude/hooks/decisiones.json`](../claude/.claude/hooks/decisiones.json).
- Input: only the prompt text (or the agent's `description` + `prompt`), cut to 6,000 characters.
- Prompts starting with `<` (notifications, internal commands) are skipped.

## Agents and the frontmatter suggestion

The engine decides the model of a subagent; the `model:` in the agent's frontmatter only
suggests one.

- On `PreToolUse(Agent)` the hook finds the agent by `subagent_type` in `agentsDir`
  (`~/.claude/agents`) and prepends `[agent suggests model: <m>]` to the question. The log keeps
  it as `suggested`, next to `final`; `decisiones-report` prints how often the engine differed.
- While in shadow mode nothing is applied, so the frontmatter `model:` is what runs. It is also
  the fallback when the engine fails open or answers `ninguna`.
- When `modelo-subagente` starts acting (`updatedInput.model`), its answer wins over the
  frontmatter. The acting requirements below still apply first.
- `agent` only picks the subagent. It does not pick the model; `modelo-subagente` does, once the
  agent is launched.

## Pieces

| Piece | What it does |
|---|---|
| `claude/.claude/hooks/decision-shadow.mjs` | `UserPromptSubmit` and `PreToolUse(Agent)` hook; spawns a background worker and exits in ~30 ms |
| `claude/.claude/hooks/decisiones.json` | Endpoint, model, key file and variable, exclusion file, questions and criteria |
| `claude/.local/bin/decisiones-report` | Per-Decision summary of the log |
| `~/.config/9router.env` | The key (`ANTHROPIC_AUTH_TOKEN`); not in the repo |
| `~/.config/decisiones/excluir.json` | Work-session list; local, not in the repo |

## Privacy

The prompt text goes to 9router and on to Cloudflare, except in work sessions.

- A work session never decides: no network call, nothing in the log, no output.
- The check runs in the worker, before the key is read, and before any request.
- The list lives in `~/.config/decisiones/excluir.json` (path set by `excludeFile`), never in the repo.
- It takes three lists, all optional:

```json
{"paths": ["~/dir"], "gitOrgs": ["org"], "configDirs": ["~/dir"]}
```

- `paths`: the session `cwd` is under one of them (compared by path components).
- `gitOrgs`: the `origin` remote of the repo at `cwd` belongs to one of these organizations.
- `configDirs`: `transcript_path` or `CLAUDE_CONFIG_DIR` is under one of them.
- Fails closed: a missing or unreadable `excluir.json`, no `cwd`, or `git` failing inside a repo
  makes the session count as work.
- A `cwd` that is not a git repo does not match `gitOrgs`.
- The key is never printed or logged.

## Fail open

- The hook never prints anything or blocks: Claude Code carries on as if the engine did not exist.
- Without `~/.config/9router.env` or its `ANTHROPIC_AUTH_TOKEN` line, the worker exits without logging.
- If the engine fails or takes more than 15 s: `error` is logged and `final` is `null`.
- The log is `0600` (it holds prompt text).
- `DECISIONES_OFF=1` turns the hook off; `DECISIONES_WORKER=1` marks the worker so it never decides in a loop.

## Log

One JSON line per Decision in `~/.local/state/decisiones/YYYY-MM.jsonl`:

```json
{"ts":"…","session_id":"…","transcript_path":"…","decision":"skill","input":"…",
 "motor":{"choice":"code-review","confidence":0.93,"ms":322},
 "final":"code-review","applied":false,"error":null}
```

```sh
decisiones-report   # per Decision: volume, engine/error, chosen options
```

Lines logged before the fallback was removed also carry `respaldo`; the report still reads them.

## From shadow to acting

Per Decision, not global. Requirements:

- ≥ 200 real log lines for that Decision.
- ≥ 95 % accuracy of `final` on a hand-labelled sample of 50.
- Below `threshold` (`0.6` in `decisiones.json`) the engine would not act: the Decision fails open.

Acting is not implemented. Each Decision needs its own hook point (see
[`docs/claude-code.md`](claude-code.md)): `updatedInput.model` in `PreToolUse(Agent)`,
`additionalContext` in `UserPromptSubmit` for the skill, and a mod with `turn.step` for the thread.

## Measurement

84 own cases (44 model, 40 skill) on the RTX 3080; label sample reviewed on 2026-10-14. The Clef-Flash Q4 and Q8 rows were measured on the retired local engine:

| | model | skill | latency |
|---|---|---|---|
| Clef-Flash Q4 | 89 % (97 % at conf ≥ 0.6, covers 82 %) | 98 % (100 % at conf ≥ 0.6, covers 85 %) | ~90 / ~170 ms |
| Clef-Flash Q8 | same as Q4, 9.7 GB VRAM | same as Q4 | ~80 / ~160 ms |
| Haiku 5.5 | 98 % | 100 % | ~3.5 s |

Haiku 5.5 is a comparison, not part of the pipeline.

# Claude Code

## Accounts (Omarchy swap)

Omarchy manages the Claude subscriptions. The login in `~/.claude` is the primary account. Each
added account gets its own home under `~/.local/state/omarchy/agents/accounts/claude/<id>/`,
which holds its login and links settings, `CLAUDE.md`, agents, skills, hooks, themes, history
and transcripts back to `~/.claude`.

| Command | Account |
|---|---|
| `claude` | the active one in the swap |
| `ccw [args...]` | always `urbn`, whichever is active |

`ccw` is a zsh and bash function. It reads the `urbn` home from
`omarchy-agent-account-state homes claude` and runs `claude` with `CLAUDE_CONFIG_DIR` set to it.
Without Omarchy, or without an `urbn` account, it says why and does not open Claude.

### Using the swap

```sh
omarchy agent account add claude urbn              # sign in to another subscription
omarchy agent account list claude                  # accounts and their limits
omarchy agent account use claude urbn              # account for new sessions
omarchy agent account mode claude auto 95          # switch near a limit, or `manual`
omarchy agent account rename claude main Personal  # display name of the primary
```

- Running sessions keep their account. `use` only affects new ones.
- `auto` currently never switches to or from `urbn`, because Anthropic does not return its
  limits (`Claude limits unavailable`). Pick it with `ccw` or `use`.
- MCP servers live in each account's `.claude.json`. Omarchy copies them from the primary when
  an account is added. `scripts/install-claude-skills.sh` registers `context7` in `~/.claude`
  only, so an account added before that needs its own `ccw mcp add`.
- `/status` shows which account a session is on.

## 9router

`claude-9r` (`claude/.local/bin/claude-9r`, stowed into `~/.local/bin`) exports
`~/.config/9router.env` and runs `claude` against <https://9router.savaf.cloud>. In zsh, `claude`
is an alias for it when the env file exists; `command claude` skips the alias.
9router publishes Claude models with a `cc/` prefix, so the launcher sets
`ANTHROPIC_DEFAULT_{OPUS,SONNET,HAIKU,FABLE}_MODEL` to `cc/claude-*` unless already set.

The env file holds the key and is not in the repo. `scripts/bootstrap.sh` creates it as its last
step (`ensure_9router_env`, `scripts/modules/ninerouter.sh`) with mode 600:

1. Once, in Bitwarden: a Login item named `9router` with the key as its password. Only one item
   may match that name.
2. Self-hosted or EU vault, once per machine, before the first login: `bw config server <url>`.
3. Run the bootstrap in a terminal. It asks for the Bitwarden login or master password, reads the
   key and locks the vault again. `bw` comes from mise.

An existing `9router.env` is never touched. To rotate the key, delete `9router.env` **and**
`9router.key` and run the bootstrap again.

`9router.key` (mode 600, only the key) is what opencode reads with `{file:}`; the bootstrap keeps it
next to the env. It never writes through a symlink and replaces the file atomically. An empty key is
regenerated, a wrong mode is fixed to 600, and a non-empty key that differs from the env's token is
kept with a warning (no values printed). The token is extracted from the env's
`ANTHROPIC_AUTH_TOKEN=` line without sourcing the file.
If Bitwarden fails or there is no terminal, the step is skipped and the rest of the setup is done.

## Versioned config

Versioned pieces (stow package `claude/`, linked into `~/.claude/`):

- `claude/.claude/settings.json` — user settings (model, theme). Local/runtime state
  (sessions, cache, plugins, `.claude.json`) is NOT versioned; stow links per file
  (`--no-folding`), so it stays untouched.

  `"theme": "custom:omarchy"` hace que Claude Code siga al tema de Omarchy: el archivo de
  colores (`~/.claude/themes/omarchy.json`) lo regenera `omarchy-theme-set-claude` en cada
  cambio de tema, y Claude Code lo recarga en caliente. En Ubuntu/WSL y macOS ese archivo no
  existe y Claude Code cae a su tema por defecto — es el precio de compartir un único
  `settings.json`.

  > **No ejecutes `omarchy-theme-set-claude --activate`.** Ese flag escribe el `theme` con un
  > `mv` sobre `settings.json`, lo que reemplazaría el symlink de stow por un archivo real y
  > desconectaría la config del repo. La activación ya está versionada aquí.
- `claude/.claude/CLAUDE.md` — relative link to `agents/.agents/AGENTS.md` (the real file): global
  memory loaded in every session. Keep it tiny: every line costs tokens in every conversation.
- `claude/.claude/agents/*.md` — subagent definitions. User-level agents override the
  built-ins with the same `name`. See "Project-agnostic AI layer" below.
- `claude/.claude/hooks/` — guardrails and session-start context, wired from `settings.json`.
- `claude/.claude/skills/<skill>/<file>` — one relative link per file into
  `agents/.agents/skills/` (see "`~/.agents`" below), so Claude Code still finds them.
- `claude/.claude/docs/` — contracts the agents share, e.g. the review output format.

## Project-agnostic AI layer

Every project gets the same baseline, even one with no AI config of its own. Ported and
generalized from a large private frontend repo, with the project-specific parts (issue tracker,
CMS, framework) stripped out.

Three pieces, all versioned in `claude/.claude/` and linked by stow.

### Hooks

`claude/.claude/hooks/`, wired in `settings.json`. They run in every project, on every account.

| Hook | Event | What it does |
|---|---|---|
| `git-guardrails.mjs` | `PreToolUse` on `Bash` | Denies irreversible commands before they run, and commits or pushes to a protected branch |
| `guard-protected-branch.mjs` | `PreToolUse` on `Write`/`Edit` | Blocks edits to repo files on a protected branch |
| `guard-secrets.mjs` | `PreToolUse` on `Bash`/`Read`/`Grep`/`Write`/`Edit`/`MultiEdit`/`NotebookEdit`, `PostToolUse` on the write tools | Blocks reading secret files and writing live-looking API keys; warns when a key is already on disk |
| `guard-worktree-path.mjs` | `PreToolUse` on `Bash` | Denies `git worktree add\|move` whose target is outside `<repo>/.claude/worktrees/` |
| `cleanup-wt.mjs` | `SessionStart` (`startup`, `resume`) | Removes worktrees and local branches already merged into the base branch |
| `env-check.sh` | called by Claude through `Bash` | Prints `present`, `empty` or `missing` per variable, never the value |
| `load-agents-md.sh` | `SessionStart` | Injects the project's `AGENTS.md` when Claude Code would not load it |
| `decision-shadow.mjs` | `UserPromptSubmit`, `PreToolUse` on `Agent` | Logs Decisions from the local engine in shadow mode; applies nothing (see `docs/decision-engine.md`) |

`git-guardrails.mjs` splits its rules in two:

- **SAFETY**, always on. Recursive force-delete, hard reset, force-clean, force-push to
  `main`/`master`, force-push without a lease, force-delete of a branch, reflog expiry, and the
  whole-tree forms of `checkout`/`restore`. Each one destroys work with no recovery.
- **POLICY**, opt-in. Staging every file at once, skipping commit hooks, amending. These are team
  conventions, not universal safety, so they stay off unless a project asks for them.

Rules are evaluated **per shell segment** (split on newlines, `&&`, `||`, `;`, `|`), not over the
whole command string. Evaluating the whole string produces false positives: a recursive delete on
the last line of a compound command combines with a `[ -f ... ]` test inside a heredoc body and
reads as a force-delete.

The hooks also speak Cursor (`beforeShellExecution`) and Gemini (`BeforeTool`) response shapes via
`--runtime=`, so the same file can back a project's `.cursor/hooks.json`.

### opencode

`opencode/.config/opencode/` (paquete Stow `opencode`) trae un plugin y una lista de permisos. El
plugin `plugins/guardrails.js` corre en `execute.before` los mismos hooks con `--runtime=opencode`
(entrada `{ tool, input }`, salida `{ decision: "deny", reason }`) y lanza una excepción si
niegan; falla cerrado. `guard-secrets` traduce `shell`, `read`, `write`, `edit` y `patch` con
`fromOpencode`. Cubre tres garantías: shell destructivo, commit/push a ramas protegidas
(`main,master` por defecto) y secretos.

Verificado con opencode 2.4.5 y un modelo de 9router:

- `execute.before` corre también en subagentes (`agent: "general"`).
- El plugin corre antes que las `permissions`: la llamada llega al plugin aunque la regla la niegue.
- Las `permissions` dejan pasar `git push [-u|--set-upstream] origin savaf/*`, niegan force, `+`, `:`,
  `--all`, `--mirror` y `main`/`master` por nombre, y preguntan el resto de pushes. La decisión por
  rama la toma el hook (también con `git -C . push`, que las `permissions` no normalizan).
- `gh pr create *` está permitido y `gh pr merge *` negado: opencode abre PRs, pero no los fusiona.
- Los cambios de `permissions` no entran en efecto hasta reiniciar opencode.
- `bash -c '...'` pasa tanto el `deny` como el hook: solo lo cubre el contenedor.
- Un plugin local necesita un `node` en el `PATH`: `process.execPath` es el binario de opencode.

`opencode.json` (mismo paquete, escrito desde cero, sin ninguna clave dentro) trae:

- proveedor `9router` (`@opencode/ai/providers/openai-compatible`) con `baseURL` terminado en `/v1`
  (sin él responde 404). Modelos, probados el 2026-12-05:
  - `gemini/gemini-3.6-flash` (por defecto), `gemini/gemini-3.5-flash-lite`,
    `gemini/gemini-3-flash-preview` y `gemini/gemini-3.1-flash-lite-preview`: chat y `tool_calls`
    responden.
  - `gemini/gemini-3.8-flash`: el chat responde; la prueba de `tool_calls` dio 503/524
    (transitorio), así que sus herramientas no están confirmadas.
  - `cc/claude-opus-5-5`, `cc/claude-sonnet-5-5` y `cc/claude-haiku-4-5-20251001`: se mantienen,
    pero hoy dan 404 porque 9router no tiene credenciales activas para `cc/`.
  - Fuera de la lista: `gemini/gemini-4-argon` (404, retirado) y `gemini/gemma-4-31b-it`
    (devuelve `tool_calls` vacío). `cc/claude-fable-5*` dio 503, `mmf/` 502 y `oc/` 400; `ag/` no
    está publicado.
- la clave con `{file:~/.config/9router.key}`: `{file:}` sustituye el archivo **completo**, así que no
  vale `9router.env` (líneas `VAR=valor`). `9router.key` (solo la clave, modo 600) lo crea
  `ensure_9router_env` desde el mismo elemento de Bitwarden; si ya existe `9router.env` y falta la
  clave, se deriva de él sin tocar Bitwarden. `~` se expande en `{file:}`.
- `permissions` con las mismas reglas que `guardrails.permissions.json`. La **fuente** es
  `opencode.json`, que es lo que opencode lee; `guardrails.permissions.json` queda como espejo
  para quien lo copie a otro lado, y `scripts/test-opencode-config.sh` falla si difieren (se edita
  uno y se copia al otro) y el plugin, que opencode descubre solo en `plugins/` del directorio de config (listarlo en
  `plugins` falla: pide un directorio).
- tres modos que reemplazan a `build` y `plan` (desactivados) y se cambian con Shift+Tab; arranca en
  `manual-mode` (`default_agent`):
  - `manual-mode`: pregunta antes de editar, escribir o ejecutar comandos (lectura y `ls`, `cat`, `git status/diff/log` pasan).
  - `plan-mode`: solo lectura, devuelve el plan en el chat; niega `edit` y `subagent`. Reemplaza a `revisor`.
  - `auto-mode`: permite todo. Cada modo termina con las reglas globales, y como gana la última regla que
    coincide, un `allow` del modo no puede anular un `deny` global; `scripts/test-opencode-config.sh` lo comprueba.
  `opencode --agent plan-mode`, o con `--argv '["opencode","--agent","plan-mode"]'`. Sin clasificador de
  riesgo: solo reglas fijas y el plugin `guardrails` (`--auto` no los salta).
- Es el paquete Stow `opencode`: en otra máquina basta el bootstrap (`stow`) y reiniciar opencode.

Abrir un agente en un worktree desde herdr-app, sin lanzador:
`herdr-app do space.new --name <repo>-<slug> --folder <worktree> --argv '["opencode","--standalone","--prompt"]' --task "…"`.
**La `task` solo llega a opencode si `--prompt` es el último elemento del `argv`**: sin él, opencode
interpreta el texto como un directorio o comando y falla. `--standalone` evita el servicio en segundo
plano compartido (sin él respondió otro modelo, el último usado, no el de la config). Probado con
opencode 2.4.5: la respuesta se lee con `hc read`.

Los hooks salen de `~/.claude/hooks` (o de `AI_GUARD_HOOKS_DIR`); deben ser los de este repo: los
instalados antes de #106 no entienden `--runtime=opencode` y el plugin deniega todo (falla cerrado).

**Known false positive.** The hook matches text, not intent, so a heredoc that *documents* a
dangerous command is blocked the same as running one. Writing this very section through `cat`
tripped it. Use the `Write` tool for that content. A safety hook should over-block rather than
under-block, so this is not worth loosening.

Push to a protected branch is denied too: an explicit refspec (`origin main`, `HEAD:main`,
`refs/heads/main`), also through `git -C <path> push`, and a push with no refspec made from the
protected branch. `HEAD` counts as the current branch, a leading `+` counts as a force push,
and `--all`/`--mirror` are denied. With `-C` the current branch of the other repo is unknown, so
`git -C <path> push` needs an explicit feature-branch refspec.

`guard-secrets.mjs` has two rule groups, each with an id for `AI_GUARD_DISABLE`:

- `secret-read`: denies dotenv files (`.env`, `.env.local`), SSH private keys, `.npmrc`,
  `credentials*`, `*service-account*.json` and `*.pem`. `.env.example`, `.env.sample` and
  `.env.template` stay readable. Applies to `Read`, `Grep` and `Bash`.
  - `Bash`: every token of the command is checked, not only the one being read.
    `git add .env`, `ls .env` and `echo .env` are denied too (over-blocking by design).
  - `Bash` glob tokens are tested as patterns: `.e*` and `cat .env*` are denied.
    A glob needs two literal characters before its first wildcard (`.e*` is the one allowed
    two-character prefix), so `ls *`, `ls s*`, `ls .*` and `*.json` keep working. `*.pem` is denied.
    A single-character class such as `[e]` counts as a literal; `[!x]` and `[^x]` match one character.
  - `:` separates tokens, so `git show HEAD:.env` and `git show :.env` are denied.
  - `grep -r`, `grep -R`, `grep --recursive`, `rg`, `ag` and `ack` are denied when the target
    directory (the cwd if none is given) holds a secret file at its top level, like `Grep`.
    A single file or a clean subdirectory passes.
  - `Grep`: denied when `path` or `glob` names a secret file.
  - `Grep` over a directory is denied when its top level holds a secret file.
    Name the files to search, or search a subdirectory without secrets.
- `key-literal`: denies writing a key with a known prefix (Anthropic, OpenAI, AWS, GitHub, Slack,
  Google, PEM private key). The reason and the post-write warning give line numbers, never the
  value. The warning reads `notebook_path` first, then `file_path`.
  - A placeholder exempts the key only when the whole body after the prefix is markers:
    `x`, `your`, `example`, `placeholder`, `-` and `_`. A real key that merely contains one is denied.
  - A real key that ends in `xxxx` is still denied.

`env-check.sh KEY...` is how to learn whether a variable is set without reading `.env`.
It is exempt from `secret-read` and is not part of `key-literal`.
The deny reason gives the helper's full path, next to the hook.
The exemption applies only when the whole command is the helper (optionally with `bash`)
plus variable names, separated by spaces or tabs. Text before it, a pipe, chain, redirect,
newline or `${IFS}` makes it a normal command again.
A trailing `# comment` in `.env` is not part of the value, so `KEY= # note` is `empty`.

Limits: the guard stops accidental reads, not deliberate evasion. It does not catch split quotes,
variables, brace expansion, `python -c`, `source`, or the files `.netrc`, `.pgpass`,
`.git-credentials` and `.envrc`. Against those, the real protection is not keeping the secret
on the machine.

`guard-worktree-path.mjs`:

- Honours `cd X &&` and `git -C X`.
- Lets through targets it cannot resolve (`$VAR`, `$(...)`).
- Does not affect `/horde`, which creates worktrees with `herdr worktree create`.

`cleanup-wt.mjs` modes:

| Command | Effect |
|---|---|
| `cleanup-wt.mjs` | Dry run: prints the plan, changes nothing |
| `cleanup-wt.mjs --apply` | Runs the plan |
| `cleanup-wt.mjs --auto` | What `SessionStart` runs: applies only if a base branch tip moved since the last session. Messages go to stderr |
| `cleanup-wt.mjs --post-merge` | Applies every time. Use it after merging a ticket |
| `cleanup-wt.mjs --base <branch>` | Adds `<branch>` as a base, next to the default ones. Combines with the modes above |

- Base branches: `main`, `master`, each branch in `AI_GUARD_PROTECT_BRANCHES` and `--base`.
  Only those that exist locally count.
- A branch counts as merged only when its tip is an ancestor of a base and differs from the base
  tip. A fresh branch with no commits, a fast-forward merge and a squash merge are all kept.
- Never touches a base branch, the main worktree or the worktree it runs in.
- A dirty worktree on a merged branch gets a `wip: cleanup-wt autosave` commit; its worktree is
  removed and its branch kept.
- Before deleting branches it writes `<git-common-dir>/cleanup-wt/<timestamp>.tsv` with
  `branch<TAB>sha`. Restore with `git branch <branch> <sha>`.
- A branch whose worktree could not be removed is left out of the TSV and is not deleted.
- `AI_GUARD_DISABLE=cleanup-wt` turns it off, also in `--auto`.

Tests: `bash scripts/test-hooks.sh` runs every hook test (`git-guardrails`,
`guard-protected-branch`, `guard-secrets`, `guard-worktree-path`, `cleanup-wt`, `decision-shadow`) y el del plugin de opencode.
Run it after touching a rule. The repo has no CI.

### Per-project switches

Environment variables, set in a project's `.claude/settings.json` under `env`:

| Variable | Effect |
|---|---|
| `AI_GUARD_PROTECT_BRANCHES` | Comma list of branches where commits, pushes and repo edits are blocked, and which `cleanup-wt` treats as base branches (never deleted, merges counted against them). Empty (default) = off |
| `AI_GUARD_ENABLE` | Comma list of POLICY rule ids to turn on. `all` enables every one |
| `AI_GUARD_DISABLE` | Comma list of SAFETY rule ids to turn off, plus `secret-read`, `key-literal`, `worktree-path` and `cleanup-wt` |
| `AI_GUARD_WORKTREE_DIRS` | Comma list of extra directories where `git worktree add` is allowed (relative to the repo) |

The default is permissive on workflow, strict on data loss. A solo repo where committing to the
default branch is normal (this one) needs no config. A shared repo with a PR workflow sets
`"AI_GUARD_PROTECT_BRANCHES": "main"`.

### Agents

`claude/.claude/agents/`. The first three route models per subagent type; the rest are review
lenses and a compressor, dispatchable by name.

| Agent | Model | Effort | Why |
|---|---|---|---|
| `Explore` | haiku | medium | mechanical searching; cheapest model does it fine |
| `Plan` | opus | high | deep reasoning is worth it for architecture |
| `general-purpose` | sonnet | medium | implementation workhorse; haiku falls short on non-trivial code |
| `architecture-reviewer` | opus | high | boundaries, contracts, state, error paths, test gaps |
| `security-reviewer` | opus | xhigh | injection, secrets, auth, data leakage |
| `performance-reviewer` | sonnet | high | algorithmic cost, N+1 queries, bundle weight |
| `contrarian` | opus | high | counterarguments only pay off with depth |
| `feedback-resolver` | sonnet | medium | turns critiques into fixes; no deep reasoning needed |
| `summarizer` | haiku | low | compresses logs and command output out of the main thread |
| `researcher` | sonnet | medium | primary-source research into a Markdown note; reads and synthesises, no design calls |
| `builder` | sonnet | medium | one ticket end to end in its worktree; `/horde` starts builders with `--agent builder` |
| `test-runner` | sonnet | low | runs the tests, reports only failures and probable cause |
| `docs-reviewer` | sonnet | medium | mechanical check that README/docs/CLAUDE.md still match the diff |
| `pr-reviewer` | opus | high | PR review for a team (paste-ready comments) or for another agent (ticket and frozen checks); never posts |

The reviewers (`architecture`, `security`, `performance`, `docs`) share an output contract in
`claude/.claude/docs/review-output.md`: gates a
finding must pass, the findings table, and the severity scale. A project that defines its own
review format overrides it. `pr-reviewer` uses it too.

`researcher`, `builder`, `test-runner`, `docs-reviewer` and `pr-reviewer` are project-agnostic: none reads a tracker or depends on a third-party skill.
`researcher` and `pr-reviewer` draft in `.scratch/` (or outside the repo) and publish to GitHub
only when the caller says so; `pr-reviewer` never writes into tracked files. Wayfinder is wired by
one line in the global `CLAUDE.md` ("Research (including `wayfinder:research` tickets): `researcher`"), not by editing the skill.

`model:` in an agent's frontmatter is a suggestion for the decision engine, not a rule: see
"Agents and the frontmatter suggestion" in `docs/decision-engine.md`.

Do NOT set `CLAUDE_CODE_SUBAGENT_MODEL` in `settings.json`: that env var takes precedence over
per-agent `model:` frontmatter and would force a single model for every subagent.

### Main-thread model

The table above routes subagents. The main thread is the expensive one — it carries the whole
conversation and re-sends it on every tool call — so it gets its own default.

`settings.json` sets `"model": "sonnet"` as the floor. Opus is an opt-in escalation.

| Work | Model | Why |
|---|---|---|
| Editing code, features, refactors | sonnet | The workhorse, same call as `general-purpose` |
| Config, dotfiles, docs | sonnet | Editing JSON and shell is not Opus work |
| Architecture and design | opus | Trade-offs before implementation pay for it |
| Hard debugging, security | opus | Escalate per session, not by default |

Escalate mid-session with `/model opus`; start there with `cco` (alias in `aliases.zsh`).
`/model` beats `settings.json`, so the floor never blocks anything.

The `statusLine` exists for this: without the active model on screen, sessions stay on whatever
they opened with. Before it was added, 100% of sampled requests in `~/.claude/projects/` were
Opus 5.

`claude/.claude/hooks/statusline.sh` also surfaces, straight from the statusLine JSON (no
transcript parsing needed):
- context window usage as a color-coded bar, so `/context` is rarely needed mid-session
- git branch, dirty file count, and ahead/behind vs. upstream
- session cost and lines added/removed
- output style, when it isn't `default`, and the effort level
- plan limits, on plans that expose them: 5-hour usage with its reset time, and weekly usage
- the session's account label (`Personal`, `URBN`), resolved from `CLAUDE_CONFIG_DIR` (unset means
  primary) against Omarchy's registry,
  `${XDG_STATE_HOME:-~/.local/state}/omarchy/agents/accounts/claude.json`, so a later swap doesn't
  change it; nothing outside Omarchy or for an unregistered home
- context color: yellow from 50% (where the model degrades), red from 75%

Relies on `jq`, which every platform manifest in `packages/*.txt` installs as a base package.

### Effort

Effort is independent of the model. Each agent and skill sets `effort:` in its frontmatter.

Scale: `low` → `medium` → `high` → `xhigh` → `max`. `max` is not used here.

| Level | Use |
|---|---|
| `low` | summaries, mechanical skills |
| `medium` | search (`Explore` on Haiku 5.5, whose default it is), standard implementation, drafting |
| `high` | design, review, analysis |
| `xhigh` | security, critical architecture |

Skills (`claude/.claude/skills/`, all inline):

| Skill | Effort |
|---|---|
| `git-commit` | low |
| `create-pr` | low |
| `ask-skill` | low |
| `ralph` | medium |
| `doc-write` | medium |
| `ai-project-init` | medium |
| `autopilot` | high |
| `session-retro` | high |
| `skill-from-chat` | high |
| `branch-cleanup` | low |

Rules:
- An inline skill's `effort:` replaces the session's for that turn only.
- The `Skill` tool takes no effort parameter; only the skill's frontmatter sets it.
- The `Agent` tool takes `effort` per spawn; it beats the agent's frontmatter for that spawn.
- Main-thread dispatch rule lives in `agents/.agents/AGENTS.md` (linked as `claude/.claude/CLAUDE.md`).
- `Explore` and `summarizer` run on haiku. Haiku 5.5 honors `effort`; older Haiku models ignore it
  without an error, so `low` is documentation only there.

Precedence, highest first:
1. `CLAUDE_CODE_EFFORT_LEVEL`
2. `--effort`
3. `effort:` in agent or skill frontmatter
4. Session level (`effortLevel` or `/effort`)
5. Model default

`maxEffortLevel` caps every source, frontmatter included.

Do NOT set `CLAUDE_CODE_EFFORT_LEVEL`: it beats every `effort:` frontmatter and would force one
level on all agents and skills, like `CLAUDE_CODE_SUBAGENT_MODEL` does for models.

`/effort` saves its level per model in `modelSettings`, which beats top-level `effortLevel`.
After one `/effort` call, the `settings.json` default stops applying to that model.

### Skills

`claude/.claude/skills/`, versioned here rather than installed by `npx skills add`. Stow links
each file (`SKILL.md`, `pr-template.md`, `references/`, `scripts/`) into `~/.claude/skills/<name>/`, alongside the third-party ones, so both kinds
coexist. Unprefixed on purpose: a project skill of the same name shadows the global one.

| Skill | What it is for |
|---|---|
| `ai-project-init` | Scaffold `AGENTS.md` + `.claude/settings.json` in a repo that has none, or refresh one that drifted |
| `session-retro` | Turn friction in a chat into a fix in the narrowest config that would have prevented it |
| `skill-from-chat` | Turn a flow that worked in this chat into a new `SKILL.md`; invoked by hand, drafted and approved before anything is written |
| `doc-write` | House style for persistent markdown: rules first, one idea per line, no filler. Bundles `scripts/check-skill.py`, which validates a `SKILL.md` against the best-practices limits |
| `git-commit` | Commit using the convention inferred from `git log`, not an imposed one |
| `ask-skill` | Router for the skills outside Matt's flow (super-board, pstack, my own); defers the Matt flow to `/ask-matt`. Invoked by hand, picks one skill and does not start the work |
| `ralph` | Loop on a task until a falsifiable check passes, then have a fresh subagent re-run it and attack the diff. Stops after 3 identical failures or the iteration cap |
| `autopilot` | Idea to verified code by chaining installed skills (`grilling`, `to-spec`, `implement`, `code-review`). Flags: `--plan-only`, `--ralph`, `--qa`, `--no-review` |
| `branch-cleanup` | Delete local branches and worktrees whose PR is merged. `scripts/plan.sh` is read-only (JSON); `scripts/apply.sh` deletes only with `--confirmed`, which the skill sets after the user says yes; `--include-unpushed` is needed for branches with unpushed commits, and `--dry-run` stops after the summary. Never touches the default or current branch, a dirty worktree, or remote branches |
| `create-pr` | Open a PR with title, template, labels and base inferred from recent merged PRs; draft approved before creating. Its `pr-template.md` is only a fallback: the repo's template wins |

`horde` and `idea-to-prs` are not user skills: they live in `home` (`.claude/skills/`) and load only in sessions opened there.

### Workflow and agents

The third-party skills (`ponytail`, `mattpocock/skills`) are wired in by name, not copied: the
global `CLAUDE.md` carries a five-line "Workflow" map, and each agent body points at the skill
that fits its job. Bodies load only when an agent runs, so this costs no per-request tokens.

| Situation | Skill |
|---|---|
| Any coding task | `ponytail` (reuse, stdlib, native, one line) |
| Feature or fix with tests | `tdd` |
| Hard bug, perf regression | `diagnosing-bugs` |
| Fuzzy plan or design | `grilling`, then `domain-modeling` |
| Pre-merge review | `code-review`; over-engineering only: `ponytail-review` |
| Small diff in shared code | `blast-radius` (pstack) |
| Merge conflicts | `fix-merge-conflicts` (pstack) |
| Prose for humans | `humanizer` |
| Frontend design or polish | `impeccable` |

| Agent | Wired to |
|---|---|
| `Plan` | `ponytail` ladder, repo `CONTEXT.md`/ADRs, `codebase-design` |
| `general-purpose` | `ponytail` ladder, `tdd`, `diagnosing-bugs` |
| `architecture-reviewer` | over-engineering bullet reading `ponytail-review` and `codebase-design` |
| `contrarian` | `ponytail` ladder as the "build nothing" baseline |

`security-reviewer` and `performance-reviewer` stay unwired on purpose: minimalism is not a
lens for security. Reviewers have no `Skill` tool, so they `Read` the `SKILL.md` by path.

### AGENTS.md over CLAUDE.md

`AGENTS.md` is the cross-tool standard (Claude Code, Codex, Cursor, Gemini). Claude Code only
auto-loads `CLAUDE.md`, so `load-agents-md.sh` injects `AGENTS.md` at session start when the repo
has one and no `CLAUDE.md`. It stays quiet when the project defines its own `SessionStart` hook,
which is how a project that ships its own loader avoids doing it twice.

Write project conventions in `AGENTS.md`. Every tool reads it.

### Cost

Skill and agent descriptions land in the system prompt of every request. Measured here:

| Addition | Tokens per request |
|---|---:|
| 10 own skills | ~487 |
| 4 agents | ~215 |
| **total** | **~702** |

The hooks cost nothing in tokens: they are shell, not prompt. `guard-protected-branch.mjs` exits
before spawning git when no branch is protected, and `git-guardrails.mjs` only shells out to git
for a commit or push in a repo that set `AI_GUARD_PROTECT_BRANCHES`.

## Skills and MCP servers

`packages/claude-skills.txt` lists GitHub repos installed user-level
(`~/.claude/skills/`) by `scripts/install-claude-skills.sh` (run by the bootstrap) via
`npx skills@<pinned version> add <repo> -g -a claude-code -s <names> -y`; a manifest line may add a comma-separated skill list, the default is every skill in the repo. The CLI version is pinned in the script.
A line with two extra columns (`owner/repo#<commit> <skill> <path-in-repo> <sha256>`) skips the CLI and goes through the verified tarball step (see `impeccable` below). The same script registers the
`context7` MCP server (library docs) at user scope with `claude mcp add`; that
lands in `~/.claude.json`, which is runtime state and can't be stowed.

Security note: third-party skills are instructions injected into the agent. Before adding a
repo to the manifest:

1. Read every file in it, scripts and `references/` included.
2. Run `python3 -I ~/.claude/skills/doc-write/scripts/check-skill.py --audit` after installing and
   read each warning (network calls, scripts, secrets, manipulation phrases).
3. Pin what you accepted; a later update is a new review, not a free upgrade.

The weekly `deps/skills` PR bumps these pins for you (commit and sha256) and lists each repo with a
compare link as an audit checklist; merge it only after steps 1 and 2. See "Updating pinned
dependencies" in `docs/shell-and-dotfiles.md`.

`~/.claude/skills/` now holds two kinds: the ones this script installs, and the ones versioned
in `claude/.claude/skills/` and linked by stow. They sit side by side; `npx skills add` leaves the
symlinked directories alone unless a repo ships a skill with the same name.

Token note: every installed skill puts its `name` + `description` in the system prompt of
**every** request (the body loads on demand, so size on disk is irrelevant). Count and cost: `check-skill.py --all` (below).
`marketingskills` was 47 skills (~8,000 tokens) and is commented out of the manifest — its
directories sit in `~/.claude/skills-disabled/`, as do `transitions-dev`, `transitions-polish` and
the 13 skills from `Leonxlnx/taste-skill` (UI-only, off by default here).

Plugins de terceros: el marketplace `better-claude` (`midudev/better-claude`, con `autoUpdate`) está en
`extraKnownMarketplaces` de `settings.json` y se activan `image-preview` y `quick-peek` en
`enabledPlugins`. En una máquina nueva, Claude Code los instala solo al aceptar el marketplace; cada uno
trae una opción sin definir: `/plugin configure <plugin>@better-claude`.

`mattpocock/skills` is installed through the manifest, **not** as the
`mattpocock-skills@claude-plugins-official` plugin: enabling both lists every skill twice
(`tdd` and `mattpocock-skills:tdd`). Per repo, run `/setup-matt-pocock-skills` once (issue
tracker, triage labels, `docs/agents/`); `code-review` and `triage` need it.
Solo se instalan `ponytail`, `mattpocock/skills` (todos, sin lista explícita), dos skills de `pstack-claude` (`blast-radius` y `fix-merge-conflicts`, fijadas a un commit) y las skills propias. Los plugins de la cuenta (`design`, `engineering`, `productivity`, `figma`,
`humanizer`, `brightdata-plugin`) y `cloudflare` están a `false` en `enabledPlugins`.
Re-enable a single one with `mv ~/.claude/skills-disabled/<skill> ~/.claude/skills/`.

To validate and re-measure after adding or removing skills:

```sh
python3 -I ~/.claude/skills/doc-write/scripts/check-skill.py --all
```

### super-board dependencies

This machine is set up to use the dependencies of `EricTechPro/super-board`.
The board itself is not installed.

It needs:

- Tools: `gh`, `jq`, `python3` >= 3.9, `node` + `npx`, `git`, `bash`, `curl`, `tar`.
- A `gh` token with the scopes `project`, `read:project` and `repo`.
- Skills (required): `tdd`, `diagnosing-bugs`, `implement`, `codebase-design`, `code-review`,
  `domain-modeling`, `ask-matt`, `to-spec`, `to-tickets`, `implement-spec`,
  `improve-codebase-architecture`, `ponytail`, `ponytail-review`,
  `verification-before-completion`, `testing-strategy`, `pr-security-review`, `impeccable`.
- Skills (optional, warn only): `resolving-merge-conflicts`, `vitest`,
  `playwright-best-practices`, `security-audit`, `humanizer`.

Check readiness with `bash scripts/check-skills.sh`.
It prints one line per item and exits 0 only when every required item is present.
`install-packages.sh` runs it at the end of `post_checks`; it warns and never aborts.
Its test is `bash scripts/test-check-skills.sh` (fake `gh` and fixture homes).

Fix missing `gh` scopes by hand; the script never runs this:

```sh
gh auth refresh -s project,read:project,repo
```

Turn on the "Dynamic workflows" toggle in `/config` by hand.

Pinning: the skills CLI accepts `owner/repo#<ref>` (tag or full commit SHA).
A bogus ref fails the install, so the ref is honored.
The new manifest lines use `#<audited sha>`.
`ponytail` and `mattpocock/skills` are pinned to their audited commits too (`96608e07`, `4ae2317d`).
`mattpocock/skills` installs every skill of the repo, audited or not; only 14 were audited.
`skills add --help` lists no pin flag; the `#ref` suffix is the only way.
`humanizer` lives at the repo root, so the CLI copies the whole repo (14 files);
`install-claude-skills.sh` keeps only `SKILL.md`, as the audit requires.

Audit table (notes from 2026-11-05; `content_sha256` checked against a temp-HOME install, all matched):

| Skill | Repo | Audited commit | Verdict | Reservation |
|---|---|---|---|---|
| `verification-before-completion` | `obra/superpowers` | `22f0b463` (v7.0.2) | acceptable | none; the skill dir only, not the plugin |
| `testing-strategy` | `anthropics/knowledge-work-plugins` | `d9008407` | acceptable | broad trigger overlaps `tdd`; the skill only, not the plugin |
| `pr-security-review` | `EricTechPro/super-board` | `d0b7d5a6` | with reservations | not in any release; wide `allowed-tools` (`git fetch:*`); injection surface from diffs |
| `humanizer` | `blader/humanizer` | `0ef9fe5b` (v3.1.0 `SKILL.md` identical) | with reservations | `SKILL.md` only; not for AGENTS.md, specs or ADRs; Spanish unverified |
| `vitest` | `antfu/skills` | `f63e9ec7` | with reservations | LLM-generated from a Vitest beta; mixes v3/v4/v5; no tags |
| `playwright-best-practices` | `currents-dev/playwright-best-practices-skill` | `283d5cbc` | with reservations | partial read of example code; 762 KB; flaky-test advice may loosen gates |
| `security-audit` | `cloudflare/security-audit-skill` | `c1c8a8c1` | with reservations | no tags; heavy; broad trigger; runs target code if a sandbox exists |
| `ponytail`, `ponytail-review` | `DietrichGebert/ponytail` | `96608e07` | `ponytail` acceptable; `ponytail-review` with reservations | session-wide style; its output format clashes with fixed-format agents |
| `mattpocock/skills` (14 audited) | `mattpocock/skills` | `4ae2317d` | acceptable to with reservations | `improve-codebase-architecture` loads unpinned CDN scripts; `implement-spec` and `to-tickets` write to the tracker; `setup-matt-pocock-skills` edits the repo |
| `resolving-merge-conflicts` | `mattpocock/skills` | none | not auditable | retired upstream in 1.3.2; optional here |
| `impeccable` | `pbakaus/impeccable` | `c3bb418e` (untagged `main` commit; last tag `skill-v4.8.0`) | with reservations (audit was for `414603bf`; the bump to `c3bb418e` was accepted without a fresh audit) | installed by default by the maintainer's decision, against the audit's "opt-in only"; 22 MB binary, network calls, agent directives, live mode with `bypassPermissions`; the CLI would install the `.agents/` mirror (different hash), so it goes by verified tarball |

`impeccable` (`pbakaus/impeccable`) is installed by default, as a required skill.
Audit verdict: "aceptable con reservas, solo opt-in".
The maintainer decided to install it anyway, knowing the risks below.
`check-skills.sh` fails (`✗`, not ready) when it is missing.

Install path: a verified pinned tarball, not the skills CLI.
Why not the CLI: it installs the `.agents/` mirror, 63 files, `content_sha256` `45f5d9c2…7826`.
That is not the audited dir `.claude/skills/impeccable`: 58 files, `content_sha256` `532aa989…5b8b`, git tree `a3d67b2a…8945`.
The manifest line carries two extra columns: `<path-in-repo> <content_sha256>`.
`install-claude-skills.sh` sees them and calls `fetch_skill` from `scripts/lib/third-party.sh`.
`fetch_skill` downloads `codeload.github.com/<repo>/tar.gz/<commit>`, hashes the path and copies it to `~/.claude/skills/<name>` only on a match.
It never runs anything it downloaded.
A rerun is a no-op when the installed copy already matches.
On a mismatch the step exits non-zero, a previous copy that does not match is removed, and the other steps go on.
A malformed manifest line also fails the step, loudly.
`scripts/lib/third-party.sh` is copied verbatim from `b0-conuco`; its test is `bash scripts/test-third-party.sh` (fixture tarballs, no network).
To run only this step: `bash scripts/install-claude-skills.sh pinned`.
Pin: commit `c3bb418ee38ee49a6b999b7752c1368f3123a2bd`, path hash `e6a272c9…65cc`.
The audit above covers the earlier pin, tag `skill-v4.8.0` (`414603bf`, hash `532aa989…5b8b`); the move to `c3bb418e` came from `update-deps.sh skills` (#46) and was accepted without re-auditing.
An update is a new audit: change the commit, path and hash together.

Risks accepted:
- It downloads a ~22 MB binary on its first run, outside our hash and with no attestation.
- It calls `impeccable.style` by default (version check, telemetry).
- Its output carries directives that override the agent, and they cannot be turned off; treat it as untrusted data.
- Live mode launches agents with `bypassPermissions`.
- `generate-image --ref` uploads any file you point it at to OpenAI.
- Nothing enforces mitigations M2 to M10 of the audit; they depend on how you call it.

Set `IMPECCABLE_NO_UPDATE_CHECK=1`, `IMPECCABLE_NO_TELEMETRY=1`, `DO_NOT_TRACK=1`, `IMPECCABLE_API_TIMEOUT=0` and `IMPECCABLE_NO_STALENESS_CHECK=1`.
Only safe verbs: `impeccable detect --json --no-config <files>` and `impeccable context`.
Forbidden: `live*`, `generate`, `generate-image`, `serve-question`, `concept-seed`, `install`, `update`, `link`, `skills`, `check`, `help`, `npx impeccable`, `hooks`, `pin`, `component-review`, `detect <url>`.
Only `/ui-refine-loop` needs it.

Token cost, measured with `check-skill.py --all` on a temp HOME holding only the 7 new skills:
7 skills, about 659 tokens of name + description per request.
The real `~/.claude/skills` measured 57 skills, about 1,940 tokens, before them.
The optional four (`vitest`, `playwright-best-practices`, `security-audit`, `humanizer`) cost part of that;
drop their manifest lines to save it.
The checker also flags `playwright-best-practices` and `security-audit` for reference depth and missing `## Contents`; the skills load fine.

## Inventario de terceros

Qué hay instalado de verdad en esta máquina (`~/.claude/plugins/installed_plugins.json`,
`known_marketplaces.json`, `settings.json` y `packages/claude-skills.txt`) y de dónde viene.
**Sin fijar** = la versión instalada depende de cuándo se instaló o se actualizó; no hay commit
que la congele.

| Nombre | Tipo | Origen | Versión / commit | Estado |
|---|---|---|---|---|
| `skills` (CLI) | herramienta | npm, usada por `scripts/install-claude-skills.sh` | `1.7.2` | Fijada en el script |
| `ponytail` (y `ponytail-review`, `-audit`, `-debt`, `-gain`, `-help`) | skills sueltas en `~/.claude/skills` | GitHub `DietrichGebert/ponytail`, vía la CLI | commit `96608e07` | Fijada en el manifiesto con `#<sha>`; solo `ponytail` y `ponytail-review` están auditadas |
| `mattpocock/skills` (`tdd`, `grilling`, `codebase-design`, `code-review`, …) | skills sueltas en `~/.claude/skills` | GitHub `mattpocock/skills`, vía la CLI | commit `4ae2317d` | Fijada en el manifiesto con `#<sha>`; el instalador trae todas las skills del repo y solo 14 están auditadas |
| `mattpocock-skills@claude-plugins-official` | plugin | marketplace `anthropics/claude-plugins-official` | `1.3.1`, commit `49dd158d1076` | Instalado y fijado por commit, pero **no habilitado** (no está en `enabledPlugins`); el marketplace en sí no está fijado |
| `cloudflare@cloudflare` | plugin | marketplace `cloudflare/skills` | `1.0.0`, commit `f96bff754e42` | Deshabilitado (`false`) |
| `image-preview@better-claude` | plugin | marketplace `midudev/better-claude` | `0.2.2`, commit `5abacf0ff67a` | Habilitado; el marketplace tiene `autoUpdate`, **sin fijar** |
| `quick-peek@better-claude` | plugin | marketplace `midudev/better-claude` | `0.2.0`, commit `5abacf0ff67a` | Habilitado; **sin fijar**, igual que arriba |
| `replay-theater@dotfiles-mods` | plugin propio | `claude-mods/` de este repo (directorio local) | `0.1.0` | Propio; versionado con este repo |
| `design`, `engineering`, `productivity`, `figma`, `humanizer`, `brightdata-plugin` (`@synced`) | plugins de la cuenta | sincronizados por la cuenta de claude.ai; no hay marketplace local | — | Deshabilitados (`false`); sin origen ni versión que verificar |
| `context7` | servidor MCP | `https://mcp.context7.com/mcp` (HTTP remoto) | — | Remoto: no hay versión que fijar |

Las skills de `mattpocock/skills` y `ponytail` son las que más pesan: son instrucciones que se
inyectan al agente y hoy se actualizan sin revisión. Para fijarlas hay que clonar el repo a un
commit revisado e instalarlo desde ahí, o vendorizar las skills usadas en `claude/.claude/skills/`.
No se ha hecho.

## Modo CI

Claude Code sin interfaz para un builder o un reviewer. Los flags de abajo están verificados con
`claude --help` en la versión 2.1.316.

```sh
claude -p "<prompt>" \
  --output-format json \
  --max-budget-usd 2 \
  --permission-mode dontAsk \
  --allowedTools "Bash(git *) Bash(npm test) Edit Write Read"
```

| Flag | Para qué |
|---|---|
| `-p`, `--print` | Responde y sale. Los demás flags de esta tabla, salvo `--bare` y `--permission-mode`, solo funcionan con `-p` |
| `--output-format json` | Un único objeto de resultado al final (`text` es el valor por defecto; `stream-json` emite eventos) |
| `--max-budget-usd <monto>` | Tope de gasto de la corrida; la corta al llegar |
| `--resume <id>`, `-r` | Continúa una conversación por **id de sesión** o nombre, no por ruta de transcript. Úsalo para una segunda ronda del mismo builder |
| `--permission-mode <modo>` | `acceptEdits`, `auto`, `bypassPermissions`, `manual`, `dontAsk`, `plan`. En CI sin humano, `dontAsk` niega lo que no esté permitido en vez de preguntar |
| `--allowedTools` | Lista (separada por coma o espacio) de herramientas permitidas, p. ej. `"Bash(git *) Edit"`. Es la lista blanca del builder |
| `--no-session-persistence` | No guarda la sesión en disco: no se puede reanudar ni leer su transcript. Solo con `-p` |
| `--bare` | Ver abajo |

**No existe `--max-turns`** en 2.1.316 (no aparece en `claude --help`). El único tope de una corrida
es `--max-budget-usd`.

### `--bare`

Modo mínimo: no lee `CLAUDE.md`, ni skills de `~/.claude`, ni plugins, ni **hooks**, ni auto-memoria,
ni keychain. La autenticación es solo `ANTHROPIC_API_KEY` o `apiKeyHelper` vía `--settings`; OAuth y
keychain nunca se leen. Todo lo demás se pasa explícito:

```sh
claude -p "<prompt>" --bare \
  --settings ci-settings.json \
  --agents ci-agents.json \
  --append-system-prompt "$(cat conventions.md)" \
  --output-format json --max-budget-usd 2 --permission-mode dontAsk
```

- `--settings <archivo-o-json>`: permisos, `env` (p. ej. `AI_GUARD_PROTECT_BRANCHES`) y `apiKeyHelper`.
- `--agents <json-o-archivo>`: con `-p`, la ruta de un archivo con las definiciones de agentes.
- `--append-system-prompt`: las convenciones del repo (lo que en una sesión normal traería `CLAUDE.md`).

**`--bare` apaga los hooks.** `git-guardrails.mjs` y `guard-protected-branch.mjs` no corren: en CI
la protección de `main` tiene que venir de fuera (rama protegida en el remoto, runner sin
credenciales de push a `main`) o hay que correr sin `--bare`. Lo mismo vale para `guard-secrets.mjs`,
`guard-worktree-path.mjs` y `cleanup-wt.mjs`: en CI los secretos se protegen con permisos del
runner, no con el hook.

### Salida JSON y las columnas de `results.tsv`

Campos reales del objeto `type: "result"` (comprobado con una corrida real): `subtype`, `is_error`,
`result`, `session_id`, `duration_ms`, `duration_api_ms`, `num_turns`, `total_cost_usd`, `usage`
(`input_tokens`, `cache_creation_input_tokens`, `cache_read_input_tokens`, `output_tokens`),
`modelUsage` (lo mismo por modelo), `permission_denials`, `stop_reason`, `terminal_reason`.

| Columna de `results.tsv` | Campo |
|---|---|
| `minutes` | `duration_ms / 60000` |
| `tokens_in` | `usage.input_tokens + usage.cache_creation_input_tokens + usage.cache_read_input_tokens` |
| `tokens_out` | `usage.output_tokens` |
| `cost_usd` | `total_cost_usd` |

Los valores son de **esa** invocación. Con `--resume` el `session_id` se mantiene, pero el objeto
describe solo la ronda nueva (comprobado: `num_turns` y `output_tokens` de la segunda llamada no
suman la primera), así que no hace falta restar una base. En un panel de herdr no hay JSON: ahí `horde` saca tokens y costo
del registro `cost-state` del transcript (`.claude/skills/horde/scripts/usage.mjs` en `home`), un registro interno no
documentado que solo es válido mientras el proceso de `claude` siga vivo; tras un `--resume`
interactivo el costo se reinicia y los tokens no.

## Auditing token usage

- `/usage` — session cost broken down by model, subagents, skills, MCP.
- `/context` — what's occupying the context window.
- `/mcp` — disable connectors you're not using (each one adds tool schemas).
- `/compact [focus]` — manually summarize a long conversation; `/clear` between
  unrelated tasks.

## Where the tokens actually go

Measured across 19 local sessions (1,884 requests, from `~/.claude/projects/**/*.jsonl`):

| component | share of cost |
|---|---:|
| `cache_read` (conversation re-sent every request) | 47.6% |
| `cache_creation` | 31.2% |
| `output` | 19.3% |
| uncached `input` | 1.9% |

Input-to-output ratio is **128:1**. The cost is not what Claude writes — it's re-sending the
conversation on every tool call. Context per request: median 105k, p90 292k. ~99 requests per
session on average.

So the levers that matter, in order:

1. **`/clear` between unrelated tasks.** At p90, staying in a finished session makes every
   subsequent tool call re-read ~292k tokens.
2. **Short, single-goal sessions.** Cost grows with turns × context-per-turn, so it compounds.
3. **Trim the fixed prompt overhead** (skills above, `/mcp` connectors).
4. **Model per task** — Sonnet 5 ($3/$15, intro $2/$10 through 2026-08-31) is 0.6× Opus 5
   ($5/$25), 0.4× while the intro price lasts. `settings.json` makes `sonnet` the floor; see
   "Main-thread model" for when to escalate. Opus's 1M context carries **no long-context
   premium**; `[1m]` costs nothing extra by itself.

`CLAUDE.md` is *not* on this list: at ~100 tokens it's 0.04% of consumption. Keep it short for
signal-to-noise, not for savings.

## Mods (`claude-mods/`)

Marketplace local `dotfiles-mods` (declarado en `settings.json`, ruta `~/dotfiles/claude-mods`), activo en todas las cuentas. Se leen desde la carpeta: edita y `/reload-plugins`.

| Mod | Qué hace |
|---|---|
| `replay-theater` | `/replay`: recorre uno a uno los diffs de los archivos que Claude editó en el último turno. Vendorizado del mod de ejemplo de [anthropics/claude-code-playground](https://github.com/anthropics/claude-code-playground) (commit `569c528`); solo lee archivos |

Regla para mods ajenos: se **copian** al repo y se revisan (qué `$.*` llaman; `claude plugin
validate` lo lista), nunca se instalan desde el repo upstream, para que una actualización no
cambie lo que corre.

Descartados: `blast-radius` (ya cubierto por `git-guardrails.mjs`, `guard-protected-branch.mjs` y el bloqueo de `rm -rf`), `token-weather` (el contexto ya está en `statusline.sh`) y `am-context-bar` (casi todo cabe en `statusline.sh`; solo aportaba el desglose por categoría y el contador de compactaciones, y `/context` los cubre).

## `~/.agents`: the neutral source

The `agents` Stow package holds what is mine and not tied to Claude Code, so other agents
(opencode, codex) can read it without a copy:

- `agents/.agents/AGENTS.md` — the global instructions. `~/.claude/CLAUDE.md` is a link to it.
- `agents/.agents/skills/<skill>/` — the ten own skills (`ai-project-init`, `ask-skill`,
  `autopilot`, `branch-cleanup`, `create-pr`, `doc-write`, `git-commit`, `ralph`, `session-retro`, `skill-from-chat`). The `claude` package keeps one
  relative link per file, so `~/.claude/skills/<skill>/SKILL.md` still resolves.

`~/.agents/skills/` already holds links from other installers (Omarchy, Superwhisper). Stow runs
with `--no-folding` and links only the ten own folders, one by one; it never owns `skills/`.
`AGENTS.md` is always the real file and `CLAUDE.md` the link. `scripts/test-agents-package.sh`
checks the chain in a temporary home.

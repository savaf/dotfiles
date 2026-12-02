# CLAUDE.md

Dotfiles multiplataforma (Ubuntu/WSL, Arch/Omarchy, macOS) gestionados como
paquetes de [GNU Stow](https://www.gnu.org/software/stow/).

Este archivo es solo un **índice**. La documentación real vive en `README.md` y `docs/`; no
la dupliques aquí. Antes de cambiar algo, lee lo que corresponda en lugar de re-escanear el
repo entero.

## Empieza por aquí

**`README.md`** ya cubre: estructura del repo, cómo enlaza Stow, el flujo de
`scripts/bootstrap.sh`, los package lists (`packages/*.txt`) y las notas por plataforma.

## Qué leer según la tarea

| Si vas a tocar… | Lee |
|---|---|
| Estructura del repo / aplicar dotfiles con Stow | `docs/shell-and-dotfiles.md` |
| zsh, prompt, aliases o funciones | `docs/shell-and-dotfiles.md` + `zsh/.config/zsh/*.zsh` |
| nvim (LazyVim) | `docs/nvim.md` |
| tmux | `docs/tmux.md` |
| herdr, `hw` | `docs/herdr.md` |
| herdr desktop app (`herdr-app`, `hc`), layouts y mods, el board | `docs/herdr-app.md` (receta de la UI: `docs/herdr-app/RECIPE.md`) |
| git / ssh | `docs/git-and-ssh.md` |
| lazygit | `docs/lazygit.md` |
| VS Code | `docs/vscode.md` |
| Claude Code (settings, agentes, skills, hooks) | `docs/claude-code.md` |
| Motor de decisiones (Clef-Flash por 9router, Modo sombra) | `docs/decision-engine.md` (inglés) + `GLOSSARY.md` |
| Node.js | `docs/nodejs.md` |
| Actualizar dependencias fijadas (workflow semanal, `scripts/update-deps.sh`) | `docs/shell-and-dotfiles.md` |
| Discos `Games` / `LIBRARY`, fstab o montajes | `docs/storage.md` |
| CoolerControl (perfiles de temperatura, API, modo Rendimiento con Steam) | `docs/coolercontrol-api.md` (inglés) |
| Setup de una plataforma concreta | `docs/{ubuntu-wsl,omarchy,macos-setup}.md` |
| Apps/Windows Terminal nativos en Windows (host, no WSL) | `docs/windows-host.md` |

## Dónde editar

- **Config de una herramienta**: su paquete Stow, espejando la ruta de `$HOME`
  (p.ej. `tmux/.config/tmux/tmux.conf`, `git/.gitconfig`).
- **zsh** (modular): `zsh/.zshrc` es un loader delgado que carga `zsh/.config/zsh/*.zsh`
  (`exports`, `path`, `plugins`, `completion`, `history`, `keybindings`, `aliases`,
  `functions`, `integrations`).
- **Instalación / enlazado**: `scripts/bootstrap.sh` y los manifiestos `packages/*.txt`.

- **Chequeos** (tests + shellcheck): `bash scripts/ci.sh`; es lo que corre el CI.

## Añadir un paquete Stow nuevo

1. Crea `<tool>/` espejando la estructura de `$HOME` (p.ej. `<tool>/.config/<tool>/...`).
2. Añádelo al array `STOW_PACKAGES` en `scripts/modules/stow.sh` para que se auto-enlace.
3. Si trae paquetes que instalar, añádelos a los manifiestos `packages/*.txt` por gestor.

## Notas

- `.claude/` está en `.gitignore` (estado local de sesión; no se versiona).
- Mantén este archivo corto: es un índice, no un espejo de la documentación.

## Agent skills

### Issue tracker

Markdown local: los issues y specs viven en `.scratch/<feature>/` (ignorado por git). See `docs/agents/issue-tracker.md`.

### Triage labels

Vocabulario por defecto (`needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`), guardado como línea `Status:`. See `docs/agents/triage-labels.md`.

### Domain docs

Single-context: `GLOSSARY.md` y `docs/adr/` en la raíz. See `docs/agents/domain.md`.

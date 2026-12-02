#!/usr/bin/env bash
set -euo pipefail

# Sincroniza solo lo de IA / Claude Code (sin tocar paquetes, nvim, etc.):
# stow de los paquetes `agents` y `claude` y skills + MCP. Idempotente.
# Ver docs/claude-code.md.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

source "${ROOT_DIR}/scripts/lib/common.sh"

exists stow || { log "stow no está instalado; corre scripts/bootstrap.sh primero."; exit 1; }

# -type l: en claude/ las skills propias y CLAUDE.md son enlaces al paquete agents.
for pkg in agents claude; do
  while IFS= read -r -d '' f; do
    rel="${f#"${ROOT_DIR}/${pkg}/"}"
    backup_if_real "${HOME}/${rel}" "${rel}"
  done < <(find "${ROOT_DIR}/${pkg}" \( -type f -o -type l \) -print0)
done

log "Enlazando paquetes agents y claude con stow…"
stow -d "${ROOT_DIR}" --no-folding --target="${HOME}" agents claude

"${SCRIPT_DIR}/install-claude-skills.sh"

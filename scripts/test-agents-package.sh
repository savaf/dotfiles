#!/usr/bin/env bash
set -euo pipefail

# Paquetes `agents` + `claude` en un HOME falso (mktemp): el contenido llega por la cadena de
# enlaces y `~/.agents/skills` no se toma entero. No toca el $HOME real.
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "${TMP}"' EXIT

fail() { echo "FAIL: $*"; exit 1; }

SKILLS=(ai-project-init ask-skill autopilot branch-cleanup create-pr doc-write git-commit ralph session-retro skill-from-chat)
H="${TMP}/home"
mkdir -p "${H}/.agents/skills/omarchy"
echo ajeno >"${H}/.agents/skills/omarchy/SKILL.md"

stow -d "${ROOT_DIR}" --no-folding -t "${H}" agents claude || fail "stow falló"

[[ -f "${H}/.claude/CLAUDE.md" ]] || fail "falta ~/.claude/CLAUDE.md"
cmp -s "${H}/.claude/CLAUDE.md" "${ROOT_DIR}/agents/.agents/AGENTS.md" || fail "CLAUDE.md no resuelve a AGENTS.md"
[[ -f "${H}/.agents/AGENTS.md" ]] || fail "falta ~/.agents/AGENTS.md"

for s in "${SKILLS[@]}"; do
  f="${H}/.claude/skills/${s}/SKILL.md"
  [[ -r "${f}" ]] || fail "${s}: SKILL.md ilegible en ~/.claude/skills"
  grep -qx "name: ${s}" "${f}" || fail "${s}: frontmatter name distinto de la carpeta"
  [[ -e "${H}/.agents/skills/${s}" ]] || fail "${s}: falta en ~/.agents/skills"
done
# Todo archivo de cada skill llega por el enlace de claude.
for s in "${SKILLS[@]}"; do
  while IFS= read -r -d '' f; do
    rel="${f#"${ROOT_DIR}/agents/.agents/skills/"}"
    cmp -s "${f}" "${H}/.claude/skills/${rel}" || fail "${rel}: no llega a ~/.claude/skills"
  done < <(find "${ROOT_DIR}/agents/.agents/skills/${s}" -type f -print0)
done

[[ -d "${H}/.agents/skills" && ! -L "${H}/.agents/skills" ]] || fail ".agents/skills es un enlace"
[[ "$(cat "${H}/.agents/skills/omarchy/SKILL.md")" == ajeno ]] || fail "la skill ajena no sobrevivió"

echo "OK: test-agents-package"

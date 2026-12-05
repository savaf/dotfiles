#!/usr/bin/env bash
set -euo pipefail

# ensure_9router_env y el lanzador claude-9r con bw y claude falsos: no toca la bóveda ni $HOME.
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fail() { echo "FAIL: $*"; exit 1; }

TMP="$(mktemp -d)"
ENVF="${TMP}/home/.config/9router.env"
KEYF="${TMP}/home/.config/9router.key"
LOG="${TMP}/bw.log"
cleanup() {
  command rm -f "${ENVF}" "${KEYF}" "${LOG}" "${TMP}/bin/bw" "${TMP}/bin/claude"
  rmdir "${TMP}/home/.config" "${TMP}/home" "${TMP}/bin" "${TMP}" 2>/dev/null || true
}
trap cleanup EXIT
mkdir -p "${TMP}/bin" "${TMP}/home"

# bw falso: BW_STATE fija el estado; BW_KEY vacío simula que no existe el elemento.
cat >"${TMP}/bin/bw" <<'STUB'
#!/bin/sh
echo "$*" >>"${BW_LOG}"
case "$1" in
  status) printf '{"status":"%s"}\n' "${BW_STATE}" ;;
  login|unlock) echo sesion ;;
  get) [ "${BW_SESSION}" = sesion ] && [ -n "${BW_KEY}" ] && printf '%s' "${BW_KEY}" ;;
esac
STUB
# shellcheck disable=SC2016 # las variables las expande el claude falso
printf '#!/bin/sh\necho "$ANTHROPIC_BASE_URL|$ANTHROPIC_AUTH_TOKEN|$*"\n' >"${TMP}/bin/claude"
chmod +x "${TMP}/bin/bw" "${TMP}/bin/claude"

# shellcheck source=lib/common.sh
source "${ROOT_DIR}/scripts/lib/common.sh"
# shellcheck source=modules/ninerouter.sh
source "${ROOT_DIR}/scripts/modules/ninerouter.sh"

run() { # $1 estado, $2 clave, $3 hay terminal (0|1)
  : >"${LOG}"
  OUT="$(BW_STATE="$1" BW_KEY="$2" NINEROUTER_TTY="$3" BW_LOG="${LOG}" BW_SESSION="${SESSION:-}" \
    HOME="${TMP}/home" PATH="${TMP}/bin:/usr/bin:/bin" ensure_9router_env)" || fail "abortó ($1): ${OUT}"
}
launch() { HOME="${TMP}/home" PATH="${TMP}/bin:/usr/bin:/bin" "${ROOT_DIR}/claude/.local/bin/claude-9r" "$@"; }
# shellcheck disable=SC2016 # espacio y $ literales: prueban el escapado del env
KEY='sk-a b$c'

run locked "${KEY}" 0
[[ ! -e "${ENVF}" && ! -s "${LOG}" ]] || fail "sin terminal no debe usar bw"

run locked "" 1
[[ ! -e "${ENVF}" ]] || fail "creó el env sin clave"
grep -qx lock "${LOG}" || fail "no volvió a bloquear tras fallar"

run locked "${KEY}" 1
grep -qx 'unlock --raw' "${LOG}" || fail "no desbloqueó"
grep -qx lock "${LOG}" || fail "no volvió a bloquear"
[[ "$(stat -c %a "${ENVF}" 2>/dev/null || stat -f %Lp "${ENVF}")" == 600 ]] || fail "permisos distintos de 600"
[[ "${OUT}" != *"${KEY}"* ]] || fail "imprimió la clave"
# opencode lee la clave con {file:...}: un archivo propio, solo la clave, sin salto de línea, modo 600
[[ "$(cat "${KEYF}")" == "${KEY}" ]] || fail "9router.key sin la clave exacta"
[[ "$(stat -c %a "${KEYF}" 2>/dev/null || stat -f %Lp "${KEYF}")" == 600 ]] || fail "9router.key: permisos distintos de 600"
# con el env ya existente y sin 9router.key se deriva de él, sin tocar bw
command rm -f "${KEYF}"
run locked "otra" 0
[[ "$(cat "${KEYF}")" == "${KEY}" ]] || fail "no derivó 9router.key del env existente"
[[ ! -s "${LOG}" ]] || fail "derivar 9router.key no debe usar bw"

# 9router publica los modelos de Claude con prefijo cc/; el lanzador los fija y deja sobreescribir
# shellcheck disable=SC2016 # las variables las expande el claude falso
printf '#!/bin/sh\necho "$ANTHROPIC_DEFAULT_OPUS_MODEL $ANTHROPIC_DEFAULT_SONNET_MODEL $ANTHROPIC_DEFAULT_HAIKU_MODEL $ANTHROPIC_DEFAULT_FABLE_MODEL"\n' >"${TMP}/bin/claude-models"
chmod +x "${TMP}/bin/claude-models"
cp "${TMP}/bin/claude" "${TMP}/bin/claude.keep"
cp "${TMP}/bin/claude-models" "${TMP}/bin/claude"
got="$(launch)"
[[ "${got}" == "cc/claude-opus-5-5 cc/claude-sonnet-5-5 cc/claude-haiku-5-5 cc/claude-fable-5-2" ]] || fail "modelos: ${got}"
got="$(ANTHROPIC_DEFAULT_SONNET_MODEL=otro launch)"
[[ "${got}" == *" otro "* ]] || fail "no respeta el override: ${got}"
mv "${TMP}/bin/claude.keep" "${TMP}/bin/claude"
command rm -f "${TMP}/bin/claude-models"

# un CLAUDE_CONFIG_DIR heredado no llega a claude: las sesiones van a ~/.claude
# shellcheck disable=SC2016 # las variables las expande el claude falso
printf '#!/bin/sh\necho "config=${CLAUDE_CONFIG_DIR-unset}"\n' >"${TMP}/bin/claude-cfg"
chmod +x "${TMP}/bin/claude-cfg"
cp "${TMP}/bin/claude" "${TMP}/bin/claude.keep"
cp "${TMP}/bin/claude-cfg" "${TMP}/bin/claude"
got="$(CLAUDE_CONFIG_DIR=/heredado launch)"
[[ "${got}" == "config=unset" ]] || fail "CLAUDE_CONFIG_DIR heredado: ${got}"
mv "${TMP}/bin/claude.keep" "${TMP}/bin/claude"
command rm -f "${TMP}/bin/claude-cfg"

# el lanzador exporta el env y pasa los argumentos
got="$(launch --resume x)"
[[ "${got}" == "https://9router.savaf.cloud|${KEY}|--resume x" ]] || fail "lanzador: ${got}"

run locked "otra" 1
[[ ! -s "${LOG}" ]] || fail "pisó un env existente"

command rm -f "${ENVF}"
run unauthenticated "${KEY}" 1
grep -qx 'login --raw' "${LOG}" || fail "no hizo login"

command rm -f "${ENVF}"
SESSION=sesion run unlocked "${KEY}" 1
[[ -e "${ENVF}" ]] || fail "no usó la sesión abierta"
grep -qx lock "${LOG}" && fail "bloqueó una sesión que no abrió"

command rm -f "${ENVF}"
rc=0
err="$(launch 2>&1)" || rc=$?
[[ ${rc} -ne 0 && "${err}" == *9router.env* ]] || fail "lanzador sin env: rc=${rc} ${err}"

echo "OK: test-9router"

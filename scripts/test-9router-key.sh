#!/usr/bin/env bash
set -euo pipefail

# 9router.key (la clave sola, para {file:} de opencode): symlinks, rotación, modo y lectura del
# env sin ejecutarlo. HOME falso y claves inventadas; no toca la bóveda ni el $HOME real.
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fail() { echo "FAIL: $*"; exit 1; }
TMP="$(mktemp -d)"
trap 'chmod -R u+rwX "${TMP}" 2>/dev/null; find "${TMP}" -delete 2>/dev/null || true' EXIT
mkdir -p "${TMP}/bin"
# shellcheck source=lib/common.sh
source "${ROOT_DIR}/scripts/lib/common.sh"
# shellcheck source=modules/ninerouter.sh
source "${ROOT_DIR}/scripts/modules/ninerouter.sh"

mode() { stat -c %a "$1" 2>/dev/null || stat -f %Lp "$1"; }
N=0
fresh() { # nuevo HOME con ~/.config; deja H, C (config), ENVF y KEYF
  H="${TMP}/h$((++N))"
  C="${H}/.config"
  mkdir -p "${C}"
  ENVF="${C}/9router.env"
  KEYF="${C}/9router.key"
}
# mismo formato que escribe el bootstrap (printf %q)
mkenv() { printf 'ANTHROPIC_BASE_URL=https://9router.savaf.cloud\nANTHROPIC_AUTH_TOKEN=%q\n' "$1" >"${ENVF}"; }
ensure() { OUT="$(HOME="${H}" PATH="${TMP}/bin:/usr/bin:/bin" ensure_9router_env 2>&1)" || fail "abortó: ${OUT}"; }
KEY='sk-inventada-1'

# 1. symlink roto: no se escribe a través del enlace
fresh; mkenv "${KEY}"
mkdir -p "${TMP}/fuera"
ln -s "${TMP}/fuera/destino" "${KEYF}"
ensure
[[ ! -e "${TMP}/fuera/destino" ]] || fail "escribió a través de un symlink roto"
[[ -L "${KEYF}" ]] || fail "reemplazó el symlink"

# 1b. symlink a un archivo existente: el destino queda intacto
fresh; mkenv "${KEY}"
echo intacto >"${TMP}/ajeno"
ln -s "${TMP}/ajeno" "${KEYF}"
ensure
[[ "$(cat "${TMP}/ajeno")" == intacto ]] || fail "modificó el destino de un symlink"

# 1c. escritura normal: modo 600 real, contenido exacto y sin temporales
fresh; mkenv "${KEY}"
ensure
[[ "$(cat "${KEYF}")" == "${KEY}" ]] || fail "contenido de 9router.key"
[[ "$(mode "${KEYF}")" == 600 ]] || fail "modo de 9router.key: $(mode "${KEYF}")"
[[ "$(find "${C}" -type f | wc -l)" -eq 2 ]] || fail "dejó temporales en ${C}"

# 3a. vacío -> se regenera
fresh; mkenv "${KEY}"; : >"${KEYF}"; chmod 600 "${KEYF}"
ensure
[[ "$(cat "${KEYF}")" == "${KEY}" ]] || fail "no regeneró una clave vacía"
# 3b. modo 644 con la misma clave -> chmod 600
fresh; mkenv "${KEY}"; printf '%s' "${KEY}" >"${KEYF}"; chmod 644 "${KEYF}"
ensure
[[ "$(mode "${KEYF}")" == 600 ]] || fail "no corrigió el modo 644"
# 3c. distinta y no vacía -> se conserva y se avisa sin imprimir valores
fresh; mkenv "${KEY}"; printf '%s' 'otra-vieja' >"${KEYF}"; chmod 600 "${KEYF}"
ensure
[[ "$(cat "${KEYF}")" == otra-vieja ]] || fail "pisó una clave distinta"
[[ "${OUT}" == *difiere* && "${OUT}" == *9router.key* ]] || fail "sin aviso de que difiere: ${OUT}"
[[ "${OUT}" != *"${KEY}"* && "${OUT}" != *otra-vieja* ]] || fail "imprimió una clave"

# 4. el env no se ejecuta: token con comillas, espacios y sustitución de comando
fresh
# shellcheck disable=SC2016 # literales: prueban que nada se expande ni ejecuta
BAD='a b"c'"'"'d $(touch '"${TMP}"'/ejecutado) `touch '"${TMP}"'/ejecutado2` \x'
mkenv "${BAD}"
ensure
[[ ! -e "${TMP}/ejecutado" && ! -e "${TMP}/ejecutado2" ]] || fail "ejecutó el contenido del env"
[[ "$(cat "${KEYF}")" == "${BAD}" ]] || fail "no decodificó el token con caracteres especiales"
# una línea ajena con código dentro del env tampoco se ejecuta
fresh; mkenv "${KEY}"; echo "touch ${TMP}/ejecutado3" >>"${ENVF}"
ensure
[[ ! -e "${TMP}/ejecutado3" ]] || fail "ejecutó una línea ajena del env"
# forma no reconocible ($'...'): falla cerrado, sin clave
fresh; printf "ANTHROPIC_AUTH_TOKEN=\$'a\\\\nb'\n" >"${ENVF}"
ensure
[[ ! -e "${KEYF}" ]] || fail "creó clave desde una forma no reconocida"
# token vacío o ausente: falla cerrado
fresh; printf 'ANTHROPIC_AUTH_TOKEN=\n' >"${ENVF}"
ensure
[[ ! -e "${KEYF}" ]] || fail "creó clave con token vacío"
fresh; printf 'ANTHROPIC_BASE_URL=x\n' >"${ENVF}"
ensure
[[ ! -e "${KEYF}" ]] || fail "creó clave sin token"

# 5. ~/.config se crea con modo 700 si no existe
H="${TMP}/sinconfig"; mkdir -p "${H}"
HOME="${H}" write_9router_key "${KEY}" >/dev/null
[[ "$(mode "${H}/.config")" == 700 ]] || fail "modo de ~/.config: $(mode "${H}/.config")"
[[ "$(mode "${H}/.config/9router.key")" == 600 ]] || fail "modo de la clave en config nuevo"

echo "OK: test-9router-key"

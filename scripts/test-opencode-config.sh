#!/usr/bin/env bash
set -euo pipefail

# opencode.json del paquete Stow: sin clave dentro, baseURL con /v1, permisos integrados y agente de solo lectura.
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIR="${ROOT_DIR}/opencode/.config/opencode"
CFG="${DIR}/opencode.json"
fail() { echo "FAIL: $*"; exit 1; }
command -v jq >/dev/null 2>&1 || { echo "FAIL: falta jq (el CI debe tenerlo)"; exit 1; }

jq -e . "${CFG}" >/dev/null || fail "opencode.json no es JSON válido"
jq -e '.providers["9router"].settings.baseURL | endswith("/v1")' "${CFG}" >/dev/null || fail "baseURL sin /v1"
jq -e '.providers["9router"].settings.apiKey | test("^\\{(file|env):[^}]+\\}$")' "${CFG}" >/dev/null \
  || fail "apiKey debe ser {file:...} o {env:...}"
jq -e '[.providers["9router"].models[].modelID] | all(test("^(cc|gemini)/"))' "${CFG}" >/dev/null || fail "modelo sin prefijo cc/ o gemini/"
jq -e '.model as $m | ($m | startswith("9router/")) and ((.providers["9router"].models | keys) | index($m | sub("^9router/"; "")) != null)' \
  "${CFG}" >/dev/null || fail "model por defecto no está entre los modelos"
if grep -Eq 'sk-[A-Za-z0-9_-]{10,}|Bearer [A-Za-z0-9]|eyJ[A-Za-z0-9_-]{20,}' "${CFG}"; then fail "parece llevar una clave"; fi

# las reglas de guardrails.permissions.json van integradas (una sola fuente de verdad)
[[ "$(jq -c .permissions "${CFG}")" == "$(jq -c .permissions "${DIR}/guardrails.permissions.json")" ]] \
  || fail "permissions difiere de guardrails.permissions.json"
# el plugin se autodescubre desde plugins/ del directorio de config
[[ -f "${DIR}/plugins/guardrails.js" ]] || fail "falta plugins/guardrails.js"

# el agente de solo lectura niega editar y escribir
jq -e '.agents.revisor.permissions | (map(select(.action=="edit" and .effect=="deny")) | length > 0)
  and (map(select(.action=="write" and .effect=="deny")) | length > 0)
  and (map(select(.effect=="allow")) | length == 0)' "${CFG}" >/dev/null || fail "revisor no es de solo lectura"

echo "OK: test-opencode-config"

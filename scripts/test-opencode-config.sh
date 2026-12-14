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

# modos: manual, plan y auto reemplazan a build y plan; arranca en manual
[[ "$(jq -r .default_agent "${CFG}")" == manual-mode ]] || fail "default_agent no es manual-mode"
jq -e '.agents.build.disabled == true and .agents.plan.disabled == true' "${CFG}" >/dev/null || fail "build y plan siguen activos"
jq -e '.agents | has("revisor") | not' "${CFG}" >/dev/null || fail "revisor sigue definido (lo reemplaza plan-mode)"

# cada modo termina con las reglas globales: gana la última, así que un allow del modo no anula un deny global
N_GLOBAL="$(jq '.permissions | length' "${CFG}")"
for m in manual-mode plan-mode auto-mode; do
  [[ "$(jq -c --arg m "${m}" --argjson n "${N_GLOBAL}" '.agents[$m].permissions[-$n:]' "${CFG}")" == "$(jq -c .permissions "${CFG}")" ]] \
    || fail "${m} no termina con las reglas globales"
done

# efecto de cada modo sobre una acción: gana la última regla que coincide (comodín solo al final)
eff() { # $1 modo, $2 acción, $3 recurso
  jq -r --arg m "$1" --arg a "$2" --arg r "$3" '[.agents[$m].permissions[]
    | select((.action == $a or .action == "*")
      and (.resource as $g | $r | test("^" + ($g | gsub("(?<c>[.+?^${}()|\\[\\]\\\\])"; "\\\(.c)") | gsub("\\*"; ".*")) + "$")))] | last | .effect' "${CFG}"
}
check() { [[ "$(eff "$1" "$2" "$3")" == "$4" ]] || fail "$1 $2 '$3': $(eff "$1" "$2" "$3"), esperado $4"; }
check manual-mode edit src/a.ts ask;  check manual-mode shell "npm test" ask;  check manual-mode read src/a.ts allow
check plan-mode edit src/a.ts deny;   check plan-mode shell "git status -s" allow;  check plan-mode shell "npm test" ask
check auto-mode edit src/a.ts allow;  check auto-mode shell "npm test" allow
for m in manual-mode plan-mode auto-mode; do
  check "${m}" read /x/.env deny;  check "${m}" shell "git push origin main" deny
  check "${m}" shell "git push origin otra" ask;  check "${m}" shell "rm -rf x" deny;  check "${m}" shell "gh pr merge 1" deny
done

echo "OK: test-opencode-config"

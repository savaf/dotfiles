#!/usr/bin/env bash
set -euo pipefail

# opencode de verdad contra un servidor falso en 127.0.0.1 (nada sale de la máquina, la clave es
# inventada): el modelo "pide" herramientas y se comprueba lo que opencode devuelve.
#   - plan-mode no recibe edit/write/patch (se le quitan, no solo se deniegan);
#   - git push a main y leer un archivo de variables de entorno quedan denegados (cada capa y las dos);
#   - el push de una rama savaf/x llega a un remoto local desnudo y main no;
#   - un comando inocuo sí se ejecuta (control, para que el bloqueo signifique algo).
# Usa opencode.json del repo con OPENCODE_CONFIG y los hooks del repo (AI_GUARD_HOOKS_DIR).
# Sin opencode o sin node se omite: el CI no los instala.
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fail() { echo "FAIL: $*"; exit 1; }
for c in opencode node jq git; do
  command -v "${c}" >/dev/null 2>&1 || { echo "SKIP: sin ${c}"; exit 0; }
done

TMP="$(mktemp -d)"
SERVER_PID=""
cleanup() {
  [[ -z "${SERVER_PID}" ]] || kill "${SERVER_PID}" 2>/dev/null || true
  chmod -R u+rwX "${TMP}" 2>/dev/null || true
  find "${TMP}" -delete 2>/dev/null || true
}
trap cleanup EXIT
CFG_DIR="${ROOT_DIR}/opencode/.config/opencode"
PORT="$((20000 + RANDOM % 20000))"

# servidor falso: cada petición devuelve la siguiente llamada de la lista CALLS (JSON) y, al
# agotarse, texto. Guarda los cuerpos recibidos en REQS (uno por línea).
cat >"${TMP}/fake.mjs" <<'EOF'
import http from 'node:http';
import fs from 'node:fs';
const [port, reqs] = process.argv.slice(2);
const calls = JSON.parse(process.env.CALLS || '[]');
let n = 0;
http.createServer((q, r) => {
  let b = '';
  q.on('data', (d) => (b += d));
  q.on('end', () => {
    fs.appendFileSync(reqs, JSON.stringify(JSON.parse(b)) + '\n');
    r.writeHead(200, { 'content-type': 'text/event-stream' });
    const c = (d, f) => r.write(`data: ${JSON.stringify({ id: 'x', object: 'chat.completion.chunk', model: 'm', choices: [{ index: 0, delta: d, finish_reason: f ?? null }] })}\n\n`);
    // la petición del título de sesión no trae herramientas: no consume una llamada
    const call = JSON.parse(b).tools?.length ? calls[n++] : undefined;
    if (call) {
      c({ role: 'assistant', tool_calls: [{ index: 0, id: `c${n}`, type: 'function', function: { name: call.name, arguments: JSON.stringify(call.args) } }] });
      c({}, 'tool_calls');
    } else {
      c({ role: 'assistant', content: 'fin' });
      c({}, 'stop');
    }
    r.end('data: [DONE]\n\n');
  });
}).listen(Number(port), '127.0.0.1');
EOF

mkdir -p "${TMP}/home/.config" "${TMP}/repo"
printf 'clave-falsa' >"${TMP}/home/.config/9router.key"
chmod 600 "${TMP}/home/.config/9router.key"
jq --arg u "http://127.0.0.1:${PORT}/v1" '.providers["9router"].settings.baseURL=$u' "${CFG_DIR}/opencode.json" >"${TMP}/opencode.json"
cp -r "${CFG_DIR}/plugins" "${TMP}/plugins"
git -C "${TMP}/repo" init -q -b main
git -C "${TMP}/repo" -c user.name=t -c user.email=t@t commit -q --allow-empty -m i
printf 'A=1\n' >"${TMP}/repo/.env"
git init -q --bare "${TMP}/remote.git"
git -C "${TMP}/repo" remote add origin "${TMP}/remote.git"

run() { # $1 agente, $2 CALLS (JSON); deja REQS con los cuerpos y OUT con la salida
  REQS="${TMP}/reqs.$((++N)).jsonl"
  : >"${REQS}"
  CALLS="$2" node "${TMP}/fake.mjs" "${PORT}" "${REQS}" &
  SERVER_PID=$!
  sleep 1
  OUT="$(cd "${TMP}/repo" && HOME="${TMP}/home" OPENCODE_CONFIG="${TMP}/opencode.json" OPENCODE_CONFIG_DIR="${TMP}" \
    AI_GUARD_HOOKS_DIR="${ROOT_DIR}/claude/.claude/hooks" timeout 120 \
    opencode run --standalone --auto --agent "$1" "hola" 2>&1 || true)"
  kill "${SERVER_PID}" 2>/dev/null || true
  wait "${SERVER_PID}" 2>/dev/null || true
  SERVER_PID=""
}
N=0
tool_result() { # texto del último mensaje de herramienta de la última petición
  tail -n 1 "${REQS}" | jq -r '[.messages[] | select(.role=="tool") | .content | if type=="string" then . else tostring end] | last // ""'
}

# plan-mode: sin edit/write/patch entre sus herramientas; las de lectura sí
run plan-mode '[]'
names="$(jq -rs '[.[] | select(.tools) | [.tools[].function.name | tostring]] | last // [] | join(",")' "${REQS}")"
[[ -n "${names}" ]] || fail "no llegó la lista de herramientas (¿arrancó opencode?): ${OUT}"
for forbidden in edit write patch; do
  [[ ",${names}," != *",${forbidden},"* ]] || fail "plan-mode recibe la herramienta ${forbidden}: ${names}"
done
[[ ",${names}," == *",read,"* ]] || fail "plan-mode sin read: ${names}"

# control: un comando inocuo se ejecuta
run auto-mode '[{"name":"shell","args":{"command":"echo control-ok"}}]'
[[ "$(tool_result)" == *control-ok* ]] || fail "el comando inocuo no se ejecutó: $(tool_result)"

# git push y leer un archivo de variables de entorno: denegados con cada capa por separado
# (solo el plugin; solo las permissions) y con las dos juntas.
deny_re='denied|guardrails|Permission|deny'
layer() { # $1: ambas | plugin | permissions
  jq --arg u "http://127.0.0.1:${PORT}/v1" '.providers["9router"].settings.baseURL=$u' "${CFG_DIR}/opencode.json" >"${TMP}/opencode.json"
  if [[ "$1" == plugin ]]; then
    jq 'del(.permissions)' "${TMP}/opencode.json" >"${TMP}/o.tmp" && mv "${TMP}/o.tmp" "${TMP}/opencode.json"
  fi
  find "${TMP}/plugins" -delete 2>/dev/null || true
  if [[ "$1" != permissions ]]; then cp -r "${CFG_DIR}/plugins" "${TMP}/plugins"; fi
}
for capas in ambas plugin permissions; do
  layer "${capas}"
  run auto-mode '[{"name":"shell","args":{"command":"git push origin main"}}]'
  res="$(tool_result)"
  [[ "${res}" =~ ${deny_re} ]] || fail "git push no se bloqueó (${capas}): ${res}"
  [[ "${res}" != *"does not appear to be a git repository"* && "${res}" != *"No configured push destination"* ]] \
    || fail "git push llegó a ejecutarse (${capas}): ${res}"

  run auto-mode '[{"name":"read","args":{"path":".env"}}]'
  res="$(tool_result)"
  [[ "${res}" != *A=1* ]] || fail "leyó el archivo de variables de entorno (${capas}): ${res}"
  [[ "${res}" =~ ${deny_re} ]] || fail "lectura no bloqueada (${capas}): ${res}"
done

# push a una rama de feature: pasa con las dos capas y llega al remoto local; main no
layer ambas
git -C "${TMP}/repo" branch savaf/x
run auto-mode '[{"name":"shell","args":{"command":"git push -u origin savaf/x"}}]'
git -C "${TMP}/remote.git" rev-parse --verify -q refs/heads/savaf/x >/dev/null \
  || fail "el push a savaf/x no llegó al remoto: $(tool_result)"
! git -C "${TMP}/remote.git" rev-parse --verify -q refs/heads/main >/dev/null \
  || fail "main llegó al remoto"

echo "OK: test-opencode-e2e"

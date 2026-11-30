#!/usr/bin/env bash
# Crea ~/.config/9router.env (la clave de 9router, fuera del repo) desde la contraseña del
# elemento `9router` de Bitwarden. Un archivo existente no se toca y ningún fallo aborta el
# bootstrap. Pide la contraseña maestra, así que sin terminal se omite.
ensure_9router_env() {
  local file="${HOME}/.config/9router.env" session="${BW_SESSION:-}" opened=0 status key=""
  [[ -e "${file}" ]] && return 0
  # bw viene de mise y sus shims pueden no estar en el PATH del bootstrap.
  local PATH="${PATH}:${HOME}/.local/share/mise/shims"
  exists bw || { log "9router: sin bw (Bitwarden CLI); no se crea ${file}."; return 0; }
  [[ "${NINEROUTER_TTY:-}" == 1 ]] || { [[ -z "${NINEROUTER_TTY:-}" && -t 0 ]]; } \
    || { log "9router: sin terminal; re-ejecuta el bootstrap en una para crear ${file}."; return 0; }

  status="$(bw status 2>/dev/null || true)"
  if [[ "${status}" != *'"status":"unlocked"'* ]]; then
    log "9router: Bitwarden pide tu acceso para leer la clave (servidor propio o EU: antes 'bw config server <url>')."
    if [[ "${status}" == *'"status":"unauthenticated"'* ]]; then
      session="$(bw login --raw)" || session=""
    else
      session="$(bw unlock --raw)" || session=""
    fi
    [[ -n "${session}" ]] || { log "9router: Bitwarden no se desbloqueó; se omite."; return 0; }
    opened=1
  fi

  BW_SESSION="${session}" bw sync >/dev/null 2>&1 || log "9router: no pude sincronizar; uso la copia local."
  key="$(BW_SESSION="${session}" bw get password 9router)" || key=""
  if ((opened)); then
    bw lock >/dev/null 2>&1 || log "9router: no pude bloquear Bitwarden; hazlo con 'bw lock'."
  fi
  [[ -n "${key}" ]] || { log "9router: no hay contraseña en el elemento '9router' de Bitwarden; se omite."; return 0; }

  mkdir -p "$(dirname "${file}")"
  (
    umask 077
    printf 'ANTHROPIC_BASE_URL=https://9router.savaf.cloud\nANTHROPIC_AUTH_TOKEN=%q\n' "${key}" >"${file}"
  )
  log "9router: ${file} creado."
}

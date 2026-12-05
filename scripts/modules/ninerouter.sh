#!/usr/bin/env bash
# Crea ~/.config/9router.env (la clave de 9router, fuera del repo) desde la contraseña del
# elemento `9router` de Bitwarden. Un env existente no se toca y ningún fallo aborta el
# bootstrap. Pide la contraseña maestra, así que sin terminal se omite.
# Junto al env mantiene ~/.config/9router.key (solo la clave, modo 600): opencode la lee con
# {file:~/.config/9router.key} porque no puede apuntar a un archivo de líneas VAR=valor.
# Sobre 9router.key: nunca se escribe a través de un symlink, se crea en atómico (temporal en el
# mismo directorio con umask 077 y mv), uno vacío se regenera, el modo se corrige a 600 y una
# clave no vacía distinta del env se conserva con un aviso (sin valores).
write_9router_key() { # $1 clave; crea o corrige ~/.config/9router.key
  local dir="${HOME}/.config" file="${HOME}/.config/9router.key" key="$1" tmp
  [[ -n "${key}" ]] || return 0
  if [[ -L "${file}" ]]; then
    log "9router: ${file} es un symlink; no se toca."
    return 0
  fi
  if [[ -e "${file}" ]]; then
    [[ -f "${file}" ]] || { log "9router: ${file} no es un archivo regular; no se toca."; return 0; }
    if [[ -s "${file}" ]]; then
      [[ "$(stat -c %a "${file}" 2>/dev/null || stat -f %Lp "${file}")" == 600 ]] || chmod 600 "${file}"
      [[ "$(cat "${file}")" == "${key}" ]] \
        || log "9router: ${file} difiere de ANTHROPIC_AUTH_TOKEN; se conserva. Para rotar, borra 9router.env y 9router.key y re-ejecuta el bootstrap."
      return 0
    fi
  fi
  (umask 077 && mkdir -p "${dir}") || return 0
  tmp="$(umask 077 && mktemp "${dir}/.9router.key.XXXXXX")" || return 0
  if printf '%s' "${key}" >"${tmp}" && chmod 600 "${tmp}" && mv -f "${tmp}" "${file}"; then
    log "9router: ${file} creado."
  else
    command rm -f "${tmp}"
  fi
}

# El token del env sin ejecutarlo: solo la línea ANTHROPIC_AUTH_TOKEN=..., con el escapado de
# printf %q (\x -> x). Cualquier otra forma (comillas, $'...') falla cerrado: sin salida.
read_9router_token() { # $1 archivo
  local raw
  raw="$(sed -n 's/^ANTHROPIC_AUTH_TOKEN=//p' "$1" 2>/dev/null | tail -n 1)"
  case "${raw}" in
    '' | \$* | \'* | \"*) return 0 ;;
  esac
  printf '%s' "${raw}" | sed 's/\\\(.\)/\1/g'
}

ensure_9router_env() {
  local file="${HOME}/.config/9router.env" session="${BW_SESSION:-}" opened=0 status key=""
  if [[ -e "${file}" ]]; then
    # El env ya existe: la clave se deriva de él, sin tocar Bitwarden.
    key="$(read_9router_token "${file}")"
    [[ -z "${key}" ]] || write_9router_key "${key}"
    return 0
  fi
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

  (umask 077 && mkdir -p "$(dirname "${file}")") || return 0
  (
    umask 077
    printf 'ANTHROPIC_BASE_URL=https://9router.savaf.cloud\nANTHROPIC_AUTH_TOKEN=%q\n' "${key}" >"${file}"
  )
  log "9router: ${file} creado."
  write_9router_key "${key}"
}

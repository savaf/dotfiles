#!/usr/bin/env bash
set -euo pipefail

# Plan de limpieza, SOLO LECTURA: por cada rama local dice el estado de su PR, el worktree que la
# usa, si está sucio y cuántos commits no están en ningún remoto. No borra ni modifica nada.
# Uso: plan.sh [--tsv]   (en la raíz de un repo o de uno de sus worktrees). JSON por defecto.
FORMAT=json
[[ "${1:-}" == "--tsv" ]] && FORMAT=tsv

command -v gh >/dev/null 2>&1 || { echo "plan.sh: falta gh" >&2; exit 1; }
git rev-parse --git-dir >/dev/null 2>&1 || { echo "plan.sh: no es un repo git" >&2; exit 1; }

# Rama por defecto, de la fuente más fiable a la menos: origin/HEAD, init.defaultBranch y la rama
# del worktree principal. Además se protegen siempre main, master, trunk, develop, staging,
# production, release/* y todas esas fuentes: sin origin/HEAD la elegida puede ser errónea.
exists() { git show-ref --verify --quiet "refs/heads/$1"; }
default="$(git symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null || true)"
default="${default#origin/}"
main_wt_branch="$(git worktree list --porcelain | awk '/^branch /{print substr($0, 8); exit} /^$/{exit}')"
main_wt_branch="${main_wt_branch#refs/heads/}"
protected=" main master trunk "
for c in "${default}" "$(git config --get init.defaultBranch || true)" "${main_wt_branch}"; do
  [[ -z "${c}" ]] || protected+="${c} "
  [[ -n "${default}" ]] || { exists "${c:-/}" && default="${c}"; } || true
done
if [[ -z "${default}" ]]; then
  for c in main master trunk; do exists "${c}" && { default="${c}"; break; }; done
fi
current="$(git branch --show-current)"
# Con HEAD desacoplado `current` queda vacío: se protege la rama de cada worktree en uso.
detached=0
[[ -n "${current}" ]] || detached=1

# Ramas que algún worktree está usando sin que salgan como `branch` en el porcelain: durante un
# rebase, bisect o similar HEAD está desacoplado. Se leen del gitdir de CADA worktree.
busy=$'\n'
while IFS= read -r wtp; do
  [[ -n "${wtp}" ]] || continue
  gd="$(git -C "${wtp}" rev-parse --absolute-git-dir 2>/dev/null || true)"
  [[ -n "${gd}" ]] || continue
  for f in "${gd}/rebase-merge/head-name" "${gd}/rebase-apply/head-name" "${gd}/BISECT_START"; do
    [[ -r "${f}" ]] || continue
    r="$(head -n1 "${f}")"
    busy+="${r#refs/heads/}"$'\n'
  done
done < <(git worktree list --porcelain | awk '/^worktree /{print substr($0, 10)}')

# Ramas base de algún PR (cualquier estado): no se borran aunque su nombre sea libre. Falla
# cerrado: si la consulta falla o llega al límite (puede haber más PRs) no se emite ningún plan.
pr_limit="${BRANCH_CLEANUP_PR_LIMIT:-1000}"
if ! bases_raw="$(gh pr list --state all --limit "${pr_limit}" --json baseRefName --jq '.[].baseRefName' 2>&1)"; then
  echo "plan.sh: falló la consulta de PRs (bases): ${bases_raw}" >&2
  exit 1
fi
if [[ -n "${bases_raw}" && "$(printf '%s\n' "${bases_raw}" | wc -l)" -ge "${pr_limit}" ]]; then
  echo "plan.sh: ${pr_limit} PRs o más: la lista puede estar truncada; sube BRANCH_CLEANUP_PR_LIMIT" >&2
  exit 1
fi
bases=$'\n'"${bases_raw}"$'\n'

# Cabezas de las ramas protegidas que existen: lo que ya llegó a ellas no cuelga de nadie.
prot_refs=()
for c in ${protected}; do exists "${c}" && prot_refs+=("refs/heads/${c}"); done

# Ramas locales que cuelgan de $1 (la tienen como ancestro y su punta es otra). Nada si lo que
# tiene $1 ya está en una rama protegida: entonces no cuelga de ella ninguna rama de trabajo.
dependents_of() {
  local b="$1" o
  [[ -n "$(git rev-list -1 "refs/heads/${b}" --not ${prot_refs[@]+"${prot_refs[@]}"})" ]] || return 0
  while IFS= read -r o; do
    [[ "${o}" != "${b}" ]] || continue
    [[ "$(git rev-parse "refs/heads/${o}")" != "$(git rev-parse "refs/heads/${b}")" ]] || continue
    git merge-base --is-ancestor "refs/heads/${b}" "refs/heads/${o}" && printf '%s\n' "${o}"
  done < <(git for-each-ref --format='%(refname:short)' refs/heads)
  return 0
}
is_protected_name() {
  [[ "${protected}" == *" $1 "* ]] && return 0
  case "$1" in develop|staging|production|release/*) return 0 ;; esac
  return 1
}

# Imprime "ruta<TAB>1|0" (1 = worktree principal) del worktree que tiene la rama, o nada.
worktree_of() {
  git worktree list --porcelain | awk -v ref="refs/heads/$1" '
    /^worktree / { path = substr($0, 10); n++ }
    $0 == "branch " ref { printf "%s\t%d\n", path, (n == 1); exit }'
}

json_str() { printf '"%s"' "$(printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g')"; }

rows="$(mktemp)"
trap 'rm -f "${rows}"' EXIT

while IFS= read -r b; do
  [[ -n "${b}" ]] || continue
  tip="$(git rev-parse "refs/heads/${b}")"

  prs="$(gh pr list --head "${b}" --state all --json number,state,headRefOid \
    --jq '.[] | "\(.state) \(.number) \(.headRefOid)"')"
  pr_state=none pr_number="" pr_oid=""
  # OPEN primero: un PR abierto manda aunque otro PR de la rama esté fusionado.
  for s in OPEN MERGED CLOSED; do
    line="$(printf '%s\n' "${prs}" | grep -m1 "^${s} " || true)"
    if [[ -n "${line}" ]]; then
      pr_state="$(printf '%s' "${s}" | tr '[:upper:]' '[:lower:]')"
      read -r _ pr_number pr_oid <<<"${line}"
      break
    fi
  done

  # Un PR fusionado cuya punta es la de la rama ya está subido aunque el remoto se borrara.
  if [[ "${pr_state}" == merged && "${pr_oid}" == "${tip}" ]]; then
    unpushed=0
  else
    unpushed="$(git rev-list --count "refs/heads/${b}" --not --remotes)"
  fi

  wt="" is_main=0 dirty=0
  wt_info="$(worktree_of "${b}")"
  if [[ -n "${wt_info}" ]]; then
    wt="${wt_info%%$'\t'*}" is_main="${wt_info##*$'\t'}"
    # Si no se puede leer el estado (worktree movido o borrado) no se asume limpio.
    if st="$(git -C "${wt}" status --porcelain 2>/dev/null)"; then
      [[ -z "${st}" ]] || dirty=1
    else
      dirty=2
    fi
  fi

  if is_protected_name "${b}"; then action=keep reason="rama por defecto o de integración"
  elif [[ "${busy}" == *$'\n'"${b}"$'\n'* ]]; then action=keep reason="rebase o bisect en curso"
  elif [[ "${bases}" == *$'\n'"${b}"$'\n'* ]]; then action=keep reason="base de un PR"
  elif [[ "${detached}" == 1 && -n "${wt}" ]]; then action=keep reason="worktree en uso con HEAD actual desacoplado"
  elif [[ "${b}" == "${current}" ]]; then action=keep reason="rama actual"
  elif [[ "${is_main}" == 1 ]]; then action=keep reason="en uso por el worktree principal"
  elif [[ "${pr_state}" == open ]]; then action=keep reason="PR abierto"
  elif [[ "${pr_state}" == none ]]; then action=keep reason="sin PR"
  elif [[ "${dirty}" == 2 ]]; then action=blocked reason="no se puede leer el estado del worktree"
  elif [[ "${dirty}" == 1 ]]; then action=blocked reason="worktree con cambios sin commitear"
  elif [[ "${pr_state}" == merged ]]; then action=delete reason="PR fusionado"
  else action=ask reason="PR cerrado sin fusionar"
  fi

  printf '%s\x1f%s\x1f%s\x1f%s\x1f%s\x1f%s\x1f%s\x1f%s\x1f%s\n' "${b}" "${action}" "${pr_state}" \
    "${pr_number}" "${wt}" "${dirty}" "${unpushed}" "${reason}" "${is_main}" >>"${rows}"
done < <(git for-each-ref --format='%(refname:short)' refs/heads)

# Segunda pasada: una rama con ramas locales colgando de ella solo es candidata si TODAS son
# también delete en este mismo plan y no tienen commits sin subir. Si cualquiera es keep, ask,
# blocked, sin PR o tiene commits sin subir, la rama sigue en keep (es lo seguro: p. ej. una hija
# abandonada sin PR). Con eso, un padre y su hija fusionados salen juntos en un solo plan.
# Fichero interno separado por \x1f (no es espacio, así `read` no colapsa los campos vacíos).
field() { awk -F'\037' -v b="$1" -v n="$2" '$1 == b { print $n; exit }' "${rows}"; }
first=1
if [[ "${FORMAT}" == json ]]; then
  printf '{"default":%s,"current":%s,"branches":[' "$(json_str "${default}")" "$(json_str "${current}")"
fi
while IFS=$'\x1f' read -r b action pr_state pr_number wt dirty unpushed reason is_main; do
  if [[ "${action}" == delete || "${action}" == ask ]]; then
    while IFS= read -r d; do
      [[ -n "${d}" ]] || continue
      if [[ "$(field "${d}" 2)" != delete || "$(field "${d}" 7)" != 0 ]]; then
        action=keep reason="otras ramas locales cuelgan de ella"
        break
      fi
    done < <(dependents_of "${b}")
  fi
  if [[ "${FORMAT}" == tsv ]]; then
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "${b}" "${action}" "${pr_state}" "${pr_number}" \
      "${wt}" "${dirty}" "${unpushed}" "${reason}"
  else
    [[ ${first} -eq 1 ]] || printf ','
    first=0
    printf '{"branch":%s,"action":%s,"reason":%s,"pr_state":"%s","pr_number":%s,"worktree":%s,"worktree_is_main":%s,"dirty":%s,"unpushed":%s}' \
      "$(json_str "${b}")" "$(json_str "${action}")" "$(json_str "${reason}")" "${pr_state}" \
      "${pr_number:-null}" "$([[ -n "${wt}" ]] && json_str "${wt}" || echo null)" \
      "$([[ "${is_main}" == 1 ]] && echo true || echo false)" \
      "$([[ "${dirty}" != 0 ]] && echo true || echo false)" "${unpushed}"
  fi
done <"${rows}"

if [[ "${FORMAT}" == json ]]; then printf ']}\n'; fi
exit 0

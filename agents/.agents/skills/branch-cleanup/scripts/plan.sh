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
# del worktree principal. Además se protegen siempre main, master, trunk y todas esas fuentes,
# porque sin origin/HEAD la elegida puede ser errónea: nunca se propone borrarlas.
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
top="$(git rev-parse --show-toplevel)"
# Con HEAD desacoplado `current` queda vacío: se protege la rama de cada worktree en uso.
detached=0
[[ -n "${current}" ]] || detached=1

# Imprime "ruta<TAB>1|0" (1 = worktree principal) del worktree que tiene la rama, o nada.
worktree_of() {
  git worktree list --porcelain | awk -v ref="refs/heads/$1" '
    /^worktree / { path = substr($0, 10); n++ }
    $0 == "branch " ref { printf "%s\t%d\n", path, (n == 1); exit }'
}

json_str() { printf '"%s"' "$(printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g')"; }

first=1
if [[ "${FORMAT}" == json ]]; then
  printf '{"default":%s,"current":%s,"branches":[' "$(json_str "${default}")" "$(json_str "${current}")"
fi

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
    [[ -z "$(git -C "${wt}" status --porcelain)" ]] || dirty=1
  fi

  if [[ "${protected}" == *" ${b} "* ]]; then action=keep reason="rama por defecto"
  elif [[ "${detached}" == 1 && -n "${wt}" && "${wt}" == "${top}" ]]; then
    action=blocked reason="HEAD desacoplado en su worktree"
  elif [[ "${detached}" == 1 && -n "${wt}" ]]; then action=keep reason="worktree en uso con HEAD actual desacoplado"
  elif [[ "${b}" == "${current}" ]]; then action=keep reason="rama actual"
  elif [[ "${is_main}" == 1 ]]; then action=keep reason="en uso por el worktree principal"
  elif [[ "${pr_state}" == open ]]; then action=keep reason="PR abierto"
  elif [[ "${pr_state}" == none ]]; then action=keep reason="sin PR"
  elif [[ "${dirty}" == 1 ]]; then action=blocked reason="worktree con cambios sin commitear"
  elif [[ "${pr_state}" == merged ]]; then action=delete reason="PR fusionado"
  else action=ask reason="PR cerrado sin fusionar"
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
      "$([[ "${dirty}" == 1 ]] && echo true || echo false)" "${unpushed}"
  fi
done < <(git for-each-ref --format='%(refname:short)' refs/heads)

if [[ "${FORMAT}" == json ]]; then printf ']}\n'; fi
exit 0

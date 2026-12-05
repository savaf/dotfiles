#!/usr/bin/env bash
set -euo pipefail

# Aplica la limpieza SOLO a las ramas indicadas y SOLO con --confirmed, que la skill pone
# únicamente después de que el usuario confirme. Vuelve a calcular el plan y rechaza lo que no sea
# delete/ask (rama por defecto, actual, sucia, abierta, sin PR). No toca ramas remotas.
# Uso: apply.sh --confirmed [--dry-run] [--include-unpushed] <rama>...
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
confirmed=0 dry=0 unpushed_ok=0 branches=()
for a in "$@"; do
  case "${a}" in
    --confirmed) confirmed=1 ;;
    --dry-run) dry=1 ;;
    --include-unpushed) unpushed_ok=1 ;;
    -*) echo "apply.sh: bandera desconocida ${a}" >&2; exit 2 ;;
    *) branches+=("${a}") ;;
  esac
done
[[ ${confirmed} -eq 1 ]] || { echo "apply.sh: sin --confirmed no se borra nada" >&2; exit 2; }
[[ ${#branches[@]} -gt 0 ]] || { echo "apply.sh: faltan ramas" >&2; exit 2; }

# Hijas primero: una rama va después de las que cuelgan de ella (las más profundas antes). Se
# ordena por el número de ramas pedidas que son su ancestro, de mayor a menor.
ordered=()
while IFS= read -r line; do ordered+=("${line#*$'\t'}"); done < <(
  for b in "${branches[@]}"; do
    depth=0
    for o in "${branches[@]}"; do
      [[ "${o}" != "${b}" ]] || continue
      git merge-base --is-ancestor "refs/heads/${o}" "refs/heads/${b}" 2>/dev/null &&
        [[ "$(git rev-parse "refs/heads/${o}" 2>/dev/null)" != "$(git rev-parse "refs/heads/${b}" 2>/dev/null)" ]] &&
        depth=$((depth + 1))
    done
    printf '%s\t%s\n' "$((1000 - depth))" "${b}"
  done | sort -n -s -k1,1
)

rc=0
for b in "${ordered[@]}"; do
  # El plan se recalcula antes de CADA borrado: si falla (p. ej. gh), no se borra nada más.
  plan="$("${HERE}/plan.sh" --tsv)" || { echo "apply.sh: plan.sh falló; no se borra ${b}" >&2; exit 1; }
  row="$(printf '%s\n' "${plan}" | awk -F'\t' -v b="${b}" '$1 == b')"
  if [[ -z "${row}" ]]; then echo "rechazada ${b}: no existe"; rc=1; continue; fi
  # awk y no read: con IFS=tab los campos vacíos (pr, worktree) se colapsarían.
  action="$(printf '%s' "${row}" | awk -F'\t' '{print $2}')"
  wt="$(printf '%s' "${row}" | awk -F'\t' '{print $5}')"
  unpushed="$(printf '%s' "${row}" | awk -F'\t' '{print $7}')"
  reason="$(printf '%s' "${row}" | awk -F'\t' '{print $8}')"
  if [[ "${action}" != delete && "${action}" != ask ]]; then
    echo "rechazada ${b}: ${reason}"; rc=1; continue
  fi
  if [[ "${unpushed}" -gt 0 && ${unpushed_ok} -eq 0 ]]; then
    echo "rechazada ${b}: ${unpushed} commit(s) sin subir (usa --include-unpushed)"; rc=1; continue
  fi
  if [[ ${dry} -eq 1 ]]; then
    [[ -z "${wt}" ]] || echo "borraría worktree ${wt}"
    echo "borraría rama ${b}"; continue
  fi
  if [[ -n "${wt}" ]]; then
    git worktree remove "${wt}" || { echo "falló worktree ${wt}"; rc=1; continue; }
  fi
  # Un PR fusionado por squash no es ancestro de la base: -d no sirve, y el plan ya lo verificó.
  git branch -D "${b}"
done
exit "${rc}"

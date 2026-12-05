#!/usr/bin/env bash
set -euo pipefail

# Tests de la skill branch-cleanup con repos temporales (mktemp) y un `gh` simulado.
# El gh falso responde `gh pr list --head <rama>` con las líneas "ESTADO número oid [base]" de
# $FAKE_GH/<rama> (el formato que deja el --jq real). No toca repos ni credenciales reales.
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
S="${ROOT_DIR}/agents/.agents/skills/branch-cleanup/scripts"
TMP="$(mktemp -d)"
trap 'rm -rf "${TMP}"' EXIT

fail() { echo "FAIL: $*"; exit 1; }
command -v jq >/dev/null 2>&1 || { echo "SKIP: falta jq"; exit 0; }

export FAKE_GH="${TMP}/gh"
mkdir -p "${TMP}/bin" "${FAKE_GH}"
cat >"${TMP}/bin/gh" <<'EOF'
#!/usr/bin/env bash
[[ "$1 $2" == "pr list" ]] || exit 1
head=""
while [[ $# -gt 0 ]]; do [[ "$1" == --head ]] && { head="$2"; break; }; shift; done
if [[ -z "${head}" ]]; then # consulta de bases: una por línea (4.º campo "ESTADO n oid base")
  [[ -e "${FAKE_GH_FAIL_BASES:-/nonexistent}" ]] && { echo "gh: simulated failure" >&2; exit 1; }
  cat "${FAKE_GH}"/* 2>/dev/null | awk 'NF >= 4 { print $4 }'
  exit 0
fi
[[ -f "${FAKE_GH}/${head}" ]] && cat "${FAKE_GH}/${head}"
exit 0
EOF
chmod +x "${TMP}/bin/gh"
export PATH="${TMP}/bin:${PATH}"
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t

# Remoto bare + clon con main publicado.
git init -q --bare -b main "${TMP}/remote.git"
git clone -q "${TMP}/remote.git" "${TMP}/repo" 2>/dev/null
cd "${TMP}/repo"
git checkout -q -b main 2>/dev/null || true
git commit -q --allow-empty -m base
git push -q -u origin main
git remote set-head origin main >/dev/null

# Rama con un commit propio; la publica si $2 = push.
mk() { # $1 rama, $2 push|local
  git checkout -q -b "$1" main
  git commit -q --allow-empty -m "work $1"
  [[ "${2:-}" == push ]] && git push -q origin "$1"
  git checkout -q main
}
pr() { echo "$2 $3 $(git rev-parse "$1")" >"${FAKE_GH}/$1"; } # rama ESTADO número

mk merged-wt push; pr merged-wt MERGED 1
mk merged-nowt;    pr merged-nowt MERGED 2
mk closed-b push;  pr closed-b CLOSED 3
mk open-b push;    pr open-b OPEN 4
mk nopr push
mk dirty-b push;   pr dirty-b MERGED 5
mk unpushed-b;     pr unpushed-b CLOSED 6
git worktree add -q "${TMP}/wt-merged" merged-wt
git worktree add -q "${TMP}/wt-dirty" dirty-b
echo x >"${TMP}/wt-dirty/new.txt"
# Un commit posterior al PR fusionado cuenta como sin subir.
git checkout -q -b late main; git commit -q --allow-empty -m late; git checkout -q main
echo "MERGED 7 0000000000000000000000000000000000000000" >"${FAKE_GH}/late"

before="$(git for-each-ref refs/heads | sha256sum)"
plan="$("${S}/plan.sh")"
[[ "$(git for-each-ref refs/heads | sha256sum)" == "${before}" ]] || fail "plan.sh modificó refs"
echo "${plan}" | jq -e . >/dev/null || fail "JSON inválido"

f() { echo "${plan}" | jq -r --arg b "$1" ".branches[] | select(.branch==\$b) | $2"; }
[[ "$(f merged-wt .action)" == delete ]] || fail "merged-wt debía ser delete"
[[ "$(f merged-wt .worktree)" == "${TMP}/wt-merged" ]] || fail "merged-wt: worktree"
[[ "$(f merged-nowt .action)" == delete ]] || fail "merged-nowt debía ser delete"
[[ "$(f merged-nowt .worktree)" == null ]] || fail "merged-nowt sin worktree"
[[ "$(f closed-b .action)" == ask ]] || fail "closed-b debía ser ask"
[[ "$(f open-b .action)" == keep ]] || fail "open-b debía ser keep"
[[ "$(f nopr .action)" == keep && "$(f nopr .pr_state)" == none ]] || fail "nopr debía ser keep/none"
[[ "$(f dirty-b .action)" == blocked && "$(f dirty-b .dirty)" == true ]] || fail "dirty-b debía ser blocked"
[[ "$(f unpushed-b .unpushed)" == 1 ]] || fail "unpushed-b debía tener 1 commit sin subir"
[[ "$(f late .unpushed)" == 1 ]] || fail "late: punta distinta de la del PR cuenta como sin subir"
[[ "$(f main .action)" == keep && "$(f main .reason)" == "rama por defecto o de integración" ]] || fail "main: keep"
[[ "$(echo "${plan}" | jq -r .default)" == main ]] || fail "default"

# La rama actual y la por defecto nunca son candidatas, aunque tengan PR fusionado.
git checkout -q merged-nowt
[[ "$("${S}/plan.sh" | jq -r '.branches[] | select(.branch=="merged-nowt") | .action')" == keep ]] ||
  fail "la rama actual debía ser keep"
git checkout -q main

# apply.sh: sin --confirmed no borra nada.
"${S}/apply.sh" merged-nowt >/dev/null 2>&1 && fail "apply sin --confirmed debía fallar"
git show-ref --verify --quiet refs/heads/merged-nowt || fail "apply sin --confirmed borró"

# --dry-run no borra.
"${S}/apply.sh" --confirmed --dry-run merged-nowt >/dev/null
git show-ref --verify --quiet refs/heads/merged-nowt || fail "dry-run borró"

# Rechaza rama sucia, abierta, por defecto, sin subir.
for b in dirty-b open-b main unpushed-b; do
  "${S}/apply.sh" --confirmed "${b}" >/dev/null 2>&1 && fail "apply aceptó ${b}"
  git show-ref --verify --quiet "refs/heads/${b}" || fail "apply borró ${b}"
done
[[ -d "${TMP}/wt-dirty" ]] || fail "apply quitó el worktree sucio"

# Borra rama fusionada con su worktree; no toca el remoto.
"${S}/apply.sh" --confirmed merged-wt merged-nowt >/dev/null
git show-ref --verify --quiet refs/heads/merged-wt && fail "merged-wt sigue"
git show-ref --verify --quiet refs/heads/merged-nowt && fail "merged-nowt sigue"
[[ ! -d "${TMP}/wt-merged" ]] || fail "worktree limpio no se quitó"
git ls-remote --exit-code --heads origin merged-wt >/dev/null || fail "se borró la rama remota"

# --include-unpushed permite borrar con commits sin subir (la skill los nombra antes).
"${S}/apply.sh" --confirmed --include-unpushed unpushed-b >/dev/null
git show-ref --verify --quiet refs/heads/unpushed-b && fail "unpushed-b sigue"

# ---- Casos de la revisión: cada uno con su repo ----
newrepo() { # $1 dir; repo sin remoto, rama inicial $2 (por defecto main)
  rm -f "${FAKE_GH}"/*
  git init -q -b "${2:-main}" "$1"
  cd "$1"
  git commit -q --allow-empty -m base
}
plan_of() { "${S}/plan.sh"; }
act() { echo "$plan" | jq -r --arg b "$1" '.branches[] | select(.branch==$b) | .action'; }

# (1) Varios PRs para la rama: uno abierto manda sobre uno fusionado con otra punta.
newrepo "${TMP}/r1"
git checkout -q -b multi; git commit -q --allow-empty -m w; git checkout -q main
echo "MERGED 10 1111111111111111111111111111111111111111" >"${FAKE_GH}/multi"
echo "OPEN 11 $(git rev-parse multi)" >>"${FAKE_GH}/multi"
plan="$(plan_of)"
[[ "$(act multi)" == keep ]] || fail "(1) con un PR abierto nunca debe ser delete (fue $(act multi))"
echo "$plan" | jq -e '.branches[] | select(.branch=="multi") | .pr_state=="open"' >/dev/null || fail "(1) pr_state open"
# Con el abierto primero en la salida de gh el resultado es el mismo.
{ echo "OPEN 11 $(git rev-parse multi)"; echo "MERGED 10 1111111111111111111111111111111111111111"; } >"${FAKE_GH}/multi"
plan="$(plan_of)"; [[ "$(act multi)" == keep ]] || fail "(1) orden inverso"
"${S}/apply.sh" --confirmed multi >/dev/null 2>&1 && fail "(1) apply aceptó multi"

# (2) Sin origin/HEAD: trunk (sin remoto) nunca es candidata, ni main ni master.
newrepo "${TMP}/r2" trunk
for b in main master develop; do git branch "$b"; echo "MERGED 20 $(git rev-parse "$b")" >"${FAKE_GH}/$b"; done
echo "MERGED 21 $(git rev-parse trunk)" >"${FAKE_GH}/trunk"
git checkout -q -b work
git config init.defaultBranch develop
plan="$(plan_of)"
for b in trunk main master develop; do
  [[ "$(act "$b")" == keep ]] || fail "(2) ${b} protegida, fue $(act "$b")"
done
# trunk protegida también cuando el repo principal está en otra rama.
git worktree add -q "${TMP}/r2-wt" -b other
cd "${TMP}/r2-wt"
plan="$(plan_of)"
[[ "$(act trunk)" == keep ]] || fail "(2) trunk desde otro worktree"
cd "${TMP}/r2"; git config --unset init.defaultBranch
"${S}/apply.sh" --confirmed trunk main master >/dev/null 2>&1 && fail "(2) apply aceptó una protegida"
git show-ref --verify --quiet refs/heads/trunk || fail "(2) apply borró trunk"

# (3) HEAD desacoplado: no queda sin protección ninguna rama con worktree.
newrepo "${TMP}/r3"
git checkout -q -b used; git commit -q --allow-empty -m w; git checkout -q main
git checkout -q -b free;  git commit -q --allow-empty -m w; git checkout -q main
for b in used free; do echo "MERGED 30 $(git rev-parse "$b")" >"${FAKE_GH}/$b"; done
git worktree add -q "${TMP}/r3-wt" used
git checkout -q --detach
plan="$(plan_of)"
[[ "$(echo "$plan" | jq -r .current)" == "" ]] || fail "(3) current debía estar vacío"
[[ "$(act used)" == keep ]] || fail "(3) la rama de un worktree en uso debía ser keep (fue $(act used))"
[[ "$(act free)" == delete ]] || fail "(3) free (sin worktree) sigue siendo delete"
"${S}/apply.sh" --confirmed used >/dev/null 2>&1 && fail "(3) apply aceptó used"
[[ -d "${TMP}/r3-wt" ]] || fail "(3) apply quitó un worktree en uso"
# Con HEAD desacoplado en el worktree de used, free (sin worktree) sigue siendo delete.
cd "${TMP}/r3-wt"; git checkout -q --detach
plan="$(plan_of)"
[[ "$(act free)" == delete ]] || fail "(3) free desde el worktree desacoplado"

# (4) Nombres raros: git rechaza tab y salto de línea; comillas sí las acepta.
newrepo "${TMP}/r4"
git branch "$(printf 'a\tb')" 2>/dev/null && fail "(4) git aceptó un tab" || true
git branch "$(printf 'a\nb')" 2>/dev/null && fail "(4) git aceptó un salto de línea" || true
git branch 'q"uote'
printf 'MERGED 40 %s\n' "$(git rev-parse 'q"uote')" >"${FAKE_GH}/q\"uote"
git branch quote-safe; printf 'OPEN 41 %s\n' "$(git rev-parse quote-safe)" >"${FAKE_GH}/quote-safe"
plan="$(plan_of)"
echo "$plan" | jq -e . >/dev/null || fail "(4) JSON inválido con comillas"
[[ "$(act 'q"uote')" == delete ]] || fail "(4) q\"uote debía ser delete"
"${S}/apply.sh" --confirmed 'q"uote' >/dev/null
git show-ref --verify --quiet 'refs/heads/q"uote' && fail "(4) q\"uote sigue"
git show-ref --verify --quiet refs/heads/quote-safe || fail "(4) apply borró otra rama"

# (5) Rebase en curso: HEAD desacoplado y la rama no sale como branch en el porcelain.
newrepo "${TMP}/r5"
echo 1 >x; git add x; git commit -q -m x1
git checkout -q -b f; echo 2 >x; git commit -q -am x2; git checkout -q main
echo 3 >x; git commit -q -am x3
echo "MERGED 50 $(git rev-parse f)" >"${FAKE_GH}/f"
git worktree add -q "${TMP}/r5-wt" f
(cd "${TMP}/r5-wt" && git rebase main >/dev/null 2>&1) || true
[[ -z "$(git -C "${TMP}/r5-wt" branch --show-current)" ]] || fail "(5) el rebase debía dejar HEAD desacoplado"
plan="$(plan_of)"
[[ "$(act f)" != delete ]] || fail "(5) f en medio de un rebase no debe ser delete"
"${S}/apply.sh" --confirmed f >/dev/null 2>&1 && fail "(5) apply aceptó f en rebase"
git show-ref --verify --quiet refs/heads/f || fail "(5) apply borró f"
cd "${TMP}/r5-wt"; plan="$(plan_of)"
[[ "$(act f)" != delete ]] || fail "(5) f no debe ser delete desde su propio worktree"
cd "${TMP}/r5"

# (6) Ramas base: develop sin origin/HEAD ni init.defaultBranch, y una base de PR con nombre libre.
newrepo "${TMP}/r6"
for b in develop feature-base stack-a; do
  git checkout -q -b "$b" main; git commit -q --allow-empty -m "w $b"; git checkout -q main
  echo "MERGED 60 $(git rev-parse "$b")" >"${FAKE_GH}/$b"
done
git checkout -q -b child feature-base; git commit -q --allow-empty -m child; git checkout -q main
echo "OPEN 61 $(git rev-parse child) feature-base" >"${FAKE_GH}/child"
git checkout -q -b stack-b stack-a; git commit -q --allow-empty -m sb; git checkout -q main
git checkout -q -b elsewhere
plan="$(plan_of)"
[[ "$(act develop)" == keep ]] || fail "(6) develop debía ser keep (fue $(act develop))"
[[ "$(act feature-base)" == keep ]] || fail "(6) la base de un PR debía ser keep (fue $(act feature-base))"
[[ "$(act stack-a)" == keep ]] || fail "(6) una rama de la que cuelgan otras debía ser keep (fue $(act stack-a))"
"${S}/apply.sh" --confirmed develop feature-base stack-a >/dev/null 2>&1 && fail "(6) apply aceptó una base"
for b in develop feature-base stack-a; do git show-ref --verify --quiet "refs/heads/$b" || fail "(6) apply borró ${b}"; done

# (7) La consulta de bases de PR falla o se trunca: falla cerrado, sin plan ni borrados.
newrepo "${TMP}/r7"
git checkout -q -b base-b main; git commit -q --allow-empty -m w; git checkout -q main
git checkout -q -b child-b main; git commit -q --allow-empty -m c; git checkout -q main
git checkout -q -b other-b main; git commit -q --allow-empty -m o; git checkout -q main
echo "MERGED 70 $(git rev-parse base-b)" >"${FAKE_GH}/base-b"
echo "OPEN 71 $(git rev-parse child-b) base-b" >"${FAKE_GH}/child-b"
echo "OPEN 72 $(git rev-parse other-b) main" >"${FAKE_GH}/other-b"
git checkout -q -b elsewhere7
export FAKE_GH_FAIL_BASES="${TMP}/fail-bases"
touch "${FAKE_GH_FAIL_BASES}"
out="$("${S}/plan.sh" 2>/dev/null)" && fail "(7) plan.sh debía fallar si la consulta de bases falla"
[[ "${out}" != *delete* ]] || fail "(7) plan.sh emitió un delete con la consulta rota"
[[ -z "${out}" ]] || fail "(7) plan.sh imprimió un plan con la consulta rota"
"${S}/apply.sh" --confirmed base-b >/dev/null 2>&1 && fail "(7) apply debía propagar el fallo"
git show-ref --verify --quiet refs/heads/base-b || fail "(7) apply borró base-b con la consulta rota"
rm -f "${FAKE_GH_FAIL_BASES}"
# Truncamiento: si llegan exactamente --limit PRs puede haber más; aborta.
BRANCH_CLEANUP_PR_LIMIT=2 "${S}/plan.sh" >/dev/null 2>&1 && fail "(7) plan.sh debía abortar al llegar al límite"
BRANCH_CLEANUP_PR_LIMIT=2 "${S}/apply.sh" --confirmed base-b >/dev/null 2>&1 && fail "(7) apply debía abortar al llegar al límite"
git show-ref --verify --quiet refs/heads/base-b || fail "(7) apply borró base-b con el plan truncado"
BRANCH_CLEANUP_PR_LIMIT=5 "${S}/plan.sh" >/dev/null || fail "(7) con margen debía funcionar"

# (8) Si no se puede leer el estado del worktree, no es delete ni se borra.
newrepo "${TMP}/r8"
git checkout -q -b gone main; git commit -q --allow-empty -m w; git checkout -q main
echo "MERGED 80 $(git rev-parse gone)" >"${FAKE_GH}/gone"
git worktree add -q "${TMP}/r8-wt" gone
mv "${TMP}/r8-wt" "${TMP}/r8-wt-moved"
plan="$(plan_of)"
[[ "$(act gone)" == blocked ]] || fail "(8) gone con worktree ilegible debía ser blocked (fue $(act gone))"
"${S}/apply.sh" --confirmed gone >/dev/null 2>&1 && fail "(8) apply aceptó gone"
git show-ref --verify --quiet refs/heads/gone || fail "(8) apply borró gone"

# (9) Dependientes: p y su hija child, ambas fusionadas, se borran de una vez y en orden.
newrepo "${TMP}/r9"
git checkout -q -b p9 main; git commit -q --allow-empty -m p
git checkout -q -b child9 p9; git commit -q --allow-empty -m c; git checkout -q main
echo "MERGED 90 $(git rev-parse p9)" >"${FAKE_GH}/p9"
echo "MERGED 91 $(git rev-parse child9)" >"${FAKE_GH}/child9"
git checkout -q -b elsewhere9
plan="$(plan_of)"
[[ "$(act p9)" == delete && "$(act child9)" == delete ]] || fail "(9) p y su hija fusionadas debían ser delete (fueron $(act p9)/$(act child9))"
"${S}/apply.sh" --confirmed --dry-run p9 child9 | grep -n "rama" | head -1 | grep -q child9 || fail "(9) el orden debía empezar por la hija"
"${S}/apply.sh" --confirmed p9 child9 >/dev/null || fail "(9) apply debía borrar ambas de una vez"
git show-ref --verify --quiet refs/heads/p9 && fail "(9) p9 sigue"
git show-ref --verify --quiet refs/heads/child9 && fail "(9) child9 sigue"

# (10) Hija abandonada sin PR: p sigue keep. Hija con commits sin subir: p sigue keep.
newrepo "${TMP}/r10"
git checkout -q -b p10 main; git commit -q --allow-empty -m p
git checkout -q -b nopr10 p10; git commit -q --allow-empty -m c; git checkout -q main
echo "MERGED 100 $(git rev-parse p10)" >"${FAKE_GH}/p10"
git checkout -q -b elsewhere10
plan="$(plan_of)"
[[ "$(act p10)" == keep ]] || fail "(10) p con hija sin PR debía ser keep (fue $(act p10))"
"${S}/apply.sh" --confirmed p10 >/dev/null 2>&1 && fail "(10) apply aceptó p10"
git show-ref --verify --quiet refs/heads/p10 || fail "(10) apply borró p10"

newrepo "${TMP}/r11"
git checkout -q -b p11 main; git commit -q --allow-empty -m p
git checkout -q -b child11 p11; git commit -q --allow-empty -m c; git checkout -q main
echo "MERGED 110 $(git rev-parse p11)" >"${FAKE_GH}/p11"
echo "MERGED 111 $(git rev-parse p11)" >"${FAKE_GH}/child11" # PR con otra punta: la hija tiene commits sin subir
git checkout -q -b elsewhere11
plan="$(plan_of)"
[[ "$(echo "$plan" | jq -r '.branches[] | select(.branch=="child11") | .unpushed')" -gt 0 ]] || fail "(11) child11 debía tener commits sin subir"
[[ "$(act p11)" == keep ]] || fail "(11) p con hija con commits sin subir debía ser keep (fue $(act p11))"

echo "OK: test-branch-cleanup"

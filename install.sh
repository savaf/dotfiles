#!/usr/bin/env bash
# Installs or updates this computer from the dotfiles repo. Safe to run again.
#
#   curl -fsSL https://raw.githubusercontent.com/savaf/dotfiles/main/install.sh | bash
#   ~/Projects/dotfiles/install.sh [--dry-run] [--yes] [machine[,module...]]
#
# It only does what must happen before mise can work: get git, mise and the repo, choose
# the Machine and back up files. What gets installed is declared in mise/, never here.
# Must run on the bash 3.2 that macOS ships.
set -euo pipefail

repo_url=${DOTFILES_REPO:-https://github.com/savaf/dotfiles.git}
repo=$HOME/Projects/dotfiles
state=${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles
local_rc=${XDG_CONFIG_HOME:-$HOME/.config}/mise/miserc.local.toml
step=start

say() { printf '\n==> %s\n' "$*"; }
die() { printf '\nerror: %s\n' "$*" >&2; trap - EXIT; exit 1; }
finish() {
  local rc=$?
  [ $rc = 0 ] || printf '\nStopped at: %s. Fix the error above and run the same command again.\n' "$step" >&2
}

get_repo() {
  step="getting git, mise and the repo"
  export PATH="$HOME/.local/bin:$PATH"
  if ! command -v mise >/dev/null; then
    say "Installing mise"
    curl -fsSL https://mise.run | sh
  fi
  # On a new Mac, git is a stub that only opens a dialog. This installs it and asks for the password.
  if [ "$(uname)" = Darwin ] && ! xcode-select -p >/dev/null 2>&1; then
    mise bootstrap macos command-line-tools apply
  fi
  git --version >/dev/null || die "git does not work"
  if [ ! -e "$repo" ]; then
    say "Cloning into $repo"
    git clone -q "$repo_url" "$repo"
  elif ! [ -f "$repo/install.sh" ] || ! [ -f "$repo/mise/mise.toml" ]; then
    die "$repo exists and is not this repo. Move it and run this again."
  elif [ -n "$(git -C "$repo" status --porcelain)" ]; then
    say "Not updating the repo: it has uncommitted changes"
  else
    git -C "$repo" pull -q --ff-only || say "Not updating the repo: could not fast-forward. Continuing with the local version"
  fi
}

choose_machine() {
  step="choosing the Machine"
  if [ -z "$machine" ] && [ -f "$local_rc" ]; then
    machine=$(sed -n 's/^env = \[\(.*\)\]/\1/p' "$local_rc" | tr -d '" ')
  fi
  if [ -z "$machine" ]; then
    [ $tty = 1 ] || die "say which Machine this is: install.sh <machine>"
    say "Which Machine is this? Add optional modules after a comma."
    machines
    printf '> '; read -r machine
  fi
  machine=${machine// /}
  [ -n "$machine" ] || die "no Machine chosen"
  local name
  for name in $(printf %s "$machine" | tr ',' ' '); do
    [ -f "$repo/mise/mise.$name.toml" ] || { machines >&2; die "there is no mise/mise.$name.toml"; }
  done
}

# Every mise.<name>.toml that mise does not already load by OS, with its first comment.
machines() {
  local file name
  for file in "$repo"/mise/mise.*.toml; do
    name=${file##*/mise.}; name=${name%.toml}
    case $name in linux | macos | windows) ;; *) printf '  %-14s %s\n' "$name" "$(sed -n '1s/^# *//p' "$file")" ;; esac
  done
}

bootstrap() { (cd "$repo/mise" && MISE_AUTO_ENV=true mise -E "$machine" bootstrap "$@"); }

# mise 2026.12.15 overwrites without a backup. Its plan lists the files where it sets lines or keys, and its
# refusal the ones it would replace.
deploy_files() {
  step="linking files"
  local out
  backup=$state/backups/$(date +%Y%m%d-%H%M%S)-$$
  bootstrap --only dotfiles --dry-run --force-dotfiles | sed -n 's|^edit ~/\(.*\) ([^()]*)$|\1|p' | save_files
  if out=$(bootstrap --only dotfiles --yes 2>&1); then
    printf '%s\n' "$out"
    return
  fi
  case $out in *'refusing to overwrite'*) ;; *) printf '%s\n' "$out" >&2; return 1 ;; esac
  out=$(printf '%s\n' "$out" | sed -n 's|^  ~/||p')
  [ -n "$out" ] || die "could not tell which files to save; nothing was replaced"
  printf '%s\n' "$out" | save_files
  bootstrap --only dotfiles --yes --force-dotfiles
}

save_files() { # reads paths inside HOME, one per line
  local file
  while IFS= read -r file; do
    [ -e "$HOME/$file" ] && ! [ -e "$backup/$file" ] || continue
    mkdir -p "$backup/$(dirname "$file")"
    cp -RPp "$HOME/$file" "$backup/$file"
    say "Saved ~/$file in $backup"
  done
}

remember_machine() {
  step="saving the Machine"
  mkdir -p "$(dirname "$local_rc")"
  local rest; rest=$(grep -vE '^(auto_env|env) *=' "$local_rc" 2>/dev/null || true)
  {
    printf 'auto_env = true\nenv = ["%s"]\n' "$(printf %s "$machine" | sed 's/,/", "/g')"
    [ -z "$rest" ] || printf '%s\n' "$rest"
  } > "$local_rc.new"
  mv "$local_rc.new" "$local_rc"
}

main() {
  local machine='' dry=0 yes=0 tty=0 answer arg
  for arg; do
    case $arg in
      --dry-run) dry=1 ;;
      --yes) yes=1 ;;
      -*) die "unknown option: $arg" ;;
      *) machine=$arg ;;
    esac
  done
  trap finish EXIT
  # Piped from curl, stdin is this script: read answers from the terminal instead.
  if { : </dev/tty; } 2>/dev/null; then tty=1; exec </dev/tty; fi

  if [ -z "${DOTFILES_READY:-}" ]; then
    get_repo
    trap - EXIT
    DOTFILES_READY=1 exec bash "$repo/install.sh" "$@" # the version just pulled
  fi

  choose_machine
  step="reading the configuration"
  mise trust -q "$repo/mise"
  say "Plan for $machine"
  bootstrap --dry-run --force-dotfiles
  [ $dry = 0 ] || return 0
  if [ $yes = 0 ]; then
    [ $tty = 1 ] || die "nobody to ask for confirmation; add --yes"
    printf '\nApply it? [y/N] '; read -r answer
    case $answer in y | Y | yes) ;; *) say "Nothing was changed"; return 0 ;; esac
  fi

  # Files first: if a package fails, the computer is already usable.
  deploy_files
  remember_machine
  step="installing the rest (if pacman could not download a file, run omarchy update first)"
  (cd "$HOME" && mise bootstrap --yes)
  step="checking the result"
  (cd "$HOME" && mise dot status --missing >/dev/null) || die "some files are not in place; see: mise dot status"
  say "Done. Steps only you can do: $repo/docs/setup.md"
}

main "$@"

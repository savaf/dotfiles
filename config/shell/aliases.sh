# Aliases and functions for bash and zsh. No name here may exist in Omarchy: its names win.

# Ask before overwriting or deleting. Not in `bash -ic "..."`, where an agent or a script cannot answer.
if [ -z "${BASH_EXECUTION_STRING-}${ZSH_EXECUTION_STRING-}" ]; then
  alias rm='rm -i' mv='mv -i' cp='cp -i'
fi

alias cat='bat -pp' # with colors and no pager
! command -v eza > /dev/null || alias tree='eza --tree --icons=auto' # not on macOS

mkcd() { mkdir -p -- "$1" && builtin cd -- "$1"; }

# Extracts any archive into the current folder, and keeps the original.
extract() {
  [ $# -gt 0 ] || { echo "Usage: extract <file>..." >&2; return 1; }
  local file
  for file in "$@"; do
    case $file in
      *.tar.*) bsdtar -xf "$file" ;;
      *.gz) gzip -dk -- "$file" ;;
      *.bz2) bzip2 -dk -- "$file" ;;
      *.xz) xz -dk -- "$file" ;;
      *.zst) zstd -dk -- "$file" ;;
      *) bsdtar -xf "$file" ;;
    esac || return
  done
}

# Git. Omarchy uses ga and gd for worktrees and gcm to commit: add and diff are `g a` and `g d`.
alias gst='git status' gaa='git add --all'
alias gco='git checkout' gcb='git checkout -b'
alias gl='git pull' gp='git push' push='git push origin'
alias glog='git lg'
alias lzg='lazygit'

# Switches to the main branch, whatever its name.
gswm() {
  local branch
  for branch in main trunk master; do
    if git show-ref -q "refs/heads/$branch" "refs/remotes/origin/$branch"; then
      git switch "$branch"
      return
    fi
  done
  echo "gswm: there is no main, trunk or master branch here" >&2
  return 1
}

# What is added to Omarchy's bash. ~/.bashrc loads this after Omarchy's own files.
dotfiles_shell=${BASH_SOURCE[0]%/*}
source "$dotfiles_shell/aliases.sh"

# Other names for Omarchy's own commands.
alias l='ls' ll='ls' la='lsa'
alias v='n' vim='n'

shopt -s autocd globstar

# The session already has it; a terminal opened through SSH or an old tmux does not.
export SSH_AUTH_SOCK=${SSH_AUTH_SOCK:-$HOME/.bitwarden-ssh-agent.sock}

# `**` and Tab opens fzf, as in `nvim **`.
[[ -r /usr/share/fzf/completion.bash ]] && source /usr/share/fzf/completion.bash

# Esc Esc adds sudo to the line, or removes it. On an empty line it takes the last command.
_dotfiles_sudo() {
  [[ $READLINE_LINE ]] || READLINE_LINE=$(HISTTIMEFORMAT='' history 1 | sed -E 's/^ *[0-9]+\*? +//')
  if [[ $READLINE_LINE == "sudo "* ]]; then
    READLINE_LINE=${READLINE_LINE#sudo }
  else
    READLINE_LINE="sudo $READLINE_LINE"
  fi
  READLINE_POINT=${#READLINE_LINE}
}
bind -x '"\e\e": _dotfiles_sudo'
bind 'set keyseq-timeout 50' # do not wait half a second for a third key

# Terminals share their history at each prompt. ble.sh does it in its own way.
source "$dotfiles_shell/blesh.bash" || PROMPT_COMMAND+=$'\nhistory -a; history -c; history -r'
unset dotfiles_shell

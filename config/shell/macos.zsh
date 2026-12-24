# The whole ~/.zshrc of macOS.

export PATH="$HOME/.local/bin:$PATH" # mise lives there
eval "$(mise activate zsh)"
export EDITOR=nvim
export SSH_AUTH_SOCK=${${SSH_AUTH_SOCK:#*com.apple.launchd*}:-$HOME/.bitwarden-ssh-agent.sock} # not the agent of macOS

HISTFILE=~/.zsh_history HISTSIZE=50000 SAVEHIST=50000
setopt share_history hist_ignore_all_dups hist_ignore_space
setopt auto_cd interactive_comments

autoload -Uz compinit && compinit
zstyle ':completion:*' matcher-list 'm:{a-z}={A-Za-z}' # without looking at capitals
zstyle ':completion:*' menu select

bindkey -e
bindkey '^[[1;5C' forward-word '^[[1;5D' backward-word # Ctrl and the arrows

source ~/.config/dotfiles/shell/aliases.sh
alias ls='ls -G' ll='ls -lhG' la='ls -lahG'
alias n='nvim' v='nvim' vim='nvim'

eval "$(starship init zsh)"
eval "$(zoxide init zsh --cmd cd)" # cd learns the folders you use, as in Omarchy
source <(fzf --zsh)

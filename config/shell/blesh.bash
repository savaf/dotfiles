# Suggestions while typing, syntax colors and a completion menu. mise installs ble.sh.
# To live without it, delete this file and the tool in mise.linux.toml, and keep only the PROMPT_COMMAND part
# of its line in omarchy.bash.
[[ -r ~/.local/share/mise/installs/http-blesh/latest/ble.sh ]] || return 1
source ~/.local/share/mise/installs/http-blesh/latest/ble.sh || return 1
bleopt history_share=1

# ble.sh turns sleep into a builtin that Ctrl-C cannot stop, and needs it for itself.
sleep() { env sleep "$@"; }

# ble.sh watches for fzf's `printf '\e[5n'`, and fzf 0.75 writes `builtin printf`: without this, `**` and Tab
# throws away what was chosen. Remove it when ble.sh catches up.
if declare -F __fzf_generic_path_completion > /dev/null; then
  eval "$(declare -f __fzf_generic_path_completion _fzf_complete | sed "s/builtin printf '\\\\e\[5n'/printf '\\\\e[5n'/")"
  ble-import -d integration/fzf-completion integration/fzf-key-bindings
fi
return 0

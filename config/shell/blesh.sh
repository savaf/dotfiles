# Suggestions while typing, syntax colors and a completion menu. mise installs ble.sh.
# To live without it, delete this file, its line in omarchy.bash and the tool in mise.linux.toml.
[[ -r ~/.local/share/mise/installs/http-blesh/latest/ble.sh ]] || return 1
source ~/.local/share/mise/installs/http-blesh/latest/ble.sh || return 1
bleopt history_share=1

# ble.sh watches for fzf's `printf '\e[5n'`, and fzf 0.75 writes `builtin printf`: without this, `**` and Tab
# throws away what was chosen. Remove it when ble.sh catches up.
eval "$(declare -f __fzf_generic_path_completion _fzf_complete | sed "s/builtin printf '\\\\e\[5n'/printf '\\\\e[5n'/")"
ble-import -d integration/fzf-completion integration/fzf-key-bindings

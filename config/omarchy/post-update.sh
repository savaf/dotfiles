# Omarchy runs this near the end of `omarchy update`: brings this repo, applies it and refreshes ble.sh.

GIT_TERMINAL_PROMPT=0 git -C ~/Projects/dotfiles pull -q --ff-only || echo "dotfiles: not updated from GitHub"

# Files first: if Omarchy replaced one of our links, mise names it and stops. No --force here, to not undo its change.
cd ~ && mise bootstrap --only dotfiles --yes && mise bootstrap --yes ||
  echo "dotfiles: needs attention, see the message above"

# Every build of ble.sh has the same name, so `mise up` never sees a new one. --force does, but it removes the
# installed copy before it downloads: keep one, and put it back if that fails or is interrupted.
blesh=${MISE_DATA_DIR:-$HOME/.local/share/mise}/installs/http-blesh
saved=$(mktemp -d)
restore() {
  if [[ -s $saved/http-blesh/latest/ble.sh && ! -s $blesh/latest/ble.sh ]]; then
    rm -rf "$blesh"
    cp -a "$saved/http-blesh" "$blesh"
  fi
  rm -rf "$saved"
}
trap restore EXIT
cp -a "$blesh" "$saved/" 2> /dev/null
mise install --force http:blesh || echo "dotfiles: ble.sh not updated"

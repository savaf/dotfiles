# Omarchy runs this at the end of `omarchy update`: brings this repo, applies it and refreshes ble.sh.

# Read by bash as it runs, so everything is inside a function: the pull may replace this file.
update_dotfiles() {
  GIT_TERMINAL_PROMPT=0 git -C ~/Projects/dotfiles pull -q --ff-only || echo "dotfiles: not updated from GitHub"

  # Files first: if Omarchy replaced one of our links, mise names it and stops. No --force here, to not undo its change.
  cd ~ && mise bootstrap --only dotfiles --yes && mise bootstrap --yes ||
    echo "dotfiles: needs attention, see the message above"

  # Every build of ble.sh has the same name, so `mise up` never sees a new one. --force removes the
  # installed copy before it downloads the new one, so look first if GitHub answers.
  curl -fsSLI --max-time 10 -o /dev/null https://github.com/akinomyoga/ble.sh/releases/download/nightly/ble-nightly.tar.xz &&
    mise install --force http:blesh || echo "dotfiles: ble.sh not updated"
}
update_dotfiles

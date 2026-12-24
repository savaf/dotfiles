# The bash of Omarchy

Omarchy comes with bash and its own aliases, prompt and functions. We keep them and add one line to `~/.bashrc`, instead of bringing the zsh setup of the previous repo. Replacing the shell would mean copying Omarchy's work and following its changes by hand. Its names always win: no alias here uses one of them.

## Considered Options

- **zsh with plugins:** used before, and dropped. Its suggestions and colors come from ble.sh, which runs on bash.

## Consequences

- ble.sh is large and changes how bash reads the keyboard. It lives in one file, `config/shell/blesh.bash`, which says how to live without it.
- macOS comes with zsh, so `config/shell/aliases.sh` must work in both shells.

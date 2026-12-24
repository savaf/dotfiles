# Dotfiles

My computers, set up with one command. [Omarchy](https://omarchy.org) is the main system. macOS installs too, tested on a computer of GitHub. Windows is on its way.

## Install

On Omarchy, run `omarchy update` first, and restart if it asks. Then, there or on macOS:

```bash
curl -fsSL https://raw.githubusercontent.com/savaf/dotfiles/main/install.sh | bash
```

It asks which Machine this is, shows everything it is going to do, and waits for a yes. Files it replaces or changes are saved first, in `~/.local/state/dotfiles/backups`. If something fails, fix it and run the same command again.

- To only see the plan, end the command with `| bash -s -- --dry-run andrea`. It still gets mise and this repo, to read it.
- What only a person can do, such as signing in, is in [docs/setup.md](docs/setup.md).
- After that, `omarchy update` keeps everything up to date, this repo included. On macOS, see [Updating](docs/setup.md#updating).

**Not me?** Do not install it as it is: it has my name, my keys and my screens. Take the pieces you like.

## Where things are

```
install.sh     gets git, mise and this repo; mise does the rest
mise/          what is installed and linked: for every system, for one, or for one Machine
config/        the files themselves, one folder per program
bin/           the checks that run on each commit, the test of the installer, and what to save before erasing a computer
docs/          the manual steps, and the decisions that are hard to reverse
```

[mise](https://mise.jdx.dev) reads `mise.toml` everywhere, then the file of the system (`mise.linux.toml`) and the one of the Machine (`mise.andrea.toml`).

## Changing things

| To | Do this |
|---|---|
| Change a setting | Edit the file in `config/`. It is linked, so the program already sees it. For VS Code, run `mise dot apply` too |
| Install a program | Add it to `[bootstrap.packages]` or `[tools]` in `mise/`, then run `mise bootstrap` from your home folder |
| Add a file | Put it in `config/<program>/` and give it a line in `mise/`. In `config/hypr` and `config/nvim/plugins` the line is not needed. Then, `mise dot apply` |
| Add a computer | Follow [A new Machine](docs/setup.md#a-new-machine) |

Only what differs from the system's defaults goes in, and nothing private does: each commit is checked for keys, for private words and for configuration that does not load. The words this repo uses are in [GLOSSARY.md](GLOSSARY.md).

# mise instead of Stow

The previous repo used GNU Stow for the links and a growing set of scripts for the packages, with a branch for each system. mise now does both from TOML files, on the three systems, so that what gets installed is data and not code. What mise cannot do goes in a small script, and nothing else does.

## Considered Options

- **Stow and scripts:** used before, and dropped. Each system added conditions to the same scripts, and Stow does not work on Windows.
- **chezmoi:** manages files well, but not packages, and works on copies instead of links.

## Consequences

- mise is young and changes often: `min_version` and the test of the installer exist for that reason.
- Sources are written in full, `~/Projects/dotfiles/config/...`: with relative ones, links disappear depending on the folder mise runs from. The repo cannot live anywhere else.

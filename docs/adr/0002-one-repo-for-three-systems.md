# One repo for three systems

Omarchy, macOS and Windows share git, SSH, nvim and aliases, so they live in one repo. Each system has its own file in `mise/`, and no script asks which system it is on, except to get git on a new Mac. The disorder of the previous repo came from scripts with branches per system, not from having a single repo.

## Considered Options

- **One repo per system:** what they share would be copied, or need a fourth repo that the others depend on.

## Consequences

- A file for two systems is listed in the file of each, even if the line repeats.
- `mise.linux.toml` means Omarchy. If another Linux comes, such as WSL, Omarchy's entries move to a file that is chosen by name.

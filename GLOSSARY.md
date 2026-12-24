# Dotfiles

Personal, public configuration for my Machines, with Omarchy as the primary one, kept apart from agent configuration and from anything private.

## Language

**Dotfiles**:
The public repo, a single one for all operating systems, with the Deltas and what is needed to reproduce them on a new Machine.
_Avoid_: setup, config (on its own)

**Harness**:
The separate public repo with the AI agent configuration (skills, hooks, permissions, instructions), shared by all operating systems.
_Avoid_: AI dotfiles, Claude config

**Delta**:
A deliberate change to what the system ships by default (on Omarchy, what Omarchy ships). Anything that matches the default is not a Delta.
_Avoid_: override, customization

**Machine**:
A computer running a specific operating system. One dual-boot computer is two Machines: `andrea` (Omarchy) and `ANDREA` (Windows).
_Avoid_: host, PC

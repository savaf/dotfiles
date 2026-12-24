## Language

Write everything in this repo in English: docs, code comments, commit messages, file names, and issues and research under `.scratch/`. This applies even when the conversation is in another language.

## Structure

- `config/<program>/` holds each program's files; `mise/` says which system gets them and what is installed. Never write a script for what mise can declare.
- Write sources in full, `~/Projects/dotfiles/config/...`. Relative ones make links disappear.
- Only what differs from the system's defaults goes in. On Omarchy, its defaults are in `/usr/share/omarchy` and `/etc/skel`.
- This repo is public: no clients, employers, emails or own servers.

## Agent skills

### Issue tracker

Issues are tracked as local markdown files under `.scratch/`. See `docs/agents/issue-tracker.md`.

### Triage labels

Default five-label vocabulary (`needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`). See `docs/agents/triage-labels.md`.

### Domain docs

Single-context: one `GLOSSARY.md` and `docs/adr/` at the root. See `docs/agents/domain.md`.

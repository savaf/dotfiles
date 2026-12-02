---
name: skill-from-chat
description: "Use only when the user invokes /skill-from-chat with a purpose: turns a flow that just worked in this chat into a reusable SKILL.md."
argument-hint: "<purpose of the skill>"
effort: high
---

# Skill From Chat

Turn the path that worked in this chat into a skill. Draft, get approval, then write. Write
nothing before the user approves. Never suggest creating a skill unprompted.

`$ARGUMENTS` is the skill's purpose. If it is empty, ask for it.

Read `~/.claude/skills/writing-for-agents/SKILL.md` and `SKILL-MECHANICS.md` first, and apply
them. Do not restate their rules in the new skill.

## 1. Look for duplicates

Search `~/.claude/skills/`, `.claude/skills/` in the current repo, and `home/.claude/skills/`. Compare descriptions, not only names.

Done when every skill folder found is checked against the purpose.

- A skill already covers the flow: propose extending it instead, and stop here until the user
  decides.
- The proposed name collides with an existing one: stop and ask for another name.

## 2. Extract only the path that worked

From this conversation, take:

- the commands that succeeded, in order;
- the decisions made;
- the user's corrections, as rules.

Leave out failed attempts and detours. Add an "Errors to avoid" section only for an error that
is repeatable and has a clear cause.

Done when each step in the outline traces to something that worked in this chat.

## 3. Parametrize

Replace paths, repo names, issue numbers, dates, and names of people with a parameter or a
generic example (`~/...`, `<repo>`, `<issue>`).

Done when you hold a list of every replacement, as `original -> placeholder`. Show it to the
user in step 6 so they can confirm it.

## 4. Write the SKILL.md

Follow `writing-for-agents`:

- Frontmatter: `name` (the folder name), `description`, `argument-hint`, `effort`, like the
  other own skills.
- The description starts with the trigger ("Use when...").
- Steps in order, each ending in a completion criterion.
- About 100 lines at most. Add a sibling file only when a branch really needs it.
- Written in the language of the skills in the destination.

Done when the draft passes `python3 -I ~/.claude/skills/doc-write/scripts/check-skill.py` on a
temporary copy, if that script exists, or when each rule above holds by inspection.

## 5. Check safety

Scan the draft for secrets, tokens, internal URLs, personal data, client names, and employer
content. Remove or generalize each hit.

Never put in dotfiles (public) anything that comes from a work or client conversation. Such a flow
goes to `home` or to its own repo.

Done when the scan is clean and you can say so in one line.

## 6. Ask for approval

Show, in one message:

1. The whole proposed `SKILL.md`.
2. The destination path.
3. The list of replacements from step 3.
4. Anything you left out because it was a failed attempt.

Propose a destination and let the user choose. State each one's scope:

| Destination | Scope |
|---|---|
| `home/.claude/skills/` (private, default) | Loads only in sessions opened in `home` |
| The origin repo's `.claude/skills/` | Loads only in sessions opened in that repo |
| dotfiles `agents/.agents/skills/` (public) | Loads in every project. Only for a generic flow that does not come from a work or client conversation |

Use AskUserQuestion with one option per destination plus "revise" when available. Revise on
feedback and ask again until settled.

Only after approval, write the file where the user chose. Do not install, link, or activate it,
and do not create several skills from one chat. Report the path.

## Close

Tell the user: if the skill fails on its first real use, adjust it then. That use is the test.

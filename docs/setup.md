# Steps only you can do

The installer cannot sign in for you. Do this once on each computer, in this order.

## Omarchy

### 1. Before the installer

Run `omarchy update`, and restart if it asks. With old package lists, downloads fail.

### 2. Bitwarden and the SSH key

1. Open Bitwarden and sign in.
2. In its settings, turn on **Enable SSH agent**, **Start automatically on login** and **Start to tray**.
3. Restart the session, so that every program finds the agent.

A new Machine also needs its own key:

1. In Bitwarden, create an item of type **SSH key**.
2. On GitHub, [add its public key](https://github.com/settings/ssh/new) twice: as **Authentication Key** and as **Signing Key**.
3. In this repo, save the public key as `config/ssh/<machine>.pub`, add it to `config/ssh/allowed_signers`, and link it from the Machine's file as `mise/mise.andrea.toml` does.

Check it with `ssh -T git@github.com`. Bitwarden must be unlocked to push and to commit.

### 3. GitHub CLI

```bash
gh auth login --hostname github.com --git-protocol ssh --skip-ssh-key --web
```

`gh` does not see the keys in Bitwarden, and does not need them. Do not choose HTTPS: it would write to `~/.gitconfig`, which is a file of this repo.

### 4. The list of private words

To commit to this repo, write in `~/.config/dotfiles/private-words.txt` the words that must never be published, one per line: clients, employers, domains, servers. Without that file, commits stop.

### 5. VS Code extensions

Turn on **Settings Sync** with GitHub and choose only **Extensions**. The settings already come from this repo.

### 6. nvim

The first time it opens a file, it downloads the language servers, about 640 MB. Suggestions and formatting work once it finishes and you open it again.

### 7. Optional, never in this repo

- `~/.ssh/config.local`: your own servers.
- `~/.config/git/local`: git settings of one computer, such as a work email.

## macOS and Windows

Not ready yet.

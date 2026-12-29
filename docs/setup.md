# Steps only you can do

The installer cannot sign in for you. Do this once on each computer, in this order.

## Before erasing a computer

This lists what is only there: repos with something not pushed, keys, and files outside git. It only reads. `!` would be lost, and `?` is for you to decide.

```bash
curl -fsSL https://raw.githubusercontent.com/savaf/dotfiles/main/bin/unsaved | bash
```

It looks in your home folder, not at other disks or users, nor at what browsers and apps keep in their own way.

## A new Machine

Do this on a computer that is already set up, before installing the new one:

1. In Bitwarden, create an item of type **SSH key**.
2. On GitHub, [add its public key](https://github.com/settings/ssh/new) twice: as **Authentication Key** and as **Signing Key**.
3. In this repo, save the public key as `config/ssh/<machine>.pub` and add it to `config/ssh/allowed_signers`.
4. Create `mise/mise.<machine>.toml`. Its first line is `# Machine: ` and what it is, and it links the key, as `mise/mise.songbird.toml` does.
5. Commit and push.

## Omarchy

### 1. Install

If the Machine is new, do [the steps above](#a-new-machine) first. Run `omarchy update`, and restart if it asks: with old package lists, downloads fail. Then run the command in the [README](../README.md#install).

### 2. Bitwarden

1. Open Bitwarden and sign in.
2. In its settings, turn on **Enable SSH agent**, **Start automatically on login** and **Start to tray icon**.
3. Restart the session, so that every program finds the agent.

Check it with `ssh -T git@github.com`. Bitwarden must be unlocked to push and to commit.

### 3. Check it

- Caps Lock, `'`, `a` writes `á`, and `SUPER+SHIFT+ALT+K` changes the layout.
- On a laptop, its own keyboard writes in LATAM and an external one in US.
- With two screens, `SUPER+1` goes to the main one and `SUPER+2` to the other.
- `hyprctl monitors | grep @` shows the highest refresh rate of each screen.

Then, [On every system](#on-every-system).

## macOS

### 1. Install

If the Machine is new, do [the steps above](#a-new-machine) first: without its key, commits fail in every repo. Then run the command in the [README](../README.md#install). It asks for the password of the Mac. On a new one, it first installs Apple's Command Line Tools, which take a while. When it ends, open a new terminal.

On a computer of a company, look at the plan first, and stop if something there is not allowed:

```bash
curl -fsSL https://raw.githubusercontent.com/savaf/dotfiles/main/install.sh | bash -s -- --dry-run valentina
```

### 2. Bitwarden

Open Bitwarden, sign in, and in its settings turn on **Enable SSH agent** and **Start automatically on login**. Check it with `ssh -T git@github.com`.

### 3. Rectangle and AltTab

Open each one and accept what it asks for in **System Settings > Privacy & Security**: **Accessibility** for both, and **Screen & System Audio Recording** for AltTab. Set both to open at login.

Then, [On every system](#on-every-system).

### Updating

```bash
mise self-update
~/Projects/dotfiles/install.sh   # what is new in this repo
mise bootstrap --upgrade         # programs and tools
```

## On every system

### GitHub CLI

```bash
gh auth login --hostname github.com --git-protocol ssh --skip-ssh-key --web
```

The key is already on GitHub, so there is none to choose. Do not choose HTTPS: it would write to `~/.gitconfig`, which is a file of this repo.

### The list of private words

To commit to this repo, write in `~/.config/dotfiles/private-words.txt` the words that must never be published, one per line: clients, employers, domains, servers. If another Machine has the list, copy it from there. Without that file, commits stop.

### VS Code extensions

Turn on **Settings Sync** with GitHub and choose only **Extensions**. The settings already come from this repo.

### nvim

The first time it opens a file, it downloads the language servers, about 640 MB. Suggestions and formatting work once it finishes and you open it again.

### Node versions

There is nothing to set up, and no nvm: mise reads the `.nvmrc` of each project, and the version of pnpm in its `package.json`. The first `node` there installs its version if it is missing; for pnpm, run `mise install`. Outside a project, node is the latest.

| nvm | mise |
|---|---|
| `nvm use` | Nothing: entering the folder is enough |
| `nvm install` | `mise install` |
| `nvm install 22`, `nvm use 22` | `mise shell node@22`, only for that terminal |
| `nvm ls` | `mise ls node` |

### Optional, never in this repo

- `~/.ssh/config.local`: your own servers.
- `~/.config/git/local`: git settings of one computer, such as a work email for the repos of one folder:

  ```ini
  [includeIf "gitdir:~/Work/"]
  	path = ~/.config/git/work
  ```

## Windows

Not ready yet.

# Arch / Omarchy setup

These dotfiles run on Arch Linux and on [Omarchy](https://omarchy.org)
(Arch + Hyprland by DHH). The flow is the same; Omarchy-specific details are
called out below.

## 1. Update the system

```sh
omarchy update          # Omarchy (system + Omarchy configs)
sudo pacman -Syu        # plain Arch
```

## 2. Install prerequisites and clone

Omarchy ships `git` in the base install. On plain Arch:

```sh
sudo pacman -S --needed git stow
```

Then clone (HTTPS, no SSH keys needed yet):

```sh
git clone https://github.com/savaf/dotfiles.git ~/dotfiles
cd ~/dotfiles
```

> Shortcut: `curl -fsSL https://raw.githubusercontent.com/savaf/dotfiles/main/install.sh | bash`
> does steps 2–3 in one go (installs git if missing, clones, runs the bootstrap).
> Switch `origin` to SSH later — see [git-and-ssh.md](git-and-ssh.md).

## 3. Run the bootstrap

```sh
./scripts/bootstrap.sh
```

This installs the packages from [`packages/pacman-cli.txt`](../packages/pacman-cli.txt)
with `pacman -S --needed` (already-installed packages are skipped), stows the
config packages, and sets zsh as the default shell (bash stays available: `./scripts/switch-shell.sh bash`).
Hardware-specific packages are not in the manifests: see
[Paquetes según el hardware](#paquetes-según-el-hardware).

Omarchy already ships neovim (LazyVim), lazygit, fzf, ripgrep and zoxide, and
keeps its own configs in `~/.config` — any that collide with a stow package
(e.g. `~/.config/nvim`) are backed up to `~/.dotfiles-backup/<timestamp>/`
before linking, so nothing is lost.

Open a new terminal (or `exec zsh`) to load everything.

### Paquetes según el hardware

`ensure_hardware_packages` (`scripts/install-packages.sh`, Omarchy y Arch puro) decide por lo
detectado; la placa y los USB se leen de sysfs. El resto de la configuración usa la misma detección,
solo en Omarchy.

| Detección | Paquetes | Configuración |
|---|---|---|
| Placa MSI (el fabricante en DMI contiene `Micro-Star`) | `nct6687d-dkms-git` (AUR) | persiste y carga `nct6687` |
| USB NZXT (vendor `1e71`) | `coolercontrol` (AUR), `liquidctl` | servicio `coolercontrold`, watcher de modos |
| USB NZXT, Lian Li (`0cf2`) o Keychron (texto de manufacturer/product: un K2 usa el vendor de Apple) | `openrgb`, `i2c-tools` | persiste `i2c-dev` |

Sin el hardware, el paso se omite con un log y no se desinstala ni deshabilita nada (un periférico
puede estar solo desconectado); la excepción es NVIDIA. Los paquetes stow se enlazan igual. Tras
conectar un dispositivo nuevo, vuelve a correr el bootstrap. `lm_sensors`, `linux-headers` y `socat`
se instalan siempre.

## 4. The default shell (zsh)

Omarchy defaults to bash, but these dotfiles use zsh: the bootstrap runs
`chsh` to zsh (a no-op if it's already your login shell). The ported bash
config (`~/.bashrc` + `~/.config/bash/`, with ble.sh and Starship) stays
installed as an alternative.

The running Hyprland/uwsm session captures `$SHELL` at login and foot reads the
shell from it rather than from `/etc/passwd`, so after switching shells
(`./scripts/switch-shell.sh zsh|bash`) either reboot/re-login Hyprland, or rely
on the pin the bootstrap/switch script writes to `~/.config/foot/foot.ini`:

```ini
[main]
shell=/usr/bin/zsh
```

New foot windows (`SUPER`+`RETURN`) then open that shell right away.

Coexistence with Omarchy: the `omarchy-*` commands and `mise` shims live on
`PATH` via `~/.config/uwsm/env`, so they keep working in bash and zsh. Omarchy's own bash
aliases/functions are **not** loaded: `~/.bashrc` is now this repo's (stowed
from `bash/`), and your `~/.config/bash/*` config replaces them.

mise on Omarchy is the preinstalled `mise-bin` (from the `omarchy` repo), so it
is **not** listed in `packages/pacman-cli.txt` (`extra/mise` conflicts with it);
`install_arch` only installs `mise` if it is missing. Updates come through
`omarchy update`/pacman, not `mise self-update`, so `exports.zsh` sets
`MISE_DISABLE_UPDATE_WARNING=1` when mise lives in `/usr/bin`.

## 5. Fonts

The bootstrap installs the *Monaspace Nerd Font* into `~/.local/share/fonts`.
Select it in your terminal (Alacritty on Omarchy: `~/.config/alacritty/alacritty.toml`
→ `[font]` section).

## 6. Hyprland se configura en Lua, no en `.conf`

Desde Omarchy *quattro*, Hyprland usa el config provider de Lua. Compruébalo con:

```bash
hyprctl systeminfo | grep configProvider   # → configProvider: lua
```

`~/.config/hypr/hyprland.lua` carga los defaults de Omarchy y **después**
`hypr/monitors.lua`, `hypr/input.lua`, `hypr/bindings.lua`, `hypr/looknfeel.lua`
y `hypr/autostart.lua`, que es lo que versiona el paquete stow `omarchy`. Los
`.conf` equivalentes ya **no se leen** (quedan en el disco pero son inertes).

Referencia de la API: `/usr/share/hypr/stubs/hl.meta.lua` (tipos de `hl.config`,
`hl.device`, `hl.monitor`, `hl.bind`…) y los defaults en
`/usr/share/omarchy/default/hypr/` — leerlos es seguro, editarlos no.

Ejemplo, Caps Lock → Escape en `~/.config/hypr/input.lua`:

```lua
hl.config({ input = { kb_options = "caps:escape" } })
```

Luego `hyprctl reload && hyprctl configerrors`. (Omarchy usa Caps como tecla
compose por defecto; esto lo reemplaza.)

## 7. Keyboard layouts (LATAM / US, per-device)

La laptop (songbird) tiene el teclado físico en **LATAM** pero se usa con un
teclado USB EN-US (Keychron K3). El paquete stow `omarchy` versiona
`~/.config/hypr/input.lua` para resolverlo **por dispositivo**, sin udev:

- Default global `kb_layout = "us,latam"` → el USB EN-US, el teclado virtual de
  fcitx5 y las máquinas sin teclado LATAM (p.ej. ANDREA, el desktop) arrancan en
  **US**. Va hardcodeado a propósito: el default de Omarchy lo saca de
  `XKBLAYOUT` en `/etc/vconsole.conf`, que el instalador deja en `latam` y varía
  por instalación.
- Un `hl.device{}` para el teclado físico (`at-translated-set-2-keyboard`) lo
  fuerza a `latam,us` → **LATAM**. En máquinas que no tengan ese teclado la regla
  no matchea, así el mismo archivo sirve para ambas PCs.

Hyprland aplica la regla de `device` al conectar el teclado, así que el switch es
automático. Extras:

- **Toggle manual**: `SUPER` + `ALT` + `K` → `hyprctl switchxkblayout current
  next` (en `~/.config/hypr/bindings.lua`, también versionado). Ojo: esa combo es
  "Tmux keybindings" por defecto en Omarchy, hay que `hl.unbind` primero.
- **Indicador**: el widget `omarchy.keyboard-layout` en la barra
  (`~/.config/omarchy/shell.json`, versionado) muestra `US`/`LATAM`.

El nombre del `device` es el que reporta `hyprctl devices` (minúsculas, espacios
→ guiones). Con fcitx5 activo (método de entrada), el toggle `current` y el
indicador operan sobre el teclado virtual de fcitx5; solo intercepta apps Qt.
Ese teclado virtual se crea al arrancar fcitx5, así que tras un `hyprctl reload`
hay que reiniciarlo (`systemctl --user restart omarchy-fcitx5.service`) para que
tome el layout nuevo; en un arranque normal ya sale bien.

Verificación:

```bash
hyprctl devices -j | jq -r '.keyboards[] | "\(.name)\t\(.layout)\t\(.active_keymap)"'
```

## 8. Bitwarden al iniciar sesión

`omarchy/.config/hypr/autostart.lua` lanza `bitwarden-desktop` con
`o.launch_on_start`. El `~/.config/autostart/bitwarden.desktop` que crea la
propia app **no se versiona** (la app lo reescribe).

**Paso manual, una vez por máquina**: en Bitwarden, Ajustes → Opciones, desmarca
"Iniciar al abrir sesión" (`openAtLogin`) y borra
`~/.config/autostart/bitwarden.desktop` si sigue ahí. Si no, Bitwarden arranca
dos veces (Hyprland y XDG autostart).

**Minimizado en la bandeja**: no hay bandera de línea de comandos (el wrapper
`/usr/bin/bitwarden-desktop` solo pasa `$@` a Electron). Es un ajuste de la app:
Ajustes → Opciones, activa "Mostrar icono de bandeja" y luego "Iniciar en la
bandeja" (`startToTray`, requiere lo primero). Sin él, la ventana flotante se abre
en cada inicio. Comprobado por lectura del paquete; no se ha lanzado para probarlo.

## 9. Layouts de workspace, dock y ventana cuadrada

- **Layout**: `dwindle` en todos los workspaces (default de Omarchy, sin tocar). El workspace 1
  de cada monitor es **flotante** y se declara en `hypr/looknfeel.lua` con `o.workspace_mode`.
  Omarchy numera en bloques de diez por monitor, así que el primero de cada uno es 1, 11 y 21
  (se declaran los tres). En los workspaces flotantes se muestran el dock y las barras de título.
- **Convivencia con el estado local**: `~/.local/state/omarchy/workspace-layouts/<id>.lua`
  (lo que escribe `omarchy-hyprland-workspace-layout-toggle`, p. ej. `11.lua`) se carga después
  y llama a la misma función; repetir un id con el mismo modo es inocuo. Para que `o.workspace_mode`
  exista al cargar `looknfeel.lua`, el archivo hace `require("default.hypr.workspace-modes")`.
- **Dock**: abajo y siempre visible (`dock` en `shell.json`). Si molesta: `omarchy dock autohide on`.
  Atajos de Omarchy sin cambios: `SUPER+L` (layout), `SUPER+ALT+L`, `SUPER+M` (minimizar).
- **Ratio 1:1 (ventana única cuadrada y centrada)**: `layout.single_window_aspect_ratio = {1, 1}`
  solo si `/etc/hostname` es `andrea` (ultrawide 3840x1080). El ThinkPad no lo activa. El toggle de
  sesión de Omarchy (`omarchy-hyprland-window-single-square-aspect-toggle`) vive en
  `~/.local/state/omarchy/toggles/hypr/` y no se versiona.
- **No versionado**: `~/.local/state/omarchy/workspace-layouts/*.lua`, `toggles/hypr/*.lua` y
  `monitor-workspaces` (qué bloque tiene cada monitor) son estado por máquina.
- Test: `scripts/test-hypr-looknfeel.sh` (sintaxis y condición por hostname con stubs).

## 10. Tailscale

Solo conectividad entre ANDREA y el ThinkPad, más Taildrop. Servidor de coordinación oficial
de Tailscale (cuenta personal gratuita), sin Headscale. Sin exit node ni Tailscale SSH: el SSH
sigue por llaves (`docs/git-and-ssh.md`). `tailscale` **no** está en `packages/*.txt`: lo
instala el propio Omarchy.

**Paso manual, una vez por máquina**:

```bash
omarchy install service tailscale
```

El script instala el paquete `tailscale` por pacman, activa `tailscaled`, ejecuta
`tailscale up --accept-routes` (abre el login en el navegador), te configura como operador,
activa el servicio de usuario de Taildrop (recibe en `~/Downloads`), añade el plugin de la
barra e instala la webapp de administración.

**Aviso con el vigilante de sincronización**: el script reescribe
`~/.config/omarchy/shell.json` con `mv`, lo que sustituye el symlink de stow por un fichero
real. Ejecútalo con el vigilante (`sync-config`, units en `omarchy/.config/systemd/user/`) ya
activo, o revisa `git diff` justo después. El repo ya trae el widget en la barra
(`omarchy.tailscale` tras `omarchy.network`, refresco por defecto de 30 s), así que el diff
debería quedar vacío o casi.

**El widget** (`omarchy.tailscale`) solo necesita la CLI de Tailscale y `wl-copy`: muestra el
estado de la conexión y los dispositivos de la tailnet. Archivos entre máquinas:
`omarchy tailscale send` y `omarchy tailscale receive`.

**Quitarlo**: `omarchy remove service tailscale`, y borra el bloque `omarchy.tailscale` de
`bar.layout.right` en `omarchy/.config/omarchy/shell.json` (de nuevo con el vigilante activo o
revisando `git diff`).

## 11. Marca por hostname (About y fastfetch)

Cada máquina muestra su hostname en letras grandes: `about.andrea.txt` y `about.songbird.txt` en
`omarchy/.config/omarchy/branding/` (wordmarks de `omarchy ascii`, partidos en dos líneas para caber en
la caja de 54x26 de About). El portátil se asume `songbird` (sin confirmar con `hostname`).

- `~/.local/bin/branding-select` enlaza `~/.config/omarchy/branding/about.txt` al About del hostname
  actual. Corre desde el bootstrap y desde `hypr/autostart.lua`. Un About suelto previo se respalda en
  `about.txt.bak` (si ya existe, el suelto va a `about.txt.<marca de tiempo>.bak` sin pisarlo); un hostname sin archivo avisa por stderr y no toca nada.
- `omarchy branding about text|image` escribe a través del enlace, o sea en el archivo versionado
  (se ve en `git diff`). `omarchy branding about reset` copia el genérico sobre el archivo versionado:
  es destructivo, revisa `git diff` después.
- `omarchy/.config/fastfetch/config.jsonc` es copia de la global (`/etc/fastfetch`) y lee `about.txt`,
  así que sigue a la máquina. Al existir una config propia, `omarchy launch about` deja de ajustar la
  ventana y de animar el logo (lo trata como configuración personalizada).
- El screensaver (`screensaver.txt`) es común y no cambia.
- La lógica de hostname vive en dos sitios: este selector y el chequeo del ratio 1:1 en `hypr/looknfeel.lua`; una máquina nueva toca ambos.
- Nuevo equipo: añade `about.<hostname>.txt` (máx. 54 columnas x 26 filas; `scripts/test-branding.sh` lo
  comprueba).

**Pantalla de arranque (Plymouth).** Toca el sistema y pide `sudo`, así que no se aplica sola: en cada
máquina corre `plymouth-branding preview` (genera el logo en pixel art con el verde de Omarchy y tu hostname, y una imagen en
`~/.local/state/omarchy/branding/plymouth-preview.png`, sin tocar el sistema) y, si te gusta,
`plymouth-branding apply`. Usa el fondo y el texto del tema activo. Para volver al valor por defecto:
`plymouth-branding reset`. Se ve en el próximo arranque.

## 12. Vigilante de `shell.json` y `monitors.lua`

Omarchy reescribe esos dos archivos con temporal + `mv` y rompe el symlink de stow (ver Notes).
Un observador de systemd de usuario lo repara solo, sin commit: el cambio queda como `git diff`.

- **Piezas** (paquete `omarchy/`): `sync-config-omarchy.path` (vigila `~/.config/omarchy`) y
  `sync-config-hypr.path` (vigila `~/.config/hypr`) disparan `sync-config.service` (oneshot), que
  corre `~/.local/bin/sync-config-watch`. Ese wrapper llama a `sync-config` para
  `shell.json` y `monitors.lua`: si dejaron de ser symlink copia su contenido al repo (un `.json`
  inválido no se copia y se avisa en el journal) y restaura el symlink relativo. El repo se deduce
  del propio script (symlink de stow), no hay ruta fija.
- **Activación**: `ensure_sync_config_watcher` (`scripts/modules/sync-config-watcher.sh`) la hace
  el bootstrap tras el stow, solo en Omarchy: `daemon-reload` y `enable --now` de las dos `.path`.
  Idempotente. En otros sistemas no se toca systemd.
- **`stow -R` no lo dispara de forma dañina**: `sync-config` no hace nada si el archivo falta
  (fase unstow) o ya es symlink (fase restow), así que las ráfagas de eventos son no-ops;
  `StartLimitIntervalSec=0` evita que systemd corte la `.path` por tantas activaciones. El
  script no es interactivo, así que el `mv -i` del alias no interviene.
- **Cubre solo** `~/.config/omarchy/shell.json` y `~/.config/hypr/monitors.lua`. Otro archivo
  enlazado que Omarchy reescriba hay que añadirlo a `sync-config-watch`.
- **Ver / desactivar**: `systemctl --user status sync-config-omarchy.path sync-config-hypr.path`,
  `journalctl --user -u sync-config.service`; apagar con
  `systemctl --user disable --now sync-config-omarchy.path sync-config-hypr.path`. Sin él,
  sigue valiendo la reparación manual de `docs/shell-and-dotfiles.md`.
- Test: `scripts/test-sync-config-watcher.sh` (wrapper, unidades con `systemd-analyze verify` e
  instalador con `systemctl` falso).

## 13. Aviso de agentes de herdr en la barra

Widget de comando `herdr-attention` en `bar.layout.centerEnd` de `shell.json`: muestra `herdr N` con los
agentes bloqueados (`blocked`) o terminados (`done`), con el detalle en el tooltip, y no muestra nada si
no hay ninguno (o si herdr no responde). Sirve para enterarse aunque herdr (`hw`) esté tapado por otra
ventana. Un clic ejecuta `omarchy-launch-terminal herdr`, que adjunta la sesión persistente.

- Script: `omarchy/.config/omarchy/bar/scripts/herdr-attention`. Ejecuta `herdr agent list` (solo lectura)
  y filtra `result.agents[].agent_status` con `jq`. Estados de herdr: `idle`, `working`, `blocked`, `done`,
  `unknown`.
- `interval` 10 s: un `herdr` + un `jq` cada 10 s, sin demonio.
- Convive con el toast `[ui.toast] delivery = "system"` (`docs/herdr.md`); este es un indicador
  persistente, el toast avisa una vez.
- Test: `scripts/test-herdr-attention.sh` (con `herdr` falso en el PATH). Mostrar el widget en vivo
  requiere recargar la barra, que hace el integrador.

## 14. Reproductor de música propio (`savaf.media`)

Copia del plugin `omarchy.media` en `omarchy/.config/omarchy/plugins/savaf.media/` (el id sigue la
convención `<usuario>.media` de `omarchy plugin clone`). La barra usa la copia en lugar del original:
`shell.json` apunta a `savaf.media` en `bar.layout.center`, y lleva `omarchy.media` en `disabledPlugins` y
`savaf.media` en `cloneSourceRestores`, que es lo que escribe `omarchy plugin clone` (se replicó a mano,
sin ejecutarlo). La carpeta queda enlazada en `~/.config/omarchy/plugins/` con Stow.

- Cambios sobre el original (`BarWidget.qml`): ancho máximo de la etiqueta 180 -> 320 px, y botones
  visibles anterior / play-pausa / siguiente (en barra vertical solo play-pausa). Se conservan la rueda
  (anterior/siguiente), el clic medio (siguiente), el clic derecho (popup con carátula) y el clic izquierdo
  sobre la etiqueta (play/pausa).
- **La copia no recibe las actualizaciones del original.** Tras actualizar Omarchy, compara con
  `diff -ru /usr/share/omarchy/shell/plugins/services/media omarchy/.config/omarchy/plugins/savaf.media`
  y porta a mano lo que interese. Para volver al original: `omarchy plugin enable omarchy.media`.
- Validación: `omarchy plugin validate omarchy/.config/omarchy/plugins/savaf.media` (solo lectura). Verlo en
  la barra con música real requiere recargar el shell, que hace el integrador.

## 15. Supresión de ruido del micrófono

Paquete stow `pipewire` (solo Omarchy): `pipewire/.config/pipewire/pipewire.conf.d/99-input-denoising.conf`
crea con `filter-chain` + RNNoise la fuente virtual **"Noise Canceling source"**. Necesita el paquete
`noise-suppression-for-voice` (en `packages/arch-apps.txt`). Comparativa de alternativas
(Krisp, EasyEffects, DeepFilterNet, NoiseTorch) y fuentes: `docs/research/mic-noise-cancelling.md`.

- Aplicar: `stow -d ~/dotfiles -t ~ --no-folding pipewire && systemctl --user restart pipewire pipewire-pulse wireplumber`.
- Usar: poner la fuente como entrada por defecto (`pactl set-default-source rnnoise_source`)
  o elegirla en el selector de micrófono de Discord. Discord es una webapp en Brave, que usa la entrada por defecto del sistema.
- Ajustar la agresividad: `"VAD Threshold (%)"` en el `.conf` (90 por defecto; sube si se cuela ruido, baja si corta la voz).
- Límites de RNNoise: solo 48 kHz; los ruidos fuertes no vocales (teclado) solo se reducen mientras hablas.
- Si no aparece la fuente: `journalctl --user -u pipewire -b | grep -i -E "filter-chain|ladspa"`
  (PipeWire ≥ 1.6.3 rechaza rutas absolutas de plugins; el `.conf` usa el nombre `librnnoise_ladspa`).

## Notes

- **Omarchy reescribe algunos ficheros que stow enlaza.** `omarchy-shell-config` (detrás de
  cualquier `omarchy bar …`) escribe un temporal y hace `mv` sobre
  `~/.config/omarchy/shell.json`, lo que sustituye el symlink por un fichero real: a partir
  de ahí los cambios se quedan fuera del repo y el siguiente `stow` aborta por conflicto. Lo
  mismo le pasó a `~/.config/hypr/monitors.lua` con `omarchy-upgrade-to-quattro`. Cómo
  detectarlo y resolverlo: `docs/shell-and-dotfiles.md`.
- CLI tools such as `fd`, `bat`, lazygit and Neovim are installed by mise
  (`mise/.config/mise/config.toml`), not pacman, so every platform gets the same
  versions (see the [install cascade](../README.md#package-lists)).
- `wl-clipboard` is in the package list — Neovim's system clipboard needs it
  under Wayland/Hyprland.
- GUI apps (the `brew-casks.txt` equivalent) install automatically from
  `packages/arch-apps.txt` via `yay` (official repos + AUR), and web-only apps
  (Teams, Outlook, Discord, WhatsApp, Slack, Telegram) from
  `packages/omarchy-webapps.txt` via
  `omarchy-webapp-install`. Add lines there instead of installing by hand.
- Webapp manifest format is `Name|URL|IconURL[|CustomExec]`. The 4th field is
  optional and replaces the generated `Exec=`; `omarchy-launch-webapp` forwards
  everything after the URL straight to the browser, so it's how you pass
  Chromium flags. `$HOME` in that field is expanded by
  `scripts/install-packages.sh` — the desktop-entry spec does **not** expand
  `$HOME` or `~`, so a literal one would break the launcher.
- **Isolating several accounts of the same service.** Every webapp runs on the
  browser's `Default` profile, so one entry can't hold two sessions of the same
  provider — signing into a second tenant evicts the first. Give each account its
  own entry with a separate `--user-data-dir`. Teams does this for three
  Microsoft tenants (`teams-unapec`, `teams-cnc`, `teams-work`); profiles live in
  `~/.local/share/omarchy-webapps/<name>/`, outside the browser's own config, so
  normal browsing is untouched and a profile is disposable with `rm -rf`. Pair it
  with `--no-first-run --no-default-browser-check` (skips Brave's welcome screen
  on a fresh profile) and `--class=<name>` (distinct `app_id` for Hyprland
  rules). Caveat: `omarchy-webapp-install` only takes `MimeType` as a 5th
  argument, so `StartupWMClass` can't be set in the generated `.desktop` —
  `--class` still applies to the window, but the compositor's
  launcher-to-window association isn't wired up.
- **Netflix (u otro vídeo DRM) en negro con audio, en Brave/Chromium.** Causa:
  con GPU NVIDIA + Wayland (Hyprland), cuando el vídeo cae al decodificador
  software (`FFmpegVideoDecoder` — pasa con Widevine L3, que es lo único que
  hay en Linux, y también con HEVC Main10), el frame se decodifica bien pero
  el compositor no lo pinta: pantalla negra, audio normal. Es un bug conocido
  de Chromium/Brave en NVIDIA+Wayland, no de Widevine ni de los codecs (ver
  `brave/brave-browser#57974`). Solución aplicada: `--use-gl=egl` y
  `--disable-features=VaapiVideoDecoder` en `~/.config/{brave,chromium}-flags.conf` (se queda
  en Wayland, no hace falta forzar X11). **`--use-gl=egl` solo va en equipos NVIDIA**: en
  Intel/AMD (songbird) deja a Brave sin WebGL y Figma no abre ("WebGL isn't supported").
  Por eso hay dos variantes versionadas en el paquete Stow `omarchy`
  (`<nav>-flags.conf` base y `<nav>-flags.nvidia.conf`, que es la base + ese flag; lo vigila
  `scripts/test-browser-flags.sh`) y `browser-flags-select` (lo llama `bootstrap.sh`) enlaza
  la que toca según `has_nvidia_gpu` (solo `lspci`; el hostname no cuenta). Stow ignora
  esos ficheros (`omarchy/.stow-local-ignore`): sus enlaces absolutos le parecían ajenos y
  abortaban el stow de todos los paquetes.
  `ensure_nvidia_userspace` (`install-packages.sh`) instala `nvidia-utils` solo en esas
  máquinas y lo quita donde no hay NVIDIA (llega como dependencia de `hyprland`/`steam` y su
  vendor EGL compite con mesa); ver "Sin GPU NVIDIA" más abajo. Los ficheros están versionados, así que
  sobreviven a una reinstalación — tras `stow`, reinicia el navegador para que
  tome los flags nuevos. Nota: si en algún momento reactivas la aceleración
  por hardware del navegador (`brave://settings/system` /
  `chrome://settings/system`), Netflix sigue topado en 1080p igualmente — Linux
  nunca pasa de Widevine L3.
- One-off extra packages: `omarchy pkg add <name>` (or plain `pacman`/`yay`).
- Xbox controller: pair over Bluetooth (Super+Ctrl+B) — works with the
  in-kernel driver; run `omarchy-install-gaming-xbox-controllers` (xpadneo)
  if you want rumble/battery reporting. Avoid the USB Wireless Adapter
  dongle: it needs the AUR `xone-dkms` driver and, on a monitor/desk hub, it
  can brown out and stall boot ~1 min (this happened; see boot-health.sh).
- Slow boot/login? Run `scripts/boot-health.sh` — it reports per-phase boot
  times, flaky-USB enumeration errors (a bad device can stall the LUKS prompt
  ~1 min), and whether the initramfs has the NVIDIA modules. The bootstrap
  also runs it at the end.
- NVIDIA + LUKS: a black screen at the boot password prompt means the
  initramfs is missing the nvidia modules (an Omarchy update can create
  `/etc/mkinitcpio.conf.d/nvidia.conf` after the last image rebuild). The
  bootstrap detects this (only with an NVIDIA GPU) and regenerates via
  `limine-mkinitcpio`; manual fix:
  `sudo limine-mkinitcpio`.
- NVIDIA GSP crash (Xid 120): el firmware GSP del driver `nvidia-open`
  crasheaba bajo carga 3D sostenida (`NVRM: Xid ... 120, GSP task exception:
  load address misaligned`), tumbando todo Hyprland de golpe — pasó dos veces
  jugando Marvel Rivals vía Proton (2026-09-11 y 2026-09-16). Se ve en
  `coredumpctl list` como un `SIGABRT` de Hyprland + `SIGSEGV` de
  `xdg-desktop-portal-hyprland` en el mismo segundo, y en
  `journalctl -k -b <n> | grep Xid` como cientos/miles de líneas repetidas
  (el GSP queda reintentando y fallando hasta el reinicio). **No hay
  workaround por modprobe**: `NVreg_EnableGpuFirmware=0` estuvo puesto desde
  2026-09 pero `nvidia-open` exige GSP y lo ignora en silencio (compruébalo:
  `nvidia-smi -q | grep GSP` sigue mostrando versión de firmware). Si el Xid
  120 vuelve, la vía es actualizar el driver o reportarlo a NVIDIA.
- **Cuelgue de la GPU: apagar limpio, no cortar la energía.** El 2026-11-11 un cuelgue con Elden Ring
  (sin Xid, 56 °C de núcleo) obligó a forzar el apagado y dejó `/etc/coolercontrol/.tokens` en 0 bytes
  (el daemon lo escribe sin atomicidad) y los discos recuperando journal. Con el kernel vivo, usa
  **Alt + Impr Pant + R E I S U B** (una tecla cada vez, con pausa corta) en vez del botón de encendido.
  Eso requiere `kernel.sysrq=244`, que instala `system/etc/sysctl.d/90-sysrq.conf` desde el bootstrap
  (`ensure_crash_resilience`); `system/etc/systemd/journald.conf.d/sync.conf` sube el fsync del journal
  de 5 min a 30 s para no perder los últimos minutos de log. Sin confirmar: que sysrq responda con la GPU
  colgada y que Hyprland no intercepte Alt+Impr Pant.
- **`gpu-watchdog` (fase 1, solo observa)**: servicio de sistema (`system/usr/local/bin/gpu-watchdog` +
  `system/etc/systemd/system/gpu-watchdog.service`, instalado por el bootstrap solo si `has_nvidia_gpu`).
  Detecta el cuelgue por dos `nvidia-smi` fallidos separados 30 s, o porque `coolercontrold` registra
  "stopped answering". Al detectar escribe una línea `crit` en el journal, guarda una instantánea con
  `sync` en `/var/log/gpu-watchdog/<fecha>/` (journal, `nvidia-smi -q`, sensores, procesos que usan la GPU;
  conserva las últimas 10) y avisa por notificación. **No reinicia ni resetea el driver.** La fase 2
  (apagado limpio automático por sysrq) queda pendiente de ≥ 3 días sin falsos positivos: revisa
  `journalctl -t gpu-watchdog`. Plan y fuentes en `.scratch/gpu-hang-resilience/` (local).
- **Token de CoolerControl rechazado (`429`/`Invalid Credentials`)**: el watcher ya no llama a
  `coolercontrol-provision` ni reintenta en bucle; avisa una vez y espera 60 s ×2 hasta 300 s. Recupera
  creando un token en la GUI (Settings → Access Tokens, con escritura) y corriendo `coolercontrol-setup`
  (`--check` imprime estos pasos). `coolercontrold backup --include-secrets` / `restore` permite
  respaldarlo.
- NVIDIA modprobe: el contenido canónico vive versionado en
  `system/etc/modprobe.d/nvidia.conf` — no es stow (`/etc` está fuera de
  `$HOME`), lo instala `ensure_nvidia_modprobe` en `install-packages.sh`, que
  también regenera el initramfs si el archivo cambió (el módulo `nvidia` se
  carga temprano vía el hook `kms`). Requiere reiniciar para tomar efecto.
- **Sin GPU NVIDIA** el bootstrap revierte los restos, de forma idempotente: quita
  `nvidia-utils`/`lib32-nvidia-utils` (si algo los requiere, avisa y sigue), borra
  `/etc/modprobe.d/nvidia.conf` solo si es idéntico al versionado (y solo entonces regenera el
  initramfs), deshabilita y borra `gpu-watchdog` (la evidencia de `/var/log/gpu-watchdog/` se
  conserva) y enlaza los flags base del navegador (esto último solo en Omarchy; el resto también
  en Arch puro). Si la regeneración del initramfs falla, avisa y la siguiente pasada la reintenta
  (marca `/etc/modprobe.d/nvidia.conf.pendiente`). Si `lspci` no responde, no se borra nada. El
  desktop `andrea` ya no tiene la RTX 3080 (ver [hardware.md](hardware.md)): las notas de
  NVIDIA de esta página aplican a un equipo con esa GPU.
- Cuelgue total jugando (artefactos en pantalla → freeze → reset a mano, **sin
  ningún Xid en `journalctl -k`**): pasó 3 veces seguidas con Elden Ring
  (2026-11-08, a los 3–10 min de juego). Sin log no es el driver: apunta a
  VRAM GDDR6X caliente/inestable o a picos de la fuente. Ese día además el
  `coolercontrol-mode-watcher` no corría (faltaba el token de la API), así que
  la GPU jugó con la curva Silencio. **Resuelto** creando el token y habilitando
  el watcher: con la curva Rendimiento se jugó >1 h a 250 W y luego a 320 W
  (stock) sin cuelgues. Si vuelve: corre primero `coolercontrol-setup --check`;
  después aísla con
  `sudo nvidia-smi -pl 250` (no persiste) y `memtest_vulkan` (AUR) para la VRAM.
- **Reboot to Windows**: el paquete stow `omarchy` instala `~/.local/bin/reboot-windows` y
  la fila **System → Reboot to Windows** del menú (`SUPER+SPACE`), declarada en
  `~/.config/omarchy/extensions/omarchy-menu.jsonc`.
  - Windows vive en otro disco NVMe, con su propia entrada UEFI ("Windows Boot Manager")
    presente en la NVRAM pero inactiva (sin `*` en `efibootmgr`) y fuera del `BootOrder`
    de Limine.
  - El script busca esa entrada por label, no por número — una reinstalación de Windows
    puede correrlo —, la activa y arma `BootNext` (`efibootmgr -b <n> -a` / `-n <n>`).
    Es one-shot: el firmware consume `BootNext` en el próximo arranque, así que el
    reinicio siguiente vuelve solo a Omarchy sin tocar Limine ni el `BootOrder`.
  - Pide confirmación por `omarchy-menu-select` antes de tocar la NVRAM.
  - `sudo` no tiene tty al lanzarse desde el menú de Hyprland: usa un askpass de un solo
    uso con `pinentry-gtk` en vez de pedir la contraseña por stdin.
  - Reutiliza `omarchy-system-reboot` para el cierre de ventanas y el reinicio en sí.
- Temas: `omarchy-theme-set <slug>` interpola el `colors.toml` del tema sobre las
  plantillas de `~/.local/share/omarchy/default/themed/*.tpl`, deja el resultado en
  `~/.local/state/omarchy/current/theme/` (ojo: **antes vivía en `~/.config/omarchy/`**)
  y luego retinta cada app. Cómo le llega a lo que está bajo stow:

  | App | Mecanismo | Choca con stow? |
  |---|---|---|
  | Terminal | `alacritty.toml`/`ghostty.conf`/`kitty.conf` generados + `omarchy-theme-osc`, que reenvía secuencias OSC a los terminales ya abiertos | no |
  | Prompt zsh | ninguno: omarchy no trae plantilla para shells. `starship/.config/starship.toml` usa índices ANSI 0-15 para heredar la paleta del terminal (ver `docs/shell-and-dotfiles.md`) | no |
  | Neovim | `~/.config/nvim/lua/plugins/theme.lua` → symlink al `neovim.lua` generado (aether.nvim), con hot-reload. Archivo local, no versionado | no |
  | VS Code | `omarchy-theme-set-vscode` reescribe `workbench.colorTheme` con `sed --follow-symlinks` | **sí**: escribe dentro del repo (aceptado, ver `docs/vscode.md`) |
  | Claude Code | `omarchy-theme-set-claude` genera `~/.claude/themes/omarchy.json`; la activación está versionada en el repo (ver `docs/claude-code.md`) | evitado |
  | RGB | hook propio `theme-set.d/openrgb` | no |

  Los hooks propios van en `~/.config/omarchy/hooks/theme-set.d/`; `omarchy-theme-set`
  los ejecuta todos al final de cada cambio de tema (`omarchy-hook theme-set <slug>`).
  El paquete stow `omarchy` aporta uno: `openrgb`.
- RGB: el paquete stow `omarchy` instala `~/.local/bin/rgb`, que apaga todo el RGB
  del PC o lo devuelve al color accent del tema activo.
  - `rgb toggle` (por defecto) alterna. Es lo que invoca la fila **Appearance → RGB** del
    menú, declarada en `~/.config/omarchy/extensions/omarchy-menu.jsonc`.
  - `rgb off` y `rgb on` fuerzan un estado; `rgb theme` reaplica el tema salvo que lo
    hayas apagado a mano.
  - El estado vive en `$XDG_RUNTIME_DIR/omarchy-rgb-off`, que se borra al cerrar
    sesión: tras reiniciar se vuelve al color del tema.
  - El teclado Keychron queda fuera del apagado a propósito. `rgb on` sí lo cubre.
  - Las velocidades de ventilador no se tocan nunca; siguen siendo de CoolerControl.
- El RGB está repartido entre dos herramientas según quién posea el dispositivo:

  | Dispositivos | Herramienta | Detalle |
  |---|---|---|
  | RAM Corsair, GPU ZOTAC, Lian Li Strimer, placa MSI, teclado Keychron | `openrgb` | dos pasadas, `--mode direct` y `--mode static`: ningún modo de color fijo es común a todos |
  | Hub `NZXT RGB & Fan Controller`, canales `led1` y `led2` | `liquidctl` | OpenRGB lo lista, pero `coolercontrold` posee el USB y sus escrituras no llegan |
  | Conector RGB externo del Kraken Z53, canal `external` | `liquidctl` | de ahí cuelgan ventiladores que OpenRGB no ve en absoluto |
  | Pantalla LCD del Kraken Z53 | `liquidctl` | `set lcd screen brightness` |

  El canal agregado `sync` del hub no alcanza a `led2`: hay que recorrerlos uno a uno.
  Los dispositivos de OpenRGB se seleccionan por nombre (`-d Dominator`), no por
  índice, porque el índice cambia entre arranques; un nombre alcanza a todas sus
  coincidencias.
- El hook `theme-set.d/openrgb` es un wrapper de una línea sobre `rgb theme`, en
  segundo plano para no bloquear el cambio de tema. `omarchy-theme-set` lo ejecuta en
  cada cambio y `~/.config/hypr/autostart.lua` al arrancar. Los overrides de color por
  tema están en el `case` de la función `accent()` de `rgb`. El módulo `i2c-dev`
  (RGB de RAM/placa por SMBus) lo persiste el bootstrap en
  `/etc/modules-load.d/i2c-dev.conf` (ver [detección](#paquetes-según-el-hardware)).
- Menú: la extensión `~/.config/omarchy/extensions/omarchy-menu.jsonc` añade
  **Appearance → RGB** (`appearance.rgb`, alias antiguo `style`) y **System → Work
  workspaces** (`system.hw`), que abre `hw` en una terminal nueva con
  `omarchy-launch-terminal zsh -ic hw` (`hw` es una función de zsh, de ahí el `-ic`).
  Sin atajo de teclado.
- Branding: los archivos de `~/.config/omarchy/branding/` son enlaces al repo, así que
  `omarchy branding about|screensaver text|image` escribe en el archivo versionado
  (se ve en `git diff`). **`omarchy branding reset` lo pisa** con el logo por defecto de
  Omarchy: revisa el diff o restaura con git después.
- Refrigeración y Kraken (CoolerControl): `coolercontrol` (solo con
  [USB NZXT](#paquetes-según-el-hardware)) controla el AIO NZXT Kraken —bomba, ventiladores y **pantalla LCD**— vía su
  daemon `coolercontrold`, que el bootstrap habilita (`systemctl enable --now`).
  Las deps opcionales `liquidctl` (también solo con NZXT) y `lm_sensors` (siempre) le
  dan acceso a más sensores. El **contenido de la LCD** (temperatura de líquido/CPU, imagen,
  reloj) se configura desde la **GUI de CoolerControl**; esa config vive en el
  daemon (root, fuera de `$HOME`) y no se gestiona por stow. Para exponer todos
  los sensores del sistema, opcionalmente: `sudo sensors-detect --auto`.
  `coolercontrold` posee por USB tanto el Kraken como el hub NZXT: OpenRGB lista el
  hub pero no puede escribirle, así que su iluminación va por `liquidctl`.
  En placas MSI, el Nuvoton NCT6687D-R (fan headers/sensores) no tiene driver en
  `linux-omarchy`; sin él, `coolercontrold` loguea `Failed to load module nct6687`
  al arrancar. Lo provee `nct6687d-dkms-git` (AUR); el bootstrap
  lo instala, y `ensure_nct6687` (`install-packages.sh`) lo carga y persiste.

- **Perfiles de temperatura y modo Rendimiento automático** (paquete stow
  `coolercontrol/`): recién instalado, `coolercontrold` detecta todo el
  hardware pero llega **sin ninguna curva configurada** (`modes.json` y
  `calibrations.json` vacíos) — todo el hardware queda en "Unmanaged"
  (perfil `Identity`), es decir, ningún ventilador ni la bomba reaccionan a la
  temperatura real. Este paquete lo corrige y además cambia de perfil solo al
  jugar.

  Canales que realmente se gobiernan (el resto de NZXT/NCT6687 no tiene nada
  físicamente conectado y no se toca):

  | canal | dispositivo | rol |
  |---|---|---|
  | `fan` / `pump` | NZXT Kraken (AIO) | radiador + bomba |
  | `fan3` | NZXT RGB & Fan Controller | único canal del hub con algo conectado |
  | `fan1` / `fan2` | GPU (RTX 3080, ya retirada) | vía **NVML** (`nvmlDeviceSetFanSpeed_v2`) — no hace falta Xorg, Coolbits ni `nvidia-settings`, esta sesión es Wayland |

  El tacómetro `fan1` del NCT6687D-R es el mismo eje físico que la bomba del
  Kraken (cableado al header CPU_FAN de la placa): se lee para diagnóstico,
  pero su `pwm1` no se toca. `fan2`–`fan8` del NCT6687 y `fan1`/`fan2` del hub
  NZXT no tienen nada conectado.

  Dos modos, definidos declarativamente en
  `coolercontrol/.config/coolercontrol-modes/curves.json` (temp→%duty, ahí se
  ajustan las curvas sin tocar bash):
  - **Silencio** (por defecto, persiste entre arranques vía `apply_on_boot`
    del propio daemon): curvas conservadoras, ventiladores inaudibles hasta
    ~58 °C de CPU / ~52 °C de GPU.
  - **Rendimiento**: piso de RPM más alto y rampa más agresiva; se activa solo
    mientras hay una ventana de juego abierta.
  - **Ultra**: todos los ventiladores y la bomba al 100 % siempre.

  **Elegir el modo a mano**: `coolercontrol-mode auto|silencio|rendimiento|ultra|cycle|status`,
  o `SUPER+ALT+T` (cicla `auto → silencio → rendimiento → ultra → auto` y avisa con una
  notificación). La elección se guarda en `~/.local/state/coolercontrol-modes/manual-mode`
  (sobrevive a reinicios). `auto` es el comportamiento de arriba; cualquier otra
  elección la mantiene el watcher aunque abras o cierres juegos.

  **Subida automática por calor**: en `auto`, el watcher sondea cada 5 s la temperatura
  máxima entre GPU (`nvidia-smi`) y CPU (`coretemp`); a ≥ 70 °C sube a Rendimiento
  (vuelve a Silencio por debajo de 62 °C) y a ≥ 85 °C activa Ultra (vuelve por debajo de
  78 °C). Umbrales `WARM_ON`/`WARM_OFF` y `HOT_ON`/`HOT_OFF` en `coolercontrol-mode-watcher`.
  Cada minuto deja `temp máx N °C` en el journal del servicio. Ojo: lee la temperatura del núcleo, no la de la
  VRAM GDDR6X (la 3080 no la expone), así que no ve un calentamiento solo de memoria.

  `coolercontrol/.local/bin/coolercontrol-provision` aplica `curves.json` vía
  la API REST del daemon (`127.0.0.1:11987`) de forma idempotente (crea o
  actualiza functions/profiles/modes por nombre; los `device_uid` se resuelven
  en cada ejecución, nunca se hardcodean, porque son hashes que cambian si se
  mueve el Kraken de puerto USB o cambia la GPU).

  `coolercontrol/.local/bin/coolercontrol-mode-watcher` (systemd de usuario
  `coolercontrol-mode-watcher.service`, habilitado por
  `ensure_coolercontrol_mode_watcher` en `bootstrap.sh`) escucha el socket de
  eventos de Hyprland (`.socket2.sock`) y, en cada apertura/cierre de ventana,
  relee **todas** las ventanas abiertas (`hyprctl clients -j`) y activa
  "Rendimiento" si alguna clase coincide con un patrón de
  `coolercontrol/.config/coolercontrol-modes/gaming-classes.conf`; si no, vuelve
  a "Silencio". Se relee sin estado a propósito: `closewindow>>` de Hyprland no
  trae la clase de la ventana, así que llevar un mapa en memoria se
  desincroniza en cuanto se pierde un evento o se reinicia el servicio.

  **Para añadir un juego**: añade una línea (glob) a `gaming-classes.conf`, sin
  reiniciar nada — se relee en cada evento. Para saber la clase de una ventana
  abierta: `hyprctl clients -j | jq -r '.[] | .class, .initialClass'`. El
  *cliente* de Steam se deja fuera por defecto (`# steam`, comentado): suele
  quedarse abierto en segundo plano y dejaría "Rendimiento" activo todo el
  tiempo; el disparador real son las clases de juego (`steam_app_*`,
  `gamescope`, `steam_proton`).

  **Setup y verificación: `coolercontrol-setup`** (paquete `coolercontrol`).
  - Sin argumentos: pide el token si falta, aprovisiona `curves.json`, habilita y reinicia el watcher, y verifica.
  - `--check`: solo verifica (daemon, token, watcher, modos, modo activo según el juego abierto, perfil de los ventiladores de la GPU).
  - Sale con 0 si todo está OK y con 1 si algo falla.
  - Tras editar `curves.json`, basta con volver a correrlo.
  - El bootstrap lo corre sin TTY: si falta el token, no lo pide y lo lista en el resumen final.

  **Token de la API** (paso manual, una sola vez): la API exige un Bearer token
  con permiso de escritura y solo se crea desde la GUI de CoolerControl
  (Settings → Access Tokens). Corre `coolercontrol-setup` y pégalo cuando lo
  pida: lo valida contra la API y lo guarda en
  `~/.local/state/coolercontrol-modes/api-token` con permisos `600`.
- To re-apply config after pulling changes: `cd ~/dotfiles && stow -R bash zsh git starship nvim tmux shell lazygit mise`.

# ZygOS images for Droidspaces

Desktop rootfs images that run inside [Droidspaces](https://github.com/ravindu644/Droidspaces-OSS)
on an Android phone, each nested on [Zygone](https://github.com/ravindu644/zygone)'s Wayland
socket, so the desktop appears on the phone's own screen.

Four images come out of this repository:

| Asset | What it is | Base | Built by |
| --- | --- | --- | --- |
| `phosh-zygone-alpine-aarch64.tar.xz` | Phosh 0.59 on phoc | Alpine 3.25 | `.github/workflows/image.yml` |
| `ztmetro-zygone-archarm-aarch64.tar.xz` | ztOS's own shell, ztMETRO, built from source | Arch Linux ARM | `.github/workflows/image.yml` |
| `pshellmaterial-zygone-alpine-aarch64.tar.xz` | pShellMaterial with the nested-backend patch (alpha) | Alpine 3.23 | `.github/workflows/image.yml` |
| `plasma-mobile-zygone-nixos-aarch64.tar.gz` | KDE Plasma Mobile on NixOS | NixOS 25.11 | `.github/workflows/zygos-nixos-image.yml` |

The desktops themselves stay upstream. What is here is the packaging, the launchers, the one patch
that teaches pShellMaterial to draw into a Zygone window, and the workflows that build all of it.

## What is where

| Path | What it is |
| --- | --- |
| `.github/workflows/image.yml` | Builds the pShellMaterial, Phosh and ztMETRO rootfs images and publishes them as release assets on a `v*` tag. |
| `.github/workflows/zygos-nixos-image.yml` | Builds the NixOS Plasma Mobile rootfs. Manual dispatch only, no secrets. |
| `nixos/config.nix` | The NixOS configuration that workflow builds. |
| `packaging/phosh/` | The Phosh image: Dockerfile, launcher, session script, screenshot tool, dconf and schema overrides, upgrade script. |
| `packaging/ztmetro/` | The ztMETRO image's Dockerfile and launcher. |
| `packaging/zygone/`, `packaging/common/` | The pShellMaterial image's launchers, and the shared shm and upower helpers. |
| `patches/` | The nested-backend patch for pShellMaterial, and the two phoc patches. |
| `docs/` | What the Phosh image work established, kept as notes. |
| `UPSTREAM_COMMIT` | The pShellMaterial commit the patch is written against. |

## Install

1. Download `pshellmaterial-zygone-alpine-aarch64.tar.xz` from the latest release.
2. Droidspaces > Containers > + > **Install from file** > the `.tar.xz` > Privileged > a sparse
   image of 4 GB is plenty (12 GB for the Phosh image: it carries Bazaar and Flatpak, and
   the first app installed from Flathub pulls a runtime of a few hundred MB).
3. On the phone, as root, with the container running and Droidspaces' Termux:X11 toggle **off**:
   `zygone start -n NAME`
4. In the container, as `aux` (password `aux`): `desktop`

`desktop --labwc` falls back to a plain labwc desktop. `desktop-offscreen` draws the shell with no
screen at all and saves a PNG. On the Phosh image, `screenshot` (in `/usr/bin`) saves a PNG of the
desktop to `~/Pictures/Screenshots` or to a path you give it, and `screenshot -r` picks a region
first. It is a command-line tool: the image has no screenshot portal, so an app's Share button
cannot reach it.

## Upgrading a container you already have

You do not need the image again for a small change. `upgrade-image.sh` brings an installed container
up to the current build: it adds the packages the build added, drops the ones it dropped, rewrites the
launcher, the session script, `screenshot` and the schema defaults with the build's own copies,
recompiles the schemas, and enables and starts the services the build enables. It is safe to run
twice and it prints what it did. Run it inside the container as root:

```sh
sh upgrade-image.sh
```

It is attached to every release next to the image, and the same script is in the image at
`/usr/local/bin/upgrade-image`. It needs the network only for `apk`; nothing is fetched from this
repository.

## The Phosh and ztMETRO images

`image.yml` builds them as separate jobs with separate release assets, under the same rule as the
pShellMaterial image: the job fails unless the packed rootfs holds, byte for byte, what the build
put in it.

**Phosh.** Nura is postmarketOS renamed, and Nura 26.12 is Alpine 3.25 with Phosh 0.59. It ships
device images, not a generic rootfs a container can import, so this image is built from the same two
pieces Nura is made of rather than from Nura. phoc is a wlroots compositor, so `WLR_BACKENDS=wayland`
nests it on Zygone's socket; the launcher runs the session Zygone's docs give for Phosh
(`phoc -S -E start-phosh`, with `phosh-osk-stevia` behind it), and phosh's own `phoc.ini` so the nested
output has a phone's geometry. A container has no GPU, so phoc draws with
wlroots' pixman renderer. Phosh's battery and brightness come from elogind and UPower, which nothing
starts in a container: the launcher starts them if they are there and Phosh runs without them.

**Windows open maximized.** phoc maximizes every main toplevel into the output's work area, which is
what is left of the screen once the top panel and the home bar have taken their exclusive zones. It
does that from the `sm.puri.phoc auto-maximize` GSettings key (`phoc`'s `desktop.c` binds it and
calls `phoc_view_auto_maximize` on each toplevel's first commit); `phoc.ini` has no key for it. The
image pins it in a schema override and the launcher sets it again for the session, because Phosh's
docked mode is the only thing that turns it off (`docked-manager.c` writes `!docked` into the user's
dconf, where it outlives the session). With it off, a window keeps its own size and sits over the
home bar and the panel, and neither the gesture handle nor the control centre can be reached.

**The app set is the phosh stack, and nothing from GNOME's desktop.** phosh, phoc, stevia,
phosh-mobile-settings and what phosh links against; no Nautilus, Maps, Weather, Calendar, Clocks,
Console, Text Editor, Calculator, Loupe, Papers, Epiphany, Portfolio or Lollypop, and no
gnome-software. The drawer's pins are phosh's settings app, the terminal, the browser and the store,
and CI checks each pin against the `.desktop` files in the packed image. Two GNOME applications are
in the image, both for reasons rather than by accident. `gnome-control-center` is not a choice:
Alpine's `phosh-0.59.0-r3` lists it as a dependency, because phosh's quick settings open its panels,
so removing it removes phosh with it. Bazaar is the store the owner asked for after the clean build.

**The store is Bazaar, over Flatpak and Flathub.** Bazaar is in Alpine 3.25, but 3.25 still carries
0.10.0, whose installs fail on a system with no systemd (fixed in 0.10.1, in edge), so the three
bazaar packages are pinned to edge's 0.10.1 by URL: signed by Alpine, dependencies satisfied by
3.25, and the rest of the image stays on the 3.25 pin. `/etc/flatpak/remotes.d/flathub.flatpakrepo`
adds Flathub as a system remote. Flatpak apps run inside bubblewrap, which needs unprivileged user
namespaces: Droidspaces has a switch for that, and if it is off, Bazaar installs apps that cannot
start. `bwrap --unshare-all --dev-bind / / true` inside the container is the one command that
answers it. The same probe is what `desktop` uses to decide whether to keep glycin's and WebKit's
sandboxes on.

**Log lines that are expected here.** `Failed to open service channel Wayland connection, portal
dialogs may misbehave` comes from `libgxdp`, the helper GNOME's apps use to open portal dialogs
parented to Mutter's `org.gnome.Mutter.ServiceChannel`. Phosh has no Mutter and no service channel,
so the warning is normal: `libgxdp` falls back to opening the dialog on the app's own Wayland
connection and the file chooser still comes from the `phrosh` portal. `Startup of app ... with
startup id ... timed out` is Phosh's app tracker giving a first launch five seconds before it stops
waiting for the window; on a CPU-rendered container a cold launch easily takes longer, and the
window opens anyway.

`feedbackd` saying it cannot play `key-pressed` or `button-pressed` is also expected: its default
theme's entries for those events are sounds, and a container has no sound server, so every play
fails and is logged. It is one line per keypress and it is telling the truth about the container.
Silencing it would mean shipping a feedbackd theme with no sound feedbacks, which this image does
not do because feedbackd would not load the replacement theme when it was tested; treat the line as
noise, not as a defect.

What the Phosh image carries, and why each piece is there:

| Piece | Comes from | Why |
| --- | --- | --- |
| `xdg-desktop-portal` + `-phosh`, `-gtk`, `-wlr` | Alpine | The portals. `xdg-desktop-portal-phosh` ships the `phrosh` backend, whose `FileChooser` is the mobile file chooser; with no portal, GTK apps open their own desktop-style chooser. `desktop` exports `XDG_CURRENT_DESKTOP=Phosh:GNOME` so phosh's `phosh-portals.conf` picks it. |
| `stevia` + `stevia-lang`, `phosh-osk-data-en` | Alpine | The on-screen keyboard Phosh 0.59 uses (`phosh-osk-stevia`); `squeekboard` is the older one and is only a fallback. Its `layouts.json` and `completers/` are also what Mobile Settings' keyboard panel reads. |
| `xdg-user-dirs` | Alpine | `~/Pictures` and the rest. Phosh's screenshot saves into `$(xdg-user-dir PICTURES)/Screenshots`, which does not exist without this. |
| `gnome-keyring`, `gcr-ssh-agent` | Alpine | The secret service Phosh depends on. `start-phosh` starts the daemon, because a container has no PAM login to do it. |
| `gvfs`, `glycin-loaders-all` | Alpine | What the file chooser and the portals read files with, and what GTK loads icons and images through. Libraries, not applications. |
| `dbus-openrc`, `elogind-openrc`, `polkit-openrc` | Alpine | The service scripts for the system bus, login1 and polkit. Alpine splits them into their own packages; without them `rc-update` has nothing to enable and the container comes up with no system bus at all. |
| `foot` | Alpine | The terminal. GNOME's Console is not in this image and GNOME's own replacement for it (ptyxis) is a GNOME app too, so the terminal is foot. |
| `bazaar` (pinned 0.10.1 from edge), `flatpak` | Alpine | The store and the Flatpak CLI behind it. 3.25's 0.10.0 has the non-systemd install bug; 0.10.1 is taken by URL so the rest of the image stays on 3.25. `/etc/flatpak/remotes.d/flathub.flatpakrepo` adds Flathub. |
| `firefox-esr` + `mobile-config-firefox` | Alpine | The browser, set up for a phone. Not a GNOME application. |
| `nura-artwork-wallpapers`, `nura-artwork-wallpapers-gnome`, `nura-artwork-icons` | the Nura repository | The wallpaper set and the `gnome-background-properties` entry that puts it in the background picker. |
| `grim`, `slurp` | Alpine | Screenshots: the `screenshot` command in `/usr/bin` for the whole desktop, `screenshot -r` to pick a region. Command line only: `xdg-desktop-portal-wlr` is not in the image (it needs PipeWire), so nothing automatic is wired up. |

The Nura repository is in `/etc/apk/repositories` as a tagged repository (`@nura`), so `apk add
foo@nura` installs from it and nothing else does. The tag is deliberate: Nura's repository also
carries device-specific rebuilds (`eudev`, `libcamera`, `akms`, `pipewire-spa-libcamera`) whose
version numbers outrank Alpine's, and an untagged repository would let them replace the packages the
rest of the image is built on. Its packages are signed with the key the 26.12 build used, which is
not published, so `apk` is given `--allow-untrusted` for them; the index itself is signed by
`build.postmarketos.org.rsa.pub`, which is installed in the image.

Not in the image, because a container has no hardware for them: NetworkManager, ModemManager, BlueZ,
PipeWire (no sound), `xdg-desktop-portal-wlr` (its screencast backend needs PipeWire, so it can only
fail to start; screenshots are the `screenshot` command instead), the camera stack,
`udisks2`/`udiskie` (no removable media), and Nura's device
packages (`postmarketos-base` and everything that pulls it in).


**ztOS.** ztOS is a phone OS: Arch Linux ARM plus the ztMETRO shell, distributed as 1.4-1.6 GB disk
images (a Galaxy S9 port and a QEMU image) and, for desktops, an x86-64-only shell tarball. None of
those is a rootfs a container imports. Its shell is C on wlroots 0.20 and its Makefile builds on
aarch64 Arch Linux ARM, so this image is Arch Linux ARM from the official tarball with ztMETRO built
from the commit pinned in the workflow. It nests the same way, with the CPU renderer.

In both, `desktop` is the launcher, `desktop-fix-shm` fixes `/dev/shm` as root, and the runtime
directory probe is the same one the pShellMaterial image uses.

**ztMETRO does not draw in a container without a GPU.** It builds, it imports, and it starts nested
on Zygone's socket: its wayland backend comes up, it creates its output and binds the keyboard and
touch seats, and it reports "nested: in a window, hardware and system actions off". Then it stops,
because its own drawing goes through wlroots' GLES2 renderer and asserts if it is handed pixman,
while the GLES2 renderer itself needs a DRM render node. Zygone gives a container a socket, not
`/dev/dri`, so on the software path the shell dies a moment after it nests. It needs the phone's GPU
passed into the container (Droidspaces Mali passthrough) to have a chance; that is untested here. The
launcher says so when `/dev/dri` is missing. Treat this image as built and startable, not as a working
desktop.

**What the ztMETRO image carries, and why it carries more than the shell.** The first builds of this
image ran `make ztmetro` and installed that one binary. ztOS is not one binary: the shell reads files
that the rest of its install puts there, and without them the session comes up with a black Start, no
app list and a Settings button that does nothing. So the image now builds and installs, from the same
pinned ztOS commit as the shell:

- `/usr/local/bin/ztapps`, which keeps the list of installed applications in `~/.cache/ztmetro/apps`
  and the icon masks in `~/.cache/ztmetro/icons/*.a8` that Start's pinned tiles and the app list draw.
- `/usr/local/bin/ztsettings`, the binary the control centre's Settings button launches.
- `/etc/skel/.config/ztmetro/{config,tiles}`, so a user created with `useradd -m` starts with the
  shell's settings and its Start tiles. The tiles name only what this image installs (Settings and
  `foot`); a tile whose command is absent does nothing when tapped, which is worse than no tile.
- The Segoe UI fonts and `45-ztos-segoe.conf` from the ztOS overlay, carried with their EULA. The
  shell asks for "Segoe UI" by name, and its tile glyphs are Segoe UI Symbol codepoints, so without
  `seguisym.ttf` the tiles draw as empty boxes.
- One plain background at `/usr/local/share/backgrounds/ztos/default.jpg`, named in the skel config's
  `start_wallpaper` and `lock_wallpaper`. ztOS's own default points at `/usr/local/share/backgrounds/
  ztos/Lumia Cyan/Background_01.jpg`; those photos are Microsoft's and Nokia's, they are not in the
  ztOS repository (only the generator, `os/wallpapers/make-wallpapers.py`, is), and the image is
  built offline, so the Lumia paths stay absent here. Put the media pack in and the config line is
  the only thing to change.
- `sudo`, with `%wheel` and `#1000` set to `NOPASSWD: ALL` in `/etc/sudoers.d/10-ztos-nopasswd`
  (0440, validated with `visudo -c`). The container user has no password, so a sudo prompt is a hang
  rather than a question; the build proves the rule by running `sudo -n true` as `aux`, not by
  reading the file back. `#1000` is there because zygone may create the desktop user itself, with a
  name this build cannot know.

CI fails the job unless the packed image holds all of it: both binaries are aarch64 and executable,
the skel config names a background that exists in the image, the sudoers drop-in is the non-interactive
rule at mode 0440, and the symbol font is there.

(The shell still needs a GPU for its own drawing in this image. The Distros app on the phone injects
a wlroots built with a shared-memory output path, `WLR_RENDERER_SHM=1`, which is how ztMETRO draws
there without `/dev/dri`.)

## The NixOS Plasma Mobile image

`plasma-mobile-zygone-nixos-aarch64.tar.gz` is KDE Plasma Mobile on NixOS, built from
`nixos/config.nix` by `.github/workflows/zygos-nixos-image.yml`. The image shipped on 2026-12-25 was
built on a machine with Nix and qemu-user rather than on a runner; the workflow reproduces that
build on `ubuntu-latest`.

What the configuration makes:

- A container rootfs: systemd as PID 1, no kernel, no bootloader (`boot.isContainer = true`).
- The whole Nix store inside the image, so nothing is downloaded in the container.
- `aarch64-linux`, `system.stateVersion = "25.11"`, Plasma Mobile and `plasma-workspace` from
  nixpkgs' `kdePackages`, with the portals, PipeWire and the fonts a phone shell expects.
- Accounts `aux` (uid 1000, in wheel, video, render, input, audio, plugdev and networkmanager) and
  `root`, both with password `1234`, and sudo without a password for `wheel`. Change both before
  you keep anything real in it.
- `/etc/zygone-desktop` starts `startplasmamobile` on the socket zygone hands the container
  (`WAYLAND_DISPLAY`, default `/run/zygone/wayland-0`), and `/etc/profile.d/zygone.sh` sets the
  same two variables for a login shell.

The image delivered was built from nixpkgs `b6018f87da91d19d0ab4cf979885689b469cdd41` (the
`nixos-25.11` branch head): 3,161,725,642 bytes, sha256
`eb95bf8ea61983b6f63712ed65a27559a9042383c21b2cb6a5863641336024bb`. That commit is the workflow's
`nixpkgs-rev` default, so a dispatch with no arguments rebuilds from the same nixpkgs.

To use it: import the tarball in Droidspaces as a privileged container with a sparse image large
enough for the store (the tarball alone is 3.16 GB), start it, and inside it run
`/etc/zygone-desktop` as `aux`, with zygone already running on the phone.

Two limits worth knowing. The runner is x86_64, so aarch64 code runs through qemu-user and only
what cache.nixos.org is missing gets built, which is what keeps the build inside the job's time
limit. And the tarball is 3.16 GB while included Actions artifact storage is 500 MB on Free, 1 GB
on Pro and 2 GB on Team, so on those plans the upload step exceeds the included storage even though
the build and the sha256 in the run summary still succeed. A release asset is the way to keep the
file.

## The pShellMaterial image

The alpha image, `pshellmaterial-zygone-alpine-aarch64.tar.xz`, is the one the rest of this README
describes in detail: the patched shell plus the launchers, built against
`patches/0001-nested-zygone-backend.patch` and upstream `pShellMaterial` at the commit in
`UPSTREAM_COMMIT`.

## What the patch adds

`patches/0001-nested-zygone-backend.patch`, applied to upstream at the commit pinned in the
workflow (26.12.5, `d1c5e4f`):

- `src/screen/nested.rs` — connects to `WAYLAND_DISPLAY`, binds `wl_compositor`, `wl_shm`,
  `xdg_wm_base` and `wl_seat`, creates one `xdg_toplevel`, and presents each frame with the same
  `l.scene()` and `l.compose_scene()` the KMS backend uses: one `wl_shm` buffer, attach, damage,
  commit.
- Input: `wl_touch`, `wl_pointer` and `wl_keyboard` become the shell's own `Event` values, which the
  launcher already consumed, so the launcher needed no change.
- `src/main.rs` — nested runs instead of KMS when `WAYLAND_DISPLAY` is set. KMS is untouched and
  stays the default on a phone with a real display.

Two facts about Zygone's socket that the patch handles: it accepts `XRGB8888` and rejects
`XBGR8888` outright ("invalid format"), and it reads that buffer as R,G,B,A bytes, so the copy
swaps R and B.

## What works, and what does not, on a phone

Works: home screen, app drawer, quick settings, lock screen, on-screen keyboard, the shell's own
apps (Settings, Files, Gallery, Clock, Calculator, Notes, Music), and touch, mouse and keyboard
through Zygone's seat.

Does not work yet:

- **No hardware planes.** Frames are composed on the CPU and copied, so this is slower than the KMS
  path on a real Linux phone. Frame rate on a phone is unmeasured.
- **No backlight control** and **no accelerometer rotation**. Zygone rotates and scales on its side;
  use its menu.
- **Quick settings show stand-ins.** Battery, Wi-Fi and network speed come from sysfs and D-Bus
  entries a container does not have.
- **The shell's own Wayland server is not wired into the nested backend**, so apps the shell did not
  start itself (Firefox, foot) do not appear inside it. Its built-in apps do.
- **No sound.**

## Build locally

```sh
git clone https://github.com/poopware-laboratories/pShellMaterial upstream
cd upstream && git checkout d1c5e4f081e31098d7c0b91b1e9409e0f2dd1171
git apply ../patches/0001-nested-zygone-backend.patch
rustup target add aarch64-unknown-linux-musl
mkdir -p .cargo && printf '[target.aarch64-unknown-linux-musl]\nlinker = "rust-lld"\n' > .cargo/config.toml
cargo build --release --target aarch64-unknown-linux-musl
```

`rust-lld` is required: the target's default `cc` cannot link musl aarch64. Tag `v*` to make the
workflow publish an image.

## Licence and attribution

- `patches/0001-nested-zygone-backend.patch` is AGPL-3.0-or-later, like upstream
  [pShellMaterial](https://github.com/poopware-laboratories/pShellMaterial) at
  `d1c5e4f081e31098d7c0b91b1e9409e0f2dd1171`.
- Zygone and Droidspaces are ravindu644's, GPL-3.0. The kernel options and the kABI work the Phosh
  image depends on follow Droidspaces' own documentation, GPL-2.0, Copyright (C) 2026 ravindu644.
- ztMETRO is from [ztOS](https://github.com/Zerone-Laboratories/ztOS) at
  `e94fc454ee854ad075e41377b5619794da78918b`, built from source in the image.
- The Phosh image carries Alpine 3.25, Phosh 0.59 and packages from the Nura repository, each under
  its own licence.
- The NixOS image is built from nixpkgs `b6018f87da91d19d0ab4cf979885689b469cdd41` and carries KDE
  Plasma Mobile, both under their own licences.

## Where this repository comes from

Copied from `auroxion/ZygOS-Droidspaces` at commit `105481b`, which holds the whole ZygOS
integration on Droidspaces. This repository carries the image material from it: the image workflow,
the packaging, the patches and the notes, with the file history that goes with them, plus the NixOS
Plasma Mobile workflow and `nixos/config.nix` that were written separately and are added here in
their own commit. The kernel build and the M3E Joiner app live in their own repositories.

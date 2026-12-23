# The clean phosh image (v0.4.0)

The owner asked for a new phosh image on 23 December 2026: "clean build with
phosh apps only, no GNOME at all, meaning no GNOME desktop applications,
newest possible packages, and legacy packages replaced with their newer
replacements where one exists". No phoc patches and no phosh patches: he ruled
that out the same night, after the patched build was dropped.

This is what the build does about each part of that, and what it could not do.

## Newest packages: Alpine 3.25, not edge

3.25 is the newest Alpine release, and it carries the current phosh stack.
Edge carries the same four versions:

| package | 3.25 | edge |
| --- | --- | --- |
| phosh | 0.59.0-r3 | 0.59.0-r4 |
| phoc | 0.59.0-r0 | 0.59.0-r0 |
| stevia | 0.59.0-r1 | 0.59.0-r1 |
| phosh-mobile-settings | 0.59.0-r1 | 0.59.0-r1 |

Edge's `phosh-0.59.0-r4` is a rebuild, not a newer upstream release. So edge
would buy no newer phosh, phoc or stevia, and would cost the build its pin: 3.25
is a branch that gets patch releases, edge is a branch that moves under you.
The image stays on 3.25.

Reproducibility, plainly: two builds of the same commit on the same day get the
same package set, and two builds months apart get the same package *names* at
whatever patch level 3.25 is then. Nothing here pins package hashes, so a
rebuild is not bit-for-bit repeatable. What the image does carry is
`/etc/image-packages.txt`, the exact version of every installed package at build
time, so any image that shipped can be compared against what it claimed to be.

## No GNOME desktop applications - except one that cannot go

Removed: nautilus, gnome-console, portfolio, epiphany, gnome-text-editor,
gnome-calculator, papers, loupe, gnome-clocks, gnome-calendar, gnome-weather,
gnome-maps, lollypop, gnome-software (and gnome-software-plugin-apk2,
apk-polkit-rs, apk-polkit-rs-openrc behind it), gnome-backgrounds, localsearch,
glycin-thumbnailer, gst-thumbnailers.

**gnome-control-center stays.** Alpine's `phosh-0.59.0-r3` lists it in its own
dependencies, because phosh's quick settings open its panels. `apk del
gnome-control-center` takes phosh with it, so the choice is "phosh with
gnome-control-center" or "no phosh".

**Bazaar is the second GNOME application, and it is asked for.** He wanted a
store in place of gnome-software, and the answer to "is there a phosh/mobile
alternative" is Bazaar: GNOME's Flatpak store, packaged in Alpine. See the next
section.

The same dependency list keeps gnome-session, gnome-settings-daemon,
gnome-shell-schemas, evolution-data-server (phosh links libecal), accountsservice,
gnome-online-accounts, ibus, xwayland and gnome-control-center's own
dependencies (colord, cups-pk-helper, malcontent, openrc-settingsd) in the
image. All of those are libraries or daemons phosh itself uses; none of them is
an application with a window.

## The store: Bazaar, Flatpak, Flathub

Bazaar (`io.github.kolunmi.Bazaar`, 2.6 MB) is packaged in Alpine, so nothing is
built here. What it needs is Flatpak, and Flatpak needs a remote.

- **Version.** 3.25 carries bazaar 0.10.0, and 0.10.0 has the bug that matters
  in this container: its installs fail on some non-systemd systems, fixed in
  0.10.1. So bazaar, bazaar-libs and bazaar-lang are taken from edge by URL and
  pinned to 0.10.1-r0. That is not the same as moving to edge: the packages are
  fixed, signed files, every dependency they have is satisfied by 3.25
  (libflatpak, appstream, malcontent, libdex, libglycin-gtk4, gtksourceview5,
  libmd4c), and the rest of the image stays on the 3.25 pin. The cost is that a
  later 3.25 update to bazaar will not replace it until `BAZAAR_VERSION` is
  bumped here.
- **Size in the image.** Bazaar, bazaar-libs, bazaar-lang, flatpak and the few
  libraries that were not already there (gtksourceview5, libdex, libglycin-gtk4,
  libatomic, libucontext, md4c-libs) come to about 11 MB installed. Almost
  everything Bazaar links is already in the image because the portals and
  gnome-control-center pull it: libflatpak, ostree, webkit2gtk-6.0, appstream,
  malcontent, bubblewrap, xdg-dbus-proxy.
- **Size in the container.** This is the real cost, and it is not the image's:
  every Flatpak app needs a runtime, and the first install pulls
  `org.gnome.Platform` (51 on Flathub, 415 MiB to download, more once unpacked).
  The sparse image recommendation goes from 6 GB to 12 GB.
- **Flathub.** `/etc/flatpak/remotes.d/flathub.flatpakrepo` is written at build
  time, the way a distribution ships a remote: flatpak installs it as a system
  remote on first run, GPG key included. `flatpak remote-add --system` is tried
  too, and the repo file is what counts if it cannot run.
- **The thing that decides whether any of it works: user namespaces.** Flatpak
  runs apps inside bubblewrap, and bubblewrap 0.12+ has no setuid mode (Alpine
  3.25 ships 0.13.1), so it needs the kernel to let an unprivileged user create
  a user namespace. Droidspaces has a switch for that. `bwrap --unshare-all
  --dev-bind / / true` inside the container answers it: exit 0 and Flatpak
  works, "Creating new namespace failed" and Bazaar installs apps that cannot
  start.

## The sandbox switches are now conditional

`desktop` used to set `GLYCIN_DISABLE_SANDBOX` and
`WEBKIT_DISABLE_SANDBOX_THIS_IS_DANGEROUS` unconditionally, because a container
without user namespaces kills glycin's loader and GTK aborts the session. That
was true of the container, not of the image, and it turned the sandboxes off
even where they would have worked. Now the launcher runs the same bwrap probe
once and only disables the sandboxes when the probe fails, so a container with
namespaces gets real sandboxes and one without still comes up. The session gate
in CI makes the same probe, so it tests the branch the container it runs in
actually takes.

## Replacements, where a replacement exists

- **squeekboard -> stevia.** Already the case since v0.3.1: stevia is phosh
  0.59's keyboard and the one Mobile Settings reads its layouts from. The
  launcher still falls back to squeekboard if stevia is missing, but squeekboard
  is not installed.
- **gnome-console -> foot.** Console is gone with the rest of GNOME's apps, and
  GNOME's own replacement for it, ptyxis, is a GNOME application too, so it
  would have been the same rule broken in a newer package. foot is the
  terminal: Wayland-native, small, and not part of any desktop.
- **gnome-screenshot -> the `screenshot` command.** Already the case: grim
  behind a script, because the screenshot portal needs PipeWire and this
  container has no audio device.
- **evince -> papers, eog -> loupe, gedit -> gnome-text-editor** are the
  replacements GNOME made, and all three are out of this image: it is the
  phosh stack, not the GNOME app set.
- Nothing else in the surviving set has a newer replacement in 3.25. The
  libraries phosh links (gtk+3.0, gtk4.0, libhandy, libadwaita,
  gsettings-desktop-schemas, gnome-desktop, gcr/gcr4) are the current ones for
  this phosh.

## The other changes in this build

- **The OpenRC scripts were never installed.** Alpine ships `dbus-openrc`,
  `elogind-openrc` and `polkit-openrc` as separate packages, and the image
  installed `dbus`, `elogind` and polkit's libraries only. So the launcher's
  own comment ("the image enables them in OpenRC's default runlevel") was
  describing something that never happened: `rc-update` had no script to
  enable, and the container came up with no system bus. Those three packages
  are in the image now, and CI checks that `etc/init.d/dbus`, `elogind` and
  `polkit` are in the packed rootfs.
- **The drawer's pins named apps that were not there.** The schema override
  pinned Nautilus, Console, Text Editor and `firefox-esr.desktop`; the browser
  installs `org.mozilla.firefox-esr.desktop`, and the other three are now gone.
  The pins are phosh's settings app, foot and the browser, and CI resolves
  every pin against the `.desktop` files in the packed image.
- **No phoc build, no patches.** The Dockerfile no longer builds phoc from
  source: the image runs the packaged phoc, and the phoc tarball that used to
  be published next to it is gone. The two patches stay in `patches/phoc/` on
  main, unproven and unshipped, for whenever he wants to look at them again.
- **The three proven fixes stay**: the keyboard's completion engine off as a
  schema default (plus the delta write and the CI assertion), the
  `GALLIUM_DRIVER` guard in the launcher, and the root-session guard in the
  launcher. The two sandbox switches are no longer unconditional; see above.
- **The session gate stays**, and now opens the terminal too: it starts the
  image's own session headless, checks that the keyboard owns `sm.puri.OSK0`,
  that Mobile Settings launches, that foot comes up, and that `screenshot`
  writes a file.

## What CI refuses to publish

The phosh job fails, and nothing reaches the release, unless the packed rootfs
holds: the launcher, the session script and `screenshot` byte for byte as
written; the compiled schemas; every file in `/usr/local/share/phosh.sha256`;
the phosh stack at 0.59 with stevia and Mobile Settings; foot; Bazaar at 0.10.1
with flatpak and the Flathub repo file; the portals and
`phrosh`'s file chooser; the Nura wallpaper; the `@nura` repository; the three
service scripts; no `xdg-desktop-portal-wlr`; none of the removed GNOME
applications; a `.desktop` file for every drawer pin; and an aarch64 phoc.

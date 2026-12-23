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
gnome-control-center" or "no phosh". It is the only GNOME desktop application
in the image, and the report says so.

The same dependency list keeps gnome-session, gnome-settings-daemon,
gnome-shell-schemas, evolution-data-server (phosh links libecal), accountsservice,
gnome-online-accounts, ibus, xwayland and gnome-control-center's own
dependencies (colord, cups-pk-helper, malcontent, openrc-settingsd) in the
image. All of those are libraries or daemons phosh itself uses; none of them is
an application with a window.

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
  launcher.
- **The session gate stays**, and now opens the terminal too: it starts the
  image's own session headless, checks that the keyboard owns `sm.puri.OSK0`,
  that Mobile Settings launches, that foot comes up, and that `screenshot`
  writes a file.

## What CI refuses to publish

The phosh job fails, and nothing reaches the release, unless the packed rootfs
holds: the launcher, the session script and `screenshot` byte for byte as
written; the compiled schemas; every file in `/usr/local/share/phosh.sha256`;
the phosh stack at 0.59 with stevia and Mobile Settings; foot; the portals and
`phrosh`'s file chooser; the Nura wallpaper; the `@nura` repository; the three
service scripts; no `xdg-desktop-portal-wlr`; none of the removed GNOME
applications; a `.desktop` file for every drawer pin; and an aarch64 phoc.

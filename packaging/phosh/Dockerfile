# Phosh 0.59 on Alpine 3.25, as a rootfs a container imports.
#
# Alpine 3.25 is the newest Alpine release, and it carries the current phosh
# stack: phosh 0.59.0-r3, phoc 0.59.0-r0, stevia 0.59.0-r1 (phosh 0.59's
# on-screen keyboard), phosh-mobile-settings 0.59.0-r1. Edge carries the same
# four versions - phosh 0.59.0-r4 there is a rebuild, not a newer upstream
# release - so moving this build to edge would buy no newer phosh, no newer
# phoc and no newer stevia, and would trade a pinned branch for a rolling one.
#
# This image runs the packaged phoc. It carries no phoc patches and no phosh
# patches: the owner ruled that out. What it does carry is the three fixes that
# were proven on a phone, none of which is a patch: the on-screen keyboard's
# completion engine off (a schema default, plus the delta script and a CI
# assertion), the GALLIUM_DRIVER guard in the launcher, and the root-session
# guard in the launcher.
#
# The app set is the phosh stack and what phosh itself needs to run, with
# GNOME's desktop applications gone: no Nautilus, Maps, Weather, Calendar,
# Clocks, Console, Text Editor, Calculator, Loupe, Papers, Epiphany, Portfolio,
# Lollypop, no gnome-software and no apk-polkit-rs behind it. The one GNOME
# desktop app that stays is gnome-control-center, and it stays for a reason
# that is not a preference: Alpine's phosh 0.59.0-r3 lists it in its own
# dependencies, because phosh's quick settings open its panels. Removing it
# removes phosh with it. Everything else in the list below is either phosh
# itself, a library phosh links, or a daemon a phone session needs.

FROM --platform=linux/arm64 alpine:3.25

# The Nura repository is added so the artwork (the wallpaper set) can be
# installed, and it stays in the image for the user afterwards. It is added
# *tagged* (@nura): apk only takes a package from it when the package is asked
# for as name@nura, so Nura's device-specific rebuilds (eudev, libcamera, akms,
# pipewire-spa-libcamera, ...) can never replace the Alpine packages the rest
# of the image is built on. Nura 26.12 and this image are both Alpine 3.25,
# which is what makes its packages installable here at all.
ARG NURA_REPO=https://mirror.postmarketos.org/postmarketos/v26.12
COPY packaging/phosh/keys/build.postmarketos.org.rsa.pub /etc/apk/keys/
RUN echo "@nura ${NURA_REPO}" >> /etc/apk/repositories

# What is installed, and why each piece is here:
#
#   phosh phoc stevia stevia-lang phosh-osk-data-en
#     the desktop, its compositor and its keyboard. stevia is phosh 0.59's
#     on-screen keyboard; squeekboard is the older one and is deliberately not
#     installed, because Mobile Settings reads its layouts from stevia.
#   phosh-mobile-settings
#     phosh's own settings app: the panels for the keyboard, the battery, the
#     sensors. Without it most of the stack cannot be configured at all.
#   dbus dbus-x11 dbus-openrc elogind elogind-openrc polkit-openrc
#     the system bus, login1 and seats, and polkit. The openrc packages carry
#     the service scripts: Alpine splits them out, and without them rc-update
#     has nothing to enable, so the container comes up with no system bus.
#   upower tzdata openrc dconf font-dejavu
#     the battery, the clock, init, the settings database, and a font that
#     covers what the UI draws.
#   foot
#     the terminal. gnome-console is gone with the rest of GNOME's apps, and
#     GNOME's own replacement for it (ptyxis) is a GNOME app too, so the image
#     uses foot: a Wayland terminal, small, and not part of any desktop.
#   xdg-desktop-portal + -phosh + -gtk
#     the portals. -phosh ships the "phrosh" backend, whose FileChooser is the
#     mobile file chooser; with no portal at all GTK apps open their own
#     desktop-style chooser instead. -wlr is deliberately NOT here: its
#     screencast backend needs PipeWire and a session manager, and a container
#     with no audio device has no business running either. Screenshots are the
#     `screenshot` command (grim), which needs neither.
#   xdg-user-dirs, xdg-user-dirs-gtk, xdg-utils
#     ~/Pictures and the rest, which the screenshot command writes into.
#   gnome-keyring, gcr-ssh-agent
#     the secret service phosh depends on (dbus:org.freedesktop.Secrets).
#   gvfs, glycin-loaders-all
#     what the file chooser and the portals read files with, and what GTK loads
#     icons and images through. Both are libraries, not applications.
#   gnome-bluetooth, iio-sensor-proxy, power-profiles-daemon
#     what Mobile Settings' Bluetooth, rotation and power panels talk to. In a
#     container they mostly report nothing, which is the honest answer.
#   firefox-esr, mobile-config-firefox
#     the browser, set up for a phone. Not a GNOME application.
#   grim, slurp
#     the screenshot command and its region picker.
#   font-droid, font-twemoji
#     the phone font set, and emoji.
#
# Left out on purpose: localsearch, glycin-thumbnailer, gst-thumbnailers and
# gnome-backgrounds. The first three only exist to index and preview files for
# a file manager, and this image has none; the fourth ships .jxl wallpapers
# nothing here can decode (the desktop's own wallpaper is a PNG, set by dconf).
RUN apk add --no-cache \
        phosh phoc stevia stevia-lang phosh-osk-data-en \
        phosh-mobile-settings \
        dbus dbus-x11 dbus-openrc elogind elogind-openrc polkit-openrc \
        upower tzdata openrc dconf font-dejavu \
        foot \
        xdg-desktop-portal xdg-desktop-portal-phosh xdg-desktop-portal-gtk \
        xdg-user-dirs xdg-user-dirs-gtk xdg-utils \
        gnome-keyring gcr-ssh-agent gvfs glycin-loaders-all \
        gnome-bluetooth iio-sensor-proxy power-profiles-daemon \
        firefox-esr mobile-config-firefox \
        grim slurp font-droid font-twemoji

# The wallpaper set Nura ships, taken from the Nura repository itself:
# nura-artwork-wallpapers is the artwork (/usr/share/wallpapers/nura),
# nura-artwork-wallpapers-gnome is the gnome-background-properties entry that
# makes it show up in the background picker, nura-artwork-icons is the logo.
# These packages are signed with the key the 26.12 build used (pmos@local-...),
# which is not published anywhere, so their signature cannot be checked; the
# index they come from is signed by build.postmarketos.org.rsa.pub, which is
# installed above and which apk verifies.
RUN apk add --no-cache --allow-untrusted \
        nura-artwork-wallpapers@nura nura-artwork-wallpapers-gnome@nura \
        nura-artwork-icons@nura

COPY packaging/phosh/desktop packaging/phosh/start-phosh packaging/phosh/desktop-fix-shm \
     packaging/phosh/session-test /usr/local/bin/
# The delta script that brings an older install up to this build; it is also
# attached to the release so it can be sent to a phone without a new image.
COPY packaging/phosh/upgrade-image.sh /usr/local/bin/upgrade-image
# screenshot is a plain command, so it lives where commands live.
COPY packaging/phosh/screenshot /usr/bin/screenshot
COPY packaging/phosh/zygone-wallpaper.png /usr/share/backgrounds/zygone.png
COPY packaging/phosh/dconf/profile-user /etc/dconf/profile/user
COPY packaging/phosh/dconf/00-zygone-background /etc/dconf/db/local.d/00-zygone-background
COPY packaging/phosh/schemas/10_zygone-phosh.gschema.override /usr/share/glib-2.0/schemas/
COPY packaging/common/zygoned-shm packaging/common/upowerd /usr/local/bin/
RUN chmod 755 /usr/local/bin/desktop /usr/local/bin/start-phosh /usr/local/bin/desktop-fix-shm \
              /usr/local/bin/session-test /usr/local/bin/upgrade-image /usr/bin/screenshot \
 && adduser -D -s /bin/sh aux && echo 'aux:aux' | chpasswd \
 && for g in video input tty audio; do addgroup aux "$g" 2>/dev/null || true; done

# Services come up with the container, not from the launcher: the system bus,
# elogind for login1 and seats, UPower for the battery, polkit, and /dev/shm.
# The desktop is not a service: `desktop` is a plain foreground command.
RUN set -eux; \
    install -m 755 /usr/local/bin/zygoned-shm /etc/init.d/zygoned-shm; \
    install -m 755 /usr/local/bin/upowerd /etc/init.d/upowerd; \
    for s in devfs dmesg hwdrivers mdev sysfs cgroups; do rc-update add "$s" sysinit || true; done; \
    for s in bootmisc hostname hwclock modules swap sysctl urandom localmount root; do rc-update add "$s" boot || true; done; \
    rc-update add local default || true; \
    for s in dbus elogind polkit upowerd zygoned-shm; do \
        if [ -x "/etc/init.d/$s" ]; then rc-update add "$s" default; else echo "no $s service in this image"; fi; done; \
    rc-status --all || true

# The schemas have to be compiled in: ours and the Nura wallpaper's are
# overrides dropped into /usr/share/glib-2.0/schemas after the packages that
# installed the originals, so no apk trigger has rebuilt gschemas.compiled
# since, and without this the defaults never reach a session.
RUN set -eux; \
    glib-compile-schemas /usr/share/glib-2.0/schemas; \
    dconf update

# What this image holds, recorded inside it at build time and checked again
# against the packed rootfs before anything is released.
RUN set -eux; cd /; \
    { for f in usr/bin/phoc usr/libexec/phosh usr/bin/phosh usr/bin/phosh-osk-stevia \
               usr/bin/phosh-mobile-settings usr/bin/foot \
               usr/libexec/xdg-desktop-portal-phosh usr/bin/grim usr/bin/xdg-user-dir \
               usr/bin/screenshot; do \
        [ -x "$f" ] && sha256sum "$f"; done; } > /usr/local/share/phosh.sha256; \
    test -s /usr/local/share/phosh.sha256; cat /usr/local/share/phosh.sha256; \
    apk info -v | sort > /etc/image-packages.txt

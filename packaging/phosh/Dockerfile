# phoc, built from source so our patches ride in it. The packaged phoc is the
# same upstream release; the difference is two fixes we carry:
#   0001 - a layer surface that joins a layout transaction and then goes away
#          without acking leaves phoc waiting for a commit that never comes, so
#          it applies the layout on a three second timeout instead. The
#          on-screen keyboard does exactly that while it is not shown.
#   0002 - a fullscreen request in a window's first commit is not a user
#          decision, and honouring it hides the top panel and the home bar,
#          which on a phone is the only way back to the desktop. Those are
#          ignored; a request from a mapped, focused window still works.
#
# The version is pinned, and the final stage refuses to build if the Alpine
# package it replaces is not that version, so a phoc bump is a deliberate
# change here rather than a silent mismatch.
ARG PHOC_VERSION=0.59.0

FROM --platform=linux/arm64 alpine:3.25 AS phoc
ARG PHOC_VERSION
RUN apk add --no-cache build-base meson ninja git curl tar xz \
        glib-dev gtk+3.0-dev wlroots0.20-dev wayland-dev wayland-protocols \
        libinput-dev libdrm-dev mesa-dev pixman-dev libxkbcommon-dev \
        gnome-desktop-dev gsettings-desktop-schemas-dev gmobile-dev eudev-dev
COPY patches/phoc/ /patches/
COPY packaging/phosh/tools/fs-at-map.c /tmp/fs-at-map.c
RUN set -eux; \
    # GitLab serves .tar.gz for an archive; asking for .tar.xz gets an HTML
    # error page with a 200, which is what tar then refuses to read.
    curl -fsSL "https://gitlab.gnome.org/World/Phosh/phoc/-/archive/v${PHOC_VERSION}/phoc-v${PHOC_VERSION}.tar.gz" \
        -o /tmp/phoc.tar.gz; \
    tar -C /tmp -xzf /tmp/phoc.tar.gz; \
    cd "/tmp/phoc-v${PHOC_VERSION}"; \
    for p in /patches/*.patch; do echo "applying $p"; patch -p1 < "$p"; done; \
    meson setup build --prefix=/usr -Dtests=false -Dgtk_doc=false -Dembed-wlroots=disabled; \
    ninja -C build; \
    DESTDIR=/phoc ninja -C build install
# The smoke test needs a client that asks for fullscreen before it maps.
RUN set -eux; \
    cd /tmp; \
    wayland-scanner client-header /usr/share/wayland-protocols/stable/xdg-shell/xdg-shell.xml xdg-shell-client-protocol.h; \
    wayland-scanner private-code /usr/share/wayland-protocols/stable/xdg-shell/xdg-shell.xml xdg-shell-protocol.c; \
    cc -O2 -o /fs-at-map fs-at-map.c xdg-shell-protocol.c -lwayland-client

FROM --platform=linux/arm64 alpine:3.25

# Phosh 0.59 on Alpine 3.25: the same two pieces Nura 26.12 is built from
# (Nura is postmarketOS renamed, Alpine 3.25 + Phosh 0.59), as a rootfs a
# container can import. Nura itself only publishes device images.
#
# The Nura repository is added here so the pieces that only exist there (the
# artwork) can be installed, and it stays in the image for the user
# afterwards. It is added *tagged* (@nura): apk only takes a package from it
# when the package is asked for as name@nura, so Nura's device-specific
# rebuilds (eudev, libcamera, akms, pipewire-spa-libcamera, ...) can never
# replace the Alpine packages the rest of the image is built on. Nura 26.12
# and this image are both Alpine 3.25, which is what makes its packages
# installable here at all.
ARG NURA_REPO=https://mirror.postmarketos.org/postmarketos/v26.12
COPY packaging/phosh/keys/build.postmarketos.org.rsa.pub /etc/apk/keys/
RUN echo "@nura ${NURA_REPO}" >> /etc/apk/repositories

# Phosh and the things a person reaches for. Chosen for Phosh rather than for
# being big: gnome-console and portfolio are adaptive, loupe is GNOME's touch
# viewer. Nothing that needs a modem, a camera or a SIM is here - those would
# install and then do nothing.
#
# The second block is what Nura's own phosh UI installs around Phosh
# (postmarketos-ui-phosh -> postmarketos-base-ui-gnome), minus the parts that
# need phone hardware a container does not have:
#   xdg-desktop-portal + its phosh and gtk backends: the portals.
#     xdg-desktop-portal-phosh ships the "phrosh" backend, which is the mobile
#     file chooser; with no portal at all GTK apps open their own
#     desktop-style chooser instead, and Phosh's own file handling is bypassed.
#     xdg-desktop-portal-wlr is deliberately NOT here: its screencast backend
#     needs PipeWire and a PipeWire session manager, and a container with no
#     audio device has no business running either. Without PipeWire it cannot
#     start at all, and xdg-desktop-portal then logs a failed activation every
#     session for something the user can do nothing about. Screenshots are the
#     `screenshot` command instead (grim, in /usr/bin), which needs neither.
#   xdg-user-dirs: ~/Pictures and the rest, which Phosh's screenshot writes to.
#   gnome-keyring, gcr-ssh-agent: the secret service Phosh depends on
#     (dbus:org.freedesktop.Secrets) and what apps store passwords in.
#   gvfs, localsearch, thumbnailers, glycin loaders: what nautilus, the image
#     viewer and the file chooser read files and make previews with.
#   gnome-software + its apk backend, and apk-polkit-rs behind that backend:
#     the store. gnome-software-plugin-apk2 talks to dev.Cogitri.apkPolkit2 on
#     the system bus for every catalogue and upgrade query (its setup_async
#     connects there and throws without it), so with no apk-polkit-rs the store
#     shows no apps and no plugin can list distro upgrades - exactly what an
#     image without it does. apk-polkit-rs-openrc brings the service that owns
#     the name.
#   firefox-esr + mobile-config-firefox: the browser Nura ships, set up for a
#     phone.
RUN apk add --no-cache \
        phosh phoc stevia stevia-lang phosh-osk-data-en dbus dbus-x11 elogind upower tzdata openrc ttf-dejavu \
        phosh-mobile-settings gnome-console portfolio \
        epiphany gnome-text-editor loupe gnome-calculator \
        gnome-backgrounds dconf \
        xdg-desktop-portal xdg-desktop-portal-phosh xdg-desktop-portal-gtk \
        xdg-user-dirs xdg-user-dirs-gtk xdg-utils \
        gnome-keyring gcr-ssh-agent gvfs localsearch \
        glycin-loaders-all glycin-thumbnailer gst-thumbnailers \
        gnome-bluetooth iio-sensor-proxy power-profiles-daemon \
        gnome-software gnome-software-plugin-apk2 apk-polkit-rs apk-polkit-rs-openrc \
        nautilus papers gnome-clocks gnome-calendar gnome-weather gnome-maps \
        lollypop firefox-esr mobile-config-firefox \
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

# Our phoc replaces the packaged one. The guard makes a phoc version bump fail
# here instead of shipping a patched binary that no longer matches the rest.
ARG PHOC_VERSION=0.59.0
RUN set -eux; \
    # apk info -v prints the description, not a version; apk list -I prints
    # "phoc-0.59.0-r0 aarch64 {...}", which is what we want to compare.
    installed="$(apk list -I phoc | head -1 | awk '{print $1}' | sed 's/^phoc-//; s/-r[0-9]*$//')"; \
    echo "packaged phoc ${installed}, our patches are against ${PHOC_VERSION}"; \
    test "${installed}" = "${PHOC_VERSION}"
COPY --from=phoc /phoc/ /
COPY --from=phoc /fs-at-map /usr/local/bin/fs-at-map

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
    for s in dbus elogind polkit upowerd zygoned-shm apk-polkit-server; do \
        if [ -x "/etc/init.d/$s" ]; then rc-update add "$s" default; else echo "no $s service in this image"; fi; done; \
    rc-status --all || true

# gnome-backgrounds ships .jxl, which nothing here can decode, so the desktop was
# black. A PNG and a system dconf default fix that without another loader.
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
               usr/libexec/xdg-desktop-portal-phosh usr/bin/grim usr/bin/xdg-user-dir \
               usr/bin/screenshot; do \
        [ -x "$f" ] && sha256sum "$f"; done; } > /usr/local/share/phosh.sha256; \
    test -s /usr/local/share/phosh.sha256; cat /usr/local/share/phosh.sha256; \
    apk info -v | sort > /etc/image-packages.txt

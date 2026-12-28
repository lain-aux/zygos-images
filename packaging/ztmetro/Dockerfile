FROM scratch

# Arch Linux ARM, aarch64, laid down from the official tarball exactly as it is
# published (ADD unpacks it and keeps the modes and owners pacman recorded).
# ztOS is Arch Linux ARM plus the ztMETRO shell, and its own Makefile says it
# builds on the phone itself: aarch64 Arch Linux ARM, wlroots 0.20.
ADD archarm.tar.gz /
ENV PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
ENV LANG=C.UTF-8

RUN echo 'Server = http://mirror.archlinuxarm.org/$arch/$repo' > /etc/pacman.d/mirrorlist
# pacman 7 drops to its 'alpm' download user inside a sandbox; a container build
# has neither Landlock nor the user namespaces that needs, so it refuses to work.
RUN sed -i '/^\[options\]/a DisableSandbox' /etc/pacman.conf && grep -n '^DisableSandbox' /etc/pacman.conf
RUN pacman-key --init && pacman-key --populate archlinuxarm
RUN pacman -Syu --noconfirm --needed
# What ztOS's own Makefile needs to build the session and its apps, and what
# those programs link at run time. gnome-terminal is ztOS's terminal: the skel's
# Start tiles name it. sudo is what a desktop app or a script calls, and it must
# not stop on a password prompt (see the rule below).
RUN pacman -S --noconfirm --needed gcc make pkgconf git binutils shadow \
      wlroots0.20 wayland wayland-protocols libxkbcommon cairo pango librsvg \
      gdk-pixbuf2 pixman libdrm mesa libpulse polkit json-c libsecret \
      fontconfig ttf-dejavu zlib libsodium openssl sqlite curl \
      sudo gnome-terminal \
      libdisplay-info libliftoff seatd systemd-libs \
      alsa-utils alsa-ucm-conf base-devel bluez bluez-utils brightnessctl cava \
      gcr gcr-4 gnome-keyring greetd gst-libav gst-plugin-pipewire \
      gst-plugins-bad gst-plugins-base gst-plugins-good iw mpv networkmanager \
      nodejs noto-fonts noto-fonts-emoji npm pipewire pipewire-alsa \
      pipewire-pulse playerctl pyside6 python python-cryptography python-dbus \
      python-gobject qt6-svg rtkit unzip wireplumber wl-clipboard \
      wpa_supplicant wpewebkit xdg-user-dirs yt-dlp
# That second block is ztOS's own os/packages/common, minus four things that
# exist only to run Android apps (waydroid, lxc, python-gbinder, dnsmasq) and
# minus the per-device lists, which are kernel, boot firmware and x86 media
# drivers. alsa-ucm-conf, bluez and bluez-utils come from the phone lists and
# are here because audio routing and bluetooth need them.

ARG ZTOS_COMMIT=unknown
COPY ztos /src/ztos

# The one change to the pinned tree: the zmc toolkit draws through wl_shm when
# the compositor offers no buffer path EGL can import. This phone's compositor
# is shared-memory only by design, so without it every app built on the toolkit
# (fourteen of them) blocks inside EGL's first roundtrip and the shell shows
# "Loading..." for ever. The patch is checked to have applied.
COPY packaging/ztos-patches /tmp/ztos-patches
RUN set -eux; cd /src/ztos; \
    for p in /tmp/ztos-patches/*.patch; do git apply --verbose "$p"; done; \
    grep -c gpu_import_advertised ztmetro/core/zrnmetrocore.c; \
    rm -rf /tmp/ztos-patches

# ztOSIAL before the shell, because the shell links it when pkg-config finds
# it (ztmetro/Makefile: IAL_FLAGS). That changes the shell's own code path —
# it takes the IAL backlight and hardware routes instead of its "none"
# fallback — which is why it is a deliberate line here and not a package
# that happened to be installed. In this container the generic backend finds
# almost no /sys nodes and reports each interface as not supported, which is
# the honest answer and what the OSIAL page then shows.
RUN set -eux; cd /src/ztos/ial; \
    make -j"$(nproc)"; \
    make install PREFIX=/usr; \
    sed -i 's/"version": "[^"]*"/"version": "0.2.3-ztos"/' /usr/share/ztos/gsi.json; \
    ldconfig; \
    systemctl enable ztos-iald.service; \
    ls -l /usr/bin/ztos-ial /usr/bin/ztos-iald /usr/lib/libztos-ial.so /usr/share/ztos/gsi.json

# ztOS's own build and its own install target: every program the
# session ships (the shell, ztapps, ztsettings, ztfiles, ztdevices, the store,
# the phone apps, the daemons), their .desktop files, their icons, their systemd
# units and their docs. Nothing is chosen by hand here.
RUN set -eux; cd /src/ztos/ztmetro; \
    make -j"$(nproc)" all; \
    make install; \
    if pkg-config --exists wpe-webkit-2.0 wpe-platform-2.0 wpe-platform-headless-2.0; then \
      make install-browser; \
      echo "browser: superscan installed"; \
    else \
      echo "browser: WPE's pkg-config modules are not here, so superscan is not in this image"; \
    fi; \
    cd /; \
    sha256sum usr/local/bin/ztmetro usr/local/bin/ztapps usr/local/bin/ztsettings \
      > /usr/local/share/ztmetro.sha256; \
    cat /usr/local/share/ztmetro.sha256; \
    ls /usr/local/bin | wc -l

# ztOS's own system apps, built the way its installer builds them
# (installer/ztos_installer/build.py: build_apps) and laid down where ztapps
# reads them: one self-contained executable per app in /usr/local/lib/ztos/apps,
# a .desktop in /usr/local/share/applications and an icon in hicolor. Welcome
# and Updates are the two the skel's Start tiles point at; Music is the one the
# app list carries. python3 (above) is what the apps' launcher execs.
RUN set -eux; cd /src/ztos; \
    for p in os/apps/welcome os/apps/updates apps/music; do \
      python3 sdk/bin/ztos-sdk build -C "$p" --target aarch64; \
    done; \
    install -d /usr/local/lib/ztos/apps \
      /usr/local/share/applications \
      /usr/local/share/icons/hicolor/scalable/apps; \
    for pair in os/apps/welcome:os.ztos.welcome:Welcome os/apps/updates:os.ztos.updates:Updates apps/music:com.zerone.music:Music; do \
      dir=${pair%%:*}; rest=${pair#*:}; id=${rest%%:*}; name=${rest#*:}; \
      install -m755 "$dir/dist/$id" "/usr/local/lib/ztos/apps/$id"; \
      install -m644 "$dir/icon.svg" "/usr/local/share/icons/hicolor/scalable/apps/$id.svg"; \
      printf '[Desktop Entry]\nType=Application\nName=%s\nComment=%s\nExec=/usr/local/lib/ztos/apps/%s\nIcon=/usr/local/share/icons/hicolor/scalable/apps/%s.svg\nTerminal=false\nStartupWMClass=ztos.%s\nCategories=System;\n' \
        "$name" "$name" "$id" "$id" "$id" > "/usr/local/share/applications/$id.desktop"; \
    done; \
    ls -l /usr/local/lib/ztos/apps /usr/local/share/applications; \
    rm -rf /src

# The phone's app puts its own shared-memory wlroots in front of the distro's
# at /usr/local/lib/distros-wlroots, so what has to resolve here is THAT
# library's DT_NEEDED list, not the distro package's. It is fetched by the
# workflow at a pinned tag and checked against its sha256 before it gets here.
COPY packaging/ztmetro/wlroots/libwlroots-0.20.so /tmp/injected-wlroots.so

# A missing shared library must fail the build, not reach the phone as a
# desktop that does not start: the phone's app puts its own shared-memory
# wlroots in front of the distro's, so this image has to satisfy that library's
# dependencies too, not only the distro package's. libdisplay-info is exactly
# how the first build of this image got through and then failed to start: the
# fork needed soname .so.3 and Arch Linux ARM ships .so.4 (libdisplay-info
# 0.4.0), so the fork is now built against the image's own version and this
# list names the soname the image really has.
RUN set -eux; \
    missing=0; \
    check() { \
      if ! ldd "$1" > /tmp/ldd.out 2>&1; then echo "ldd could not read $1"; cat /tmp/ldd.out; missing=1; fi; \
      if grep -q 'not found' /tmp/ldd.out; then echo "unresolved libraries in $1:"; grep 'not found' /tmp/ldd.out; missing=1; fi; \
    }; \
    for f in /usr/local/bin/ztmetro /usr/local/bin/ztapps /usr/local/bin/ztsettings; do check "$f"; done; \
    for w in /usr/lib/libwlroots-0.20.so /usr/lib/libwlroots-0.20.so.0 /usr/lib64/libwlroots-0.20.so; do \
      if [ -e "$w" ]; then check "$w"; fi; \
    done; \
    for so in $(readelf -d /tmp/injected-wlroots.so | sed -n 's/.*NEEDED.*\[\(.*\)\]/\1/p'); do \
      case "$so" in ld-linux*|ld64*) continue ;; esac; \
      if ! ldconfig -p | grep -q -- "$so"; then \
        echo "MISSING $so: the shared-memory wlroots the phone injects needs it"; missing=1; \
      fi; \
    done; \
    echo "the injected wlroots' own DT_NEEDED list is what was checked above"; \
    [ "$missing" = 0 ] || exit 1; \
    echo "every shared library these programs need resolves in this image"

COPY packaging/ztmetro/desktop packaging/ztmetro/desktop-fix-shm /usr/local/bin/
# The rest of what ztOS installs, the way ztOS's own image builder lays it down
# (its sudoers drop-ins arrive from git at 0644, so they are set to the 0440 sudo
# insists on here, exactly as build.py:379 does, and 99-ztos-alarm is renamed to
# this image's user the way build.py:381 does)
# (installer/ztos_installer/build.py: cp -a os/overlay/. $R/ and the same for
# rootfs/overlay): the skel config and its Start tiles, the Segoe UI fonts and
# their fontconfig rule, the sounds, the session script, the user templates.
COPY ztos/os/overlay /tmp/overlay-os
COPY ztos/rootfs/overlay /tmp/overlay-rootfs
COPY packaging/ztmetro/wallpapers/default.jpg /usr/local/share/backgrounds/ztos/default.jpg
RUN set -eux; \
    cp -a /tmp/overlay-os/. /; \
    cp -a /tmp/overlay-rootfs/. /; \
    rm -rf /tmp/overlay-os /tmp/overlay-rootfs; \
    chmod 0440 /etc/sudoers.d/* 2>/dev/null || true; \
    if [ -f /etc/sudoers.d/99-ztos-alarm ]; then \
      grep -q '^aux ' /etc/sudoers.d/99-ztos-alarm || \
        printf 'aux ALL=(ALL) NOPASSWD: ALL\n' >> /etc/sudoers.d/99-ztos-alarm; \
    fi; \
    chmod 755 /usr/local/bin/desktop /usr/local/bin/desktop-fix-shm; \
    echo "$ZTOS_COMMIT" > /etc/ztos-commit; \
    useradd -m -s /bin/bash aux && echo 'aux:aux' | chpasswd; \
    fc-cache -f >/dev/null; \
    ls -l /usr/local/share/fonts/segoe | head -4; \
    ls /etc/skel/.config/ztmetro

# One deliberate change to ztOS's own config, and it is the wallpaper: ztOS
# points Start and the lock screen at the Lumia photo set, which is a separate
# media pack (os/wallpapers/make-wallpapers.py, from the OneDrive pack) that
# this image cannot carry. It names the plain background in the image instead,
# so the home is not black and nobody mistakes it for the Lumia set.
#
# EVERY account that can run the desktop gets it, not just the one this file
# creates: the desktop runs as whichever real account the phone's app picks,
# and that is `alarm` on this base image (uid 1000, home made by the tarball
# before the skel existed). Writing it to aux alone left alarm on ztMETRO's
# compiled-in default, which is the Lumia path, and every launch retried a
# photo that is not here.
RUN set -eux; \
    for f in /etc/skel/.config/ztmetro/config /home/*/.config/ztmetro/config; do \
      [ -d "$(dirname "$f")" ] || continue; \
      touch "$f"; \
      sed -i '/^[[:space:]]*\(start\|lock\)_wallpaper[[:space:]]*=/d' "$f"; \
      printf '%s\n' \
        'start_wallpaper = /usr/local/share/backgrounds/ztos/default.jpg' \
        'lock_wallpaper = /usr/local/share/backgrounds/ztos/default.jpg' >> "$f"; \
      owner=$(stat -c %U "$(dirname "$(dirname "$f")")"); \
      chown "$owner" "$f"; \
    done; \
    for h in /home/*; do \
      [ -d "$h/.config/ztmetro" ] || continue; \
      [ -f "$h/.config/ztmetro/tiles" ] || cp -a /etc/skel/.config/ztmetro/tiles "$h/.config/ztmetro/tiles"; \
      chown -R "$(stat -c %U "$h")" "$h/.config"; \
    done; \
    for f in /etc/skel/.config/ztmetro/config /home/*/.config/ztmetro/config; do \
      echo "== $f"; grep -i wallpaper "$f" || true; \
    done

# sudo: the binary is already installed above; the rule comes next, at 0440, and
# is validated before the build is allowed to continue. The container user has
# no password, so a password prompt is a hang, not a question: NOPASSWD for the
# wheel group and for uid 1000 (zygone may create the desktop user itself, with
# a name this build cannot know), then proven by running it, not by reading it.
RUN set -eux; \
    usermod -aG wheel aux; \
    printf '%s\n' \
      '# ztOS: the desktop user has no password, so sudo must never prompt.' \
      '%wheel ALL=(ALL:ALL) NOPASSWD: ALL' \
      '#1000 ALL=(ALL:ALL) NOPASSWD: ALL' \
      > /etc/sudoers.d/10-ztos-nopasswd; \
    chmod 0440 /etc/sudoers.d/10-ztos-nopasswd; \
    chown root:root /etc/sudoers.d/10-ztos-nopasswd; \
    visudo -c; \
    su -s /bin/sh aux -c 'id -nG'; \
    su -s /bin/sh aux -c 'sudo -n true && echo "sudo: aux runs sudo without a password"'

# The app list and the icon masks, built once here so a fresh container starts
# with rows in the list even before ztapps runs inside the session.
RUN set -eux; su -s /bin/sh aux -c 'HOME=/home/aux ztapps --once' || true; \
    wc -l /home/aux/.cache/ztmetro/apps 2>/dev/null || true; \
    ls /home/aux/.cache/ztmetro/icons 2>/dev/null | wc -l

CMD ["/bin/sh"]

# The compiler is not part of what runs; the shell and its libraries are.
RUN pacman -R --noconfirm gcc make pkgconf git binutils || true; \
    pacman -Scc --noconfirm

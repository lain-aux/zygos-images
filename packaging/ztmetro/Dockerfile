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
# ztapps and ztsettings link the same libraries as the shell, plus zlib (the
# store's json reader). foot is the one GUI program this image ships, so the
# Start tiles and the app list have something real behind them; sudo is what a
# desktop app or a script calls, and it must not stop on a password prompt.
RUN pacman -S --noconfirm --needed gcc make pkgconf git binutils shadow \
      wlroots0.20 wayland wayland-protocols libxkbcommon cairo pango librsvg \
      gdk-pixbuf2 pixman libdrm mesa libpulse polkit json-c libsecret \
      fontconfig ttf-dejavu zlib sudo foot

ARG ZTOS_COMMIT=unknown
COPY ztos/ztmetro /src/ztmetro
# The shell, and the two programs the session needs beside it: ztapps keeps the
# list of installed applications and their icon masks (~/.cache/ztmetro/apps and
# ~/.cache/ztmetro/icons/*.a8), which is what Start's pinned tiles and the app
# list draw; ztsettings is what the control centre's Settings button launches.
RUN set -eux; cd /src/ztmetro; \
    make -j"$(nproc)" ztmetro apps/ztapps settings/ztsettings; \
    install -m 755 ztmetro /usr/local/bin/ztmetro; \
    install -m 755 apps/ztapps /usr/local/bin/ztapps; \
    install -m 755 settings/ztsettings /usr/local/bin/ztsettings; \
    cd /; sha256sum usr/local/bin/ztmetro usr/local/bin/ztapps usr/local/bin/ztsettings \
      > /usr/local/share/ztmetro.sha256; \
    cat /usr/local/share/ztmetro.sha256; \
    rm -rf /src

COPY packaging/ztmetro/desktop packaging/ztmetro/desktop-fix-shm /usr/local/bin/
RUN set -eux; chmod 755 /usr/local/bin/desktop /usr/local/bin/desktop-fix-shm; \
    echo "$ZTOS_COMMIT" > /etc/ztos-commit; \
    useradd -m -s /bin/bash aux && echo 'aux:aux' | chpasswd

# The rest of what the session reads, from the same ztOS tree as the shell:
# the Start config (with a wallpaper that exists here), the Segoe UI fonts the
# shell asks for by name, and one plain background. The Lumia photo set is a
# separate media pack in ztOS and is deliberately not faked here.
COPY packaging/ztmetro/skel /etc/skel
COPY packaging/ztmetro/wallpapers/default.jpg /usr/local/share/backgrounds/ztos/default.jpg
COPY ztos/os/overlay/usr/local/share/fonts/segoe /usr/local/share/fonts/segoe
COPY ztos/os/overlay/etc/fonts/conf.d/45-ztos-segoe.conf /etc/fonts/conf.d/
RUN set -eux; fc-cache -f >/dev/null; \
    mkdir -p /home/aux/.config; \
    cp -a /etc/skel/.config/ztmetro /home/aux/.config/; \
    chown -R aux:aux /home/aux/.config; \
    ls -l /usr/local/share/backgrounds/ztos /etc/skel/.config/ztmetro /home/aux/.config/ztmetro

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
    ls -l /home/aux/.cache/ztmetro 2>/dev/null || true; \
    ls /home/aux/.cache/ztmetro/icons 2>/dev/null | head || true

CMD ["/bin/sh"]

# The compiler is not part of what runs; the shell and its libraries are.
RUN pacman -R --noconfirm gcc make pkgconf git binutils || true; \
    pacman -Scc --noconfirm

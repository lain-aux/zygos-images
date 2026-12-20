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
RUN pacman -S --noconfirm --needed gcc make pkgconf git binutils shadow \
      wlroots0.20 wayland wayland-protocols libxkbcommon cairo pango librsvg \
      gdk-pixbuf2 pixman libdrm mesa libpulse polkit json-c libsecret \
      fontconfig ttf-dejavu

ARG ZTOS_COMMIT=unknown
COPY ztos/ztmetro /src/ztmetro
RUN set -eux; cd /src/ztmetro; \
    make -j"$(nproc)" ztmetro; \
    install -m 755 ztmetro /usr/local/bin/ztmetro; \
    cd /; sha256sum usr/local/bin/ztmetro > /usr/local/share/ztmetro.sha256; \
    cat /usr/local/share/ztmetro.sha256; \
    rm -rf /src

COPY packaging/ztmetro/desktop packaging/ztmetro/desktop-fix-shm /usr/local/bin/
COPY packaging/common/desktop-session /usr/local/bin/
COPY packaging/ztmetro/zygoned.service /etc/systemd/system/zygoned.service
RUN set -eux; chmod 755 /usr/local/bin/desktop /usr/local/bin/desktop-fix-shm /usr/local/bin/desktop-session; \
    echo "$ZTOS_COMMIT" > /etc/ztos-commit; \
    useradd -m -s /bin/bash aux && echo 'aux:aux' | chpasswd; \
    systemctl --root=/ enable zygoned.service || true

CMD ["/bin/sh"]

# The compiler is not part of what runs; the shell and its libraries are.
RUN pacman -R --noconfirm gcc make pkgconf git binutils || true; \
    pacman -Scc --noconfirm

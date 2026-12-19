FROM --platform=linux/arm64 alpine:3.25

# Phosh 0.59 on Alpine 3.25: the same two pieces Nura 26.12 is built from
# (Nura is postmarketOS renamed, Alpine 3.25 + Phosh 0.59), as a rootfs a
# container can import. Nura itself only publishes device images.
RUN apk add --no-cache phosh phoc squeekboard dbus dbus-x11 elogind upower \
                       tzdata openrc ttf-dejavu

COPY packaging/phosh/desktop packaging/phosh/start-phosh packaging/phosh/desktop-fix-shm /usr/local/bin/
RUN chmod 755 /usr/local/bin/desktop /usr/local/bin/start-phosh /usr/local/bin/desktop-fix-shm \
 && adduser -D -s /bin/sh aux && echo 'aux:aux' | chpasswd \
 && for g in video input tty audio; do addgroup aux "$g" 2>/dev/null || true; done

# What this image holds, recorded inside it at build time and checked again
# against the packed rootfs before anything is released.
RUN set -eux; cd /; \
    { for f in usr/bin/phoc usr/libexec/phosh usr/bin/phosh usr/bin/squeekboard; do \
        [ -x "$f" ] && sha256sum "$f"; done; } > /usr/local/share/phosh.sha256; \
    test -s /usr/local/share/phosh.sha256; cat /usr/local/share/phosh.sha256; \
    apk info -v | sort > /etc/image-packages.txt

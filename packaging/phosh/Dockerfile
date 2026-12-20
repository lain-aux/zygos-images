FROM --platform=linux/arm64 alpine:3.25

# Phosh 0.59 on Alpine 3.25: the same two pieces Nura 26.12 is built from
# (Nura is postmarketOS renamed, Alpine 3.25 + Phosh 0.59), as a rootfs a
# container can import. Nura itself only publishes device images.
# Phosh and the things a person actually reaches for: its own settings app, a
# terminal, a file manager built for a phone, a browser, an editor, an image
# viewer, a calculator, and GNOME's backgrounds so the desktop is not black.
# Chosen for Phosh rather than for being big: gnome-console and portfolio are
# adaptive, loupe is GNOME's touch viewer. Nothing that needs a modem, a camera
# or a SIM is here - those would install and then do nothing.
RUN apk add --no-cache phosh phoc squeekboard dbus dbus-x11 elogind upower \
                       tzdata openrc ttf-dejavu \
                       phosh-mobile-settings gnome-console portfolio \
                       epiphany gnome-text-editor loupe gnome-calculator \
                       gnome-backgrounds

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

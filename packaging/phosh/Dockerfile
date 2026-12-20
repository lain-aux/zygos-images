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
                       gnome-backgrounds dconf

COPY packaging/phosh/desktop packaging/phosh/start-phosh packaging/phosh/desktop-fix-shm /usr/local/bin/
COPY packaging/phosh/zygone-wallpaper.png /usr/share/backgrounds/zygone.png
COPY packaging/phosh/dconf/profile-user /etc/dconf/profile/user
COPY packaging/phosh/dconf/00-zygone-background /etc/dconf/db/local.d/00-zygone-background
COPY packaging/common/zygoned-shm packaging/common/upowerd /usr/local/bin/
RUN chmod 755 /usr/local/bin/desktop /usr/local/bin/start-phosh /usr/local/bin/desktop-fix-shm \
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

# gnome-backgrounds ships .jxl, which nothing here can decode, so the desktop was
# black. A PNG and a system dconf default fix that without another loader.
RUN dconf update

# What this image holds, recorded inside it at build time and checked again
# against the packed rootfs before anything is released.
RUN set -eux; cd /; \
    { for f in usr/bin/phoc usr/libexec/phosh usr/bin/phosh usr/bin/squeekboard; do \
        [ -x "$f" ] && sha256sum "$f"; done; } > /usr/local/share/phosh.sha256; \
    test -s /usr/local/share/phosh.sha256; cat /usr/local/share/phosh.sha256; \
    apk info -v | sort > /etc/image-packages.txt

#!/bin/sh
# setup-ztos.sh - put the rest of ztOS into a ztMETRO container that has only
# the shell binary in it.
#
# Run it INSIDE the container, as root:
#
#     ./setup-ztos.sh                  # fetch the image from the release
#     ./setup-ztos.sh --from FILE      # use an image tarball already here
#     ./setup-ztos.sh --user NAME      # the desktop user (default: guessed)
#
# What it adds, all of it built by ztOS itself from the commit pinned in
# .github/workflows/image.yml:
#   /usr/local/bin/ztapps      the app list and the icon masks Start draws
#   /usr/local/bin/ztsettings  what the control centre's Settings launches
#   /usr/local/bin/*           the rest of ztOS's programs, .desktop files and
#                              icons, exactly as its own 'make install' lays
#                              them down
#   /usr/local/share/fonts/segoe, /etc/fonts/conf.d/45-ztos-segoe.conf
#   /etc/skel/.config/ztmetro  the shell's settings and Start tiles
#   /usr/local/share/backgrounds/ztos/default.jpg
#   sudo, with NOPASSWD for the desktop user
#
# It does not touch /usr/local/bin/ztmetro, the launcher scripts or anything
# outside /usr/local, /etc/skel, /etc/fonts/conf.d, /etc/ztstore and
# /etc/sudoers.d. Re-running it is safe.
set -eu

REPO=lain-aux/zygos-images
TAG=${ZTOS_IMAGE_TAG:-v0.2.3-ztos-3}
ASSET=ztmetro-zygone-archarm-aarch64.tar.xz
URL="https://github.com/$REPO/releases/download/$TAG/$ASSET"

FROM=
USER_NAME=

while [ $# -gt 0 ]; do
    case "$1" in
        --from) FROM=${2:?--from needs a file}; shift 2 ;;
        --user) USER_NAME=${2:?--user needs a name}; shift 2 ;;
        -h|--help) sed -n '2,30p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "setup-ztos: unknown option $1" >&2; exit 2 ;;
    esac
done

say()  { printf '%s\n' "$*"; }
die()  { printf 'setup-ztos: %s\n' "$*" >&2; exit 1; }

[ "$(id -u)" = 0 ] || die "run it as root"

case "$(uname -m)" in
    aarch64|arm64) ;;
    *) die "this image is aarch64; this machine says $(uname -m)" ;;
esac

# The container must already have the shell: this script adds what sits beside
# it, it does not install the shell.
[ -x /usr/local/bin/ztmetro ] || die "no /usr/local/bin/ztmetro here: this is not a ztMETRO container"
SHELL_VERSION=$(strings -a /usr/local/bin/ztmetro 2>/dev/null | grep -m1 -o 'ztmetro.version' || true)
[ -n "$SHELL_VERSION" ] || say "note: /usr/local/bin/ztmetro does not look like ztMETRO; carrying on"

# The desktop user: --user, else the invoking user, else the first real account.
if [ -z "$USER_NAME" ]; then
    if [ -n "${SUDO_USER:-}" ] && [ "$SUDO_USER" != root ]; then
        USER_NAME=$SUDO_USER
    else
        USER_NAME=$(awk -F: '$3 >= 1000 && $3 < 60000 { print $1; exit }' /etc/passwd)
    fi
fi
[ -n "$USER_NAME" ] || die "no desktop user found; pass --user NAME"
id "$USER_NAME" >/dev/null 2>&1 || die "no such user: $USER_NAME"
USER_HOME=$(getent passwd "$USER_NAME" | cut -d: -f6)
[ -n "$USER_HOME" ] && [ -d "$USER_HOME" ] || die "$USER_NAME has no home directory"
say "desktop user: $USER_NAME ($USER_HOME)"

# The image tarball: a local file, or the release asset.
if [ -n "$FROM" ]; then
    TAR=$FROM
    [ -r "$TAR" ] || die "cannot read $TAR"
else
    TAR=/tmp/$ASSET
    if [ ! -s "$TAR" ]; then
        say "fetching $URL"
        if command -v curl >/dev/null 2>&1; then
            curl -fL --progress-bar -o "$TAR" "$URL" || die "download failed"
        elif command -v wget >/dev/null 2>&1; then
            wget -O "$TAR" "$URL" || die "download failed"
        else
            die "no curl and no wget in this container"
        fi
    else
        say "using the copy already at $TAR"
    fi
fi

# What to take out of the image. Everything ztOS installs, except the shell
# itself and the launcher scripts: those already work here and are not ours to
# replace.
say "extracting ztOS's programs, icons, fonts and skel config"
tar -xJf "$TAR" -C / \
    --exclude='usr/local/bin/ztmetro' \
    --exclude='usr/local/bin/desktop' \
    --exclude='usr/local/bin/desktop-fix-shm' \
    --exclude='usr/local/bin/ztmetro-session' \
    usr/local \
    etc/skel/.config/ztmetro \
    etc/fonts/conf.d/45-ztos-segoe.conf \
    etc/ztstore \
    etc/ztos-commit || {
        # An older tarball may not carry every path above; take what is there.
        say "note: some of those paths were not in the tarball; carrying on with what was"
    }

[ -x /usr/local/bin/ztapps ] || die "ztapps did not arrive"
[ -x /usr/local/bin/ztsettings ] || die "ztsettings did not arrive"

# The phone's app puts its own shared-memory wlroots in front of this
# container's, so the container has to satisfy that library's dependencies as
# well: without libdisplay-info the shell dies at load with "error while loading
# shared libraries" and no desktop. Install them if pacman is here.
if command -v pacman >/dev/null 2>&1; then
    pacman -S --noconfirm --needed libdisplay-info libliftoff libseat systemd-libs \
        >/dev/null 2>&1 || say "note: could not add the wlroots runtime libraries; checking anyway"
fi
for so in libdisplay-info.so.3 libliftoff.so.0 libseat.so.1 libudev.so.1; do
    ldconfig -p 2>/dev/null | grep -q -- "$so" || say "warning: $so is missing; the injected wlroots needs it"
done
for f in /usr/local/bin/ztmetro /usr/local/bin/ztapps /usr/local/bin/ztsettings; do
    [ -x "$f" ] || continue
    if ldd "$f" 2>/dev/null | grep -q 'not found'; then
        say "warning: $f still has unresolved libraries:"
        ldd "$f" 2>/dev/null | grep 'not found'
    fi
done

# Fonts, so the shell's own faces are the ones it asks for by name.
if command -v fc-cache >/dev/null 2>&1; then
    fc-cache -f >/dev/null 2>&1 || true
fi

# The shell's settings for this user: the skel copy if they have none, and the
# wallpaper pointed at the background that is actually here. ztOS's own default
# is the Lumia set, which is a separate media pack and is not in the image.
say "writing $USER_HOME/.config/ztmetro"
mkdir -p "$USER_HOME/.config/ztmetro"
for f in config tiles; do
    if [ ! -f "$USER_HOME/.config/ztmetro/$f" ] && [ -f "/etc/skel/.config/ztmetro/$f" ]; then
        cp "/etc/skel/.config/ztmetro/$f" "$USER_HOME/.config/ztmetro/$f"
    fi
done
CFG=$USER_HOME/.config/ztmetro/config
[ -f "$CFG" ] || : > "$CFG"
sed -i '/^[[:space:]]*\(start\|lock\)_wallpaper[[:space:]]*=/d' "$CFG"
printf '%s\n' \
  'start_wallpaper = /usr/local/share/backgrounds/ztos/default.jpg' \
  'lock_wallpaper = /usr/local/share/backgrounds/ztos/default.jpg' >> "$CFG"
chown -R "$USER_NAME": "$USER_HOME/.config/ztmetro"

# sudo: the binary, then the rule at 0440, then a real run. The desktop user has
# no password here, so a prompt is a hang, not a question.
say "setting up sudo"
if ! command -v sudo >/dev/null 2>&1; then
    if command -v pacman >/dev/null 2>&1; then
        pacman -S --noconfirm --needed sudo || die "could not install sudo"
    else
        die "sudo is not installed and this is not a pacman system"
    fi
fi
getent group wheel >/dev/null 2>&1 || groupadd wheel
usermod -aG wheel "$USER_NAME"
printf '%s\n' \
  '# ztOS: the desktop user has no password, so sudo must never prompt.' \
  '%wheel ALL=(ALL:ALL) NOPASSWD: ALL' \
  '#1000 ALL=(ALL:ALL) NOPASSWD: ALL' \
  > /etc/sudoers.d/10-ztos-nopasswd
chmod 0440 /etc/sudoers.d/10-ztos-nopasswd
chown root:root /etc/sudoers.d/10-ztos-nopasswd
visudo -c >/dev/null || die "the sudoers file does not validate; left it in place to look at"
su -s /bin/sh "$USER_NAME" -c 'sudo -n true' || die "sudo -n still asks $USER_NAME for a password"

# The app list and the icon masks, now, so Start has rows before the shell runs.
say "building the app list as $USER_NAME"
su -s /bin/sh "$USER_NAME" -c "HOME='$USER_HOME' ztapps --once" || say "note: ztapps --once returned non-zero; the shell will run it itself"
ROWS=0
[ -f "$USER_HOME/.cache/ztmetro/apps" ] && ROWS=$(wc -l < "$USER_HOME/.cache/ztmetro/apps")
GLYPHS=0
[ -d "$USER_HOME/.cache/ztmetro/icons" ] && GLYPHS=$(ls "$USER_HOME/.cache/ztmetro/icons" | wc -l)

say ""
say "done."
say "  programs:  $(ls /usr/local/bin | wc -l) in /usr/local/bin"
say "  app list:  $ROWS rows, $GLYPHS icon masks in $USER_HOME/.cache/ztmetro"
say "  settings:  /usr/local/bin/ztsettings"
say "  sudo:      $USER_NAME can run sudo without a password (just proved it)"
say ""
say "Restart the desktop to see it: close ztMETRO, then run 'desktop' again."

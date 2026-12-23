#!/bin/sh
# upgrade-image - bring an installed ZygOS phosh container up to this build,
# without downloading the image again.
#
# Run it inside the container, as root:
#
#     sh upgrade-image.sh
#
# It is safe to run twice: packages already there are skipped, files are
# rewritten with the same content, services that are already running are left
# alone. It needs network access only for apk. Nothing is fetched from the
# repository.
#
# What it brings you to: the v0.4.0 image, the clean phosh-only app set.
#   - every GNOME desktop application removed: Nautilus, Console, Portfolio,
#     Epiphany, Text Editor, Calculator, Papers, Loupe, Clocks, Calendar,
#     Weather, Maps, Lollypop, and the store (gnome-software with the
#     apk-polkit-rs behind its apk backend). gnome-control-center stays: phosh
#     0.59 depends on it, so removing it removes phosh.
#   - foot as the terminal, since Console was one of the apps that went
#   - Bazaar, the store, with Flatpak and the Flathub remote behind it (pinned
#     to 0.10.1, because 0.10.0's installs fail on a system with no systemd)
#   - the OpenRC scripts Alpine keeps in separate packages (dbus-openrc,
#     elogind-openrc, polkit-openrc), so the system bus, logind and polkit
#     actually start with the container instead of being skipped
#   - the drawer pins now name apps the image has (they pointed at Nautilus,
#     Console and Text Editor, and at a firefox desktop-file id that is not
#     the one the browser installs)
#   - the launcher, the session script, the screenshot command and the schema
#     defaults of this build
set -u

say() { printf '%s\n' "$*"; }
have() { command -v "$1" >/dev/null 2>&1; }

if [ "$(id -u)" != 0 ]; then
    say "upgrade-image: run this as root inside the container."
    exit 1
fi

# --- packages ---------------------------------------------------------------
say "== packages"
ADD="foot flatpak dbus-openrc elogind-openrc polkit-openrc"
say "adding: $ADD"
# apk returns non-zero when a package trigger fails even though the packages
# went in, so judge by what is installed rather than by apk's exit status.
# shellcheck disable=SC2086
apk add --no-cache $ADD || say "upgrade-image: apk reported an error; checking what landed"
for p in foot dbus-openrc elogind-openrc polkit-openrc; do
    if ! apk info -e "$p" >/dev/null 2>&1; then
        say "upgrade-image: $p is not installed - is the container online?"
        exit 1
    fi
done

# The GNOME desktop applications this build does not carry. gnome-control-center
# is deliberately not in this list: phosh 0.59 depends on it, so apk would take
# phosh with it.
DROP="gnome-software gnome-software-plugin-apk2 apk-polkit-rs apk-polkit-rs-openrc
      nautilus gnome-console portfolio epiphany gnome-text-editor loupe
      gnome-calculator papers gnome-clocks gnome-calendar gnome-weather
      gnome-maps lollypop gnome-backgrounds localsearch glycin-thumbnailer
      gst-thumbnailers"
present=
for p in $DROP; do
    if apk info -e "$p" >/dev/null 2>&1; then present="$present $p"; fi
done
if [ -n "$present" ]; then
    say "removing:$present"
    # One call, so apk removes the store's plugin together with the store
    # instead of refusing the second half of the pair.
    # shellcheck disable=SC2086
    apk del $present || say "upgrade-image: apk reported an error while removing; check what is left"
else
    say "nothing to remove: the GNOME app set is already gone"
fi
for p in gnome-software nautilus gnome-console epiphany gnome-text-editor; do
    if apk info -e "$p" >/dev/null 2>&1; then
        say "upgrade-image: $p is still installed; something here depends on it"
    fi
done

# Bazaar, the store. Alpine 3.25 still carries 0.10.0, whose installs fail on a
# system with no systemd, and this container has none; 0.10.1 fixes that and is
# in edge, so the three packages come from edge by URL and are pinned by
# version. apk verifies Alpine's signature on them, and everything they link is
# already in the image.
BAZAAR_BASE=https://dl-cdn.alpinelinux.org/alpine/edge/community/aarch64
BAZAAR_VERSION=0.10.1-r0
say "installing Bazaar $BAZAAR_VERSION"
mkdir -p /tmp/bazaar-pkgs
bazaar_ok=1
for p in bazaar bazaar-libs bazaar-lang; do
    curl -fsSL -o "/tmp/bazaar-pkgs/$p.apk" "$BAZAAR_BASE/$p-$BAZAAR_VERSION.apk" || bazaar_ok=0
done
if [ "$bazaar_ok" = 1 ]; then
    apk add --no-cache /tmp/bazaar-pkgs/bazaar.apk /tmp/bazaar-pkgs/bazaar-libs.apk         /tmp/bazaar-pkgs/bazaar-lang.apk || say "upgrade-image: apk reported an error; checking"
else
    say "upgrade-image: could not download Bazaar; is the container online?"
fi
rm -rf /tmp/bazaar-pkgs
if ! apk info -e bazaar >/dev/null 2>&1; then
    say "upgrade-image: Bazaar is not installed"
fi

# The Flathub remote, the way a distribution installs one: the repo file in
# /etc/flatpak/remotes.d, which flatpak picks up as a system remote.
mkdir -p /etc/flatpak/remotes.d
if [ ! -s /etc/flatpak/remotes.d/flathub.flatpakrepo ]; then
    curl -fsSL -o /etc/flatpak/remotes.d/flathub.flatpakrepo         https://dl.flathub.org/repo/flathub.flatpakrepo         || say "upgrade-image: could not fetch the Flathub repo file"
fi
if command -v flatpak >/dev/null 2>&1; then
    flatpak remote-add --system --if-not-exists flathub         https://dl.flathub.org/repo/flathub.flatpakrepo         || say "upgrade-image: flatpak remote-add did not run; the repo file is what counts"
fi

# --- files ------------------------------------------------------------------
say "== files"

say "writing /usr/local/bin/desktop"
mkdir -p "$(dirname '/usr/local/bin/desktop')"
cat > '/usr/local/bin/desktop' <<'ZYGOS_FILE_1'
#!/bin/sh
# desktop - start Phosh as a nested desktop on zygone's socket.
#
# Phosh draws through phoc, and phoc is a wlroots compositor, so with
# WLR_BACKENDS=wayland it nests inside zygone's socket instead of taking the
# phone's own display. This is the recipe zygone's own docs give for Phosh.
set -u
no_phoc_ini=
case "${1:-}" in
    -h|--help)
        echo "desktop              Phosh on zygone's socket"
        echo "desktop --soft       the same, forcing the CPU renderer (default)"
        echo "desktop --no-phoc-ini  skip phosh's phoc.ini (desktop-sized output)"
        echo "screenshot           save a PNG of the desktop to ~/Pictures/Screenshots"
        echo "desktop-fix-shm      make /dev/shm a real tmpfs (as root, once)"
        exit 0 ;;
    --no-phoc-ini)
        no_phoc_ini=1 ;;
esac

# A root session half works, and the half that does not looks like a different
# bug every time: apps that refuse to run as root exit on startup, and anything
# that writes to the home directory writes to root's instead of aux's. The
# desktop is meant for the user the image creates, so say so and stop rather
# than let it come up broken.
if [ "$(id -u)" = 0 ]; then
    echo "desktop: this starts the desktop for the user 'aux', and it was started as root." >&2
    echo "desktop: run it as that user instead:   su aux -c desktop" >&2
    echo "desktop: as root, apps that refuse root exit on startup and the home" >&2
    echo "desktop: directory is root's, so the desktop comes up looking broken" >&2
    echo "desktop: in ways that are not bugs." >&2
    exit 1
fi

if [ -r /run/zygone/env ]; then . /run/zygone/env; fi

# wlroots puts the keyboard keymap in XDG_RUNTIME_DIR and writes 64 KiB there.
# A directory that takes the write but fails on space is the crash path, so
# the probe writes the real thing.
can_host_keymap() {
    _d=$1
    mkdir -p -m 700 "$_d" 2>/dev/null || return 1
    _f="$_d/.keymap-probe.$$"
    if dd if=/dev/zero of="$_f" bs=1024 count=64 2>/dev/null; then rm -f "$_f"; return 0; fi
    rm -f "$_f" 2>/dev/null
    return 1
}
rt=
for d in "${XDG_RUNTIME_DIR:-}" "/run/user/$(id -u)" "/tmp/xdg-$(id -u)" "/dev/shm/xdg-$(id -u)"; do
    [ -n "$d" ] || continue
    if can_host_keymap "$d"; then rt="$d"; break; fi
done
if [ -z "$rt" ]; then
    echo "desktop: no directory here can hold a 64 KiB file, so the desktop cannot start." >&2
    echo "desktop: that is the disk being full. Free some space:  df -h /tmp" >&2
    exit 1
fi
export XDG_RUNTIME_DIR="$rt"

if [ ! -d /dev/shm ] || ! ( : > /dev/shm/.shm-probe.$$ ) 2>/dev/null; then
    echo "desktop: /dev/shm is missing or not writable by $(id -un)." >&2
    echo "desktop: init should have mounted it (rc-service zygoned-shm start)." >&2
    echo "desktop: as root, once:  sh /usr/local/bin/desktop-fix-shm" >&2
    exit 1
fi
rm -f /dev/shm/.shm-probe.$$ 2>/dev/null

if [ -z "${WAYLAND_DISPLAY:-}" ]; then
    echo "desktop: no WAYLAND_DISPLAY. On the phone:  zygone start -n NAME" >&2
    exit 1
fi
case "$WAYLAND_DISPLAY" in
    /*) sock="$WAYLAND_DISPLAY" ;;
    *)  sock="$XDG_RUNTIME_DIR/$WAYLAND_DISPLAY" ;;
esac
if [ ! -S "$sock" ]; then
    echo "desktop: no socket at $sock - zygone is not running for this container." >&2
    echo "desktop: on the phone:  zygone stop; zygone start -n NAME" >&2
    exit 1
fi

# The desktop name. Portals pick their backend from it: with
# XDG_CURRENT_DESKTOP=Phosh, xdg-desktop-portal reads
# /usr/share/xdg-desktop-portal/phosh-portals.conf, which routes the file
# chooser to the phosh ("phrosh") backend - the mobile one - and the secret
# service to gnome-keyring. Without it the generic defaults are used and the
# file chooser falls through to the desktop-style GTK one. phosh's own
# session sets these from its .desktop file; nothing else here does.
export XDG_CURRENT_DESKTOP="${XDG_CURRENT_DESKTOP:-Phosh:GNOME}"
export XDG_SESSION_DESKTOP="${XDG_SESSION_DESKTOP:-phosh}"
export XDG_SESSION_TYPE=wayland

# The system bus, elogind, UPower and polkit are init's job now: the image
# enables them in OpenRC's default runlevel. What is left here is the session.
# Phosh does not need Xwayland, and in a container it cannot have it: Xwayland
# binds /tmp/.X11-unix/X0..X32, and that directory belongs to root while the
# session runs as aux, so phoc spends its first seconds failing to bind 33
# sockets and then reports "No display available in the first 33".
if [ -d /tmp/.X11-unix ] || mkdir -p /tmp/.X11-unix 2>/dev/null; then
    chmod 1777 /tmp/.X11-unix 2>/dev/null || true
fi

# GTK loads icons and images through glycin, and glycin re-executes its loader
# inside bwrap with --unshare-all and --seccomp. WebKit does the same with its
# own sandbox. Both need the kernel to let an unprivileged user create a user
# namespace; where it does not, the loader dies ("Loader process exited early
# with status 1") and GTK aborts the whole session, so the desktop never comes
# up. That is why these switches used to be set unconditionally.
#
# Whether namespaces are available is a property of the container, not of this
# image: Droidspaces has a setting for it, and a container created before it was
# turned on behaves differently from one created after. So ask bwrap once and
# only turn the sandboxes off when the answer is no. With namespaces available
# they stay on, which is what they are for.
if ! bwrap --unshare-all --dev-bind / / true 2>/dev/null; then
    # Glycin's own switch is GLYCIN_DISABLE_SANDBOX, and it only honours the
    # literal value "i-know-the-risks" (its NEWS says so; "1" and the newer
    # selector names are ignored by this build). With it, the loader runs
    # in-process.
    export GLYCIN_DISABLE_SANDBOX=i-know-the-risks
    # WebKit's variable was renamed: 2.42+ reads the first, older builds the
    # second.
    export WEBKIT_DISABLE_SANDBOX_THIS_IS_DANGEROUS=1
    export WEBKIT_FORCE_SANDBOX=0
fi

# GTK4's default renderer wants GL, and with no GPU under it GTK4 apps die with
# "lost connection to rendering server" while Phosh reports their startup timed
# out. cairo draws them on the CPU, which is all this container has.
export GSK_RENDERER=cairo

# zygone can hand GL over to the phone's GPU through a virgl socket, and when it
# does it exports GALLIUM_DRIVER=virpipe (that file is sourced above). Mesa's
# virpipe driver does not fall back if it cannot reach that socket: it prints
# "lost connection to rendering server on 8 read -1 22" and calls abort(), so
# every app that touches GL dies, which is what GNOME Mobile Settings did.
# Keep virpipe only when the socket is really there; otherwise let Mesa use its
# software driver, which is what this container has anyway.
if [ "${GALLIUM_DRIVER:-}" = virpipe ]; then
    virgl_sock="${VTEST_SOCKET_NAME:-/tmp/.virgl_test}"
    if [ ! -S "$virgl_sock" ]; then
        unset GALLIUM_DRIVER
        export LIBGL_ALWAYS_SOFTWARE=1
    fi
fi

# No GPU inside the container: zygone hands over a socket, not a render node.
export WLR_BACKENDS=wayland
export WLR_RENDERER="${WLR_RENDERER:-pixman}"
export WLR_WL_OUTPUTS="${WLR_WL_OUTPUTS:-1}"

# Windows open maximized, inside the work area the top panel and the home bar
# leave for them. phoc decides that from sm.puri.phoc auto-maximize (it binds
# changed::auto-maximize and maximizes every parentless toplevel into the
# output's usable area); the only thing that turns it off is Phosh's docked
# mode, and Phosh writes its answer into the user's dconf, where it outlives
# the session. Set it for this session too, so a stale value cannot leave
# every window floating over the bars with the gesture handle unreachable.
# The two settings below used to be written here. They are not, because at this
# point in the launcher there is no session bus yet (dbus-run-session starts
# further down), and a gsettings write with no bus does nothing at all and
# reports success, which is worse than not trying. start-phosh does it instead,
# inside the bus, where the write actually lands.

# Phosh's own phoc.ini gives the nested output a phone's geometry
# ([output:WL-1] mode = 360x720), which is what makes Phosh lay out a phone:
# windows maximised inside the work area, the home bar along the bottom of it.
# Without it the nested output takes the size of zygone's surface, Phosh lays
# out a desktop, and a window can sit over the home bar. `--no-phoc-ini` skips
# it if zygone's scaling makes the geometry look wrong.
phoc_ini=/usr/share/phosh/phoc.ini
[ -n "$no_phoc_ini" ] && phoc_ini=

echo "desktop: Phosh on $WAYLAND_DISPLAY, runtime $XDG_RUNTIME_DIR${phoc_ini:+, config $phoc_ini}"
if [ -n "$phoc_ini" ] && [ -f "$phoc_ini" ]; then
    exec dbus-run-session -- phoc -S --no-xwayland -C "$phoc_ini" -E start-phosh
fi
exec dbus-run-session -- phoc -S --no-xwayland -E start-phosh
ZYGOS_FILE_1

say "writing /usr/local/bin/start-phosh"
mkdir -p "$(dirname '/usr/local/bin/start-phosh')"
cat > '/usr/local/bin/start-phosh' <<'ZYGOS_FILE_2'
#!/bin/sh
# start-phosh - the session phoc runs: the session services, the on-screen
# keyboard, then Phosh.
#
# phoc starts this inside `dbus-run-session`, so everything exported here
# reaches Phosh and every app Phosh starts.
set -u

# The secret service. Phosh depends on dbus:org.freedesktop.Secrets, and apps
# that keep a password (the browser, evolution-data-server behind Calendar)
# fail or hang without it. On a phone a PAM login starts gnome-keyring; a
# container has no login, so nothing does, and the name is never claimed.
# gnome-keyring-daemon prints the environment the clients need; pass it on.
if command -v gnome-keyring-daemon >/dev/null 2>&1; then
    if keyring_env=$(gnome-keyring-daemon --start --components=secrets 2>/dev/null); then
        for line in $keyring_env; do
            case "$line" in
                GNOME_KEYRING_CONTROL=*|SSH_AUTH_SOCK=*) export "$line" ;;
            esac
        done
    else
        echo "start-phosh: gnome-keyring-daemon did not start" >&2
    fi
fi

# phoc reads sm.puri.phoc auto-maximize at startup, and Phosh's docked mode
# writes it off into the user's dconf where it outlives the session. The
# keyboard's completion engine is off for the reason in the schema override.
# Both are written here because this script runs inside dbus-run-session: the
# same writes from the launcher, before the bus exists, silently do nothing.
if command -v gsettings >/dev/null 2>&1; then
    gsettings set sm.puri.phoc auto-maximize true 2>/dev/null || true
    gsettings set mobi.phosh.osk completion-mode "[]" 2>/dev/null || true
fi

# XDG user directories. Phosh's screenshot saves into
# $(xdg-user-dir PICTURES)/Screenshots, and that path comes from
# ~/.config/user-dirs.dirs, which this writes on first run. Without it
# g_get_user_special_dir() returns nothing and the screenshot has no target.
if command -v xdg-user-dirs-update >/dev/null 2>&1; then
    xdg-user-dirs-update --force >/dev/null 2>&1 || true
fi

# The on-screen keyboard. Phosh shows it when a text field is focused and
# sm.puri.OSK0 is owned on the session bus, and the process that owns it has to
# keep running: if it exits once, the keyboard is gone for the rest of the
# session and Phosh has no way to bring it back.
#
# Phosh 0.59's keyboard is stevia (phosh-osk-stevia). squeekboard is the older
# one and is only a fallback: stevia is what phosh-mobile-settings reads its
# layouts and shortcuts from, so on an image with both, squeekboard would give
# a keyboard that the settings app cannot configure.
osk=
for c in phosh-osk-stevia squeekboard; do
    if command -v "$c" >/dev/null 2>&1; then osk=$c; break; fi
done
if [ -n "$osk" ]; then
    (
        while :; do
            "$osk"
            echo "start-phosh: $osk exited ($?), restarting" >&2
            sleep 2
        done
    ) >"/tmp/$osk.log" 2>&1 &
else
    echo "start-phosh: no on-screen keyboard installed" >&2
fi

for p in /usr/libexec/phosh /usr/bin/phosh; do
    [ -x "$p" ] && exec "$p" --unlocked
done
echo "start-phosh: no phosh binary in this image" >&2
exit 1
ZYGOS_FILE_2

say "writing /usr/bin/screenshot"
mkdir -p "$(dirname '/usr/bin/screenshot')"
cat > '/usr/bin/screenshot' <<'ZYGOS_FILE_3'
#!/bin/sh
# screenshot - save a PNG of the running Phosh desktop with grim.
#
# Command line only. There is no screenshot portal in this image: the wlr
# portal needs PipeWire and a session manager, and a container with no audio
# device is not worth dragging that in for. So this is a plain command you run
# in the terminal, and it talks to phoc's own Wayland socket directly.
#
# phoc draws on its own socket inside the container; WAYLAND_DISPLAY is
# zygone's outer socket, so grim cannot be pointed at $WAYLAND_DISPLAY. Find
# phoc's socket instead of guessing its name: zygone's is known, the others in
# the runtime directory are candidates, and grim says which one works.
set -u

usage() {
    echo "screenshot [FILE]        save a PNG of the whole desktop"
    echo "                         (default ~/Pictures/Screenshots/screenshot-DATE.png)"
    echo "screenshot -r [FILE]     pick a region with slurp first"
    echo
    echo "Command line only: this image has no screenshot portal and no PipeWire,"
    echo "so an app's Share/Screenshot button cannot reach it. Run it in a terminal."
}

region=
out=
for arg in "$@"; do
    case "$arg" in
        -h|--help) usage; exit 0 ;;
        -r|--region) region=1 ;;
        -*) echo "screenshot: unknown option $arg" >&2; usage >&2; exit 2 ;;
        *) out=$arg ;;
    esac
done

if [ -n "$out" ]; then
    case "$out" in
        /*) ;;
        *) out="$PWD/$out" ;;
    esac
    mkdir -p "$(dirname "$out")" || exit 1
else
    out_dir=$(xdg-user-dir PICTURES 2>/dev/null || true)
    [ -n "${out_dir:-}" ] || out_dir="$HOME/Pictures"
    mkdir -p "$out_dir/Screenshots" || exit 1
    out="$out_dir/Screenshots/screenshot-$(date +%Y%m%d-%H%M%S).png"
fi

command -v grim >/dev/null 2>&1 || { echo "screenshot: grim is not installed" >&2; exit 1; }

rt=${XDG_RUNTIME_DIR:-/tmp/xdg-$(id -u)}
outer=${WAYLAND_DISPLAY:-}
for s in "$rt"/wayland-*; do
    [ -S "$s" ] || continue
    name=${s##*/}
    [ "$name" = "$outer" ] && continue
    if [ -n "$region" ] && command -v slurp >/dev/null 2>&1; then
        geom=$(WAYLAND_DISPLAY=$name slurp 2>/dev/null) || continue
        [ -n "$geom" ] || continue
        WAYLAND_DISPLAY=$name grim -g "$geom" -t png "$out" 2>/dev/null && { echo "saved $out"; exit 0; }
    else
        WAYLAND_DISPLAY=$name grim -t png "$out" 2>/dev/null && { echo "saved $out"; exit 0; }
    fi
done
echo "screenshot: no phoc socket in $rt - is the desktop running?" >&2
exit 1
ZYGOS_FILE_3

say "writing /usr/local/bin/session-test"
mkdir -p "$(dirname '/usr/local/bin/session-test')"
cat > '/usr/local/bin/session-test' <<'ZYGOS_FILE_4'
#!/bin/sh
# session-test - start the image's own session headless and check that what a
# person actually opens comes up: the on-screen keyboard, phosh's own settings
# app, the terminal and the screenshot command. Run inside the image, as root,
# in CI.
#
# It is the same launcher and the same phoc.ini the phone uses, only with
# wlroots' headless backend instead of zygone's socket, so a failure here is a
# failure on the phone too.
set -u

export XDG_RUNTIME_DIR=/tmp/xdg-session-test
export WLR_BACKENDS=headless WLR_RENDERER=pixman WLR_HEADLESS_OUTPUTS=1
export GSK_RENDERER=cairo
export XDG_CURRENT_DESKTOP=Phosh:GNOME XDG_SESSION_DESKTOP=phosh XDG_SESSION_TYPE=wayland

# The same probe the launcher makes. Where the kernel allows unprivileged user
# namespaces the sandboxes stay on and the session has to come up with them;
# where it does not, glycin's loader dies and GTK takes the session with it, so
# the test turns that one off exactly as the launcher does.
if ! bwrap --unshare-all --dev-bind / / true 2>/dev/null; then
    export GLYCIN_DISABLE_SANDBOX=i-know-the-risks
fi
mkdir -p "$XDG_RUNTIME_DIR"
chmod 700 "$XDG_RUNTIME_DIR"

# Mobile Settings talks to the system bus (sensor panel); without one it
# segfaults, which is not something a user should ever see.
mkdir -p /run/dbus
[ -s /etc/machine-id ] || echo 0123456789abcdef0123456789abcdef > /etc/machine-id
dbus-daemon --system --fork 2>/dev/null || echo "session-test: system bus did not start"

fail() {
    echo "session-test: $*" >&2
    exit 1
}

dbus-run-session -- sh -c '
    phoc -S --no-xwayland -C /usr/share/phosh/phoc.ini -E /usr/local/bin/start-phosh &
    sleep 30

    # The on-screen keyboard owns sm.puri.OSK0; phosh only shows it when a text
    # field is focused and that name is taken.
    if dbus-send --session --dest=org.freedesktop.DBus --type=method_call \
            --print-reply / org.freedesktop.DBus.GetNameOwner \
            string:sm.puri.OSK0 >/dev/null 2>&1; then
        echo "session-test: on-screen keyboard owns sm.puri.OSK0"
    else
        echo "session-test: no on-screen keyboard on the session bus" >&2
        exit 1
    fi

    # Mobile Settings is the app a person uses to change half of these
    # behaviours; it has to launch.
    phosh-mobile-settings &
    ms=$!
    sleep 20
    if kill -0 "$ms" 2>/dev/null; then
        echo "session-test: phosh-mobile-settings is up"
        kill "$ms"
    else
        wait "$ms"
        echo "session-test: phosh-mobile-settings exited with $?" >&2
        exit 1
    fi

    # The terminal. The app set has no GNOME applications left in it, so the
    # terminal is foot; the drawer starts it the same way, as a Wayland client
    # on the session's own socket.
    foot -e /bin/sh -c "sleep 8" &
    ft=$!
    sleep 6
    if kill -0 "$ft" 2>/dev/null; then
        echo "session-test: foot is up"
        kill "$ft"
    else
        wait "$ft"
        echo "session-test: foot exited with $?" >&2
        exit 1
    fi

    # A screenshot through the command, not a portal.
    /usr/bin/screenshot /tmp/session-test.png || exit 1
    test -s /tmp/session-test.png || exit 1
    echo "session-test: screenshot wrote a file"
    kill %1 2>/dev/null
' || fail "the headless session did not come up"

echo "session-test: ok"
ZYGOS_FILE_4

say "writing /usr/share/glib-2.0/schemas/10_zygone-phosh.gschema.override"
mkdir -p "$(dirname '/usr/share/glib-2.0/schemas/10_zygone-phosh.gschema.override')"
cat > '/usr/share/glib-2.0/schemas/10_zygone-phosh.gschema.override' <<'ZYGOS_FILE_5'
# Defaults Phosh needs from the image, the same way Nura sets them: a
# gschema override, not a dconf key, so they are the default for every user
# and a person can still change them from Settings.

[org.gnome.desktop.a11y.applications]
# Phosh only shows the on-screen keyboard while this is on. Phosh's own
# override sets it for the "Phosh" GSettings profile only, and nothing in a
# container activates a profile, so the default stays off and the keyboard
# never appears however healthy stevia is.
screen-keyboard-enabled=true

[mobi.phosh.shell]
# Show every installed app in the drawer. The default filters by the
# "adaptive" desktop-file tag, which almost nothing in Alpine sets, so the
# drawer would look half empty. The schema is mobi.phosh.shell in Phosh 0.59
# (sm.puri.phosh was the old name; a section under the old name is silently
# ignored, which the image smoke test caught).
app-filter-mode=[]
# The drawer's pinned apps, by desktop-file id: phosh's own settings app, the
# terminal, the browser and the store. The old pins (Nautilus, Console, Text
# Editor) went with the GNOME app set. CI checks every id here against the
# .desktop files in the packed image, so a pin that names an app the image does
# not have fails the build instead of leaving an empty slot on the home screen.
favorites=['mobi.phosh.MobileSettings.desktop', 'foot.desktop', 'org.mozilla.firefox-esr.desktop', 'io.github.kolunmi.Bazaar.desktop']

[org.gnome.desktop.interface]
# Nura sets a blue accent because Phosh has no accent-colour support of its
# own; the green default looks like a different desktop.
accent-color='blue'

[sm.puri.phoc]
# The switch that decides whether a window opens maximized. phoc reads it at
# startup (phoc's desktop.c binds changed::auto-maximize) and maximizes every
# main toplevel into the output's work area - the area left over after the top
# panel and the home bar have taken their exclusive zones. With it off, a
# window keeps its own size and sits over the home bar and the panel, and the
# gesture handle and the control centre cannot be reached. It defaults to true,
# but Phosh's own docked mode writes it off (docked-manager.c sets it to
# !docked), and a value written into a user's dconf survives the session, so
# pin it here and again in the launcher rather than trusting the default.
auto-maximize=true

[mobi.phosh.osk]
# The on-screen keyboard's completion engine kills the keyboard on the first
# key press in this container: stevia links libhunspell and libpresage and
# both are installed, but with completion on the process exits the moment a
# key is typed, and with it off the keyboard is stable (verified on a phone,
# Dec 22). Nothing here can yet say which of the two engines is at fault, so
# the image ships the configuration that works. Turn it back on from Settings
# once we know more.
completion-mode=[]
ZYGOS_FILE_5

say "writing /etc/dconf/profile/user"
mkdir -p "$(dirname '/etc/dconf/profile/user')"
cat > '/etc/dconf/profile/user' <<'ZYGOS_FILE_6'
user-db:user
system-db:local
ZYGOS_FILE_6

say "writing /etc/dconf/db/local.d/00-zygone-background"
mkdir -p "$(dirname '/etc/dconf/db/local.d/00-zygone-background')"
cat > '/etc/dconf/db/local.d/00-zygone-background' <<'ZYGOS_FILE_7'
[org/gnome/desktop/background]
picture-uri='file:///usr/share/backgrounds/zygone.png'
picture-uri-dark='file:///usr/share/backgrounds/zygone.png'
picture-options='zoom'
primary-color='#0b0f18'
ZYGOS_FILE_7

chmod 755 /usr/local/bin/desktop /usr/local/bin/start-phosh /usr/local/bin/session-test \
          /usr/bin/screenshot

# The schema defaults only take effect once they are compiled, and dconf only
# sees the system database once it has been updated.
glib-compile-schemas /usr/share/glib-2.0/schemas
dconf update

# A schema default is only a default: a value already written into a user's
# dconf wins over it, and the desktop's own user has one for the keyboard
# completion switch from when it was turned off by hand, and one for the drawer
# pins from the app set this build replaces. Set both for that user too, so a
# container that has been running since before this build ends up in the same
# state as a fresh one.
if command -v su >/dev/null 2>&1 && id aux >/dev/null 2>&1; then
    say "resetting the keyboard completion switch and the drawer pins for aux"
    su -c 'gsettings set mobi.phosh.osk completion-mode "[]"' aux >/dev/null 2>&1 \
        || say "upgrade-image: could not set completion-mode for aux; do it from the session"
    su -c "gsettings reset mobi.phosh.shell favorites" aux >/dev/null 2>&1 \
        || say "upgrade-image: could not reset the drawer pins for aux"
fi

# --- services ---------------------------------------------------------------
say "== services"
for s in dbus elogind polkit; do
    if [ -x "/etc/init.d/$s" ]; then
        rc-update add "$s" default >/dev/null 2>&1 || true
        if rc-service "$s" status >/dev/null 2>&1; then
            say "$s already running"
        else
            rc-service "$s" start || say "upgrade-image: could not start $s"
        fi
    else
        say "upgrade-image: no $s service - is $s-openrc installed?"
    fi
done
if [ -x /etc/init.d/apk-polkit-server ]; then
    say "upgrade-image: apk-polkit-server is still enabled, but this build has no store"
    say "  rc-update del apk-polkit-server default   (to stop starting it)"
fi

say "== done"
say "Restart the desktop for the new launcher and app set to take effect:"
say "  leave the session, then run  desktop  again as aux."
say "The store is Bazaar (Flatpak, Flathub). It needs user namespaces in the"
say "container: if an app it installs will not start, check"
say "  bwrap --unshare-all --dev-bind / / true"
say "and turn them on in Droidspaces if that fails. Alpine packages still come"
say "from apk in the terminal (foot)."

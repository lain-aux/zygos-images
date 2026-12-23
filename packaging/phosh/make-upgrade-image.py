#!/usr/bin/env python3
"""Generate packaging/phosh/upgrade-image.sh from the files this repo ships.

The script is what a person runs inside an existing ZygOS container to bring it
up to the current build without downloading a new image: packages to add,
packages to drop, the config files rewritten verbatim, schemas recompiled,
services enabled. It must not fetch anything from the repo, so every file it
writes is embedded here.
"""
import os
import pathlib

root = pathlib.Path(__file__).resolve().parent
files = [
    ("/usr/local/bin/desktop", root / "desktop"),
    ("/usr/local/bin/start-phosh", root / "start-phosh"),
    ("/usr/bin/screenshot", root / "screenshot"),
    ("/usr/local/bin/session-test", root / "session-test"),
    ("/usr/share/glib-2.0/schemas/10_zygone-phosh.gschema.override",
     root / "schemas/10_zygone-phosh.gschema.override"),
    ("/etc/dconf/profile/user", root / "dconf/profile-user"),
    ("/etc/dconf/db/local.d/00-zygone-background", root / "dconf/00-zygone-background"),
]

head = """#!/bin/sh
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

say() { printf '%s\\n' "$*"; }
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
    apk add --no-cache /tmp/bazaar-pkgs/bazaar.apk /tmp/bazaar-pkgs/bazaar-libs.apk \
        /tmp/bazaar-pkgs/bazaar-lang.apk || say "upgrade-image: apk reported an error; checking"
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
    curl -fsSL -o /etc/flatpak/remotes.d/flathub.flatpakrepo \
        https://dl.flathub.org/repo/flathub.flatpakrepo \
        || say "upgrade-image: could not fetch the Flathub repo file"
fi
if command -v flatpak >/dev/null 2>&1; then
    flatpak remote-add --system --if-not-exists flathub \
        https://dl.flathub.org/repo/flathub.flatpakrepo \
        || say "upgrade-image: flatpak remote-add did not run; the repo file is what counts"
fi

# --- files ------------------------------------------------------------------
say "== files"
"""

tail = """
chmod 755 /usr/local/bin/desktop /usr/local/bin/start-phosh /usr/local/bin/session-test \\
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
    su -c 'gsettings set mobi.phosh.osk completion-mode "[]"' aux >/dev/null 2>&1 \\
        || say "upgrade-image: could not set completion-mode for aux; do it from the session"
    su -c "gsettings reset mobi.phosh.shell favorites" aux >/dev/null 2>&1 \\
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
"""

out = [head]
for i, (dest, src) in enumerate(files, start=1):
    text = src.read_text()
    delim = f"ZYGOS_FILE_{i}"
    assert delim not in text, dest
    out.append(f"""
say "writing {dest}"
mkdir -p "$(dirname '{dest}')"
cat > '{dest}' <<'{delim}'
{text}{delim}
""")
out.append(tail)

target = root / "upgrade-image.sh"
target.write_text("".join(out))
os.chmod(target, 0o755)
print(f"wrote {target} ({target.stat().st_size} bytes)")

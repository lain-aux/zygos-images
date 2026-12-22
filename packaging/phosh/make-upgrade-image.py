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
# What it brings you to: the v0.3.3 image.
#   - the keyboard phosh 0.59 actually uses (stevia) instead of squeekboard,
#     which is also what Mobile Settings reads its layouts from
#   - apk-polkit-rs, without which gnome-software's apk plugin has no catalogue
#     and cannot list upgrades: the store works after this
#   - xdg-desktop-portal-wlr removed (it cannot start without PipeWire, which
#     this image does not carry, so it only logged a failure every session)
#   - screenshot in /usr/bin, taking an output path, command line only
#   - the launcher, the session script and the schema defaults of this build
set -u

say() { printf '%s\\n' "$*"; }
have() { command -v "$1" >/dev/null 2>&1; }

if [ "$(id -u)" != 0 ]; then
    say "upgrade-image: run this as root inside the container."
    exit 1
fi

# --- packages ---------------------------------------------------------------
say "== packages"
ADD="stevia stevia-lang phosh-osk-data-en apk-polkit-rs apk-polkit-rs-openrc grim slurp"
say "adding: $ADD"
# apk returns non-zero when a package trigger fails even though the packages
# went in, so judge by what is installed rather than by apk's exit status.
# shellcheck disable=SC2086
apk add --no-cache $ADD || say "upgrade-image: apk reported an error; checking what landed"
for p in stevia apk-polkit-rs apk-polkit-rs-openrc grim; do
    if ! apk info -e "$p" >/dev/null 2>&1; then
        say "upgrade-image: $p is not installed - is the container online?"
        exit 1
    fi
done

for p in squeekboard xdg-desktop-portal-wlr; do
    if apk info -e "$p" >/dev/null 2>&1; then
        say "removing: $p"
        apk del "$p" || say "upgrade-image: could not remove $p (something may depend on it)"
    fi
done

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
# completion switch from when it was turned off by hand. Set it for that user
# too, so a container that has been running since before this build ends up in
# the same state as a fresh one.
if command -v su >/dev/null 2>&1 && id aux >/dev/null 2>&1; then
    say "turning off keyboard completion for aux"
    su -c 'gsettings set mobi.phosh.osk completion-mode "[]"' aux >/dev/null 2>&1 \
        || say "upgrade-image: could not set completion-mode for aux; do it from the session"
fi

# --- services ---------------------------------------------------------------
say "== services"
if [ -x /etc/init.d/apk-polkit-server ]; then
    rc-update add apk-polkit-server default >/dev/null 2>&1 || true
    if rc-service apk-polkit-server status >/dev/null 2>&1; then
        say "apk-polkit-server already running"
    else
        rc-service apk-polkit-server start || say "upgrade-image: could not start apk-polkit-server"
    fi
else
    say "upgrade-image: no apk-polkit-server service; the store will stay empty"
fi

say "== done"
say "Restart the desktop for the new launcher and keyboard to take effect:"
say "  leave the session, then run  desktop  again as aux."
say "The store needs the system bus and apk-polkit-server, both of which this"
say "script leaves enabled; if Software still shows nothing, run"
say "  rc-service apk-polkit-server status"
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

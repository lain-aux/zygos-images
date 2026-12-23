# Phosh image: what we established (22–23 December 2026)

Standing state: **no tag, no build, nothing running.** The last complete release is
**v0.3.3** (phosh, pshellmaterial, ztmetro). v0.3.4 and v0.3.5 were incomplete
builds; their releases are deleted and their tags kept. Work stopped because the
owner is looking at other phone UIs before coming back to this image.

The phoc patches in this tree are **unproven for the symptom they were written
for**. Read the last section before trusting them.

## The symptoms, as reported from the phone

1. Non-adaptive GTK4/libadwaita apps (Nautilus, Maps) cover the top panel and the
   home bar, so the gesture handle and the control centre are unreachable.
2. The wlr screencast portal cannot start (no PipeWire in the image).
3. Nautilus logs a Mutter ServiceChannel warning and Files startup times out.
4. The keyboard is dead in text fields inside those apps.

## Fixed, verified, in the tree

- **Keyboard dies on first keypress** — phosh 0.59's OSK is stevia; it dies on the
  first key when the completion engine is on. `mobi.phosh.osk completion-mode "[]"`
  fixes it, verified on the phone. Shipped as a schema default (`2773c0b`), a
  delta-script write for the `aux` user (`b6a5dc5`) and a CI assertion (`1dcf620`).
- **GTK4 apps crash at startup (Mobile Settings)** — zygone exports
  `GALLIUM_DRIVER=virpipe` via `/run/zygone/env`; virpipe needs a virgl socket the
  container does not have, and Mesa aborts ("lost connection to rendering server
  on 8 read -1 22", exit 134) instead of falling back. `71ddcb4` unsets virpipe
  when the socket is absent and sets `LIBGL_ALWAYS_SOFTWARE=1`; virpipe is kept
  when the socket exists. Verified on device.
- **Root session trap** — `desktop` used to start as root, and Files and
  gnome-software refuse to launch as root, so any test run that way half-works
  and proves nothing. `2f5dfb3` makes `desktop` refuse root and print
  `su aux -c desktop`. A root session is **orthogonal** to the missing bars.
- **Settings writes that do nothing** — `gsettings set` with no session bus exits
  0 and changes nothing. Every settings write must run inside
  `dbus-run-session`. v0.3.1's auto-maximize line was inert for exactly this
  reason; `fe07fc7` moved the writes into `start-phosh`.
- **gnome-software's apk plugin** — it does not live in
  `/usr/lib/gnome-software/plugins`, and it needs apk-polkit-rs
  (`dev.Cogitri.apkPolkit2`) on the system bus. `b7490f3` finds the plugin
  instead of hardcoding its path.

## Not fixed, and what we actually measured

**The missing bars were never reproduced here.** Measurements from a headless
phoc + phosh harness with `tools/fs-at-map.c`, a client that asks for a state
before its first commit (which is what GTK4 does in
`synthesize_initial_surface_state()`):

| client request | configure | result |
| --- | --- | --- |
| maximized at map | 360x673 | panel and home bar drawn; the client's surface starts at y=32, below the panel; phosh states 0,0,2 |
| fullscreen at map | 360x720 | view in state 3, TOP layer not drawn, both bars gone |

So the bars vanish only in the fullscreen case, and a maximized window cannot
cover the TOP layer. With the keyboard shown and then hidden in the same session
(the case that was supposed to be his), the maximized client still got 360x673
with the panel drawn. Screenshots of both cases are in the session notes.

Other facts worth keeping:

- phoc and phosh never fullscreen a window on their own; phosh's app tracker
  launches with a bitmask that never includes fullscreen.
- The **layout transaction stalls with the keyboard running**: 3s timeout, "3
  configures pending", then `notify_layer_configured: assertion
  'pending_layer_configures > 0' failed`. It also happened in runs where both
  bars still drew, so the stall alone does not explain the missing bars.
- Killing phosh takes phoc down with it (`on_session_exit`), so restarting phosh
  alone is not a workaround.
- Alpine 3.25 ships only phoc 0.59.0-r0, so there is no downgrade route.
- `phosh-mobile-settings` is GTK4; `phosh` and `stevia` are GTK3.
- The screencast portal needs PipeWire and xdg-desktop-portal-wlr in the image;
  nothing has been done about it.

## The two phoc patches (unproven)

Both are in `patches/phoc/`, both are built by the Dockerfile `phoc` stage from
phoc 0.59.0 and both compile cleanly in CI.

- `0001-layer-surface-transaction.patch` — join the layout transaction only for
  layer surfaces that are mapped, and release pending configures on unmap and
  destroy. This fixes the stall and the assertion failures above. It is a real
  defect fix; it is **not** shown to be his bug.
- `0002-no-fullscreen-at-map.patch` — ignore `requested.fullscreen` in the
  initial-commit block when the view is not mapped, logging at debug instead. It
  removes the one route by which an app can hide the bars at startup. It is also
  **not** shown to be his bug.

Do not describe either as the fix for the missing bars. The CI gate
(`594b0e7`) asserts the maximized-at-map case with the keyboard running (panel
pixel and window height) and then the fullscreen case; it never reproduced a
missing panel from a maximized client, which is why the patches stay unproven.

## Harness notes for the next session

- Headless phoc + phosh inside a chroot of the image. `/proc/PID/environ` is not
  readable from inside the session, so find the bus and socket on disk instead.
- `/workspace` is rclone and has no sockets; `XDG_RUNTIME_DIR` must live under
  the rootfs; a system dbus needs a config without the setgid helper.
- The chroot's wlroots headers do not match the image's, so a local phoc build
  is not authoritative. CI is.

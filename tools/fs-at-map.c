#define _GNU_SOURCE
/* fs-at-map: request fullscreen before the first commit, then map.
 * Reproduces the "app fullscreens itself as it starts" case. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/mman.h>
#include <wayland-client.h>
#include "xdg-shell-client-protocol.h"

static struct wl_compositor *compositor;
static struct wl_shm *shm;
static struct xdg_wm_base *wm_base;
static struct wl_surface *surface;
static struct xdg_surface *xsurf;
static struct xdg_toplevel *toplevel;
static int configured = 0;

static void wm_ping(void *d, struct xdg_wm_base *b, uint32_t serial) {
  (void)d; xdg_wm_base_pong(b, serial);
}
static const struct xdg_wm_base_listener wm_listener = { .ping = wm_ping };

static void xsurf_configure(void *d, struct xdg_surface *s, uint32_t serial) {
  (void)d;
  xdg_surface_ack_configure(s, serial);
  configured = 1;
}
static const struct xdg_surface_listener xsurf_listener = { .configure = xsurf_configure };

static void tl_configure(void *d, struct xdg_toplevel *t, int32_t w, int32_t h, struct wl_array *st) {
  (void)d; (void)t; (void)st;
  fprintf(stderr, "fs-at-map: toplevel configure %dx%d\n", w, h);
}
static void tl_close(void *d, struct xdg_toplevel *t) { (void)d; (void)t; exit(0); }
static const struct xdg_toplevel_listener tl_listener = {
  .configure = tl_configure, .close = tl_close,
};

static void reg_global(void *d, struct wl_registry *r, uint32_t name,
                       const char *iface, uint32_t version) {
  (void)d;
  if (!strcmp(iface, "wl_compositor"))
    compositor = wl_registry_bind(r, name, &wl_compositor_interface, 4);
  else if (!strcmp(iface, "wl_shm"))
    shm = wl_registry_bind(r, name, &wl_shm_interface, 1);
  else if (!strcmp(iface, "xdg_wm_base"))
    wm_base = wl_registry_bind(r, name, &xdg_wm_base_interface, 1);
}
static void reg_remove(void *d, struct wl_registry *r, uint32_t name) { (void)d; (void)r; (void)name; }
static const struct wl_registry_listener reg_listener = { reg_global, reg_remove };

int main(void) {
  struct wl_display *dpy = wl_display_connect(NULL);
  if (!dpy) { fprintf(stderr, "fs-at-map: no display\n"); return 1; }
  struct wl_registry *reg = wl_display_get_registry(dpy);
  wl_registry_add_listener(reg, &reg_listener, NULL);
  wl_display_roundtrip(dpy);
  if (!compositor || !shm || !wm_base) { fprintf(stderr, "fs-at-map: missing globals\n"); return 1; }
  xdg_wm_base_add_listener(wm_base, &wm_listener, NULL);

  surface = wl_compositor_create_surface(compositor);
  xsurf = xdg_wm_base_get_xdg_surface(wm_base, surface);
  xdg_surface_add_listener(xsurf, &xsurf_listener, NULL);
  toplevel = xdg_surface_get_toplevel(xsurf);
  xdg_toplevel_add_listener(toplevel, &tl_listener, NULL);
  xdg_toplevel_set_title(toplevel, "fs-at-map");
  xdg_toplevel_set_app_id(toplevel, "fs-at-map");
  /* The point of this client: ask for a state before anything is mapped.
   * FS_AT_MAP_MAXIMIZE=1 asks to be maximized, otherwise fullscreen. */
  if (getenv("FS_AT_MAP_MAXIMIZE"))
    xdg_toplevel_set_maximized(toplevel);
  else
    xdg_toplevel_set_fullscreen(toplevel, NULL);
  wl_surface_commit(surface);           /* initial commit, no buffer */
  fprintf(stderr, "fs-at-map: requested fullscreen before the first commit\n");

  while (!configured)
    wl_display_dispatch(dpy);

  /* A buffer so the surface maps. */
  int w = 200, h = 200, stride = w * 4, size = stride * h;
  int fd = memfd_create("fs-at-map", 0);
  if (fd < 0 || ftruncate(fd, size) < 0) { fprintf(stderr, "fs-at-map: no buffer\n"); return 1; }
  uint32_t *px = mmap(NULL, size, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0);
  for (int i = 0; i < w * h; i++) px[i] = 0xff3060a0;
  struct wl_shm_pool *pool = wl_shm_create_pool(shm, fd, size);
  struct wl_buffer *buf = wl_shm_pool_create_buffer(pool, 0, w, h, stride, WL_SHM_FORMAT_ARGB8888);
  wl_surface_attach(surface, buf, 0, 0);
  wl_surface_damage_buffer(surface, 0, 0, w, h);
  wl_surface_commit(surface);
  fprintf(stderr, "fs-at-map: mapped\n");

  while (wl_display_dispatch(dpy) != -1)
    ;
  return 0;
}

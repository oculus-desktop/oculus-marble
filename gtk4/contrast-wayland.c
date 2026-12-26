/*
 * Copyright 2026 Oculus Desktop Project
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#include "contrast-wayland.h"

#include <string.h>

#ifdef GDK_WINDOWING_WAYLAND

#include <gdk/wayland/gdkwayland.h>
#include "oculus-contrast-v1-client-protocol.h"

struct _MarbleContrastWatch {
  GtkWidget *widget;
  GdkSurface *surface;
  gulong layout_id;
  struct oculus_contrast_region_v1 *region;
  int x, y, width, height;
  MarbleContrastFunc func;
  void *user_data;
};

static void
registry_global (void *data, struct wl_registry *registry, uint32_t name, const char *interface, uint32_t version)
{
  struct oculus_contrast_v1 **manager = data;

  if (strcmp (interface, oculus_contrast_v1_interface.name) == 0)
    *manager = wl_registry_bind (registry, name, &oculus_contrast_v1_interface, 1);
}

static void
registry_global_remove (void *data, struct wl_registry *registry, uint32_t name)
{
}

static const struct wl_registry_listener registry_listener = { registry_global, registry_global_remove };

/* Once per process, on a queue of its own so that nothing of GDK's is dispatched from here */
static struct oculus_contrast_v1 *
get_manager (struct wl_display *display)
{
  static struct oculus_contrast_v1 *manager = NULL;
  static gboolean looked = FALSE;

  if (!looked)
    {
      struct wl_event_queue *queue = wl_display_create_queue (display);
      struct wl_display *wrapper = wl_proxy_create_wrapper (display);
      wl_proxy_set_queue ((struct wl_proxy *) wrapper, queue);

      struct wl_registry *registry = wl_display_get_registry (wrapper);
      wl_registry_add_listener (registry, &registry_listener, &manager);
      wl_display_roundtrip_queue (display, queue);

      if (manager != NULL)
        wl_proxy_set_queue ((struct wl_proxy *) manager, NULL);
      wl_registry_destroy (registry);
      wl_proxy_wrapper_destroy (wrapper);
      wl_event_queue_destroy (queue);
      looked = TRUE;
    }

  return manager;
}

static void
region_foreground (void *data, struct oculus_contrast_region_v1 *region, uint32_t foreground)
{
  MarbleContrastWatch *watch = data;

  watch->func (foreground == OCULUS_CONTRAST_REGION_V1_FOREGROUND_DARK, watch->user_data);
}

static const struct oculus_contrast_region_v1_listener region_listener = { region_foreground };

static void
update_region (MarbleContrastWatch *watch)
{
  graphene_rect_t bounds;
  GtkNative *native = gtk_widget_get_native (watch->widget);
  double offset_x = 0, offset_y = 0;

  if (native == NULL || !gtk_widget_compute_bounds (watch->widget, GTK_WIDGET (native), &bounds))
    return;

  gtk_native_get_surface_transform (native, &offset_x, &offset_y);

  int x = (int) (bounds.origin.x + offset_x);
  int y = (int) (bounds.origin.y + offset_y);
  int width = (int) bounds.size.width;
  int height = (int) bounds.size.height;

  if (x == watch->x && y == watch->y && width == watch->width && height == watch->height)
    return;

  watch->x = x;
  watch->y = y;
  watch->width = width;
  watch->height = height;
  oculus_contrast_region_v1_set_region (watch->region, x, y, width, height);
}

static void
surface_layout (GdkSurface *surface, int width, int height, MarbleContrastWatch *watch)
{
  update_region (watch);
}

MarbleContrastWatch *
marble_contrast_watch_new (GtkWidget *widget, MarbleContrastFunc func, void *user_data)
{
  GtkNative *native = gtk_widget_get_native (widget);
  GdkSurface *surface = native != NULL ? gtk_native_get_surface (native) : NULL;

  if (surface == NULL || !GDK_IS_WAYLAND_SURFACE (surface))
    return NULL;

  struct wl_display *display = gdk_wayland_display_get_wl_display (gdk_surface_get_display (surface));
  struct oculus_contrast_v1 *manager = get_manager (display);
  if (manager == NULL)
    return NULL;

  MarbleContrastWatch *watch = g_new0 (MarbleContrastWatch, 1);
  watch->widget = widget;
  watch->surface = g_object_ref (surface);
  watch->func = func;
  watch->user_data = user_data;
  watch->region = oculus_contrast_v1_get_region (manager, gdk_wayland_surface_get_wl_surface (surface));
  oculus_contrast_region_v1_add_listener (watch->region, &region_listener, watch);
  watch->layout_id = g_signal_connect_after (surface, "layout", G_CALLBACK (surface_layout), watch);

  return watch;
}

void
marble_contrast_watch_set_glass (MarbleContrastWatch *watch, double red, double green, double blue, double alpha)
{
  update_region (watch);
  oculus_contrast_region_v1_set_glass (watch->region,
                                       (uint32_t) (red * 255), (uint32_t) (green * 255),
                                       (uint32_t) (blue * 255), (uint32_t) (alpha * 255));
}

void
marble_contrast_watch_free (MarbleContrastWatch *watch)
{
  g_signal_handler_disconnect (watch->surface, watch->layout_id);
  g_object_unref (watch->surface);
  oculus_contrast_region_v1_destroy (watch->region);
  g_free (watch);
}

#else

MarbleContrastWatch *
marble_contrast_watch_new (GtkWidget *widget, MarbleContrastFunc func, void *user_data)
{
  return NULL;
}

void
marble_contrast_watch_set_glass (MarbleContrastWatch *watch, double red, double green, double blue, double alpha)
{
}

void
marble_contrast_watch_free (MarbleContrastWatch *watch)
{
}

#endif

/*
 * Copyright 2026 Oculus Desktop Project
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * The client half of oculus-contrast-v1: asks the shell whether light or dark text reads better on a widget of
 * translucent glass. Without Wayland, or without a shell that answers, it does nothing.
 */

#pragma once

#include <gtk/gtk.h>

G_BEGIN_DECLS

typedef struct _MarbleContrastWatch MarbleContrastWatch;

typedef void (*MarbleContrastFunc) (gboolean dark_text, void *user_data);

/* NULL when the shell cannot answer. The widget has to be realized. */
MarbleContrastWatch *marble_contrast_watch_new (GtkWidget *widget, MarbleContrastFunc func, void *user_data);

/* The colour the widget paints under its text, each from 0 to 1 */
void marble_contrast_watch_set_glass (MarbleContrastWatch *watch, double red, double green, double blue, double alpha);

void marble_contrast_watch_free (MarbleContrastWatch *watch);

G_END_DECLS

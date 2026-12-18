// Waybar 0.16 CFFI ABI v2 (resources/custom_modules/cffi_example/waybar_cffi_module.h).
#include <gtk/gtk.h>
#include <gtk-layer-shell.h>

const size_t wbcffi_version = 2;
typedef struct wbcffi_module Module;
typedef struct {
    Module *obj;
    const char *version;
    GtkContainer *(*root)(Module *);
    void (*update)(Module *);
} InitInfo;
typedef struct { const char *key, *value; } Entry;

typedef struct {
    GtkWidget *box, *label;
    GFileMonitor *monitor;
    GtkWidget *top, *targets[7];
    guint attach_id;
    int hit;
    char *hover, *icon;
    double scroll;
} Mixer;

// Both files live in the per-session runtime directory. No polling, no shell
// process for pointer events, and the same panel for all Waybar outputs.
static void refresh_icon(Mixer *m) {
    g_autofree char *icon = NULL;
    if (g_file_get_contents(m->icon, &icon, NULL, NULL) && g_utf8_validate(icon, -1, NULL))
        gtk_label_set_text(GTK_LABEL(m->label), icon);
}

// One pointer tracker on the bar's toplevel replaces per-module enter/leave
// handlers: it reports which module is hovered ("mixer", "network", ...) so a
// single quickshell process can draw every hover panel.
static const char *const NAMES[] = {"clock", "mixer", "network", "battery", "custom-server", "custom-power", "custom-cava"};
#define NTARGETS (sizeof NAMES / sizeof *NAMES)

static GtkWidget *find_named(GtkWidget *w, const char *name) {
    if (!g_strcmp0(gtk_widget_get_name(w), name)) return w;
    if (!GTK_IS_CONTAINER(w)) return NULL;
    GtkWidget *found = NULL;
    GList *kids = gtk_container_get_children(GTK_CONTAINER(w));
    for (GList *k = kids; k && !found; k = k->next) found = find_named(k->data, name);
    g_list_free(kids);
    return found;
}

static void publish(Mixer *m, int hit) {
    if (hit < 0) {
        g_file_set_contents(m->hover, "out", -1, NULL);
        return;
    }
    GtkWidget *box = m->targets[hit];
    GtkWindow *win = GTK_WINDOW(m->top);
    GdkMonitor *monitor = gtk_layer_get_monitor(win);
    if (!monitor) monitor = gdk_display_get_monitor_at_window(
        gtk_widget_get_display(box), gtk_widget_get_window(box));
    GdkRectangle rect = {0};
    if (monitor) gdk_monitor_get_geometry(monitor, &rect);
    gint x = 0, y = 0;
    gtk_widget_translate_coordinates(box, m->top,
        gtk_widget_get_allocated_width(box) / 2, 0, &x, &y);
    x += gtk_layer_get_margin(win, GTK_LAYER_SHELL_EDGE_LEFT);
    int bottom = gtk_widget_get_allocated_height(m->top)
                 + gtk_layer_get_margin(win, GTK_LAYER_SHELL_EDGE_TOP);
    g_autofree char *coords = g_strdup_printf("%s %d %d %d %d", NAMES[hit], rect.x, rect.y, x, bottom);
    g_file_set_contents(m->hover, coords, -1, NULL);
}

static gboolean track(GtkWidget *top, GdkWindow *win, gdouble x, gdouble y, Mixer *m) {
    gdouble fx = x, fy = y;
    GdkWindow *gw = win, *tw = gtk_widget_get_window(top);
    while (gw && gw != tw) {
        gdk_window_coords_to_parent(gw, fx, fy, &fx, &fy);
        gw = gdk_window_get_effective_parent(gw);
    }
    gint px = (gint)fx, py = (gint)fy;
    int hit = -1;
    for (guint i = 0; i < NTARGETS && hit < 0; i++) {
        if (!m->targets[i]) m->targets[i] = find_named(top, NAMES[i]);
        GtkWidget *w = m->targets[i];
        if (!w || !gtk_widget_get_mapped(w)) continue;
        gint wx, wy;
        if (!gtk_widget_translate_coordinates(w, top, 0, 0, &wx, &wy)) continue;
        if (px >= wx && px < wx + gtk_widget_get_allocated_width(w) &&
            py >= wy && py < wy + gtk_widget_get_allocated_height(w)) hit = i;
    }
    if (hit != m->hit) {
        m->hit = hit;
        publish(m, hit);
    }
    return FALSE;
}

static gboolean motion_bar(GtkWidget *top, GdkEventMotion *ev, Mixer *m) {
    return track(top, ev->window, ev->x, ev->y, m);
}

static gboolean enter_bar(GtkWidget *top, GdkEventCrossing *ev, Mixer *m) {
    return track(top, ev->window, ev->x, ev->y, m);
}

static gboolean leave_bar(GtkWidget *top G_GNUC_UNUSED, GdkEventCrossing *ev, Mixer *m) {
    if (ev->detail == GDK_NOTIFY_INFERIOR) return FALSE;
    m->hit = -1;
    publish(m, -1);
    return FALSE;
}

// The panels replace the GTK tooltips of the clock and of native modules.
static gboolean attach(gpointer data) {
    Mixer *m = data;
    GtkWidget *top = gtk_widget_get_toplevel(m->box);
    if (!gtk_widget_is_toplevel(top) || !GTK_IS_WINDOW(top)) return G_SOURCE_CONTINUE;
    m->top = g_object_ref(top);
    gtk_widget_add_events(top, GDK_POINTER_MOTION_MASK | GDK_ENTER_NOTIFY_MASK | GDK_LEAVE_NOTIFY_MASK);
    g_signal_connect(top, "motion-notify-event", G_CALLBACK(motion_bar), m);
    g_signal_connect(top, "enter-notify-event", G_CALLBACK(enter_bar), m);
    g_signal_connect(top, "leave-notify-event", G_CALLBACK(leave_bar), m);
    GtkWidget *clock = find_named(top, "clock");
    for (GtkWidget *w = clock; w && w != top; w = gtk_widget_get_parent(w))
        gtk_widget_set_has_tooltip(w, FALSE);
    m->attach_id = 0;
    return G_SOURCE_REMOVE;
}

static void volume(const char *action) {
    g_autofree char *script = g_build_filename(g_get_user_config_dir(), "hypr", "scripts", "bar-osd.sh", NULL);
    char *args[] = {script, "volume", (char *)action, NULL};
    g_spawn_async(NULL, args, NULL, G_SPAWN_DEFAULT, NULL, NULL, NULL, NULL);
}

static gboolean scroll_bar(GtkWidget *box G_GNUC_UNUSED, GdkEventScroll *ev, Mixer *m) {
    if (ev->direction == GDK_SCROLL_SMOOTH) m->scroll += ev->delta_y;
    else if (ev->direction == GDK_SCROLL_UP) m->scroll = -1;
    else if (ev->direction == GDK_SCROLL_DOWN) m->scroll = 1;
    if (m->scroll >= 1 || m->scroll <= -1) {
        volume(m->scroll < 0 ? "raise" : "lower");
        m->scroll = 0;
    }
    return TRUE;
}

static gboolean click_bar(GtkWidget *box G_GNUC_UNUSED, GdkEventButton *ev, gpointer data G_GNUC_UNUSED) {
    if (ev->button == 1 && ev->type == GDK_BUTTON_PRESS) volume("mute");
    return TRUE;
}

void *wbcffi_init(const InitInfo *info, const Entry *entries G_GNUC_UNUSED, size_t count G_GNUC_UNUSED) {
    Mixer *m = g_new0(Mixer, 1);
    m->hit = -1;
    m->hover = g_build_filename(g_get_user_runtime_dir(), "waybar-mixer-hover", NULL);
    m->icon = g_build_filename(g_get_user_runtime_dir(), "waybar-mixer-icon", NULL);
    g_file_set_contents(m->hover, "out", -1, NULL);
    m->box = g_object_ref_sink(gtk_event_box_new());
    gtk_event_box_set_visible_window(GTK_EVENT_BOX(m->box), FALSE);
    gtk_widget_set_name(m->box, "mixer");
    m->label = gtk_label_new("󰕾");
    gtk_container_add(GTK_CONTAINER(m->box), m->label);
    gtk_widget_add_events(m->box, GDK_BUTTON_PRESS_MASK | GDK_SCROLL_MASK | GDK_SMOOTH_SCROLL_MASK);
    g_signal_connect(m->box, "button-press-event", G_CALLBACK(click_bar), m);
    g_signal_connect(m->box, "scroll-event", G_CALLBACK(scroll_bar), m);
    gtk_container_add(info->root(info->obj), m->box);
    gtk_widget_show_all(m->box);

    g_autoptr(GFile) file = g_file_new_for_path(m->icon);
    m->monitor = g_file_monitor_file(file, G_FILE_MONITOR_NONE, NULL, NULL);
    if (m->monitor) g_signal_connect_swapped(m->monitor, "changed", G_CALLBACK(refresh_icon), m);
    refresh_icon(m);
    m->attach_id = g_timeout_add(300, attach, m);
    g_autofree char *qml = g_build_filename(g_get_user_config_dir(), "waybar", "mixer", "shell.qml", NULL);
    char *args[] = {"quickshell", "-n", "-d", "-p", qml, NULL};
    g_spawn_async(NULL, args, NULL, G_SPAWN_SEARCH_PATH, NULL, NULL, NULL, NULL);
    return m;
}

void wbcffi_deinit(Mixer *m) {
    g_file_set_contents(m->hover, "out", -1, NULL);
    if (m->attach_id) g_source_remove(m->attach_id);
    if (m->top) {
        g_signal_handlers_disconnect_by_data(m->top, m);
        g_object_unref(m->top);
    }
    if (m->monitor) {
        g_signal_handlers_disconnect_by_data(m->monitor, m);
        g_file_monitor_cancel(m->monitor);
        g_object_unref(m->monitor);
    }
    g_signal_handlers_disconnect_by_data(m->box, m);
    gtk_widget_destroy(m->box);
    g_object_unref(m->box);
    g_free(m->hover);
    g_free(m->icon);
    g_free(m);
}

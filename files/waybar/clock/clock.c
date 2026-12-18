// Waybar 0.16 CFFI ABI v2. The calendar lives in the clock's GTK tooltip.
#include <gtk/gtk.h>

const size_t wbcffi_version = 2;
typedef struct wbcffi_module Module;
typedef struct {
    Module *obj;
    const char *version;
    GtkContainer *(*root)(Module *);
    void (*update)(Module *);
} InitInfo;
typedef struct { const char *key, *value; } Entry;

static const char *const months[] = {
    "janvier", "février", "mars", "avril", "mai", "juin",
    "juillet", "août", "septembre", "octobre", "novembre", "décembre"
};
static const char *const weekdays[] = {
    "lundi", "mardi", "mercredi", "jeudi", "vendredi", "samedi", "dimanche"
};
static const char *const headings[] = {"Lu", "Ma", "Me", "Je", "Ve", "Sa", "Di"};

enum { CELL = 30, ROW = 20, HEADER = 43, WIDTH = 7 * CELL + 4 };
typedef struct {
    int year, month, first, count, today;
} Month;
typedef struct {
    GtkWidget *box, *label, *calendar;
    Month view;
    guint timer;
    int offset;
    double scroll;
} Clock;

static Month month_for(GDateTime *now, int offset) {
    g_autoptr(GDateTime) date = g_date_time_add_months(now, offset);
    int year = g_date_time_get_year(date), month = g_date_time_get_month(date);
    GDate first;
    g_date_clear(&first, 1);
    g_date_set_dmy(&first, 1, month, year);
    return (Month){year, month, g_date_get_weekday(&first) - 1,
                   g_date_get_days_in_month(month, year),
                   offset == 0 ? g_date_time_get_day_of_month(now) : 0};
}

static int height_for(Month m) {
    return HEADER + ROW * ((m.first + m.count + 6) / 7) + 2;
}

// Draw the outline only. Its interior keeps the tooltip's own background.
static void outline(cairo_t *cr, int x, int y) {
    const double r = 5.5;
    cairo_new_sub_path(cr);
    cairo_arc(cr, x+6, y-3, r, -G_PI_2, 0);
    cairo_arc(cr, x+6, y+3, r, 0, G_PI_2);
    cairo_arc(cr, x-6, y+3, r, G_PI_2, G_PI);
    cairo_arc(cr, x-6, y-3, r, G_PI, 3*G_PI_2);
    cairo_close_path(cr);
    cairo_set_line_width(cr, 1);
    cairo_stroke(cr);
}

static void text_at(cairo_t *cr, PangoLayout *layout, const char *text, int x, int y, gboolean center) {
    int w, h;
    pango_layout_set_text(layout, text, -1);
    pango_layout_get_pixel_size(layout, &w, &h);
    cairo_move_to(cr, center ? x - w / 2 : x, y - h / 2);
    pango_cairo_show_layout(cr, layout);
}

static void paint(cairo_t *cr, Month m, GdkRGBA ink, GdkRGBA gold, GdkRGBA blue) {
    g_autoptr(PangoLayout) layout = pango_cairo_create_layout(cr);
    g_autoptr(PangoFontDescription) font = pango_font_description_from_string("Adwaita Sans Bold 15px");
    pango_layout_set_font_description(layout, font);
    g_autofree char *initial = g_utf8_strup(months[m.month-1], 1);
    g_autofree char *title = g_strdup_printf("%s%s %d", initial, months[m.month-1]+1, m.year);
    gdk_cairo_set_source_rgba(cr, &ink);
    text_at(cr, layout, title, 7, 11, FALSE);

    pango_font_description_set_absolute_size(font, 12 * PANGO_SCALE);
    pango_font_description_set_weight(font, PANGO_WEIGHT_SEMIBOLD);
    pango_layout_set_font_description(layout, font);
    gdk_cairo_set_source_rgba(cr, &blue);
    for (int col = 0; col < 7; col++)
        text_at(cr, layout, headings[col], 2 + CELL/2 + CELL*col, 32, TRUE);

    ink.alpha *= 0.87;
    pango_font_description_set_absolute_size(font, 13 * PANGO_SCALE);
    for (int day = 1; day <= m.count; day++) {
        int slot = m.first + day - 1;
        int x = 2 + CELL/2 + CELL*(slot%7), y = HEADER + ROW/2 + ROW*(slot/7);
        gboolean today = day == m.today;
        gdk_cairo_set_source_rgba(cr, today ? &gold : &ink);
        if (today) outline(cr, x, y);
        pango_font_description_set_weight(font, today ? PANGO_WEIGHT_BOLD : PANGO_WEIGHT_MEDIUM);
        pango_layout_set_font_description(layout, font);
        char number[4];
        g_snprintf(number, sizeof number, "%d", day);
        text_at(cr, layout, number, x, y, TRUE);
    }
}

static GdkRGBA theme(Clock *clock, const char *name, const char *fallback) {
    GdkRGBA color;
    if (!gtk_style_context_lookup_color(gtk_widget_get_style_context(clock->label), name, &color))
        gdk_rgba_parse(&color, fallback);
    return color;
}

static gboolean draw(GtkWidget *widget G_GNUC_UNUSED, cairo_t *cr, Clock *clock) {
    paint(cr, clock->view, theme(clock, "first", "#eeeae2"),
          theme(clock, "second", "#e0b04a"), theme(clock, "third", "#7692ac"));
    return TRUE;
}

static void update_month(Clock *clock, GDateTime *now) {
    clock->view = month_for(now, clock->offset);
    gtk_widget_set_size_request(clock->calendar, WIDTH, height_for(clock->view));
    gtk_widget_queue_draw(clock->calendar);
}

static gboolean tick(gpointer data) {
    Clock *clock = data;
    g_autoptr(GDateTime) now = g_date_time_new_now_local();
    GdkRGBA color = theme(clock, "second", "#e0b04a");
    g_autofree char *text = g_strdup_printf(
        "<span weight='600' font_features='tnum=1'>%02d:%02d</span>  "
        "<span foreground='#%02x%02x%02x' size='80%%'>•</span>  "
        "<span alpha='66%%' size='90%%'>%s %2d %s</span>",
        g_date_time_get_hour(now), g_date_time_get_minute(now),
        (unsigned)(color.red*255+0.5), (unsigned)(color.green*255+0.5), (unsigned)(color.blue*255+0.5),
        weekdays[g_date_time_get_day_of_week(now)-1], g_date_time_get_day_of_month(now),
        months[g_date_time_get_month(now)-1]);
    gtk_label_set_markup(GTK_LABEL(clock->label), text);
    update_month(clock, now);
    guint ms = (60 - g_date_time_get_second(now))*1000 - g_date_time_get_microsecond(now)/1000;
    clock->timer = g_timeout_add(ms + 5, tick, clock);
    return G_SOURCE_REMOVE;
}

static gboolean tooltip(GtkWidget *box G_GNUC_UNUSED, gint x G_GNUC_UNUSED, gint y G_GNUC_UNUSED,
                        gboolean keyboard G_GNUC_UNUSED, GtkTooltip *tip, Clock *clock) {
    gtk_tooltip_set_custom(tip, clock->calendar);
    return TRUE;
}

static gboolean scroll_month(GtkWidget *box, GdkEventScroll *event, Clock *clock) {
    if (event->direction == GDK_SCROLL_SMOOTH) clock->scroll += event->delta_y;
    else if (event->direction == GDK_SCROLL_UP) clock->scroll = -1;
    else if (event->direction == GDK_SCROLL_DOWN) clock->scroll = 1;
    if (clock->scroll >= 1 || clock->scroll <= -1) {
        clock->offset = CLAMP(clock->offset + (clock->scroll < 0 ? -1 : 1), -1200, 1200);
        clock->scroll = 0;
        g_autoptr(GDateTime) now = g_date_time_new_now_local();
        update_month(clock, now);
        gtk_widget_trigger_tooltip_query(box);
    }
    return TRUE;
}

static gboolean leave(GtkWidget *box G_GNUC_UNUSED, GdkEventCrossing *event, Clock *clock) {
    if (event->detail == GDK_NOTIFY_INFERIOR) return FALSE;
    clock->scroll = 0;
    if (clock->offset) {
        clock->offset = 0;
        g_autoptr(GDateTime) now = g_date_time_new_now_local();
        update_month(clock, now);
    }
    return FALSE;
}

void *wbcffi_init(const InitInfo *info, const Entry *entries G_GNUC_UNUSED, size_t count G_GNUC_UNUSED) {
    Clock *clock = g_new0(Clock, 1);
    clock->box = g_object_ref_sink(gtk_event_box_new());
    gtk_event_box_set_visible_window(GTK_EVENT_BOX(clock->box), FALSE);
    clock->label = gtk_label_new(NULL);
    gtk_widget_set_name(clock->label, "clock");
    gtk_container_add(GTK_CONTAINER(clock->box), clock->label);
    gtk_container_add(info->root(info->obj), clock->box);
    clock->calendar = g_object_ref_sink(gtk_drawing_area_new());
    g_signal_connect(clock->calendar, "draw", G_CALLBACK(draw), clock);
    gtk_widget_show(clock->calendar);
    gtk_widget_set_has_tooltip(clock->box, TRUE);
    gtk_widget_add_events(clock->box, GDK_LEAVE_NOTIFY_MASK | GDK_SCROLL_MASK | GDK_SMOOTH_SCROLL_MASK);
    g_signal_connect(clock->box, "query-tooltip", G_CALLBACK(tooltip), clock);
    g_signal_connect(clock->box, "scroll-event", G_CALLBACK(scroll_month), clock);
    g_signal_connect(clock->box, "leave-notify-event", G_CALLBACK(leave), clock);
    tick(clock);
    gtk_widget_show_all(clock->box);
    return clock;
}

void wbcffi_deinit(Clock *clock) {
    g_source_remove(clock->timer);
    g_signal_handlers_disconnect_by_data(clock->box, clock);
    g_signal_handlers_disconnect_by_data(clock->calendar, clock);
    gtk_widget_destroy(clock->calendar);
    gtk_widget_destroy(clock->box);
    g_object_unref(clock->calendar);
    g_object_unref(clock->box);
    g_free(clock);
}

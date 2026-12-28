#include "my_application.h"

#include <cstdint>
#include <cstring>
#include <flutter_linux/flutter_linux.h>
#ifdef GDK_WINDOWING_X11
#include <gdk/gdkx.h>
#endif

#include "flutter/generated_plugin_registrant.h"

struct _MyApplication {
  GtkApplication parent_instance;
  char** dart_entrypoint_arguments;
  gchar* pending_initial_pdf_path;
  FlMethodChannel* intent_channel;
  FlMethodChannel* desktop_channel;
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

static gchar* resolve_pdf_argument(const gchar* raw) {
  if (raw == nullptr || raw[0] == '\0' || raw[0] == '-') {
    return nullptr;
  }

  g_autofree gchar* candidate = nullptr;
  if (g_str_has_prefix(raw, "file://")) {
    candidate = g_filename_from_uri(raw, nullptr, nullptr);
  } else if (g_path_is_absolute(raw)) {
    candidate = g_strdup(raw);
  } else {
    g_autofree gchar* cwd = g_get_current_dir();
    candidate = g_build_filename(cwd, raw, nullptr);
  }

  if (candidate == nullptr) {
    return nullptr;
  }

  const gsize len = strlen(candidate);
  if (len < 4u || g_ascii_strcasecmp(candidate + len - 4u, ".pdf") != 0) {
    return nullptr;
  }
  if (!g_file_test(candidate, G_FILE_TEST_IS_REGULAR)) {
    return nullptr;
  }
  return g_steal_pointer(&candidate);
}

static void dispatch_incoming_pdf(MyApplication* self, const gchar* path) {
  if (path == nullptr || path[0] == '\0') {
    return;
  }
  if (self->intent_channel != nullptr) {
    g_autoptr(FlValue) arg = fl_value_new_string(path);
    fl_method_channel_invoke_method(self->intent_channel, "onOpenExternalPdf",
                                    arg, nullptr, nullptr, nullptr);
  } else {
    g_free(self->pending_initial_pdf_path);
    self->pending_initial_pdf_path = g_strdup(path);
  }
}

static void intent_method_call_cb(FlMethodChannel* channel,
                                  FlMethodCall* method_call,
                                  gpointer user_data) {
  (void)channel;
  MyApplication* self = MY_APPLICATION(user_data);
  const gchar* method = fl_method_call_get_name(method_call);
  g_autoptr(FlMethodResponse) response = nullptr;

  if (g_strcmp0(method, "consumeInitialPdfPath") == 0) {
    if (self->pending_initial_pdf_path != nullptr) {
      g_autoptr(FlValue) val =
          fl_value_new_string(self->pending_initial_pdf_path);
      g_clear_pointer(&self->pending_initial_pdf_path, g_free);
      response = FL_METHOD_RESPONSE(fl_method_success_response_new(val));
    } else {
      g_autoptr(FlValue) val = fl_value_new_null();
      response = FL_METHOD_RESPONSE(fl_method_success_response_new(val));
    }
  } else {
    response = FL_METHOD_RESPONSE(fl_method_not_implemented_response_new());
  }

  g_autoptr(GError) error = nullptr;
  fl_method_call_respond(method_call, response, &error);
}

static void on_clipboard_image_received(GtkClipboard* clipboard,
                                        GdkPixbuf* pixbuf,
                                        gpointer user_data) {
  (void)clipboard;
  g_autoptr(FlMethodCall) method_call = FL_METHOD_CALL(user_data);
  g_autoptr(FlMethodResponse) response = nullptr;

  if (pixbuf != nullptr) {
    gchar* png_buf = nullptr;
    gsize png_len = 0;
    if (gdk_pixbuf_save_to_buffer(pixbuf, &png_buf, &png_len, "png", nullptr,
                                  nullptr) &&
        png_buf != nullptr && png_len > 0) {
      g_autoptr(FlValue) bytes_val = fl_value_new_uint8_list(
          reinterpret_cast<const uint8_t*>(png_buf), png_len);
      response = FL_METHOD_RESPONSE(fl_method_success_response_new(bytes_val));
      g_free(png_buf);
    }
  }

  if (response == nullptr) {
    g_autoptr(FlValue) null_val = fl_value_new_null();
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(null_val));
  }

  g_autoptr(GError) error = nullptr;
  fl_method_call_respond(method_call, response, &error);
}

static void desktop_method_call_cb(FlMethodChannel* channel,
                                   FlMethodCall* method_call,
                                   gpointer user_data) {
  (void)channel;
  (void)user_data;
  const gchar* method = fl_method_call_get_name(method_call);

  if (g_strcmp0(method, "getClipboardImage") == 0) {
    GtkClipboard* clipboard = gtk_clipboard_get(GDK_SELECTION_CLIPBOARD);
    gtk_clipboard_request_image(clipboard, on_clipboard_image_received,
                                g_object_ref(method_call));
    return;
  }

  g_autoptr(FlMethodResponse) response = nullptr;
  if (g_strcmp0(method, "openUrl") == 0) {
    gboolean ok = FALSE;
    FlValue* args = fl_method_call_get_args(method_call);
    if (args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_MAP) {
      FlValue* url_val = fl_value_lookup_string(args, "url");
      if (url_val != nullptr &&
          fl_value_get_type(url_val) == FL_VALUE_TYPE_STRING) {
        const gchar* url = fl_value_get_string(url_val);
        if (url != nullptr && (g_str_has_prefix(url, "http://") ||
                               g_str_has_prefix(url, "https://"))) {
          ok = g_app_info_launch_default_for_uri(url, nullptr, nullptr);
        }
      }
    }
    g_autoptr(FlValue) res_val = fl_value_new_bool(ok);
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(res_val));
  } else if (g_strcmp0(method, "openFile") == 0) {
    gboolean ok = FALSE;
    FlValue* args = fl_method_call_get_args(method_call);
    if (args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_MAP) {
      FlValue* path_val = fl_value_lookup_string(args, "path");
      if (path_val != nullptr &&
          fl_value_get_type(path_val) == FL_VALUE_TYPE_STRING) {
        const gchar* path = fl_value_get_string(path_val);
        if (path != nullptr && path[0] != '\0' &&
            g_file_test(path, G_FILE_TEST_IS_REGULAR)) {
          g_autofree gchar* file_uri =
              g_filename_to_uri(path, nullptr, nullptr);
          if (file_uri != nullptr) {
            ok = g_app_info_launch_default_for_uri(file_uri, nullptr, nullptr);
          }
        }
      }
    }
    g_autoptr(FlValue) res_val = fl_value_new_bool(ok);
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(res_val));
  } else {
    response = FL_METHOD_RESPONSE(fl_method_not_implemented_response_new());
  }

  g_autoptr(GError) error = nullptr;
  fl_method_call_respond(method_call, response, &error);
}

static void on_drag_data_received(GtkWidget* widget,
                                  GdkDragContext* context,
                                  gint x,
                                  gint y,
                                  GtkSelectionData* data,
                                  guint info,
                                  guint time,
                                  gpointer user_data) {
  (void)widget;
  (void)x;
  (void)y;
  (void)info;
  MyApplication* self = MY_APPLICATION(user_data);
  gboolean handled = FALSE;
  gchar** uris = gtk_selection_data_get_uris(data);
  if (uris != nullptr) {
    for (int i = 0; uris[i] != nullptr; i++) {
      g_autofree gchar* resolved = resolve_pdf_argument(uris[i]);
      if (resolved != nullptr) {
        dispatch_incoming_pdf(self, resolved);
        handled = TRUE;
      }
    }
    g_strfreev(uris);
  }
  gtk_drag_finish(context, handled, FALSE, time);
}

// Called when first Flutter frame received.
static void first_frame_cb(MyApplication* self, FlView* view) {
  gtk_widget_show(gtk_widget_get_toplevel(GTK_WIDGET(view)));
}

// Reduce Ubuntu/GNOME GtkHeaderBar padding and height so the window title bar
// stays compact while preserving Wayland/X11 window controls.
static void apply_compact_header_bar_style(GtkWindow* window,
                                           GtkHeaderBar* header_bar) {
  gtk_style_context_add_class(
      gtk_widget_get_style_context(GTK_WIDGET(header_bar)),
      "compact-headerbar");

  static gboolean css_registered = FALSE;
  if (css_registered) {
    return;
  }

  static const gchar* kCompactHeaderBarCss =
      "headerbar.compact-headerbar,"
      "headerbar.compact-headerbar.titlebar {"
      "  min-height: 28px;"
      "  padding-top: 2px;"
      "  padding-bottom: 2px;"
      "  padding-left: 8px;"
      "  padding-right: 8px;"
      "}"
      "headerbar.compact-headerbar .title {"
      "  padding-top: 0;"
      "  padding-bottom: 0;"
      "}"
      "headerbar.compact-headerbar button,"
      "headerbar.compact-headerbar button.titlebutton {"
      "  min-height: 22px;"
      "  min-width: 22px;"
      "  margin-top: 0;"
      "  margin-bottom: 0;"
      "  padding: 2px;"
      "}";

  GtkCssProvider* css_provider = gtk_css_provider_new();
  g_autoptr(GError) error = nullptr;
  if (gtk_css_provider_load_from_data(css_provider, kCompactHeaderBarCss, -1,
                                      &error)) {
    GdkScreen* screen = gtk_window_get_screen(window);
    if (screen != nullptr) {
      gtk_style_context_add_provider_for_screen(
          screen, GTK_STYLE_PROVIDER(css_provider),
          GTK_STYLE_PROVIDER_PRIORITY_APPLICATION);
      css_registered = TRUE;
    }
  } else if (error != nullptr) {
    g_warning("Failed to load compact header bar CSS: %s", error->message);
  }
  g_object_unref(css_provider);
}

// Implements GApplication::activate.
static void my_application_activate(GApplication* application) {
  MyApplication* self = MY_APPLICATION(application);
  GtkWindow* window =
      GTK_WINDOW(gtk_application_window_new(GTK_APPLICATION(application)));

  // Use a header bar when running in GNOME as this is the common style used
  // by applications and is the setup most users will be using (e.g. Ubuntu
  // desktop).
  // If running on X and not using GNOME then just use a traditional title bar
  // in case the window manager does more exotic layout, e.g. tiling.
  // If running on Wayland assume the header bar will work (may need changing
  // if future cases occur).
  gboolean use_header_bar = TRUE;
#ifdef GDK_WINDOWING_X11
  GdkScreen* screen = gtk_window_get_screen(window);
  if (GDK_IS_X11_SCREEN(screen)) {
    const gchar* wm_name = gdk_x11_screen_get_window_manager_name(screen);
    if (g_strcmp0(wm_name, "GNOME Shell") != 0) {
      use_header_bar = FALSE;
    }
  }
#endif
  if (use_header_bar) {
    GtkHeaderBar* header_bar = GTK_HEADER_BAR(gtk_header_bar_new());
    gtk_widget_show(GTK_WIDGET(header_bar));
    gtk_header_bar_set_title(header_bar, "PDFREOR");
    gtk_header_bar_set_has_subtitle(header_bar, FALSE);
    gtk_header_bar_set_show_close_button(header_bar, TRUE);
    apply_compact_header_bar_style(window, header_bar);
    gtk_window_set_titlebar(window, GTK_WIDGET(header_bar));
  } else {
    gtk_window_set_title(window, "PDFREOR");
  }

  gtk_window_set_default_size(window, 1280, 800);
  gtk_widget_set_size_request(GTK_WIDGET(window), 720, 520);

  GtkTargetEntry drop_targets[] = {
      {const_cast<gchar*>("text/uri-list"), 0, 0},
  };
  gtk_drag_dest_set(GTK_WIDGET(window), GTK_DEST_DEFAULT_ALL, drop_targets, 1,
                    GDK_ACTION_COPY);
  g_signal_connect(window, "drag-data-received",
                   G_CALLBACK(on_drag_data_received), self);

  g_autoptr(FlDartProject) project = fl_dart_project_new();
  fl_dart_project_set_dart_entrypoint_arguments(
      project, self->dart_entrypoint_arguments);

  FlView* view = fl_view_new(project);
  GdkRGBA background_color;
  // Background defaults to black, override it here if necessary, e.g. #00000000
  // for transparent.
  gdk_rgba_parse(&background_color, "#000000");
  fl_view_set_background_color(view, &background_color);
  gtk_widget_show(GTK_WIDGET(view));
  gtk_container_add(GTK_CONTAINER(window), GTK_WIDGET(view));

  // Show the window when Flutter renders.
  // Requires the view to be realized so we can start rendering.
  g_signal_connect_swapped(view, "first-frame", G_CALLBACK(first_frame_cb),
                           self);
  gtk_widget_realize(GTK_WIDGET(view));

  fl_register_plugins(FL_PLUGIN_REGISTRY(view));

  FlBinaryMessenger* messenger =
      fl_engine_get_binary_messenger(fl_view_get_engine(view));
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();

  g_clear_object(&self->intent_channel);
  self->intent_channel = fl_method_channel_new(
      messenger, "com.yin.pdfreor/intent", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(
      self->intent_channel, intent_method_call_cb, self, nullptr);

  g_clear_object(&self->desktop_channel);
  self->desktop_channel = fl_method_channel_new(
      messenger, "com.yin.pdfreor/desktop", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(
      self->desktop_channel, desktop_method_call_cb, self, nullptr);

  gtk_widget_grab_focus(GTK_WIDGET(view));
}

// Implements GApplication::local_command_line.
static gboolean my_application_local_command_line(GApplication* application,
                                                  gchar*** arguments,
                                                  int* exit_status) {
  MyApplication* self = MY_APPLICATION(application);
  // Strip out the first argument as it is the binary name.
  self->dart_entrypoint_arguments = g_strdupv(*arguments + 1);
  if (self->dart_entrypoint_arguments != nullptr) {
    for (int i = 0; self->dart_entrypoint_arguments[i] != nullptr; i++) {
      g_autofree gchar* resolved =
          resolve_pdf_argument(self->dart_entrypoint_arguments[i]);
      if (resolved != nullptr) {
        g_free(self->pending_initial_pdf_path);
        self->pending_initial_pdf_path = g_steal_pointer(&resolved);
        break;
      }
    }
  }

  g_autoptr(GError) error = nullptr;
  if (!g_application_register(application, nullptr, &error)) {
    g_warning("Failed to register: %s", error->message);
    *exit_status = 1;
    return TRUE;
  }

  g_application_activate(application);
  *exit_status = 0;

  return TRUE;
}

// Implements GApplication::startup.
static void my_application_startup(GApplication* application) {
  // MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application startup.

  G_APPLICATION_CLASS(my_application_parent_class)->startup(application);
}

// Implements GApplication::shutdown.
static void my_application_shutdown(GApplication* application) {
  // MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application shutdown.

  G_APPLICATION_CLASS(my_application_parent_class)->shutdown(application);
}

// Implements GObject::dispose.
static void my_application_dispose(GObject* object) {
  MyApplication* self = MY_APPLICATION(object);
  g_clear_object(&self->intent_channel);
  g_clear_object(&self->desktop_channel);
  g_clear_pointer(&self->pending_initial_pdf_path, g_free);
  g_clear_pointer(&self->dart_entrypoint_arguments, g_strfreev);
  G_OBJECT_CLASS(my_application_parent_class)->dispose(object);
}

static void my_application_class_init(MyApplicationClass* klass) {
  G_APPLICATION_CLASS(klass)->activate = my_application_activate;
  G_APPLICATION_CLASS(klass)->local_command_line =
      my_application_local_command_line;
  G_APPLICATION_CLASS(klass)->startup = my_application_startup;
  G_APPLICATION_CLASS(klass)->shutdown = my_application_shutdown;
  G_OBJECT_CLASS(klass)->dispose = my_application_dispose;
}

static void my_application_init(MyApplication* self) {}

MyApplication* my_application_new() {
  // Set the program name to the application ID, which helps various systems
  // like GTK and desktop environments map this running application to its
  // corresponding .desktop file. This ensures better integration by allowing
  // the application to be recognized beyond its binary name.
  g_set_prgname(APPLICATION_ID);

  return MY_APPLICATION(g_object_new(my_application_get_type(),
                                     "application-id", APPLICATION_ID, "flags",
                                     G_APPLICATION_NON_UNIQUE, nullptr));
}

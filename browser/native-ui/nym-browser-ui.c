/*
 * NYMrt Browser v2.0 — Standalone Native Red Team Browser
 * UI Shell: GTK3 + WebKit2GTK 4.1 (zero Firefox chrome, ~150-220 MB RAM)
 * Backend:  Zero-dependency Rust binary (/usr/local/bin/nym-browser-core)
 *
 * Compile:
 *   gcc -O2 -Wno-deprecated-declarations nym-browser-ui.c \
 *       $(pkg-config --cflags --libs gtk+-3.0 webkit2gtk-4.1) \
 *       -o /usr/local/bin/nym-browser
 */

#include <gtk/gtk.h>
#include <webkit2/webkit2.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <ctype.h>

#define STARTPAGE_URI "file:///opt/nymrt/browser/startpage.html"
#define ENGINES_JSON  "/opt/nymrt/browser/engines.json"
#define CORE_BIN      "/usr/local/bin/nym-browser-core"

typedef struct {
    char bang[32];
    char url[512];
} EngineEntry;

typedef struct {
    GtkWidget *window;
    GtkWidget *notebook;
    GtkWidget *url_entry;
    GtkWidget *proxy_combo;
    GtkWidget *role_combo;
    GtkWidget *scope_toggle;
    GtkWidget *paned;
    GtkWidget *workbench;
    GtkWidget *status_label;
    GtkWidget *recon_view;
    GtkWidget *history_store;
    GtkWidget *history_tree;
    GtkWidget *codec_in;
    GtkWidget *codec_out;
    GtkWidget *inspect_view;

    gchar *target_host;
    gchar *current_role;
    WebKitWebsiteDataManager *data_mgr;
    EngineEntry engines[96];
    int engine_count;
} AppState;

static const char *NYM_CSS =
    "window, box, notebook, headerbar { background: #1e1e2e; color: #cdd6f4; font-family: 'JetBrains Mono', monospace; font-size: 11px; }"
    "#nym-toolbar { background: #181825; border-bottom: 1px solid #313244; padding: 4px 6px; }"
    "#nym-brand { color: #f38ba8; font-weight: 800; font-size: 12px; padding: 0 8px 0 4px; }"
    "#nym-url { background: #11111b; color: #cdd6f4; border: 1px solid #313244; border-radius: 5px; padding: 4px 8px; }"
    "#nym-url:focus { border-color: #89b4fa; }"
    "button { background: #313244; color: #cdd6f4; border: 1px solid #45475a; border-radius: 4px; padding: 3px 7px; }"
    "button:hover { border-color: #89b4fa; color: #89b4fa; }"
    "button.nym-danger { background: #3b1f2b; border-color: #f38ba8; color: #f38ba8; }"
    "button.nym-scope:checked { background: #f9e2af; color: #181825; border-color: #f9e2af; font-weight: 700; }"
    "combobox button { padding: 2px 6px; font-size: 10px; }"
    "textview, textview text { background: #11111b; color: #cdd6f4; font-family: 'JetBrains Mono', monospace; font-size: 11px; }"
    "treeview { background: #11111b; color: #cdd6f4; font-size: 11px; }"
    "notebook tab { background: #181825; color: #a6adc8; padding: 3px 8px; }"
    "notebook tab:checked { background: #313244; color: #89b4fa; font-weight: 700; }"
    "#nym-status { background: #11111b; color: #94e2d5; padding: 2px 8px; font-size: 10px; border-top: 1px solid #313244; }";

/* ---------------- Utility helpers ---------------- */

static void set_status(AppState *app, const char *msg) {
    gtk_label_set_text(GTK_LABEL(app->status_label), msg ? msg : "");
}

static void set_textview(GtkWidget *tv, const char *text) {
    GtkTextBuffer *buf = gtk_text_view_get_buffer(GTK_TEXT_VIEW(tv));
    gtk_text_buffer_set_text(buf, text ? text : "", -1);
}

static gchar *get_textview(GtkWidget *tv) {
    GtkTextBuffer *buf = gtk_text_view_get_buffer(GTK_TEXT_VIEW(tv));
    GtkTextIter s, e;
    gtk_text_buffer_get_bounds(buf, &s, &e);
    return gtk_text_buffer_get_text(buf, &s, &e, FALSE);
}

static gchar *run_core_with_stdin(const char *arg, const char *stdin_data) {
    gchar *cmd = g_strdup_printf("%s %s", CORE_BIN, arg);
    FILE *fp = NULL;
    gchar *in_path = NULL;
    if (stdin_data && *stdin_data) {
        gint fd = g_file_open_tmp("nym_in_XXXXXX", &in_path, NULL);
        if (fd >= 0) {
            (void)write(fd, stdin_data, strlen(stdin_data));
            close(fd);
            g_free(cmd);
            cmd = g_strdup_printf("%s %s < '%s'", CORE_BIN, arg, in_path);
        }
    }
    fp = popen(cmd, "r");
    g_free(cmd);
    if (!fp) {
        if (in_path) { unlink(in_path); g_free(in_path); }
        return g_strdup("[error] failed to run nym-browser-core");
    }
    GString *out = g_string_new("");
    char buf[4096];
    size_t n;
    while ((n = fread(buf, 1, sizeof(buf), fp)) > 0) {
        g_string_append_len(out, buf, (gssize)n);
    }
    pclose(fp);
    if (in_path) { unlink(in_path); g_free(in_path); }
    return g_string_free(out, FALSE);
}

static void load_target(AppState *app) {
    g_free(app->target_host);
    gchar *t = run_core_with_stdin("--target", NULL);
    g_strstrip(t);
    app->target_host = t;
}

static void load_engines(AppState *app) {
    gchar *contents = NULL;
    app->engine_count = 0;
    if (!g_file_get_contents(ENGINES_JSON, &contents, NULL, NULL)) {
        return;
    }
    const char *p = contents;
    while ((p = strstr(p, "\"bang\"")) != NULL && app->engine_count < 96) {
        const char *q1 = strchr(p + 6, '"');
        if (!q1) break;
        q1++;
        const char *q2 = strchr(q1, '"');
        if (!q2) break;
        size_t blen = (size_t)(q2 - q1);
        if (blen >= sizeof(app->engines[0].bang)) blen = sizeof(app->engines[0].bang) - 1;
        memcpy(app->engines[app->engine_count].bang, q1, blen);
        app->engines[app->engine_count].bang[blen] = '\0';

        const char *up = strstr(q2, "\"url\"");
        if (!up) break;
        const char *u1 = strchr(up + 5, '"');
        if (!u1) break;
        u1++;
        const char *u2 = strchr(u1, '"');
        if (!u2) break;
        size_t ulen = (size_t)(u2 - u1);
        if (ulen >= sizeof(app->engines[0].url)) ulen = sizeof(app->engines[0].url) - 1;
        memcpy(app->engines[app->engine_count].url, u1, ulen);
        app->engines[app->engine_count].url[ulen] = '\0';

        app->engine_count++;
        p = u2 + 1;
    }
    g_free(contents);
}

static gchar *resolve_input_url(AppState *app, const char *raw) {
    gchar *s = g_strstrip(g_strdup(raw ? raw : ""));
    if (!*s) {
        g_free(s);
        return g_strdup(STARTPAGE_URI);
    }
    if (s[0] == '@') {
        gchar *space = strchr(s, ' ');
        gchar *bang = space ? g_strndup(s, (gsize)(space - s)) : g_strdup(s);
        const char *query = space ? space + 1 : "";
        for (int i = 0; i < app->engine_count; i++) {
            if (g_ascii_strcasecmp(app->engines[i].bang, bang) == 0) {
                gchar *enc = g_uri_escape_string(query, NULL, FALSE);
                gchar *pos = strstr(app->engines[i].url, "{q}");
                gchar *final_url = NULL;
                if (pos) {
                    gchar *pre = g_strndup(app->engines[i].url, (gsize)(pos - app->engines[i].url));
                    final_url = g_strdup_printf("%s%s%s", pre, enc, pos + 3);
                    g_free(pre);
                } else {
                    final_url = g_strdup(app->engines[i].url);
                }
                g_free(enc);
                g_free(bang);
                g_free(s);
                return final_url;
            }
        }
        g_free(bang);
    }
    if (g_str_has_prefix(s, "http://") || g_str_has_prefix(s, "https://") ||
        g_str_has_prefix(s, "file://") || g_str_has_prefix(s, "about:")) {
        return s;
    }
    if (!strchr(s, ' ') && strchr(s, '.')) {
        gchar *u = g_strdup_printf("https://%s", s);
        g_free(s);
        return u;
    }
    gchar *enc = g_uri_escape_string(s, NULL, FALSE);
    gchar *ddg = g_strdup_printf("https://duckduckgo.com/?q=%s", enc);
    g_free(enc);
    g_free(s);
    return ddg;
}

static WebKitWebView *active_webview(AppState *app) {
    int idx = gtk_notebook_get_current_page(GTK_NOTEBOOK(app->notebook));
    if (idx < 0) return NULL;
    return WEBKIT_WEB_VIEW(gtk_notebook_get_nth_page(GTK_NOTEBOOK(app->notebook), idx));
}

/* ---------------- Proxy handling ---------------- */

static void apply_proxy_mode(AppState *app, const char *mode) {
    if (!app->data_mgr) return;
    const char *proxy_uri = NULL;
    gchar *health = NULL;

    if (g_strcmp0(mode, "DIRECT") == 0) {
        webkit_website_data_manager_set_network_proxy_settings(
            app->data_mgr, WEBKIT_NETWORK_PROXY_MODE_NO_PROXY, NULL);
        set_status(app, "Proxy: DIRECT");
        return;
    } else if (g_strcmp0(mode, "BURP") == 0 || g_strcmp0(mode, "CAIDO") == 0) {
        proxy_uri = "http://127.0.0.1:8080";
    } else if (g_strcmp0(mode, "TOR") == 0) {
        proxy_uri = "socks5://127.0.0.1:9050";
    } else if (g_strcmp0(mode, "SOCKS") == 0) {
        proxy_uri = "socks5://127.0.0.1:1080";
    } else {
        /* AUTO mode: probe :8080 via Rust core */
        health = run_core_with_stdin("--health", NULL);
        if (strstr(health, "\"port_8080\":true")) {
            proxy_uri = "http://127.0.0.1:8080";
        } else if (strstr(health, "\"port_8081\":true")) {
            proxy_uri = "http://127.0.0.1:8081";
        } else {
            webkit_website_data_manager_set_network_proxy_settings(
                app->data_mgr, WEBKIT_NETWORK_PROXY_MODE_NO_PROXY, NULL);
            set_status(app, "Proxy: AUTO -> DIRECT (:8080 down)");
            g_free(health);
            return;
        }
        g_free(health);
    }

    const gchar *ignore[] = { "localhost", "127.0.0.1", NULL };
    WebKitNetworkProxySettings *settings = webkit_network_proxy_settings_new(proxy_uri, ignore);
    webkit_website_data_manager_set_network_proxy_settings(
        app->data_mgr, WEBKIT_NETWORK_PROXY_MODE_CUSTOM, settings);
    webkit_network_proxy_settings_free(settings);

    gchar *msg = g_strdup_printf("Proxy: %s -> %s", mode, proxy_uri);
    set_status(app, msg);
    g_free(msg);
}

static void on_proxy_changed(GtkComboBoxText *combo, gpointer user_data) {
    AppState *app = (AppState *)user_data;
    gchar *mode = gtk_combo_box_text_get_active_text(combo);
    if (mode) {
        apply_proxy_mode(app, mode);
        g_free(mode);
    }
}

/* ---------------- Role containers ---------------- */

static WebKitWebsiteDataManager *make_role_data_mgr(const char *role) {
    gchar *base = g_build_filename(g_get_home_dir(), ".nymrt-browser", "roles", role, "data", NULL);
    gchar *cache = g_build_filename(g_get_home_dir(), ".nymrt-browser", "roles", role, "cache", NULL);
    g_mkdir_with_parents(base, 0700);
    g_mkdir_with_parents(cache, 0700);
    WebKitWebsiteDataManager *mgr = webkit_website_data_manager_new(
        "base-data-directory", base,
        "base-cache-directory", cache,
        NULL);
    webkit_website_data_manager_set_tls_errors_policy(mgr, WEBKIT_TLS_ERRORS_POLICY_IGNORE);
    g_free(base);
    g_free(cache);
    return mgr;
}

/* ---------------- Scope guard ---------------- */

static gboolean is_in_scope(AppState *app, const char *uri) {
    if (!gtk_toggle_button_get_active(GTK_TOGGLE_BUTTON(app->scope_toggle))) return TRUE;
    if (!uri || g_str_has_prefix(uri, "file://") || g_str_has_prefix(uri, "about:")) return TRUE;
    if (!app->target_host || !*app->target_host) return TRUE;
    if (strstr(uri, "127.0.0.1") || strstr(uri, "localhost")) return TRUE;
    return strstr(uri, app->target_host) != NULL;
}

static gboolean on_decide_policy(WebKitWebView *view, WebKitPolicyDecision *decision,
                                 WebKitPolicyDecisionType type, gpointer user_data) {
    AppState *app = (AppState *)user_data;
    (void)view;
    if (type == WEBKIT_POLICY_DECISION_TYPE_NAVIGATION_ACTION) {
        WebKitNavigationPolicyDecision *nav = WEBKIT_NAVIGATION_POLICY_DECISION(decision);
        WebKitNavigationAction *action = webkit_navigation_policy_decision_get_navigation_action(nav);
        WebKitURIRequest *req = webkit_navigation_action_get_request(action);
        const char *uri = webkit_uri_request_get_uri(req);
        if (!is_in_scope(app, uri)) {
            gchar *msg = g_strdup_printf("SCOPE BLOCKED: %s", uri);
            set_status(app, msg);
            g_free(msg);
            webkit_policy_decision_ignore(decision);
            return TRUE;
        }
    }
    return FALSE;
}

/* ---------------- Tab management ---------------- */

static void on_tab_close(GtkButton *btn, gpointer user_data) {
    AppState *app = (AppState *)user_data;
    GtkWidget *page = GTK_WIDGET(g_object_get_data(G_OBJECT(btn), "page"));
    int idx = gtk_notebook_page_num(GTK_NOTEBOOK(app->notebook), page);
    if (idx >= 0 && gtk_notebook_get_n_pages(GTK_NOTEBOOK(app->notebook)) > 1) {
        gtk_notebook_remove_page(GTK_NOTEBOOK(app->notebook), idx);
    }
}

static void on_uri_changed(GObject *obj, GParamSpec *pspec, gpointer user_data) {
    (void)pspec;
    AppState *app = (AppState *)user_data;
    if (WEBKIT_WEB_VIEW(obj) == active_webview(app)) {
        const char *uri = webkit_web_view_get_uri(WEBKIT_WEB_VIEW(obj));
        if (uri) gtk_entry_set_text(GTK_ENTRY(app->url_entry), uri);
    }
}

static void on_title_changed(GObject *obj, GParamSpec *pspec, gpointer user_data) {
    (void)pspec;
    GtkWidget *label = GTK_WIDGET(user_data);
    const char *title = webkit_web_view_get_title(WEBKIT_WEB_VIEW(obj));
    if (title && *title) {
        gchar *short_t = g_strndup(title, 22);
        gtk_label_set_text(GTK_LABEL(label), short_t);
        g_free(short_t);
    }
}

static void on_resource_load(WebKitWebView *view, WebKitWebResource *res,
                             WebKitURIRequest *req, gpointer user_data) {
    (void)view; (void)res;
    AppState *app = (AppState *)user_data;
    const char *uri = webkit_uri_request_get_uri(req);
    if (!uri || g_str_has_prefix(uri, "file://") || g_str_has_prefix(uri, "data:")) return;
    GtkTreeIter iter;
    gtk_list_store_prepend(GTK_LIST_STORE(app->history_store), &iter);
    gtk_list_store_set(GTK_LIST_STORE(app->history_store), &iter, 0, uri, -1);
}

static void add_tab(AppState *app, const char *uri) {
    WebKitWebContext *ctx = webkit_web_context_new_with_website_data_manager(app->data_mgr);
    webkit_web_context_set_tls_errors_policy(ctx, WEBKIT_TLS_ERRORS_POLICY_IGNORE);
    WebKitWebView *view = WEBKIT_WEB_VIEW(webkit_web_view_new_with_context(ctx));
    g_object_unref(ctx);

    WebKitSettings *ws = webkit_web_view_get_settings(view);
    webkit_settings_set_enable_developer_extras(ws, TRUE);
    webkit_settings_set_enable_webrtc(ws, FALSE);
    webkit_settings_set_enable_dns_prefetching(ws, FALSE);
    webkit_settings_set_hardware_acceleration_policy(ws, WEBKIT_HARDWARE_ACCELERATION_POLICY_NEVER);

    GtkWidget *tab_box = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 4);
    GtkWidget *tab_lbl = gtk_label_new("NYMrt");
    GtkWidget *close_btn = gtk_button_new_with_label("×");
    gtk_button_set_relief(GTK_BUTTON(close_btn), GTK_RELIEF_NONE);
    g_object_set_data(G_OBJECT(close_btn), "page", view);
    g_signal_connect(close_btn, "clicked", G_CALLBACK(on_tab_close), app);
    gtk_box_pack_start(GTK_BOX(tab_box), tab_lbl, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(tab_box), close_btn, FALSE, FALSE, 0);
    gtk_widget_show_all(tab_box);

    g_signal_connect(view, "notify::uri", G_CALLBACK(on_uri_changed), app);
    g_signal_connect(view, "notify::title", G_CALLBACK(on_title_changed), tab_lbl);
    g_signal_connect(view, "decide-policy", G_CALLBACK(on_decide_policy), app);
    g_signal_connect(view, "resource-load-started", G_CALLBACK(on_resource_load), app);

    int idx = gtk_notebook_append_page(GTK_NOTEBOOK(app->notebook), GTK_WIDGET(view), tab_box);
    gtk_widget_show(GTK_WIDGET(view));
    gtk_notebook_set_current_page(GTK_NOTEBOOK(app->notebook), idx);
    webkit_web_view_load_uri(view, uri ? uri : STARTPAGE_URI);
}

/* ---------------- Toolbar callbacks ---------------- */

static void on_url_activate(GtkEntry *entry, gpointer user_data) {
    AppState *app = (AppState *)user_data;
    WebKitWebView *v = active_webview(app);
    if (!v) return;
    gchar *target = resolve_input_url(app, gtk_entry_get_text(entry));
    webkit_web_view_load_uri(v, target);
    g_free(target);
}

static void on_back(GtkButton *b, gpointer d)    { (void)b; WebKitWebView *v = active_webview(d); if (v) webkit_web_view_go_back(v); }
static void on_fwd(GtkButton *b, gpointer d)     { (void)b; WebKitWebView *v = active_webview(d); if (v) webkit_web_view_go_forward(v); }
static void on_reload(GtkButton *b, gpointer d)  { (void)b; WebKitWebView *v = active_webview(d); if (v) webkit_web_view_reload(v); }
static void on_home(GtkButton *b, gpointer d)    { (void)b; WebKitWebView *v = active_webview(d); if (v) webkit_web_view_load_uri(v, STARTPAGE_URI); }
static void on_newtab(GtkButton *b, gpointer d)  { (void)b; add_tab((AppState *)d, STARTPAGE_URI); }

static void on_role_changed(GtkComboBoxText *combo, gpointer user_data) {
    AppState *app = (AppState *)user_data;
    gchar *role = gtk_combo_box_text_get_active_text(combo);
    if (!role) return;
    g_free(app->current_role);
    app->current_role = role;
    if (app->data_mgr) g_object_unref(app->data_mgr);
    app->data_mgr = make_role_data_mgr(app->current_role);
    gchar *pmode = gtk_combo_box_text_get_active_text(GTK_COMBO_BOX_TEXT(app->proxy_combo));
    if (pmode) { apply_proxy_mode(app, pmode); g_free(pmode); }
    gchar *msg = g_strdup_printf("Role switched -> %s (isolated cookies/storage on new tabs)", app->current_role);
    set_status(app, msg);
    g_free(msg);
}

static void on_scope_toggled(GtkToggleButton *btn, gpointer user_data) {
    AppState *app = (AppState *)user_data;
    load_target(app);
    if (gtk_toggle_button_get_active(btn)) {
        gchar *msg = g_strdup_printf("Scope LOCKED to: %s", *app->target_host ? app->target_host : "(set with nym-target set <host>)");
        set_status(app, msg);
        g_free(msg);
    } else {
        set_status(app, "Scope UNLOCKED");
    }
}

static void on_toggle_workbench(GtkButton *b, gpointer user_data) {
    (void)b;
    AppState *app = (AppState *)user_data;
    gboolean vis = gtk_widget_get_visible(app->workbench);
    gtk_widget_set_visible(app->workbench, !vis);
}

static void on_burn(GtkButton *b, gpointer user_data) {
    (void)b;
    AppState *app = (AppState *)user_data;
    webkit_website_data_manager_clear(app->data_mgr, WEBKIT_WEBSITE_DATA_ALL, 0, NULL, NULL, NULL);
    gtk_list_store_clear(GTK_LIST_STORE(app->history_store));
    set_textview(app->recon_view, "");
    set_textview(app->inspect_view, "");
    WebKitWebView *v = active_webview(app);
    if (v) webkit_web_view_load_uri(v, STARTPAGE_URI);
    set_status(app, "SESSION BURNED — cookies, cache & history wiped");
}

/* ---------------- Workbench actions ---------------- */

static void on_scan_js_done(GObject *src, GAsyncResult *res, gpointer user_data) {
    AppState *app = (AppState *)user_data;
    JSCValue *val = webkit_web_view_evaluate_javascript_finish(WEBKIT_WEB_VIEW(src), res, NULL);
    if (!val) {
        set_textview(app->recon_view, "[error] Could not read page HTML");
        return;
    }
    char *html = jsc_value_to_string(val);
    g_object_unref(val);
    gchar *report = run_core_with_stdin("--scan", html ? html : "");
    set_textview(app->recon_view, report);
    g_free(report);
    g_free(html);
    set_status(app, "Rust recon scan complete");
}

static void on_scan_clicked(GtkButton *b, gpointer user_data) {
    (void)b;
    AppState *app = (AppState *)user_data;
    WebKitWebView *v = active_webview(app);
    if (!v) return;
    webkit_web_view_evaluate_javascript(v, "document.documentElement.outerHTML", -1, NULL, NULL, NULL, on_scan_js_done, app);
}

static void on_export_clicked(GtkButton *b, gpointer user_data) {
    (void)b;
    AppState *app = (AppState *)user_data;
    gchar *txt = get_textview(app->recon_view);
    gchar *res = run_core_with_stdin("--export", txt);
    g_strstrip(res);
    set_status(app, res);
    g_free(res);
    g_free(txt);
}

static void on_inspect_js_done(GObject *src, GAsyncResult *res, gpointer user_data) {
    AppState *app = (AppState *)user_data;
    JSCValue *val = webkit_web_view_evaluate_javascript_finish(WEBKIT_WEB_VIEW(src), res, NULL);
    if (!val) return;
    char *out = jsc_value_to_string(val);
    g_object_unref(val);
    set_textview(app->inspect_view, out ? out : "(empty)");
    g_free(out);
    set_status(app, "Page cookies / hidden inputs / scripts inspected");
}

static void on_inspect_clicked(GtkButton *b, gpointer user_data) {
    (void)b;
    AppState *app = (AppState *)user_data;
    WebKitWebView *v = active_webview(app);
    if (!v) return;
    const char *js =
        "'=== COOKIES ===\\n' + (document.cookie || '(none/HttpOnly)') + "
        "'\\n\\n=== HIDDEN INPUTS ===\\n' + Array.from(document.querySelectorAll('input[type=hidden]')).map(i => i.name + '=' + i.value).join('\\n') + "
        "'\\n\\n=== SCRIPTS ===\\n' + Array.from(document.querySelectorAll('script[src]')).map(s => s.src).join('\\n')";
    webkit_web_view_evaluate_javascript(v, js, -1, NULL, NULL, NULL, on_inspect_js_done, app);
}

static gchar *selected_history_url(AppState *app) {
    GtkTreeSelection *sel = gtk_tree_view_get_selection(GTK_TREE_VIEW(app->history_tree));
    GtkTreeModel *model;
    GtkTreeIter iter;
    if (gtk_tree_selection_get_selected(sel, &model, &iter)) {
        gchar *url = NULL;
        gtk_tree_model_get(model, &iter, 0, &url, -1);
        return url;
    }
    return NULL;
}

static void copy_text(AppState *app, const char *txt, const char *label) {
    GtkClipboard *cb = gtk_clipboard_get(GDK_SELECTION_CLIPBOARD);
    gtk_clipboard_set_text(cb, txt, -1);
    set_status(app, label);
}

static void on_copy_curl(GtkButton *b, gpointer d) {
    (void)b; AppState *app = d;
    gchar *u = selected_history_url(app);
    if (!u) return;
    gchar *cmd = g_strdup_printf("curl -sk -i '%s'", u);
    copy_text(app, cmd, "Copied curl command to clipboard");
    g_free(cmd); g_free(u);
}

static void on_copy_ffuf(GtkButton *b, gpointer d) {
    (void)b; AppState *app = d;
    gchar *u = selected_history_url(app);
    if (!u) return;
    gchar *cmd = g_strdup_printf("ffuf -u '%s/FUZZ' -w /usr/share/wordlists/seclists/Discovery/Web-Content/common.txt", u);
    copy_text(app, cmd, "Copied ffuf command to clipboard");
    g_free(cmd); g_free(u);
}

static void on_copy_sqlmap(GtkButton *b, gpointer d) {
    (void)b; AppState *app = d;
    gchar *u = selected_history_url(app);
    if (!u) return;
    gchar *cmd = g_strdup_printf("sqlmap -u '%s' --batch --random-agent", u);
    copy_text(app, cmd, "Copied sqlmap command to clipboard");
    g_free(cmd); g_free(u);
}

static void on_clear_history(GtkButton *b, gpointer d) {
    (void)b; AppState *app = d;
    gtk_list_store_clear(GTK_LIST_STORE(app->history_store));
}

static void run_codec(GtkButton *btn, gpointer user_data) {
    AppState *app = (AppState *)user_data;
    const char *flag = (const char *)g_object_get_data(G_OBJECT(btn), "flag");
    gchar *in = get_textview(app->codec_in);
    gchar *out = run_core_with_stdin(flag, in);
    set_textview(app->codec_out, out);
    g_free(out);
    g_free(in);
}

/* ---------------- Main ---------------- */

int main(int argc, char **argv) {
    gtk_init(&argc, &argv);

    AppState app;
    memset(&app, 0, sizeof(app));
    app.current_role = g_strdup("Admin");
    app.data_mgr = make_role_data_mgr(app.current_role);
    load_target(&app);
    load_engines(&app);

    /* Apply custom Red Team GTK theme */
    GtkCssProvider *css = gtk_css_provider_new();
    gtk_css_provider_load_from_data(css, NYM_CSS, -1, NULL);
    gtk_style_context_add_provider_for_screen(
        gdk_screen_get_default(), GTK_STYLE_PROVIDER(css), GTK_STYLE_PROVIDER_PRIORITY_APPLICATION);
    g_object_unref(css);

    app.window = gtk_window_new(GTK_WINDOW_TOPLEVEL);
    gtk_window_set_title(GTK_WINDOW(app.window), "NYMrt Browser — Red Team Edition");
    gtk_window_set_default_size(GTK_WINDOW(app.window), 1280, 760);
    g_signal_connect(app.window, "destroy", G_CALLBACK(gtk_main_quit), NULL);

    GtkWidget *vbox = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);
    gtk_container_add(GTK_CONTAINER(app.window), vbox);

    /* Custom Tactical Toolbar */
    GtkWidget *tb = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 4);
    gtk_widget_set_name(tb, "nym-toolbar");

    GtkWidget *brand = gtk_label_new("NYMrt");
    gtk_widget_set_name(brand, "nym-brand");
    gtk_box_pack_start(GTK_BOX(tb), brand, FALSE, FALSE, 0);

    GtkWidget *b_back = gtk_button_new_with_label("←");
    GtkWidget *b_fwd  = gtk_button_new_with_label("→");
    GtkWidget *b_rel  = gtk_button_new_with_label("↻");
    GtkWidget *b_home = gtk_button_new_with_label("⌂");
    gtk_box_pack_start(GTK_BOX(tb), b_back, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(tb), b_fwd, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(tb), b_rel, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(tb), b_home, FALSE, FALSE, 0);

    app.url_entry = gtk_entry_new();
    gtk_widget_set_name(app.url_entry, "nym-url");
    gtk_entry_set_placeholder_text(GTK_ENTRY(app.url_entry), "URL or @bang (@shodan, @fofa, @naver, @baidu, @yandex, @yaani...)");
    gtk_box_pack_start(GTK_BOX(tb), app.url_entry, TRUE, TRUE, 4);

    app.proxy_combo = gtk_combo_box_text_new();
    gtk_combo_box_text_append_text(GTK_COMBO_BOX_TEXT(app.proxy_combo), "AUTO");
    gtk_combo_box_text_append_text(GTK_COMBO_BOX_TEXT(app.proxy_combo), "DIRECT");
    gtk_combo_box_text_append_text(GTK_COMBO_BOX_TEXT(app.proxy_combo), "BURP");
    gtk_combo_box_text_append_text(GTK_COMBO_BOX_TEXT(app.proxy_combo), "CAIDO");
    gtk_combo_box_text_append_text(GTK_COMBO_BOX_TEXT(app.proxy_combo), "TOR");
    gtk_combo_box_text_append_text(GTK_COMBO_BOX_TEXT(app.proxy_combo), "SOCKS");
    gtk_combo_box_set_active(GTK_COMBO_BOX(app.proxy_combo), 0);
    gtk_box_pack_start(GTK_BOX(tb), app.proxy_combo, FALSE, FALSE, 0);

    app.role_combo = gtk_combo_box_text_new();
    gtk_combo_box_text_append_text(GTK_COMBO_BOX_TEXT(app.role_combo), "Admin");
    gtk_combo_box_text_append_text(GTK_COMBO_BOX_TEXT(app.role_combo), "User-A");
    gtk_combo_box_text_append_text(GTK_COMBO_BOX_TEXT(app.role_combo), "User-B");
    gtk_combo_box_text_append_text(GTK_COMBO_BOX_TEXT(app.role_combo), "Unauth");
    gtk_combo_box_set_active(GTK_COMBO_BOX(app.role_combo), 0);
    gtk_box_pack_start(GTK_BOX(tb), app.role_combo, FALSE, FALSE, 0);

    app.scope_toggle = gtk_toggle_button_new_with_label("Scope");
    gtk_style_context_add_class(gtk_widget_get_style_context(app.scope_toggle), "nym-scope");
    gtk_box_pack_start(GTK_BOX(tb), app.scope_toggle, FALSE, FALSE, 0);

    GtkWidget *b_new = gtk_button_new_with_label("+Tab");
    GtkWidget *b_wb  = gtk_button_new_with_label("Workbench");
    GtkWidget *b_burn = gtk_button_new_with_label("Burn");
    gtk_style_context_add_class(gtk_widget_get_style_context(b_burn), "nym-danger");
    gtk_box_pack_start(GTK_BOX(tb), b_new, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(tb), b_wb, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(tb), b_burn, FALSE, FALSE, 0);

    gtk_box_pack_start(GTK_BOX(vbox), tb, FALSE, FALSE, 0);

    /* Main vertical paned: Tabs on top, Red Team Workbench on bottom */
    app.paned = gtk_paned_new(GTK_ORIENTATION_VERTICAL);
    app.notebook = gtk_notebook_new();
    gtk_notebook_set_scrollable(GTK_NOTEBOOK(app.notebook), TRUE);
    gtk_paned_pack1(GTK_PANED(app.paned), app.notebook, TRUE, FALSE);

    /* Built-in Red Team Workbench Dock */
    app.workbench = gtk_notebook_new();
    gtk_widget_set_size_request(app.workbench, -1, 210);

    /* Tab 1: Recon & Secrets */
    GtkWidget *recon_box = gtk_box_new(GTK_ORIENTATION_VERTICAL, 4);
    GtkWidget *recon_bar = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 4);
    GtkWidget *b_scan = gtk_button_new_with_label("Scan Live Page (Rust)");
    GtkWidget *b_exp  = gtk_button_new_with_label("Export -> ~/engagements/");
    gtk_box_pack_start(GTK_BOX(recon_bar), b_scan, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(recon_bar), b_exp, FALSE, FALSE, 0);
    app.recon_view = gtk_text_view_new();
    gtk_text_view_set_editable(GTK_TEXT_VIEW(app.recon_view), FALSE);
    GtkWidget *recon_sc = gtk_scrolled_window_new(NULL, NULL);
    gtk_container_add(GTK_CONTAINER(recon_sc), app.recon_view);
    gtk_box_pack_start(GTK_BOX(recon_box), recon_bar, FALSE, FALSE, 2);
    gtk_box_pack_start(GTK_BOX(recon_box), recon_sc, TRUE, TRUE, 0);
    gtk_notebook_append_page(GTK_NOTEBOOK(app.workbench), recon_box, gtk_label_new("Recon & Secrets"));

    /* Tab 2: HTTP History */
    GtkWidget *hist_box = gtk_box_new(GTK_ORIENTATION_VERTICAL, 4);
    GtkWidget *hist_bar = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 4);
    GtkWidget *b_curl = gtk_button_new_with_label("Copy curl");
    GtkWidget *b_ffuf = gtk_button_new_with_label("Copy ffuf");
    GtkWidget *b_sql  = gtk_button_new_with_label("Copy sqlmap");
    GtkWidget *b_clr  = gtk_button_new_with_label("Clear");
    gtk_box_pack_start(GTK_BOX(hist_bar), b_curl, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(hist_bar), b_ffuf, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(hist_bar), b_sql, FALSE, FALSE, 0);
    gtk_box_pack_start(GTK_BOX(hist_bar), b_clr, FALSE, FALSE, 0);
    app.history_store = GTK_WIDGET(gtk_list_store_new(1, G_TYPE_STRING));
    app.history_tree = gtk_tree_view_new_with_model(GTK_TREE_MODEL(app.history_store));
    gtk_tree_view_append_column(GTK_TREE_VIEW(app.history_tree),
        gtk_tree_view_column_new_with_attributes("URL", gtk_cell_renderer_text_new(), "text", 0, NULL));
    GtkWidget *hist_sc = gtk_scrolled_window_new(NULL, NULL);
    gtk_container_add(GTK_CONTAINER(hist_sc), app.history_tree);
    gtk_box_pack_start(GTK_BOX(hist_box), hist_bar, FALSE, FALSE, 2);
    gtk_box_pack_start(GTK_BOX(hist_box), hist_sc, TRUE, TRUE, 0);
    gtk_notebook_append_page(GTK_NOTEBOOK(app.workbench), hist_box, gtk_label_new("HTTP History"));

    /* Tab 3: Offline Decoder / Encoder (Rust) */
    GtkWidget *dec_box = gtk_box_new(GTK_ORIENTATION_VERTICAL, 4);
    GtkWidget *dec_bar = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 4);
    const char *codec_btns[][2] = {
        {"JWT Decode", "--decode-jwt"},
        {"B64 Enc", "--b64-enc"}, {"B64 Dec", "--b64-dec"},
        {"URL Enc", "--url-enc"}, {"URL Dec", "--url-dec"},
        {"Hex Enc", "--hex-enc"}, {"Hex Dec", "--hex-dec"},
    };
    for (int i = 0; i < 7; i++) {
        GtkWidget *btn = gtk_button_new_with_label(codec_btns[i][0]);
        g_object_set_data(G_OBJECT(btn), "flag", (gpointer)codec_btns[i][1]);
        g_signal_connect(btn, "clicked", G_CALLBACK(run_codec), &app);
        gtk_box_pack_start(GTK_BOX(dec_bar), btn, FALSE, FALSE, 0);
    }
    GtkWidget *dec_split = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 4);
    app.codec_in = gtk_text_view_new();
    app.codec_out = gtk_text_view_new();
    gtk_text_view_set_editable(GTK_TEXT_VIEW(app.codec_out), FALSE);
    GtkWidget *sc_in = gtk_scrolled_window_new(NULL, NULL);
    GtkWidget *sc_out = gtk_scrolled_window_new(NULL, NULL);
    gtk_container_add(GTK_CONTAINER(sc_in), app.codec_in);
    gtk_container_add(GTK_CONTAINER(sc_out), app.codec_out);
    gtk_box_pack_start(GTK_BOX(dec_split), sc_in, TRUE, TRUE, 0);
    gtk_box_pack_start(GTK_BOX(dec_split), sc_out, TRUE, TRUE, 0);
    gtk_box_pack_start(GTK_BOX(dec_box), dec_bar, FALSE, FALSE, 2);
    gtk_box_pack_start(GTK_BOX(dec_box), dec_split, TRUE, TRUE, 0);
    gtk_notebook_append_page(GTK_NOTEBOOK(app.workbench), dec_box, gtk_label_new("Decoder / JWT"));

    /* Tab 4: Cookies & Page Inspect */
    GtkWidget *ins_box = gtk_box_new(GTK_ORIENTATION_VERTICAL, 4);
    GtkWidget *b_ins = gtk_button_new_with_label("Inspect Cookies, Hidden Inputs & Scripts");
    app.inspect_view = gtk_text_view_new();
    gtk_text_view_set_editable(GTK_TEXT_VIEW(app.inspect_view), FALSE);
    GtkWidget *ins_sc = gtk_scrolled_window_new(NULL, NULL);
    gtk_container_add(GTK_CONTAINER(ins_sc), app.inspect_view);
    gtk_box_pack_start(GTK_BOX(ins_box), b_ins, FALSE, FALSE, 2);
    gtk_box_pack_start(GTK_BOX(ins_box), ins_sc, TRUE, TRUE, 0);
    gtk_notebook_append_page(GTK_NOTEBOOK(app.workbench), ins_box, gtk_label_new("Cookies & DOM"));

    gtk_paned_pack2(GTK_PANED(app.paned), app.workbench, FALSE, FALSE);
    gtk_box_pack_start(GTK_BOX(vbox), app.paned, TRUE, TRUE, 0);

    app.status_label = gtk_label_new("NYMrt Browser ready");
    gtk_widget_set_name(app.status_label, "nym-status");
    gtk_label_set_xalign(GTK_LABEL(app.status_label), 0.0f);
    gtk_box_pack_start(GTK_BOX(vbox), app.status_label, FALSE, FALSE, 0);

    /* Connect signals */
    g_signal_connect(b_back, "clicked", G_CALLBACK(on_back), &app);
    g_signal_connect(b_fwd,  "clicked", G_CALLBACK(on_fwd), &app);
    g_signal_connect(b_rel,  "clicked", G_CALLBACK(on_reload), &app);
    g_signal_connect(b_home, "clicked", G_CALLBACK(on_home), &app);
    g_signal_connect(b_new,  "clicked", G_CALLBACK(on_newtab), &app);
    g_signal_connect(b_wb,   "clicked", G_CALLBACK(on_toggle_workbench), &app);
    g_signal_connect(b_burn, "clicked", G_CALLBACK(on_burn), &app);
    g_signal_connect(app.url_entry, "activate", G_CALLBACK(on_url_activate), &app);
    g_signal_connect(app.proxy_combo, "changed", G_CALLBACK(on_proxy_changed), &app);
    g_signal_connect(app.role_combo, "changed", G_CALLBACK(on_role_changed), &app);
    g_signal_connect(app.scope_toggle, "toggled", G_CALLBACK(on_scope_toggled), &app);
    g_signal_connect(b_scan, "clicked", G_CALLBACK(on_scan_clicked), &app);
    g_signal_connect(b_exp,  "clicked", G_CALLBACK(on_export_clicked), &app);
    g_signal_connect(b_ins,  "clicked", G_CALLBACK(on_inspect_clicked), &app);
    g_signal_connect(b_curl, "clicked", G_CALLBACK(on_copy_curl), &app);
    g_signal_connect(b_ffuf, "clicked", G_CALLBACK(on_copy_ffuf), &app);
    g_signal_connect(b_sql,  "clicked", G_CALLBACK(on_copy_sqlmap), &app);
    g_signal_connect(b_clr,  "clicked", G_CALLBACK(on_clear_history), &app);

    apply_proxy_mode(&app, "AUTO");
    const char *start_url = (argc > 1) ? argv[1] : STARTPAGE_URI;
    add_tab(&app, start_url);

    gtk_widget_show_all(app.window);
    gtk_widget_hide(app.workbench); /* Start clean; click Workbench to open */
    gtk_main();

    g_free(app.target_host);
    g_free(app.current_role);
    if (app.data_mgr) g_object_unref(app.data_mgr);
    return 0;
}

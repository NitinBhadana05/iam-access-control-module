/* ==========================================================================
   app.js — shared UI helpers (auth guard, nav, formatting, toasts, notifs).
   Depends on api.js (window.api) being loaded first.
   ========================================================================== */
(function () {
  "use strict";

  // ----- Auth guard ---------------------------------------------------------
  function requireAuth() {
    if (!window.api || !window.api.isAuthed()) {
      window.location.href = "index.html";
      return false;
    }
    return true;
  }

  // ----- Formatting ---------------------------------------------------------
  function formatDate(value, withTime) {
    if (!value) return "—";
    var d = new Date(value);
    if (isNaN(d.getTime())) return "—";
    var opts = { year: "numeric", month: "short", day: "numeric" };
    if (withTime !== false) { opts.hour = "2-digit"; opts.minute = "2-digit"; }
    return d.toLocaleString(undefined, opts);
  }

  function timeAgo(value) {
    if (!value) return "";
    var then = new Date(value).getTime();
    if (isNaN(then)) return "";
    var s = Math.floor((Date.now() - then) / 1000);
    if (s < 60)    return s + "s ago";
    if (s < 3600)  return Math.floor(s / 60) + "m ago";
    if (s < 86400) return Math.floor(s / 3600) + "h ago";
    return Math.floor(s / 86400) + "d ago";
  }

  function escapeHtml(str) {
    if (str === null || str === undefined) return "";
    return String(str)
      .replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
      .replace(/"/g, "&quot;").replace(/'/g, "&#39;");
  }

  function titleize(str) {
    if (!str) return "—";
    return String(str).replace(/_/g, " ").replace(/\b\w/g, function (c) { return c.toUpperCase(); });
  }

  // ----- Badges -------------------------------------------------------------
  var STATUS_CLASS = {
    active: "badge-active", invited: "badge-invited",
    locked: "badge-locked", deactivated: "badge-deactivated"
  };
  function statusBadge(status) {
    var cls = STATUS_CLASS[status] || "badge-default";
    return '<span class="badge ' + cls + '">' + escapeHtml(status || "—") + "</span>";
  }

  // Colour-code audit event_type by its verb suffix.
  function eventBadge(eventType) {
    var t = eventType || "";
    var cls = "evt-default";
    if (/\.(success|reset)$/.test(t))        cls = "evt-success";
    else if (/\.(failure|denied)$/.test(t))  cls = "evt-failure";
    else if (/\.(locked|deactivated)$/.test(t)) cls = "evt-warn";
    else if (/\.(invited|updated)$/.test(t)) cls = "evt-info";
    return '<span class="evt ' + cls + '">' + escapeHtml(t) + "</span>";
  }

  // ----- Toasts -------------------------------------------------------------
  function ensureToastHost() {
    var host = document.querySelector(".toast-host");
    if (!host) {
      host = document.createElement("div");
      host.className = "toast-host";
      document.body.appendChild(host);
    }
    return host;
  }
  function toast(message, kind) {
    var host = ensureToastHost();
    var el = document.createElement("div");
    el.className = "toast" + (kind ? " " + kind : "");
    el.textContent = message;
    host.appendChild(el);
    setTimeout(function () {
      el.style.transition = "opacity .3s";
      el.style.opacity = "0";
      setTimeout(function () { el.remove(); }, 300);
    }, 3200);
  }
  function errorToast(message) { toast(message, "error"); }
  function successToast(message) { toast(message, "success"); }

  // Translate an api error into a friendly string.
  function describeError(err) {
    if (!err) return "Something went wrong.";
    var p = err.payload || {};
    if (p.error === "validation_failed" && p.details) {
      try {
        return Object.keys(p.details).map(function (k) {
          return k + " " + [].concat(p.details[k]).join(", ");
        }).join("; ");
      } catch (e) { /* fall through */ }
    }
    if (p.error) return titleize(p.error);
    return err.message || "Request failed.";
  }

  // ----- Inline message helpers --------------------------------------------
  function showInline(el, message, ok) {
    if (!el) return;
    el.textContent = message;
    el.classList.add("show");
    el.classList.toggle("inline-ok", !!ok);
  }
  function hideInline(el) { if (el) el.classList.remove("show"); }

  // ----- Sidebar / topbar shell --------------------------------------------
  var NAV = [
    { key: "dashboard",  label: "Dashboard",  href: "dashboard.html",  ic: "▦" },
    { key: "users",      label: "Users",      href: "users.html",      ic: "👥" },
    { key: "audit_logs", label: "Audit Log",  href: "audit_logs.html", ic: "📜" },
    { key: "reports",    label: "Reports",    href: "reports.html",    ic: "📊" }
  ];

  function renderShell(activeKey, pageTitle) {
    var user = window.api.user() || {};
    var initials = (user.full_name || user.email || "?")
      .split(/[\s@.]+/).filter(Boolean).slice(0, 2)
      .map(function (s) { return s.charAt(0).toUpperCase(); }).join("");

    var navHtml = NAV.map(function (n) {
      return '<a href="' + n.href + '" class="' + (n.key === activeKey ? "active" : "") + '">' +
        '<span class="ic">' + n.ic + "</span>" + escapeHtml(n.label) + "</a>";
    }).join("");

    var sidebar = document.createElement("aside");
    sidebar.className = "sidebar";
    sidebar.innerHTML =
      '<div class="brand"><span class="logo">I</span><span>IAM Console</span></div>' +
      "<nav>" + navHtml + "</nav>" +
      '<div class="foot">Substitute Scheduling<br>Identity &amp; Access</div>';

    var topbar = document.createElement("header");
    topbar.className = "topbar";
    topbar.innerHTML =
      '<div class="page-title">' + escapeHtml(pageTitle || "") + "</div>" +
      '<div class="spacer"></div>' +
      '<div class="bell" id="bell" title="Notifications">🔔<span class="badge" id="bell-badge"></span></div>' +
      '<div class="notif-panel" id="notif-panel"></div>' +
      '<div class="user-chip"><span class="avatar">' + escapeHtml(initials || "?") + "</span>" +
        "<span>" + escapeHtml(user.full_name || user.email || "User") + "</span></div>" +
      '<button class="btn btn-ghost btn-sm" id="logout-btn">Logout</button>';

    // Find/create layout scaffold.
    var layout = document.querySelector(".layout");
    var main = document.querySelector(".main");
    if (!layout) {
      // Page provided only a .content; wrap it.
      var content = document.querySelector(".content");
      layout = document.createElement("div");
      layout.className = "layout";
      main = document.createElement("div");
      main.className = "main";
      document.body.insertBefore(layout, document.body.firstChild);
      layout.appendChild(sidebar);
      layout.appendChild(main);
      main.appendChild(topbar);
      if (content) main.appendChild(content);
    } else {
      layout.insertBefore(sidebar, layout.firstChild);
      main.insertBefore(topbar, main.firstChild);
    }

    document.getElementById("logout-btn").addEventListener("click", function () {
      window.api.logout();
    });

    setupNotifications();
  }

  // ----- Notifications dropdown --------------------------------------------
  function setupNotifications() {
    var bell  = document.getElementById("bell");
    var panel = document.getElementById("notif-panel");
    var badge = document.getElementById("bell-badge");
    if (!bell || !panel) return;

    function load() {
      window.api.get("/notifications").then(function (resp) {
        var items = (resp && (resp.notifications || resp.data || resp)) || [];
        if (!Array.isArray(items)) items = [];
        var unread = items.filter(function (n) { return !n.read_at; }).length;
        if (unread > 0) { badge.textContent = unread > 99 ? "99+" : unread; badge.classList.add("show"); }
        else { badge.classList.remove("show"); }

        if (!items.length) {
          panel.innerHTML = '<div class="nh">Notifications</div><div class="notif-empty">No notifications</div>';
          return;
        }
        panel.innerHTML = '<div class="nh">Notifications</div>' + items.map(function (n) {
          return '<div class="notif-item ' + (n.read_at ? "" : "unread") + '" data-id="' + n.id + '">' +
            '<div class="nt">' + escapeHtml(n.title || titleize(n.kind)) + "</div>" +
            '<div class="nb">' + escapeHtml(n.body || "") + "</div>" +
            '<div class="nd">' + timeAgo(n.created_at) + "</div></div>";
        }).join("");

        panel.querySelectorAll(".notif-item").forEach(function (item) {
          item.addEventListener("click", function () {
            var id = item.getAttribute("data-id");
            if (item.classList.contains("unread")) {
              window.api.put("/notifications/" + id, { read_at: true })
                .then(function () { item.classList.remove("unread"); load(); })
                .catch(function () {});
            }
          });
        });
      }).catch(function () { /* notifications are non-critical */ });
    }

    bell.addEventListener("click", function (e) {
      e.stopPropagation();
      panel.classList.toggle("show");
    });
    document.addEventListener("click", function (e) {
      if (!panel.contains(e.target) && e.target !== bell) panel.classList.remove("show");
    });

    load();
    setInterval(load, 60000);
  }

  // ----- querystring helper -------------------------------------------------
  function qs(name) {
    var m = new URLSearchParams(window.location.search).get(name);
    return m === null ? null : m;
  }

  // ----- public API ---------------------------------------------------------
  window.App = {
    requireAuth: requireAuth,
    renderShell: renderShell,
    renderNav: renderShell, // alias per spec
    formatDate: formatDate,
    timeAgo: timeAgo,
    statusBadge: statusBadge,
    eventBadge: eventBadge,
    escapeHtml: escapeHtml,
    titleize: titleize,
    toast: toast,
    errorToast: errorToast,
    successToast: successToast,
    describeError: describeError,
    showInline: showInline,
    hideInline: hideInline,
    qs: qs
  };
})();

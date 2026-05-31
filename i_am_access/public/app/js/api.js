/* ==========================================================================
   api.js — fetch wrapper around /api/v1.
   - Attaches Bearer access_token.
   - On 401, attempts a single silent refresh via POST /auth/refresh, then
     retries the original request once. If refresh fails, logs out.
   - Exposes window.api = { get, post, put, del, login, logout, raw }.
   ========================================================================== */
(function () {
  "use strict";

  var BASE = "/api/v1";
  var LS_ACCESS  = "iam_access_token";
  var LS_REFRESH = "iam_refresh_token";
  var LS_USER    = "iam_user";

  function getAccess()  { return localStorage.getItem(LS_ACCESS); }
  function getRefresh() { return localStorage.getItem(LS_REFRESH); }

  function setTokens(access, refresh) {
    if (access)  localStorage.setItem(LS_ACCESS, access);
    if (refresh) localStorage.setItem(LS_REFRESH, refresh);
  }

  function setUser(user) {
    if (user) localStorage.setItem(LS_USER, JSON.stringify(user));
  }
  function getUser() {
    try { return JSON.parse(localStorage.getItem(LS_USER) || "null"); }
    catch (e) { return null; }
  }

  function clearStorage() {
    localStorage.removeItem(LS_ACCESS);
    localStorage.removeItem(LS_REFRESH);
    localStorage.removeItem(LS_USER);
  }

  function logout() {
    var refresh = getRefresh();
    // Best-effort server-side revoke; do not block redirect on it.
    if (refresh) {
      try {
        fetch(BASE + "/auth/logout", {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({ refresh_token: refresh }),
          keepalive: true
        });
      } catch (e) { /* ignore */ }
    }
    clearStorage();
    window.location.href = "index.html";
  }

  // ----- core request with one-shot refresh-and-retry -----------------------
  var refreshPromise = null;

  function doRefresh() {
    // De-dupe concurrent refreshes.
    if (refreshPromise) return refreshPromise;
    var refresh = getRefresh();
    if (!refresh) return Promise.reject(new Error("no_refresh_token"));

    refreshPromise = fetch(BASE + "/auth/refresh", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ refresh_token: refresh })
    }).then(function (res) {
      if (!res.ok) throw new Error("refresh_failed");
      return res.json();
    }).then(function (data) {
      setTokens(data.access_token, data.refresh_token);
      if (data.user) setUser(data.user);
      return data.access_token;
    }).finally(function () {
      refreshPromise = null;
    });

    return refreshPromise;
  }

  function buildHeaders(extra, hasBody) {
    var h = extra ? Object.assign({}, extra) : {};
    if (hasBody && !h["Content-Type"]) h["Content-Type"] = "application/json";
    var token = getAccess();
    if (token) h["Authorization"] = "Bearer " + token;
    return h;
  }

  function request(method, path, body, opts) {
    opts = opts || {};
    var url = path.charAt(0) === "/" ? BASE + path : BASE + "/" + path;
    var hasBody = body !== undefined && body !== null;

    function fire() {
      return fetch(url, {
        method: method,
        headers: buildHeaders(opts.headers, hasBody),
        body: hasBody ? JSON.stringify(body) : undefined
      });
    }

    return fire().then(function (res) {
      // Try a single refresh+retry on auth expiry (but never on the auth
      // endpoints themselves, which legitimately 401 on bad credentials).
      var isAuthEndpoint = path.indexOf("/auth/") !== -1;
      if (res.status === 401 && !opts._retried && !isAuthEndpoint && getRefresh()) {
        return doRefresh()
          .then(function () {
            opts._retried = true;
            return fire().then(handle);
          })
          .catch(function () {
            logout();
            throw apiError(401, { error: "session_expired" });
          });
      }
      return handle(res);
    });

    function handle(res) {
      if (res.status === 204) return null;
      var ct = res.headers.get("content-type") || "";
      if (ct.indexOf("application/json") === -1) {
        // Non-JSON (e.g. CSV) — return raw text for callers that want it.
        return res.text().then(function (txt) {
          if (!res.ok) throw apiError(res.status, { error: txt });
          return txt;
        });
      }
      return res.json().then(function (json) {
        if (!res.ok) throw apiError(res.status, json);
        return json;
      });
    }
  }

  function apiError(status, payload) {
    var err = new Error((payload && payload.error) || ("http_" + status));
    err.status = status;
    err.payload = payload || {};
    return err;
  }

  // ----- login (no auth header / no retry) ----------------------------------
  function login(tenant_slug, email, password) {
    return fetch(BASE + "/auth/login", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ tenant_slug: tenant_slug, email: email, password: password })
    }).then(function (res) {
      return res.json().catch(function () { return {}; }).then(function (json) {
        if (!res.ok) throw apiError(res.status, json);
        setTokens(json.access_token, json.refresh_token);
        if (json.user) setUser(json.user);
        return json;
      });
    });
  }

  window.api = {
    get:  function (path, opts) { return request("GET", path, null, opts); },
    post: function (path, body, opts) { return request("POST", path, body, opts); },
    put:  function (path, body, opts) { return request("PUT", path, body, opts); },
    del:  function (path, body, opts) { return request("DELETE", path, body, opts); },
    login: login,
    logout: logout,
    token: getAccess,
    refreshToken: getRefresh,
    user: getUser,
    isAuthed: function () { return !!getAccess(); }
  };
})();

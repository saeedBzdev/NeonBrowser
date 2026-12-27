package com.saeedbz.neonbrowser

/** JavaScript injected into pages. */
object Scripts {
    /** true when the page has no vertical scroll (document or body). */
    const val FITS_CHECK = """
(function(){try{var d=document,e=d.scrollingElement||d.documentElement,b=d.body;
var h=Math.max(e?e.scrollHeight:0,b?b.scrollHeight:0);
return !!(e&&h<=window.innerHeight+4);}catch(x){return false;}})()
"""


    /**
     * Anti-fingerprinting, injected at document start in every frame when
     * the setting is on: generic hardware values, empty plugin lists, a
     * fixed language list, per-read noise on canvas exports, a generic
     * WebGL vendor/renderer, and no WebRTC (no local-IP leaks).
     */
    const val ANTI_FINGERPRINT = """
(function(){
  if (window.__neonFp) return; window.__neonFp = true;
  var def = function(o, p, v){ try { Object.defineProperty(o, p, {get: function(){ return v; }, configurable: true}); } catch (e) {} };
  try {
    var N = Navigator.prototype;
    def(N, 'hardwareConcurrency', 4);
    def(N, 'deviceMemory', 4);
    def(N, 'languages', Object.freeze(['en-US', 'en']));
    def(N, 'plugins', Object.freeze([]));
    def(N, 'mimeTypes', Object.freeze([]));
    def(N, 'maxTouchPoints', 5);
    def(N, 'platform', 'Linux armv8l');
  } catch (e) {}
  try {
    var shift = function(data){ for (var i = 0; i < data.length; i += 4) { if (Math.random() < 0.08) { data[i] = data[i] ^ 1; } } };
    var C2 = CanvasRenderingContext2D.prototype;
    var getImageData = C2.getImageData;
    C2.getImageData = function(){ var img = getImageData.apply(this, arguments); try { shift(img.data); } catch (e) {} return img; };
    var noisy = function(canvas){
      try {
        var w = canvas.width, h = canvas.height; if (!w || !h) return;
        var ctx = canvas.getContext('2d'); if (!ctx) return;
        var img = getImageData.call(ctx, 0, 0, Math.min(w, 32), Math.min(h, 32));
        shift(img.data); ctx.putImageData(img, 0, 0);
      } catch (e) {}
    };
    var HC = HTMLCanvasElement.prototype;
    var toDataURL = HC.toDataURL, toBlob = HC.toBlob;
    HC.toDataURL = function(){ noisy(this); return toDataURL.apply(this, arguments); };
    HC.toBlob = function(){ noisy(this); return toBlob.apply(this, arguments); };
  } catch (e) {}
  try {
    var patchGl = function(proto){
      if (!proto) return;
      var gp = proto.getParameter;
      proto.getParameter = function(p){
        if (p === 0x9245) return 'Google Inc.';
        if (p === 0x9246) return 'ANGLE (Generic GPU)';
        return gp.apply(this, arguments);
      };
    };
    patchGl(window.WebGLRenderingContext && WebGLRenderingContext.prototype);
    patchGl(window.WebGL2RenderingContext && WebGL2RenderingContext.prototype);
  } catch (e) {}
  try {
    ['RTCPeerConnection', 'webkitRTCPeerConnection', 'RTCDataChannel', 'RTCSessionDescription', 'RTCIceCandidate']
      .forEach(function(k){ try { Object.defineProperty(window, k, {value: undefined, writable: false, configurable: false}); } catch (e) {} });
  } catch (e) {}
})();
"""

    /**
     * Reader mode: picks the element with the most paragraph text and
     * returns its headings, paragraphs, quotes, list items and images as
     * JSON blocks for the Flutter reader page.
     */
    const val READER = """
(function(){
  try {
    var cands = Array.prototype.slice.call(document.querySelectorAll('article, main, [role=main], .post, .post-content, .entry-content, .article-body, .article, #content, .content, .story, body'));
    var best = document.body, bestScore = 0;
    cands.forEach(function(el){
      var s = 0;
      el.querySelectorAll('p').forEach(function(p){ var t = (p.innerText || '').trim(); if (t.length > 40) s += t.length; });
      if (el.tagName === 'ARTICLE') s *= 1.2;
      if (s > bestScore) { bestScore = s; best = el; }
    });
    var blocks = [];
    var seen = 0;
    best.querySelectorAll('h1, h2, h3, h4, p, li, blockquote, pre, img, figcaption').forEach(function(n){
      if (seen > 600) return;
      if (n.closest('nav, footer, aside, form, header, .comments, .related, .share, .ad, .advertisement')) return;
      var tag = n.tagName;
      if (tag === 'IMG') {
        var src = n.currentSrc || n.src || '';
        if (src.indexOf('http') === 0 && (n.naturalWidth || n.width || 0) >= 120) { blocks.push({t: 'img', v: src}); seen++; }
        return;
      }
      var text = (n.innerText || '').replace(/\s+\n/g, '\n').trim();
      if (!text) return;
      if (tag === 'LI' && n.querySelector('p')) return;
      if (tag === 'P' && n.closest('blockquote, li')) return;
      var type = /^H[1-4]$/.test(tag) ? 'h' : (tag === 'BLOCKQUOTE' ? 'q' : (tag === 'LI' ? 'li' : (tag === 'PRE' ? 'pre' : (tag === 'FIGCAPTION' ? 'cap' : 'p'))));
      if (type === 'p' && text.length < 25) return;
      blocks.push({t: type, v: text}); seen++;
    });
    var title = (document.querySelector('meta[property="og:title"]') || {}).content || document.title || '';
    var site = (document.querySelector('meta[property="og:site_name"]') || {}).content || location.hostname;
    var byline = (document.querySelector('meta[name="author"]') || {}).content || '';
    return JSON.stringify({title: title, site: site, byline: byline, url: location.href, dir: document.dir || document.documentElement.dir || '', blocks: blocks});
  } catch (e) { return JSON.stringify({title: document.title, blocks: [], error: String(e)}); }
})()
"""

    /** In-page DevTools console (Eruda), loaded on demand. */
    const val ERUDA = """
(function(){
  if (window.eruda) { try { eruda.show(); } catch (e) {} return 'shown'; }
  var s = document.createElement('script');
  s.src = 'https://cdn.jsdelivr.net/npm/eruda@3';
  s.onload = function(){ try { eruda.init(); eruda.show(); } catch (e) {} };
  (document.body || document.documentElement).appendChild(s);
  return 'loading';
})()
"""

    /** Shared helpers for the password scripts (no globals left behind). */
    private const val PW_HELPERS = """
  function vis(e){ return !!(e && (e.offsetWidth || e.offsetHeight || e.getClientRects().length)); }
  function pws(){ return Array.prototype.filter.call(document.querySelectorAll('input[type=password]'), vis); }
  function userFor(pw){
    var scope = pw.form || document;
    var all = Array.prototype.slice.call(scope.querySelectorAll('input'));
    var i = all.indexOf(pw);
    for (var k = i - 1; k >= 0; k--) {
      var t = (all[k].getAttribute('type') || 'text').toLowerCase();
      if ((t === 'text' || t === 'email' || t === 'tel') && vis(all[k])) return all[k];
    }
    var a = scope.querySelector('input[autocomplete~=username],input[type=email],input[name*=user i],input[name*=login i]');
    return vis(a) ? a : null;
  }
"""

    /**
     * Login form watcher, run in the main frame after each page load.
     * Reports a submitted username/password to the native bridge (which
     * keeps it in memory and asks the user whether to save it), and tells
     * it when a password field shows up so a fill suggestion can be shown
     * (main frame only, token-checked; see BrowserTab.installPasswordBridge).
     */
    fun passwordWatch(bridge: String, token: String, origin: String): String = """
(function(N, T, O){
  if (window.top !== window || location.origin !== O) return;
  var B = window[N]; if (!B || typeof B.postMessage !== 'function') return;
  var post = B.postMessage.bind(B), stringify = JSON.stringify;
  try { delete window[N]; } catch (e) {}
""" + PW_HELPERS + """
  function send(m){ m.t = T; try { post(stringify(m)); } catch (e) {} }
  function capture(){
    var list = pws(), pw = null;
    for (var i = 0; i < list.length; i++) if (list[i].value) { pw = list[i]; break; }
    if (!pw) return;
    var u = userFor(pw);
    send({k: 'submit', u: u ? u.value : '', p: pw.value});
  }
  document.addEventListener('submit', capture, true);
  document.addEventListener('keydown', function(e){ if (e.key === 'Enter' && e.target && e.target.type === 'password') capture(); }, true);
  document.addEventListener('click', function(e){
    var b = e.target && e.target.closest ? e.target.closest('button,input[type=submit],input[type=button],[role=button]') : null;
    if (!b) return;
    var t = (b.getAttribute('type') || '').toLowerCase();
    if (t === 'submit' || b.form || /log|sign|next|continue|submit|enter|ورود|بعدی/i.test(b.textContent || b.value || '')) capture();
  }, true);
  function check(){ if (pws().length) { send({k: 'ready'}); return true; } return false; }
  if (!check()) {
    var mo = new MutationObserver(function(){ if (check()) mo.disconnect(); });
    mo.observe(document.documentElement, {childList: true, subtree: true});
    setTimeout(function(){ mo.disconnect(); }, 20000);
  }
})($bridge, $token, $origin);
"""

    /**
     * Fills [user]/[pass] (already JSON-quoted) into the first login form of
     * the main frame, only if it is still on [origin] (JSON-quoted). Run
     * only after the user tapped the fill suggestion.
     */
    fun passwordFill(origin: String, user: String, pass: String): String = """
(function(O, U, P){
  if (window.top !== window || location.origin !== O) return false;
""" + PW_HELPERS + """
  var list = pws(); if (!list.length) return false;
  var pw = list[0], u = userFor(pw);
  var setter = Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set;
  function put(el, v){ el.focus(); setter.call(el, v); el.dispatchEvent(new Event('input', {bubbles: true})); el.dispatchEvent(new Event('change', {bubbles: true})); }
  if (u && U) put(u, U);
  put(pw, P); pw.blur();
  return true;
})($origin, $user, $pass);
"""

    // ---- Neon Extensions (userscripts), see UserScripts.kt ----

    /**
     * Runs inside each userscript wrapper (vars __nId, __nT, __nBN, __nHN,
     * __nRunAt, __nNoFrames, __nMT, __nIN, __nEX, __nEXM, __nInfo, __nMeta
     * are set by UserScripts.wrap). Checks @match/@include/@exclude for
     * this frame, then builds the GM_* / GM.* compatibility layer (__nG)
     * on top of the tab's token-protected bridge.
     */
    const val US_PRELUDE = """
var __nW = window, __nD = String.fromCharCode(36);
var __nEsc = function(c){ return /[.+?^{}()|[\]\\\/]/.test(c) || c === __nD ? '\\' + c : c; };
var __nGlob = function(p){
  p = String(p);
  if (p.length > 2 && p.charAt(0) === '/' && p.lastIndexOf('/') > 0) {
    var li = p.lastIndexOf('/');
    try { return new RegExp(p.slice(1, li), p.slice(li + 1).replace(/[^imsu]/g, '')); } catch (e) { return null; }
  }
  if (p === '*') return /^/;
  var s = '';
  for (var i = 0; i < p.length; i++) {
    var c = p.charAt(i);
    if (c === '*') s += '.*';
    else if (p.substr(i, 4) === '.tld' && (i + 4 === p.length || p.charAt(i + 4) === '/' || p.charAt(i + 4) === ':')) { s += '\\.[a-z]{2,}(?:\\.[a-z]{2,})?'; i += 3; }
    else s += __nEsc(c);
  }
  return new RegExp('^' + s + __nD, 'i');
};
var __nMatchRe = function(p){
  p = String(p);
  if (p === '<all_urls>') return /^(https?|file|ftp):/i;
  var m = /^([^:\/]+):\/\/([^\/]*)(\/.*)?/.exec(p);
  if (!m) return __nGlob(p);
  var sch = m[1] === '*' ? 'https?' : m[1].replace(/\W/g, '');
  var host = m[2], path = m[3] || '/*', h = '', i, c;
  if (host === '*' || host === '') h = '[^/]*';
  else {
    var sub = host.indexOf('*.') === 0;
    if (sub) host = host.slice(2);
    for (i = 0; i < host.length; i++) {
      c = host.charAt(i);
      if (c === '*') h += '[^/]*';
      else if (host.substr(i, 4) === '.tld' && i + 4 === host.length) { h += '\\.[a-z]{2,}(?:\\.[a-z]{2,})?'; i += 3; }
      else h += __nEsc(c);
    }
    if (sub) h = '(?:[^/]*\\.)?' + h;
  }
  var pa = '';
  for (i = 0; i < path.length; i++) { c = path.charAt(i); pa += c === '*' ? '.*' : __nEsc(c); }
  return new RegExp('^' + sch + ':\\/\\/' + h + '(?::\\d+)?' + pa + __nD, 'i');
};
var __nUrl = String(location.href).split('#')[0];
// Twitter moved to x.com: scripts that only @match twitter.com run there too.
var __nXRe = /^(https?:\/\/)((?:[^\/]*\.)?)x\.com(?![^:\/])/i;
var __nAlt = __nXRe.test(__nUrl) ? __nUrl.replace(__nXRe, function(m, a, b){ return a + b + 'twitter.com'; }) : '';
var __nAny = function(list, f){
  for (var i = 0; i < list.length; i++) {
    var r = null; try { r = f(list[i]); } catch (e) {}
    if (r && (r.test(__nUrl) || (__nAlt && r.test(__nAlt)))) return true;
  }
  return false;
};
if ((__nMT.length || __nIN.length) && !(__nAny(__nMT, __nMatchRe) || __nAny(__nIN, __nGlob))) return;
if (__nAny(__nEX, __nGlob) || __nAny(__nEXM, __nMatchRe)) return;
if (__nNoFrames && __nW.top !== __nW) return;
var __nRan = '__nUsRan_' + __nId.replace(/\W/g, '_') + '_' + __nT.slice(0, 6);
if (__nW[__nRan]) return;
try { Object.defineProperty(__nW, __nRan, {value: true}); } catch (e) {}
var __nB = __nW[__nBN] || null;
var __nHub = __nW[__nHN];
if (!__nHub) {
  __nHub = (function(){
    var h = {}, cmds = {};
    var f = function(rid, r){ var x = h[rid]; if (x) { delete h[rid]; try { x(r); } catch (e) {} } };
    f.on = function(rid, fn){ h[rid] = fn; };
    f.off = function(rid){ delete h[rid]; };
    f.cmd = function(k){ var c = cmds[k]; if (c) { try { c(); } catch (e) {} } };
    f.reg = function(k, fn){ cmds[k] = fn; };
    f.unreg = function(k){ delete cmds[k]; };
    try { Object.freeze(f); } catch (e) {}
    return f;
  })();
  try { Object.defineProperty(__nW, __nHN, {value: __nHub}); } catch (e) {}
}
var __nG = (function(){
  var B = __nB, T = __nT, SID = __nId, hub = __nHub, W = __nW;
  var b64ToBytes = function(b){ var s = atob(b), n = s.length, u = new Uint8Array(n); for (var i = 0; i < n; i++) u[i] = s.charCodeAt(i); return u; };
  var bytesToB64 = function(u){ var s = '', CH = 0x8000; for (var i = 0; i < u.length; i += CH) s += String.fromCharCode.apply(null, u.subarray(i, i + CH)); return btoa(s); };
  var absUrl = function(u){ try { return new URL(u, location.href).href; } catch (e) { return String(u || ''); } };
  var later = function(f){ setTimeout(f, 0); };

  // ---- Values (persisted per script in the app) ----
  var listeners = {}, lseq = 0;
  var getValue = function(k, d){
    var r = null;
    try { r = B ? B.getValue(T, SID, String(k)) : null; } catch (e) {}
    if (r === null || r === undefined) return d;
    try { return JSON.parse(r); } catch (e) { return d; }
  };
  var fireChange = function(k, oldV, newV){
    for (var id in listeners) { var l = listeners[id]; if (l.k === k) { try { l.f(k, oldV, newV, false); } catch (e) {} } }
  };
  var setValue = function(k, v){
    k = String(k);
    var old = getValue(k);
    try { if (B) B.setValue(T, SID, k, JSON.stringify(v === undefined ? null : v)); } catch (e) {}
    fireChange(k, old, v);
  };
  var deleteValue = function(k){
    k = String(k);
    var old = getValue(k);
    try { if (B) B.deleteValue(T, SID, k); } catch (e) {}
    fireChange(k, old, undefined);
  };
  var listValues = function(){
    try { return JSON.parse((B && B.listValues(T, SID)) || '[]'); } catch (e) { return []; }
  };
  var setValues = function(o){ for (var k in (o || {})) setValue(k, o[k]); };
  var getValues = function(keys){
    var o = {};
    if (Array.isArray(keys)) keys.forEach(function(k){ o[k] = getValue(k); });
    else if (keys && typeof keys === 'object') { for (var k in keys) o[k] = getValue(k, keys[k]); }
    return o;
  };
  var deleteValues = function(keys){ (keys || []).forEach(function(k){ deleteValue(k); }); };
  var addListener = function(k, f){ var id = ++lseq; listeners[id] = {k: String(k), f: f}; return id; };
  var removeListener = function(id){ delete listeners[id]; };

  // ---- @resource files (downloaded with the script, see UserScripts.kt) ----
  var RES = __nRes || {};
  var resText = function(name){
    var r = RES[String(name)];
    if (!r) return null;
    try { return new TextDecoder().decode(b64ToBytes(r.b)); } catch (e) { return null; }
  };
  var resUrl = function(name){
    var r = RES[String(name)];
    return r ? 'data:' + r.m + ';base64,' + r.b : null;
  };
  var resList = function(){ var a = []; for (var k in RES) a.push({name: k, url: '', content: null}); return a; };

  // ---- DOM ----
  var addStyle = function(css){
    var s = document.createElement('style');
    s.textContent = String(css);
    var p = document.head || document.documentElement;
    if (p) p.appendChild(s);
    else document.addEventListener('DOMContentLoaded', function(){ (document.head || document.documentElement).appendChild(s); });
    return s;
  };
  var addElement = function(parent, tag, attrs){
    if (typeof parent === 'string') { attrs = tag; tag = parent; parent = null; }
    var el = document.createElement(tag);
    for (var k in (attrs || {})) { if (k === 'textContent') el.textContent = attrs[k]; else el.setAttribute(k, attrs[k]); }
    (parent || document.head || document.body || document.documentElement).appendChild(el);
    return el;
  };

  // ---- Network: GM_xmlhttpRequest through the native bridge ----
  var seq = 0;
  var hasHeader = function(h, name){ for (var k in h) if (k.toLowerCase() === name) return true; return false; };
  var xhr = function(d){
    d = d || {};
    var rid = SID.replace(/\W/g, '') + '_' + (++seq) + '_' + Math.random().toString(36).slice(2);
    var aborted = false;
    var rt = String(d.responseType || '').toLowerCase();
    var url = absUrl(d.url);
    var headers = {};
    for (var hk in (d.headers || {})) headers[hk] = String(d.headers[hk]);
    var fire = function(name, resp){
      var f = d[name];
      if (typeof f === 'function') { try { f.call(d, resp); } catch (e) { setTimeout(function(){ throw e; }, 0); } }
    };
    var done = function(r){
      if (aborted) return;
      if (!r || r.error) {
        var er = {status: 0, statusText: (r && r.error) || 'error', readyState: 4, finalUrl: url, responseHeaders: '', response: null, responseText: '', error: (r && r.error) || 'error', context: d.context};
        fire(r && r.timeout ? 'ontimeout' : 'onerror', er);
        fire('onloadend', er);
        return;
      }
      var bytes = r.b64 != null ? b64ToBytes(r.b64) : null;
      var ctype = r.type || '';
      var text = null, body;
      if (rt === 'blob') body = new Blob([bytes || new Uint8Array(0)], {type: ctype});
      else if (rt === 'arraybuffer') body = (bytes || new Uint8Array(0)).buffer;
      else {
        text = r.text != null ? r.text : (bytes ? new TextDecoder().decode(bytes) : '');
        if (rt === 'json') { try { body = JSON.parse(text); } catch (e) { body = null; } }
        else if (rt === 'document') { try { body = new DOMParser().parseFromString(text, ctype.indexOf('xml') >= 0 ? 'text/xml' : 'text/html'); } catch (e) { body = null; } }
        else body = text;
      }
      var resp = {status: r.status, statusText: r.statusText || '', readyState: 4, finalUrl: r.finalUrl || url,
        responseHeaders: r.headers || '', response: body, responseText: text === null ? '' : text, context: d.context};
      try {
        Object.defineProperty(resp, 'responseXML', {get: function(){
          try { return new DOMParser().parseFromString(text || '', ctype.indexOf('html') >= 0 ? 'text/html' : 'text/xml'); } catch (e) { return null; }
        }});
      } catch (e) {}
      fire('onreadystatechange', resp);
      fire('onprogress', {loaded: r.size || 0, total: r.size || 0, lengthComputable: true});
      fire('onload', resp);
      fire('onloadend', resp);
    };
    var send = function(body, isB64){
      if (aborted) return;
      var req = {url: url, method: String(d.method || 'GET').toUpperCase(), headers: headers,
        timeout: d.timeout || 0, binary: rt === 'blob' || rt === 'arraybuffer' || rt === 'stream',
        anonymous: !!d.anonymous, mime: d.overrideMimeType || '', user: d.user || '', password: d.password || ''};
      if (body !== null && body !== undefined) { if (isB64) req.dataB64 = body; else req.data = String(body); }
      hub.on(rid, done);
      var ok = false;
      try { ok = !!(B && B.xhr(T, rid, JSON.stringify(req))); } catch (e) {}
      if (!ok) { hub.off(rid); later(function(){ done({error: 'Neon bridge unavailable'}); }); return; }
      fire('onloadstart', {});
    };
    var data = d.data;
    try {
      if (data === null || data === undefined) send(null);
      else if (typeof data === 'string') send(data);
      else if (typeof URLSearchParams !== 'undefined' && data instanceof URLSearchParams) {
        if (!hasHeader(headers, 'content-type')) headers['Content-Type'] = 'application/x-www-form-urlencoded;charset=UTF-8';
        send(data.toString());
      } else if (data instanceof ArrayBuffer) send(bytesToB64(new Uint8Array(data)), true);
      else if (ArrayBuffer.isView(data)) send(bytesToB64(new Uint8Array(data.buffer, data.byteOffset, data.byteLength)), true);
      else if (typeof Blob !== 'undefined' && data instanceof Blob) {
        if (data.type && !hasHeader(headers, 'content-type')) headers['Content-Type'] = data.type;
        data.arrayBuffer().then(function(ab){ send(bytesToB64(new Uint8Array(ab)), true); }, function(){ done({error: 'blob'}); });
      } else if (typeof FormData !== 'undefined' && data instanceof FormData) {
        var p = new URLSearchParams();
        data.forEach(function(v, k){ if (typeof v === 'string') p.append(k, v); });
        if (!hasHeader(headers, 'content-type')) headers['Content-Type'] = 'application/x-www-form-urlencoded;charset=UTF-8';
        send(p.toString());
      } else send(typeof data === 'object' ? JSON.stringify(data) : String(data));
    } catch (e) { later(function(){ done({error: String(e)}); }); }
    return {abort: function(){
      if (aborted) return;
      aborted = true; hub.off(rid);
      try { if (B) B.abort(T, rid); } catch (e) {}
      fire('onabort', {});
    }};
  };
  var xhrPromise = function(d){
    d = d || {};
    var ctl;
    var p = new Promise(function(resolve, reject){
      var c = {};
      for (var k in d) c[k] = d[k];
      c.onload = function(r){ if (d.onload) { try { d.onload(r); } catch (e) {} } resolve(r); };
      c.onerror = function(r){ if (d.onerror) { try { d.onerror(r); } catch (e) {} } reject(r); };
      c.ontimeout = function(r){ if (d.ontimeout) { try { d.ontimeout(r); } catch (e) {} } reject(r); };
      c.onabort = function(r){ if (d.onabort) { try { d.onabort(r); } catch (e) {} } reject(r); };
      ctl = xhr(c);
    });
    p.abort = function(){ if (ctl) ctl.abort(); };
    return p;
  };

  // ---- Downloads ----
  var saveUrl = function(url, name){
    return fetch(url).then(function(r){ return r.blob(); }).then(function(blob){
      return blob.arrayBuffer().then(function(ab){
        var ok = false;
        try { ok = !!(B && B.saveData(T, String(name || ''), blob.type || '', bytesToB64(new Uint8Array(ab)))); } catch (e) {}
        if (!ok) throw new Error('save failed');
      });
    });
  };
  var download = function(a, n){
    var d = (a && typeof a === 'object') ? a : {url: a, name: n};
    var url = absUrl(d.url);
    var ok = function(){ if (typeof d.onload === 'function') { try { d.onload({}); } catch (e) {} } };
    var err = function(e){ if (typeof d.onerror === 'function') { try { d.onerror({error: 'not_succeeded', details: String(e || '')}); } catch (x) {} } };
    if (/^https?:/i.test(url)) {
      var r = false;
      try { r = !!(B && B.download(T, url, String(d.name || ''))); } catch (e) {}
      later(r ? ok : err);
    } else saveUrl(url, d.name).then(ok, err);
    return {abort: function(){}};
  };
  var downloadPromise = function(a, n){
    return new Promise(function(resolve, reject){
      var d = (a && typeof a === 'object') ? a : {url: a, name: n};
      var c = {};
      for (var k in d) c[k] = d[k];
      c.onload = function(r){ if (d.onload) d.onload(r); resolve(r); };
      c.onerror = function(r){ if (d.onerror) d.onerror(r); reject(r); };
      download(c);
    });
  };
  // Pages and scripts that save through <a download href="blob:..">.
  if (B && !W[__nHN + '_a']) {
    try { Object.defineProperty(W, __nHN + '_a', {value: true}); } catch (e) {}
    var grab = function(a){
      var href = (a && a.href) || '';
      if (!a.hasAttribute || !a.hasAttribute('download') || !/^(blob|data):/i.test(href)) return false;
      saveUrl(href, a.getAttribute('download') || '').catch(function(){});
      return true;
    };
    try {
      var oc = HTMLAnchorElement.prototype.click;
      HTMLAnchorElement.prototype.click = function(){ if (grab(this)) return; return oc.apply(this, arguments); };
      document.addEventListener('click', function(e){
        var a = e.target && e.target.closest ? e.target.closest('a[download]') : null;
        if (a && grab(a)) { e.preventDefault(); e.stopImmediatePropagation(); }
      }, true);
    } catch (e) {}
  }

  // ---- Tabs, clipboard, notifications, menu ----
  var openInTab = function(url, opt){
    var bg = typeof opt === 'boolean' ? opt : !!(opt && (opt.active === false || opt.loadInBackground));
    try { if (B) B.openTab(T, absUrl(url), bg); } catch (e) {}
    return {close: function(){}, closed: false, onclose: null};
  };
  var setClipboard = function(text){ try { if (B) B.clipboard(T, String(text)); } catch (e) {} };
  var notification = function(d, title){
    var text = (d && typeof d === 'object') ? (d.text || d.title || '') : String(d || title || '');
    try { if (B && text) B.notify(T, String(text)); } catch (e) {}
    if (d && typeof d === 'object' && typeof d.ondone === 'function') later(d.ondone);
  };
  var cmdSeq = 0;
  var regCmd = function(name, fn, opts){
    var id = (opts && typeof opts === 'object' && opts.id) ? String(opts.id) : ('c' + (++cmdSeq));
    var key = SID + ':' + id;
    hub.reg(key, fn);
    if (W.top === W) { try { if (B) B.menu(T, key, String(name)); } catch (e) {} }
    return id;
  };
  var unregCmd = function(id){
    var key = SID + ':' + id;
    hub.unreg(key);
    try { if (B) B.menuRemove(T, key); } catch (e) {}
  };

  // ---- window.onurlchange (single-page sites) ----
  if (!W[__nHN + '_u']) {
    try { Object.defineProperty(W, __nHN + '_u', {value: true}); } catch (e) {}
    try {
      if (W.onurlchange === undefined) W.onurlchange = null;
      var last = location.href;
      var check = function(){
        if (location.href === last) return;
        last = location.href;
        var ev = new CustomEvent('urlchange', {detail: {url: last}});
        try { Object.defineProperty(ev, 'url', {value: last}); } catch (e) {}
        W.dispatchEvent(ev);
        if (typeof W.onurlchange === 'function') { try { W.onurlchange(ev); } catch (e) {} }
      };
      ['pushState', 'replaceState'].forEach(function(k){
        var o = history[k];
        history[k] = function(){ var r = o.apply(this, arguments); setTimeout(check, 0); return r; };
      });
      W.addEventListener('popstate', check);
      W.addEventListener('hashchange', check);
    } catch (e) {}
  }

  var info = {
    script: {name: __nInfo.name, namespace: __nInfo.namespace, version: __nInfo.version,
      description: __nInfo.description, matches: __nInfo.matches, includes: __nInfo.includes,
      excludes: __nInfo.excludes, grant: __nInfo.grant, 'run-at': __nInfo.runAt, resources: resList(), options: {}},
    scriptMetaStr: __nMeta, scriptHandler: 'NeonBrowser', version: '1.0.4', injectInto: 'page'
  };
  var resolved = function(v){ return Promise.resolve(v); };
  var GM = {
    info: info,
    getValue: function(k, d){ return resolved(getValue(k, d)); },
    setValue: function(k, v){ return resolved(setValue(k, v)); },
    deleteValue: function(k){ return resolved(deleteValue(k)); },
    listValues: function(){ return resolved(listValues()); },
    getValues: function(keys){ return resolved(getValues(keys)); },
    setValues: function(o){ return resolved(setValues(o)); },
    deleteValues: function(keys){ return resolved(deleteValues(keys)); },
    addValueChangeListener: addListener,
    removeValueChangeListener: removeListener,
    xmlHttpRequest: xhrPromise,
    xmlhttpRequest: xhrPromise,
    download: downloadPromise,
    openInTab: function(u, o){ return resolved(openInTab(u, o)); },
    setClipboard: function(t){ return resolved(setClipboard(t)); },
    notification: function(d, t){ return resolved(notification(d, t)); },
    addStyle: function(c){ return resolved(addStyle(c)); },
    addElement: function(p, t, a){ return resolved(addElement(p, t, a)); },
    registerMenuCommand: function(n, f, o){ return resolved(regCmd(n, f, o)); },
    unregisterMenuCommand: function(id){ return resolved(unregCmd(id)); },
    getResourceUrl: function(n){ return resolved(resUrl(n)); },
    getResourceURL: function(n){ return resolved(resUrl(n)); },
    getResourceText: function(n){ return resolved(resText(n)); },
    log: function(){ try { console.log.apply(console, arguments); } catch (e) {} }
  };
  return {
    GM: GM, GM_info: info, GM_addStyle: addStyle, GM_addElement: addElement,
    GM_getValue: getValue, GM_setValue: setValue, GM_deleteValue: deleteValue, GM_listValues: listValues,
    GM_addValueChangeListener: addListener, GM_removeValueChangeListener: removeListener,
    GM_xmlhttpRequest: xhr, GM_download: download, GM_openInTab: openInTab, GM_setClipboard: setClipboard,
    GM_notification: notification, GM_registerMenuCommand: regCmd, GM_unregisterMenuCommand: unregCmd,
    GM_getResourceText: resText, GM_getResourceURL: resUrl,
    GM_getValues: getValues, GM_setValues: setValues, GM_deleteValues: deleteValues,
    GM_log: GM.log, GM_getTab: function(cb){ if (cb) later(function(){ cb({}); }); },
    GM_saveTab: function(){}, GM_getTabs: function(cb){ if (cb) later(function(){ cb({}); }); },
    GM_cookie: {
      list: function(d, cb){ if (cb) later(function(){ cb([], 'not supported'); }); },
      set: function(d, cb){ if (cb) later(function(){ cb('not supported'); }); },
      delete: function(d, cb){ if (cb) later(function(){ cb('not supported'); }); }
    }
  };
})();
"""

    /** Starts the wrapped script at its @run-at. */
    const val US_LAUNCH = """
var __nGo = function(){ try { __nRun(); } catch (e) { try { console.error('[Neon Extensions] ' + __nId, e); } catch (x) {} } };
if (__nRunAt === 'document-start') __nGo();
else if (__nRunAt === 'document-body') {
  if (document.body) __nGo();
  else {
    var __nMo = new MutationObserver(function(){ if (document.body) { __nMo.disconnect(); __nGo(); } });
    __nMo.observe(document.documentElement || document, {childList: true, subtree: true});
  }
} else if (document.readyState === 'loading') {
  document.addEventListener('DOMContentLoaded', function(){
    if (__nRunAt === 'document-end') __nGo(); else setTimeout(__nGo, 0);
  }, {once: true});
} else if (__nRunAt === 'document-end') __nGo();
else setTimeout(__nGo, 0);
"""

    /**
     * Saves a blob:/data: download (WebView's download listener can't
     * fetch those) through the tab bridge. Arguments are JSON-quoted.
     */
    fun blobSave(url: String, bridge: String, token: String, name: String): String = """
(function(u, BN, T, N){
  var B = window[BN]; if (!B) return;
  fetch(u).then(function(r){ return r.blob(); }).then(function(b){
    return b.arrayBuffer().then(function(ab){
      var x = new Uint8Array(ab), s = '', CH = 0x8000;
      for (var i = 0; i < x.length; i += CH) s += String.fromCharCode.apply(null, x.subarray(i, i + CH));
      B.saveData(T, N, b.type || '', btoa(s));
    });
  }).catch(function(){ try { B.saveData(T, N, '', ''); } catch (e) {} });
})($url, $bridge, $token, $name);
"""
    /**
     * Ad-gap hiding + cookie banners (1.1.0), injected at document start
     * only while tracker blocking is on. Fails open: everything is wrapped
     * in try/catch and its work is capped, so a page that defeats the
     * heuristics just looks unchanged. Hides leftover empty ad containers
     * whose contents were removed by the blocker, and hides common
     * cookie-consent banners (nothing is ever clicked, so no consent is
     * fabricated on the user's behalf).
     */
    const val AD_GAP_CLEANUP = """
(function(){
try {
if (window.__neonAdGap) return; window.__neonAdGap = true;
var cleaned = 0, banners = 0;
var AD_PAT = /(^|[\s_\-])(ad|ads|advert|adslot|adsbygoogle|dfp|gpt|doubleclick|banner|sponsor|taboola|outbrain|ad-unit|adbox)([\s_\-]|$)/i;
function emptyBox(el){
  if (!el || el.nodeType !== 1) return false;
  var r = el.getBoundingClientRect();
  if (r.width < 60 || r.height < 40 || r.height > window.innerHeight) return false;
  if (el.querySelector('a[href],img,iframe:not([src*="doubleclick"]):not([src*="googlesyndication"]),video,canvas,button,input,li,p,h1,h2,h3,h4')) return false;
  return (el.innerText || '').trim().length < 20;
}
function sweep(){
  if (cleaned > 60) return;
  var els = document.querySelectorAll('div,aside,section,ins');
  for (var i = 0; i < els.length; i++) {
    var el = els[i];
    if (el.getAttribute('data-nag')) continue;
    var cls = (el.className && typeof el.className === 'string') ? el.className : '';
    var id = el.id || '';
    if (!AD_PAT.test(cls) && !AD_PAT.test(id)) continue;
    if (emptyBox(el)) { el.setAttribute('data-nag','1'); el.style.setProperty('display','none','important'); cleaned++; if (cleaned > 60) break; }
  }
}
var COOKIE_PAT = /(cookie|consent|gdpr|privacy[-_]?notice|cmp|onetrust|usercentrics|cookiebot|didomi)/i;
function dismissBanners(){
  if (banners > 6) return;
  var els = document.querySelectorAll('div,section,aside,dialog,iframe');
  for (var i = 0; i < els.length; i++) {
    var el = els[i];
    if (el.getAttribute('data-nag')) continue;
    var cls = (el.className && typeof el.className === 'string') ? el.className : '';
    var id = el.id || '';
    if (!COOKIE_PAT.test(cls) && !COOKIE_PAT.test(id)) continue;
    var r = el.getBoundingClientRect();
    if (r.width < 120 || r.height < 40) continue;
    // Hiding the banner counts as a refusal: no accept button is pressed.
    el.setAttribute('data-nag','1');
    el.style.setProperty('display','none','important');
    banners++;
    if (banners > 6) break;
  }
}
var tick = 0;
var iv = setInterval(function(){
  try { sweep(); dismissBanners(); } catch (e) {}
  if (++tick > 10 || (cleaned > 60 && banners > 6)) { clearInterval(iv); return; }
}, 900);
try {
  var mo = new MutationObserver(function(m){
    if (++tick > 40) { mo.disconnect(); return; }
    try { sweep(); dismissBanners(); } catch (e) {}
  });
  mo.observe(document.documentElement || document, {childList: true, subtree: true});
} catch (e) {}
} catch (e) {}
})();
"""
}

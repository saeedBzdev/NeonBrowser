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
     * it when a password field shows up so saved logins can be filled.
     */
    const val PASSWORD_WATCH = """
(function(){
  if (window.top !== window || window.__neonPwW) return; window.__neonPwW = true;
  var B = window.__neonPw; if (!B) return;
""" + PW_HELPERS + """
  function capture(){
    var list = pws(), pw = null;
    for (var i = 0; i < list.length; i++) if (list[i].value) { pw = list[i]; break; }
    if (!pw) return;
    var u = userFor(pw);
    try { B.submit(u ? u.value : '', pw.value); } catch (e) {}
  }
  document.addEventListener('submit', capture, true);
  document.addEventListener('keydown', function(e){ if (e.key === 'Enter' && e.target && e.target.type === 'password') capture(); }, true);
  document.addEventListener('click', function(e){
    var b = e.target && e.target.closest ? e.target.closest('button,input[type=submit],input[type=button],[role=button]') : null;
    if (!b) return;
    var t = (b.getAttribute('type') || '').toLowerCase();
    if (t === 'submit' || b.form || /log|sign|next|continue|submit|enter|ورود|بعدی/i.test(b.textContent || b.value || '')) capture();
  }, true);
  function check(){ if (pws().length) { try { B.ready(); } catch (e) {} return true; } return false; }
  if (!check()) {
    var mo = new MutationObserver(function(){ if (check()) mo.disconnect(); });
    mo.observe(document.documentElement, {childList: true, subtree: true});
    setTimeout(function(){ mo.disconnect(); }, 20000);
  }
})();
"""

    /** Fills [user]/[pass] (already JSON-quoted) into the first login form. */
    fun passwordFill(user: String, pass: String): String = """
(function(U, P){
""" + PW_HELPERS + """
  var list = pws(); if (!list.length) return false;
  var pw = list[0], u = userFor(pw);
  var setter = Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set;
  function put(el, v){ el.focus(); setter.call(el, v); el.dispatchEvent(new Event('input', {bubbles: true})); el.dispatchEvent(new Event('change', {bubbles: true})); }
  if (u && U) put(u, U);
  put(pw, P); pw.blur();
  return true;
})($user, $pass);
"""
}


package com.saeedbz.neonbrowser

/**
 * Page-side halves of the page translator (1.0.4). Both run only in the
 * main frame through evaluateJavascript, which the app calls; nothing here
 * can make a network request or call the app. Text goes out only when the
 * app pulls it with collect() and comes back with apply().
 */
object TranslateScripts {

    /**
     * Language probe after load: declared language, a short sample of the
     * visible text, its dominant script and how many letters the page has.
     * Returns a JSON string.
     */
    const val PROBE = """
(function(){
  if (window.top !== window) return '';
  var d = document, de = d.documentElement;
  var lang = (de && (de.getAttribute('lang') || de.getAttribute('xml:lang'))) || '';
  if (!lang) { var m = d.querySelector('meta[http-equiv="content-language" i]'); if (m) lang = (m.getAttribute('content') || '').split(',')[0]; }
  var txt = '';
  try { txt = (d.body && d.body.innerText) || ''; } catch (e) {}
  txt = txt.replace(/\s+/g, ' ').trim();
  var letters = 0, counts = {};
  var S = [['arabic', /[\u0600-\u06FF\u0750-\u077F\uFB50-\uFDFF\uFE70-\uFEFF]/], ['hebrew', /[\u0590-\u05FF]/],
    ['cyrillic', /[\u0400-\u04FF]/], ['greek', /[\u0370-\u03FF]/], ['devanagari', /[\u0900-\u097F]/],
    ['thai', /[\u0E00-\u0E7F]/], ['hangul', /[\uAC00-\uD7AF\u1100-\u11FF]/], ['kana', /[\u3040-\u30FF]/],
    ['cjk', /[\u4E00-\u9FFF]/], ['latin', /[A-Za-z\u00C0-\u024F]/]];
  var n = Math.min(txt.length, 4000);
  for (var i = 0; i < n; i++) {
    var c = txt.charAt(i);
    for (var j = 0; j < S.length; j++) { if (S[j][1].test(c)) { letters++; counts[S[j][0]] = (counts[S[j][0]] || 0) + 1; break; } }
  }
  var best = '', bn = 0;
  for (var k in counts) if (counts[k] > bn) { bn = counts[k]; best = k; }
  if (best === 'cjk' && (counts.kana || 0) > bn / 10) best = 'kana';
  var start = Math.min(Math.floor(txt.length / 4), 600);
  return JSON.stringify({lang: String(lang).slice(0, 20), script: best, letters: letters,
    sample: txt.slice(start, start + 300)});
})()
"""

    /**
     * Installs (once per document) the translator object under [name]
     * (a JSON-quoted random per-tab name) and starts it for [target]
     * (JSON-quoted base code); [rtl] sets dir="auto" on translated blocks.
     */
    fun start(name: String, target: String, rtl: Boolean): String = """
(function(N, TL, RTL){
  var W = window;
  if (W.top !== W) return 0;
  var C = W[N];
  if (!C) {
    var D = document;
    var SKIP = {SCRIPT:1, STYLE:1, NOSCRIPT:1, TEMPLATE:1, CODE:1, PRE:1, KBD:1, SAMP:1, VAR:1, TT:1,
      TEXTAREA:1, SELECT:1, OPTION:1, OPTGROUP:1, SVG:1, MATH:1, CANVAS:1, IFRAME:1, FRAME:1, OBJECT:1, EMBED:1,
      VIDEO:1, AUDIO:1, LINK:1, META:1, BASE:1};
    var CTRL = {INPUT:1, TEXTAREA:1, SELECT:1};
    var ATTRS = ['placeholder', 'title', 'alt', 'aria-label'];
    var LETTER = /\p{L}/u;
    var MAX_SEGS = 30000;
    var segs = [], queue = [], textSeg = new WeakMap(), attrSeg = new WeakMap();
    var dirSet = [], dirSeen = new WeakSet(), langOld = null, langSet = false;
    var active = false, tl = '', rtl = false, mo = null;
    var tag = function(el){ return String(el.tagName || '').toUpperCase(); };
    var hard = function(el){
      if (SKIP[tag(el)]) return true;
      if (el.isContentEditable) return true;
      var ce = el.getAttribute ? el.getAttribute('contenteditable') : null;
      if (ce !== null && ce !== 'false') return true;
      if (el.getAttribute && el.getAttribute('translate') === 'no') return true;
      if (el.classList && el.classList.contains('notranslate')) return true;
      return false;
    };
    var skipped = function(el){
      for (var e = el; e && e.nodeType === 1; e = e.parentNode) { if (hard(e) || CTRL[tag(e)]) return true; }
      return false;
    };
    var read = function(s){ return s.a ? (s.n.getAttribute(s.a) || '') : (s.n.nodeValue || ''); };
    var write = function(s, v){ if (s.a) s.n.setAttribute(s.a, v); else s.n.nodeValue = v; };
    var enqueue = function(id){ var s = segs[id]; if (!s.q) { s.q = true; queue.push(id); } };
    var track = function(node, attr, v){
      if (!v || v.length > 5000 || !LETTER.test(v)) return;
      var id;
      if (attr) { var m = attrSeg.get(node); id = m ? m[attr] : undefined; }
      else id = textSeg.get(node);
      if (id !== undefined) {
        var s = segs[id];
        if (s.t !== null && v === s.t) return;
        if (v === s.o && s.q) return;
        s.o = v; s.t = null; enqueue(id);
        return;
      }
      if (segs.length >= MAX_SEGS) return;
      id = segs.length;
      segs.push({n: node, a: attr || null, o: v, t: null, p: null, q: false});
      if (attr) { var mm = attrSeg.get(node); if (!mm) { mm = {}; attrSeg.set(node, mm); } mm[attr] = id; }
      else textSeg.set(node, id);
      enqueue(id);
    };
    var attrs = function(el){
      if (!el.getAttribute) return;
      for (var i = 0; i < ATTRS.length; i++) {
        var a = ATTRS[i];
        if (a === 'placeholder' && !(tag(el) === 'INPUT' || tag(el) === 'TEXTAREA')) continue;
        if (CTRL[tag(el)] && a !== 'placeholder' && a !== 'title' && a !== 'aria-label') continue;
        var v = el.getAttribute(a);
        if (v) track(el, a, v);
      }
    };
    var scan = function(root){
      if (!root) return;
      if (root.nodeType === 3) { if (!skipped(root.parentNode)) track(root, null, root.nodeValue); return; }
      if (root.nodeType !== 1 || skipped(root.parentNode)) return;
      if (hard(root)) return;
      attrs(root);
      if (CTRL[tag(root)]) return;
      var w = D.createTreeWalker(root, 5, {acceptNode: function(n){
        if (n.nodeType === 3) return 1;
        if (hard(n)) return 2;
        attrs(n);
        return CTRL[tag(n)] ? 2 : 1;
      }});
      var n;
      while ((n = w.nextNode())) { if (n.nodeType === 3) track(n, null, n.nodeValue); }
    };
    var fixDir = function(el){
      if (!rtl || !el || el.nodeType !== 1 || dirSeen.has(el)) return;
      dirSeen.add(el);
      if (el.hasAttribute('dir') || el === D.documentElement || el === D.body) return;
      var disp = '';
      try { disp = getComputedStyle(el).display || ''; } catch (e) {}
      // Flex / grid containers would mirror their item order: leave them.
      if (/flex|grid/.test(disp)) return;
      el.setAttribute('dir', 'auto');
      dirSet.push(el);
    };
    var onMut = function(recs){
      if (!active) return;
      for (var i = 0; i < recs.length; i++) {
        var r = recs[i];
        if (r.type === 'childList') {
          for (var j = 0; j < r.addedNodes.length; j++) scan(r.addedNodes[j]);
        } else if (r.type === 'characterData') {
          var n = r.target;
          if (textSeg.has(n) || !skipped(n.parentNode)) track(n, null, n.nodeValue);
        } else if (r.type === 'attributes' && r.attributeName) {
          var el = r.target, a = r.attributeName, m = attrSeg.get(el);
          if (m && m[a] !== undefined) track(el, a, el.getAttribute(a) || '');
          else if (!skipped(el)) attrs(el);
        }
      }
    };
    var restore = function(){
      active = false;
      if (mo) { mo.disconnect(); mo = null; }
      var n = 0;
      for (var i = 0; i < segs.length; i++) {
        var s = segs[i];
        if (s.t !== null && read(s) === s.t) { write(s, s.o); n++; }
      }
      for (var k = 0; k < dirSet.length; k++) { if (dirSet[k].getAttribute('dir') === 'auto') dirSet[k].removeAttribute('dir'); }
      if (langSet && D.documentElement) {
        if (langOld === null) D.documentElement.removeAttribute('lang');
        else D.documentElement.setAttribute('lang', langOld);
      }
      segs = []; queue = []; textSeg = new WeakMap(); attrSeg = new WeakMap();
      dirSet = []; dirSeen = new WeakSet(); langSet = false; langOld = null;
      return n;
    };
    C = {
      start: function(t, r){
        if (active && t !== tl) restore();
        tl = t; rtl = !!r;
        if (active) return segs.length;
        active = true;
        scan(D.documentElement);
        mo = new MutationObserver(onMut);
        mo.observe(D.documentElement, {childList: true, subtree: true, characterData: true,
          attributes: true, attributeFilter: ATTRS});
        return segs.length;
      },
      collect: function(maxChars, maxItems){
        var out = [], chars = 0;
        while (queue.length && out.length < maxItems) {
          var id = queue[0], s = segs[id];
          var alive = s.a ? s.n.isConnected : (s.n.parentNode && s.n.isConnected);
          var cur = alive ? read(s) : '';
          var core = cur.trim();
          if (!alive || !core || !LETTER.test(core)) { queue.shift(); s.q = false; continue; }
          if (out.length && chars + core.length > maxChars) break;
          queue.shift(); s.q = false; s.o = cur; s.p = cur;
          out.push([id, core]);
          chars += core.length;
        }
        return JSON.stringify(out);
      },
      apply: function(json){
        if (!active) return 0;
        var list = JSON.parse(json), n = 0;
        for (var i = 0; i < list.length; i++) {
          var id = list[i][0], t = String(list[i][1] || ''), s = segs[id];
          if (!s || s.p === null) continue;
          var cur = read(s);
          if (cur !== s.p || !t) continue;
          var lead = /^\s*/.exec(cur)[0], trail = /\s*$/.exec(cur)[0];
          var v = lead + t + trail;
          s.p = null;
          if (v === cur) continue;
          s.t = v;
          write(s, v);
          if (!s.a) fixDir(s.n.parentNode);
          n++;
        }
        if (n && !langSet && D.documentElement) {
          langOld = D.documentElement.getAttribute('lang');
          D.documentElement.setAttribute('lang', tl);
          langSet = true;
        }
        return n;
      },
      restore: restore,
      isActive: function(){ return active; }
    };
    try { Object.defineProperty(W, N, {value: C, enumerable: false, configurable: false, writable: false}); } catch (e) { return -1; }
  }
  return C.start(TL, RTL);
})($name, $target, $rtl)
"""

    /** Pulls the next batch of untranslated segments ([[id, text], ...]). */
    fun collect(name: String, maxChars: Int, maxItems: Int): String =
        "(function(c){return c?c.collect($maxChars,$maxItems):'[]';})(window[$name])"

    /** Writes a batch back; [json] is a JSON-quoted JSON array string. */
    fun apply(name: String, json: String): String =
        "(function(c,j){return c?c.apply(j):0;})(window[$name],$json)"

    fun restore(name: String): String =
        "(function(c){return c?c.restore():0;})(window[$name])"
}

#!/usr/bin/env python3
"""TEMP: drive the app's WebView over CDP to diagnose YouTube playback."""
import json, sys, time, subprocess, urllib.request
import websocket

OUT = sys.argv[1]
results = {}

def sh(c):
    return subprocess.run(c, shell=True, capture_output=True, text=True).stdout

def connect():
    for _ in range(60):
        socks = sorted(set(l.split('@')[-1].strip() for l in sh("adb shell cat /proc/net/unix").splitlines() if 'devtools_remote' in l))
        if socks:
            sh("adb forward --remove-all")
            sh(f"adb forward tcp:9222 localabstract:{socks[0]}")
            try:
                pages = json.load(urllib.request.urlopen("http://127.0.0.1:9222/json", timeout=20))
                pages = [p for p in pages if p.get('type') == 'page']
                yt = [p for p in pages if 'youtube' in p.get('url', '')] or pages
                if yt:
                    print("sockets", socks, "page", yt[0]['url'])
                    return websocket.create_connection(yt[0]['webSocketDebuggerUrl'], timeout=60, suppress_origin=True)
            except Exception as e:
                print("connect err", e)
        time.sleep(3)
    raise SystemExit("no devtools")

ws = connect()
mid = [0]
events = []
def call(method, params=None):
    mid[0] += 1
    ws.send(json.dumps({"id": mid[0], "method": method, "params": params or {}}))
    while True:
        m = json.loads(ws.recv())
        if m.get('id') == mid[0]:
            return m
        events.append(m)

def drain(sec):
    end = time.time() + sec
    ws.settimeout(1)
    while time.time() < end:
        try:
            events.append(json.loads(ws.recv()))
        except Exception:
            pass
    ws.settimeout(60)

PROBE = r"""(async () => {
  const r = {};
  r.url = location.href;
  r.ua = navigator.userAgent;
  try { r.uad = navigator.userAgentData ? await navigator.userAgentData.getHighEntropyValues(['fullVersionList','platform','model','mobile']) : null; r.brands = navigator.userAgentData && navigator.userAgentData.brands; } catch(e) { r.uadErr = String(e); }
  try { const p = window.ytInitialPlayerResponse || (document.querySelector('#movie_player') && document.querySelector('#movie_player').getPlayerResponse && document.querySelector('#movie_player').getPlayerResponse());
        r.playability = p && p.playabilityStatus ? JSON.stringify(p.playabilityStatus).slice(0, 1500) : null;
        r.hasStreaming = !!(p && p.streamingData); r.sabr = p && p.streamingData ? !!p.streamingData.serverAbrStreamingUrl : null; } catch(e) { r.pErr = String(e); }
  const err = document.querySelector('.ytp-error, .player-error-message-container, ytm-player-error-message-renderer, .ytp-error-content');
  r.errorText = err ? err.innerText.slice(0, 400) : null;
  const v = document.querySelector('video');
  r.video = v ? {rs: v.readyState, ns: v.networkState, err: v.error && (v.error.code + ' ' + v.error.message), src: (v.currentSrc||'').slice(0,80), paused: v.paused, t: v.currentTime} : null;
  const hosts = {};
  performance.getEntriesByType('resource').forEach(e => { try { const h = new URL(e.name).host; hosts[h] = (hosts[h]||0) + 1; } catch(_){} });
  r.hosts = hosts;
  r.cookieNames = document.cookie.split(';').map(s => s.split('=')[0].trim());
  r.mse = typeof MediaSource, r.mms = typeof ManagedMediaSource;
  return JSON.stringify(r);
})()"""

def probe(tag):
    m = call("Runtime.evaluate", {"expression": PROBE, "awaitPromise": True, "returnByValue": True})
    try:
        v = json.loads(m['result']['result']['value'])
    except Exception:
        v = m
    results[tag] = v
    print("=====", tag); print(json.dumps(v, indent=1)[:6000]); sys.stdout.flush()

call("Network.enable")
call("Runtime.enable")
probe("A_as_is")
# Try to start playback (tap) and re-probe
call("Runtime.evaluate", {"expression": "(()=>{const v=document.querySelector('video'); if(v){v.muted=true; v.play().catch(e=>window.__perr=String(e));} return 1})()"})
drain(15)
probe("A_after_play")
sh("adb exec-out screencap -p > yt/2-after-play.png")

URL = results["A_as_is"].get("url") if isinstance(results.get("A_as_is"), dict) else None
URL = URL or "https://m.youtube.com/watch?v=jNQXAC9IVRw"

def netinfo(tag):
    hdrs = {}
    for e in events:
        if e.get('method') == 'Network.requestWillBeSentExtraInfo':
            h = {k.lower(): v for k, v in e['params'].get('headers', {}).items()}
            if 'sec-ch-ua' in h or 'user-agent' in h:
                hdrs = {k: v for k, v in h.items() if k.startswith('sec-ch-ua') or k in ('user-agent', 'x-requested-with', 'x-youtube-client-name', 'x-youtube-client-version')}
    players = []
    for e in events:
        if e.get('method') == 'Network.responseReceived':
            u = e['params']['response']['url']
            if '/youtubei/v1/player' in u or '/youtubei/v1/reel' in u:
                try:
                    b = call("Network.getResponseBody", {"requestId": e['params']['requestId']})
                    body = json.loads(b['result']['body'])
                    players.append({"url": u[:100], "status": e['params']['response']['status'], "playability": json.dumps(body.get('playabilityStatus'))[:600], "streaming": bool(body.get('streamingData'))})
                except Exception as ex:
                    players.append({"url": u[:100], "err": str(ex)[:200]})
    vp = [(e['params']['response']['status'], e['params']['response']['url'][:90]) for e in events if e.get('method') == 'Network.responseReceived' and 'googlevideo' in e['params']['response']['url']]
    results[tag + "_hdrs"] = {"lastHeaders": hdrs, "players": players, "googlevideo": vp[:25]}
    print("hdrs/players", json.dumps(results[tag + "_hdrs"], indent=0)[:5000]); sys.stdout.flush()

def variant(tag, ua, meta=None):
    if ua is None:
        call("Network.setUserAgentOverride", {"userAgent": ""})
    else:
        p = {"userAgent": ua}
        if meta: p["userAgentMetadata"] = meta
        call("Network.setUserAgentOverride", p)
    call("Network.clearBrowserCookies")
    events.clear()
    call("Page.navigate", {"url": URL})
    drain(40)
    call("Runtime.evaluate", {"expression": "(()=>{const v=document.querySelector('video'); if(v){v.muted=true; v.play().catch(()=>0);} return 1})()"})
    drain(15)
    probe(tag)
    sh(f"adb exec-out screencap -p > yt/v_{tag}.png")
    reqs = {e['params']['requestId']: e['params']['request']['url'] for e in events if e.get('method') == 'Network.requestWillBeSent'}
    fails = [dict(e['params'], url=reqs.get(e['params']['requestId'], '')[:150]) for e in events if e.get('method') == 'Network.loadingFailed']
    resp = [(e['params']['response']['status'], e['params']['response']['url'][:120]) for e in events if e.get('method') == 'Network.responseReceived' and ('googlevideo' in e['params']['response']['url'] or 'youtubei' in e['params']['response']['url'] or 'jnn-pa' in e['params']['response']['url'])]
    results[tag + "_net"] = {"failed": fails[:30], "yt": resp[:60]}
    print("net", json.dumps(results[tag + "_net"], indent=0)[:3000])
    netinfo(tag)

ua = results["A_as_is"].get("ua", "") if isinstance(results.get("A_as_is"), dict) else ""
import re
major = (re.search(r"Chrome/(\d+)", ua) or [None, "120"])[1]
full = (re.search(r"Chrome/([\d.]+)", ua) or [None, major + ".0.0.0"])[1]
andv = (re.search(r"Android (\d+)", ua) or [None, "14"])[1]
wv = ua.replace(") AppleWebKit", "; wv) AppleWebKit").replace("Chrome/", "Version/4.0 Chrome/") if "; wv" not in ua else ua
_unused = f"Mozilla/5.0 (Linux; Android 14; sdk_gphone64_x86_64 Build/UE1A.230829.050; wv) AppleWebKit/537.36 (KHTML, like Gecko) Version/4.0 Chrome/{full} Mobile Safari/537.36"
chrome_meta = {"brands": [{"brand": "Chromium", "version": major}, {"brand": "Google Chrome", "version": major}, {"brand": "Not_A Brand", "version": "24"}],
               "fullVersion": full, "platform": "Android", "platformVersion": andv + ".0.0", "architecture": "", "model": "sdk_gphone64_x86_64", "mobile": True}
wv_meta = dict(chrome_meta, brands=[{"brand": "Chromium", "version": major}, {"brand": "Android WebView", "version": major}, {"brand": "Not_A Brand", "version": "24"}])
variant("A2_app_default_reload", None)

def nav_js(tag, url, wait=35):
    events.clear()
    call("Runtime.evaluate", {"expression": "location.href=" + json.dumps(url)})
    drain(wait)
    probe(tag)
    sh(f"adb exec-out screencap -p > yt/v_{tag}.png")
    netinfo(tag)

def nav_cdp(tag, url, wait=35):
    events.clear()
    call("Page.navigate", {"url": url})
    drain(wait)
    probe(tag)
    sh(f"adb exec-out screencap -p > yt/v_{tag}.png")
    netinfo(tag)

nav_js("E_js_to_wikipedia", "https://en.m.wikipedia.org/wiki/Web_browser", 25)
nav_js("F_js_back_to_youtube", "https://m.youtube.com/watch?v=jNQXAC9IVRw")
call("Page.navigate", {"url": "https://en.m.wikipedia.org/wiki/Main_Page"}); drain(20)
nav_cdp("G_cdp_to_youtube", "https://m.youtube.com/watch?v=jNQXAC9IVRw")
json.dump(results, open(OUT, "w"), indent=1)

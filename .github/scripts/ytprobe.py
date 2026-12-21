#!/usr/bin/env python3
"""TEMP: drive the app's WebView over CDP to check YouTube compatibility mode."""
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
                pages = [p for p in json.load(urllib.request.urlopen("http://127.0.0.1:9222/json", timeout=20)) if p.get('type') == 'page']
                yt = [p for p in pages if 'youtube' in p.get('url', '')] or pages
                if yt:
                    print("page", yt[0]['url'])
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
  const r = {url: location.href, ua: navigator.userAgent};
  try { r.uad = navigator.userAgentData ? await navigator.userAgentData.getHighEntropyValues(['fullVersionList','platform','model']) : null; } catch(e) { r.uadErr = String(e); }
  try { const mp = document.querySelector('#movie_player');
        const p = (mp && mp.getPlayerResponse && mp.getPlayerResponse()) || window.ytInitialPlayerResponse;
        r.playability = p && p.playabilityStatus ? JSON.stringify({status: p.playabilityStatus.status, reason: p.playabilityStatus.reason}) : null;
        r.hasStreaming = !!(p && p.streamingData); } catch(e) { r.pErr = String(e); }
  const err = document.querySelector('.ytp-error, .player-error-message-container, ytm-player-error-message-renderer, .ytp-error-content');
  r.errorText = err ? err.innerText.slice(0, 300) : null;
  const v = document.querySelector('video');
  r.video = v ? {rs: v.readyState, err: v.error && (v.error.code + ' ' + v.error.message), paused: v.paused, t: v.currentTime} : null;
  r.appScripts = {pwWatch: !!window.__neonPwW, fp: !!window.__neonFp};
  r.cookieNames = document.cookie.split(';').map(s => s.split('=')[0].trim());
  return JSON.stringify(r);
})()"""

def probe(tag):
    m = call("Runtime.evaluate", {"expression": PROBE, "awaitPromise": True, "returnByValue": True})
    try:
        v = json.loads(m['result']['result']['value'])
    except Exception:
        v = m
    results[tag] = v
    print("=====", tag); print(json.dumps(v, indent=1)[:4000]); sys.stdout.flush()

def net(tag):
    reqs = {e['params']['requestId']: e['params']['request']['url'] for e in events if e.get('method') == 'Network.requestWillBeSent'}
    fails = [{"url": reqs.get(e['params']['requestId'], '')[:140], "err": e['params'].get('errorText'), "cors": e['params'].get('corsErrorStatus')} for e in events if e.get('method') == 'Network.loadingFailed']
    ads = [(e['params']['response']['status'], e['params']['response']['url'][:110]) for e in events if e.get('method') == 'Network.responseReceived' and ('doubleclick' in e['params']['response']['url'] or 'googlevideo' in e['params']['response']['url'] or '/youtubei/v1/player' in e['params']['response']['url'])]
    players = []
    for e in events:
        if e.get('method') == 'Network.responseReceived' and '/youtubei/v1/player' in e['params']['response']['url']:
            try:
                b = json.loads(call("Network.getResponseBody", {"requestId": e['params']['requestId']})['result']['body'])
                ps = b.get('playabilityStatus') or {}
                players.append({"status": ps.get('status'), "reason": ps.get('reason'), "streaming": bool(b.get('streamingData'))})
            except Exception as ex:
                players.append({"err": str(ex)[:120]})
    hdr = {}
    for e in events:
        if e.get('method') == 'Network.requestWillBeSentExtraInfo':
            h = {k.lower(): v for k, v in e['params'].get('headers', {}).items()}
            if 'sec-ch-ua-model' in h:
                hdr = {k: v for k, v in h.items() if k.startswith('sec-ch-ua') or k in ('user-agent', 'x-requested-with')}
    results[tag + "_net"] = {"failed": fails[:30], "ads_media_player": ads[:40], "players": players, "hdr": hdr}
    print("net", tag, json.dumps(results[tag + "_net"], indent=0)[:5000]); sys.stdout.flush()

call("Network.enable"); call("Runtime.enable")
probe("A_watch_as_loaded")

def nav(tag, url, wait=40):
    events.clear()
    call("Runtime.evaluate", {"expression": "location.href=" + json.dumps(url)})
    drain(wait)
    call("Runtime.evaluate", {"expression": "(()=>{const v=document.querySelector('video'); if(v){v.muted=true; v.play().catch(()=>0);} const b=document.querySelector('.ytp-large-play-button,.ytmCuedOverlayPlayButton,button[aria-label*=Play]'); if(b) b.click(); return 1})()"})
    drain(15)
    probe(tag)
    sh(f"adb exec-out screencap -p > yt/v_{tag}.png")
    net(tag)

nav("B_watch_reload", "https://m.youtube.com/watch?v=jNQXAC9IVRw")
nav("C_embed_nocookie", "https://www.youtube-nocookie.com/embed/jNQXAC9IVRw")
nav("D_wikipedia_blocker_still_on", "https://en.m.wikipedia.org/wiki/Web_browser", 20)
nav("E_back_to_youtube", "https://m.youtube.com/watch?v=jNQXAC9IVRw")
json.dump(results, open(OUT, "w"), indent=1)

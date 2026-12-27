part of 'main.dart';

// ---------------------------------------------------------------------------
// Bridge to the native browser (Kotlin: Browser.kt / BrowserTab.kt).
// Every tab is a real Chromium WebView owned by Kotlin; Flutter shows the
// current one through an AndroidView (Texture Layer Hybrid Composition, so
// the glass chrome blurs the live page underneath).
// ---------------------------------------------------------------------------

class WebBridge {
  static const _ch = MethodChannel('neon_browser/web');
  static const viewType = 'neon_browser/webview';

  static void init() {
    _ch.setMethodCallHandler((call) async {
      if (call.method == 'event') {
        final raw = call.arguments;
        if (raw is Map) {
          browser.handleEvent(raw.map((k, v) => MapEntry('$k', v)));
        }
      }
      return null;
    });
  }

  static Future<T?> _call<T>(String method,
      [Map<String, Object?>? args]) async {
    try {
      return await _ch.invokeMethod<T>(method, args);
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  static Future<void> load(int id, String url) =>
      _call<Object?>('load', {'id': id, 'url': url});
  static Future<void> loadInsecure(int id, String url) =>
      _call<Object?>('loadInsecure', {'id': id, 'url': url});
  static Future<void> reload(int id) => _call<Object?>('reload', {'id': id});
  static Future<void> stop(int id) => _call<Object?>('stop', {'id': id});
  static Future<bool> goBack(int id) async =>
      (await _call<bool>('goBack', {'id': id})) ?? false;
  static Future<bool> goForward(int id) async =>
      (await _call<bool>('goForward', {'id': id})) ?? false;
  static Future<void> close(int id) => _call<Object?>('close', {'id': id});
  static Future<void> find(int id, String query) =>
      _call<Object?>('find', {'id': id, 'query': query});
  static Future<void> findNext(int id, bool forward) =>
      _call<Object?>('findNext', {'id': id, 'forward': forward});
  static Future<void> clearFind(int id) =>
      _call<Object?>('clearFind', {'id': id});
  static Future<void> setDesktop(int id, bool on) =>
      _call<Object?>('setDesktop', {'id': id, 'on': on});
  static Future<String?> reader(int id) => _call<String>('reader', {'id': id});
  static Future<void> eruda(int id) => _call<Object?>('eruda', {'id': id});
  static Future<Uint8List?> snapshot(int id) =>
      _call<Uint8List>('snapshot', {'id': id});
  static Future<void> share(String url, String title) =>
      _call<Object?>('share', {'url': url, 'title': title});
  static Future<void> download(int id, String url) =>
      _call<Object?>('download', {'id': id, 'url': url});
  /// Warm DNS / preconnect (and optionally prefetch) a likely next page.
  static Future<void> warm(String url, {bool prefetch = false}) =>
      _call<Object?>('warm', {'url': url, 'prefetch': prefetch});
  /// Translates the page in place to [target] (base language code).
  /// [manual]: the user asked (private tabs translate only then).
  static Future<bool> translate(int id, String target,
          {bool manual = true}) async =>
      (await _call<bool>(
          'translate', {'id': id, 'target': target, 'manual': manual})) ??
      false;
  static Future<void> translateRestore(int id) =>
      _call<Object?>('translateRestore', {'id': id});
  static Future<void> applySettings() => _call<Object?>('applySettings');
  /// Feature 3: FLAG_SECURE on the activity while the active tab is private.
  static Future<void> setSecure(bool on) =>
      _call<Object?>('setSecure', {'on': on});
  /// Feature 1: rebuild a crashed tab's WebView at [url] (Dart's copy).
  static Future<Map<Object?, Object?>?> recreate(int id, String url) =>
      _call<Map<Object?, Object?>>('recreate', {'id': id, 'url': url});
  /// Feature 5: blocklist size + last auto-update (ms epoch, 0 = never).
  static Future<Map<String, Object?>> blocklistInfo() async {
    final raw = await _call<Map<Object?, Object?>>('blocklistInfo');
    return raw?.map((k, v) => MapEntry('$k', v)) ?? {};
  }
  /// Feature 8: home-screen shortcuts supported by the launcher.
  static Future<bool> shortcutSupported() async =>
      (await _call<bool>('shortcutSupported')) ?? false;
  static Future<bool> addToHomeScreen(String url, String title) async =>
      (await _call<bool>('addToHomeScreen', {'url': url, 'title': title})) ??
      false;
  static Future<void> clearAll() => _call<Object?>('clearAll');
  static Future<bool> exitFullscreen() async =>
      (await _call<bool>('exitFullscreen')) ?? false;
  static Future<void> moveToBack() => _call<Object?>('moveToBack');
  static Future<void> openDefaultApps() => _call<Object?>('openDefaultApps');
  static Future<int> blocklistSize() async =>
      (await _call<int>('blocklistSize')) ?? 0;
  static Future<bool> privateSupported() async =>
      (await _call<bool>('privateSupported')) ?? false;
  static Future<bool> darkeningSupported() async =>
      (await _call<bool>('darkeningSupported')) ?? false;
  static Future<String?> initialUrl() => _call<String>('initialUrl');

  static Future<List<Map<String, Object?>>> downloads() async {
    final raw = await _call<List<Object?>>('downloads');
    if (raw == null) return [];
    return raw
        .whereType<Map<Object?, Object?>>()
        .map((m) => m.map((k, v) => MapEntry('$k', v)))
        .toList();
  }

  static Future<bool> openDownload(int downloadId) async =>
      (await _call<bool>('openDownload', {'downloadId': downloadId})) ?? false;
  static Future<bool> pauseDownload(int downloadId) async =>
      (await _call<bool>('pauseDownload', {'downloadId': downloadId})) ?? false;
  static Future<bool> resumeDownload(int downloadId) async =>
      (await _call<bool>('resumeDownload', {'downloadId': downloadId})) ??
      false;
  static Future<bool> cancelDownload(int downloadId) async =>
      (await _call<bool>('cancelDownload', {'downloadId': downloadId})) ??
      false;
  static Future<bool> removeDownload(int downloadId) async =>
      (await _call<bool>('removeDownload', {'downloadId': downloadId})) ??
      false;

  // ---- Neon Extensions (Kotlin UserScripts.kt) ----

  /// Downloads + caches a userscript. {ok: bool, version, name, error}.
  static Future<Map<String, Object?>> usInstall(String id, String url) async {
    final raw = await _call<Map<Object?, Object?>>(
        'usInstall', {'scriptId': id, 'url': url});
    return raw?.map((k, v) => MapEntry('$k', v)) ??
        {'ok': false, 'error': 'unavailable'};
  }

  static Future<void> usRemove(String id) =>
      _call<Object?>('usRemove', {'scriptId': id});

  /// id -> {version, updated} for enabled, downloaded scripts.
  static Future<Map<String, Map<String, Object?>>> usStatus() async {
    final raw = await _call<Map<Object?, Object?>>('usStatus');
    if (raw == null) return {};
    return {
      for (final e in raw.entries)
        if (e.value is Map)
          '${e.key}': (e.value as Map).map((k, v) => MapEntry('$k', v))
    };
  }

  static Future<void> usRun(int tabId, String key) =>
      _call<Object?>('usRun', {'id': tabId, 'key': key});

  static Future<bool> vpnStart() async =>
      (await _call<bool>('vpnStart')) ?? false;
  static Future<void> vpnStop() => _call<Object?>('vpnStop');
  static Future<Map<String, Object?>> vpnStatus() async {
    final raw = await _call<Map<Object?, Object?>>('vpnStatus');
    return raw?.map((k, v) => MapEntry('$k', v)) ?? {};
  }
}

/// The live page of [tab]. Keyed by tab id: switching tabs swaps the
/// platform view while Kotlin keeps every tab's WebView alive.
class WebSurface extends StatelessWidget {
  final BrowserTab tab;
  const WebSurface({super.key, required this.tab});

  @override
  Widget build(BuildContext context) {
    if (defaultTargetPlatform != TargetPlatform.android) {
      return const SizedBox.expand();
    }
    return AndroidView(
      key: ValueKey('web-${tab.id}-${tab.gen}'),
      viewType: WebBridge.viewType,
      layoutDirection: TextDirection.ltr,
      creationParams: <String, Object?>{
        'tabId': tab.id,
        'incognito': tab.incognito,
        'url': tab.url,
        'desktop': tab.desktop,
      },
      creationParamsCodec: const StandardMessageCodec(),
      gestureRecognizers: <Factory<OneSequenceGestureRecognizer>>{
        Factory<OneSequenceGestureRecognizer>(() => EagerGestureRecognizer()),
      },
    );
  }
}

/// Turns what was typed into a URL: a web address (https:// added, so
/// HTTPS is the default) or a search with the chosen engine.
String resolveInput(String input, SearchEngine engine) {
  final text = input.trim();
  if (text.isEmpty) return '';
  final lower = text.toLowerCase();
  if (RegExp(r'^(https?|about|data|file|intent|mailto|tel):',
          caseSensitive: false)
      .hasMatch(text)) {
    return text;
  }
  final hasSpace = text.contains(' ');
  final looksLikeHost = RegExp(
          r'^([a-z0-9\u00a1-\uffff-]+\.)+[a-z\u00a1-\uffff]{2,}(:\d+)?(/.*)?$',
          caseSensitive: false)
      .hasMatch(text);
  final isLocal = RegExp(r'^(localhost|\d{1,3}(\.\d{1,3}){3})(:\d+)?(/.*)?$')
      .hasMatch(lower);
  if (!hasSpace && (looksLikeHost || isLocal)) {
    return isLocal ? 'http://$text' : 'https://$text';
  }
  return engine.queryUrl(text);
}

/// Saved passwords (Kotlin Passwords.kt). Passwords themselves only come
/// back from [reveal] within a minute of a successful [deviceAuth].
class PasswordBridge {
  static Future<List<Map<String, Object?>>> list() async {
    final raw = await WebBridge._call<List<Object?>>('pwList');
    if (raw == null) return [];
    return raw
        .whereType<Map<Object?, Object?>>()
        .map((m) => m.map((k, v) => MapEntry('$k', v)))
        .toList();
  }

  /// "ok" | "cancel" | "fail" | "noLock"
  static Future<String> deviceAuth(String title) async =>
      (await WebBridge._call<String>('deviceAuth', {'title': title})) ?? 'fail';
  /// True while the ~30 s window opened by a successful [deviceAuth] lasts.
  static Future<bool> authValid() async =>
      (await WebBridge._call<bool>('pwAuthValid')) ?? false;
  static Future<String?> reveal(int id) =>
      WebBridge._call<String>('pwReveal', {'credId': id});
  /// Copies natively (clip marked sensitive, cleared after ~60 s).
  static Future<bool> copy(int id) async =>
      (await WebBridge._call<bool>('pwCopy', {'credId': id})) ?? false;
  static Future<bool> update(int id, String username, String? password) async =>
      (await WebBridge._call<bool>('pwUpdate',
          {'credId': id, 'username': username, 'password': password})) ??
      false;
  static Future<bool> delete(int id) async =>
      (await WebBridge._call<bool>('pwDelete', {'credId': id})) ?? false;
  static Future<bool> saveOffered(int tabId) async =>
      (await WebBridge._call<bool>('pwSaveOffered', {'id': tabId})) ?? false;
  static Future<void> dismissOffered(int tabId) =>
      WebBridge._call<Object?>('pwDismissOffered', {'id': tabId});
  static Future<bool> fill(int tabId, int credId) async =>
      (await WebBridge._call<bool>('pwFill', {'id': tabId, 'credId': credId})) ??
      false;
}

/// Pages the translator works on: http(s), and not a YouTube
/// compatibility-mode site (Kotlin SiteCompat checks the same list).
bool translatableUrl(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) {
    return false;
  }
  final h = uri.host.toLowerCase();
  const compat = [
    'youtube.com',
    'youtu.be',
    'youtube-nocookie.com',
    'youtubekids.com'
  ];
  return !compat.any((c) => h == c || h.endsWith('.$c'));
}

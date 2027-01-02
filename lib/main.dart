import 'dart:async';
import 'dart:convert';
import 'dart:io' as io;
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'i18n.dart';

part 'motion.dart';
part 'ui_kit.dart';
part 'web_bridge.dart';
part 'browser.dart';
part 'tabs.dart';
part 'pages.dart';
part 'settings_page.dart';
part 'home_page.dart';
part 'passwords_page.dart';
part 'extensions_page.dart';

/// NeonBrowser — a private Android browser on the Chromium engine
/// (Android System WebView), dressed like the other Neon apps: iOS 26
/// liquid glass chrome, a floating search dock that collapses on scroll,
/// three skins, wallpapers, dark/light, twelve languages (fa/ar RTL).
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    systemNavigationBarColor: Colors.transparent,
  ));
  WebBridge.init();
  runApp(const NeonBrowserApp());
}

/// Last touch position (glass menus open there when they have no anchor).
Offset? lastPointerDown;

// ---------------------------------------------------------------------------
// Settings persistence (Kotlin SharedPreferences "neon_browser_settings")
// ---------------------------------------------------------------------------

class SettingsBridge {
  static const _bridge = MethodChannel('neon_browser/settings');

  static Future<Map<String, Object?>> loadAll() async {
    try {
      final raw = await _bridge.invokeMapMethod<String, Object?>('getAll');
      return raw ?? {};
    } on PlatformException {
      return {};
    } on MissingPluginException {
      return {};
    }
  }

  static Future<void> save(String key, Object value) async {
    try {
      await _bridge.invokeMethod('set', {'key': key, 'value': value});
    } on PlatformException {
      // Settings still apply for this session.
    } on MissingPluginException {
      // Non-Android host: in-memory only.
    }
  }

  static Future<String?> pickWallpaper() async {
    try {
      final path = await _bridge.invokeMethod<String>('pickWallpaper');
      return (path == null || path.isEmpty) ? null : path;
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  static Future<Map<String, Object?>?> appInfo() async {
    try {
      return await _bridge.invokeMapMethod<String, Object?>('appInfo');
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}

// ---------------------------------------------------------------------------
// App settings
// ---------------------------------------------------------------------------

class SearchEngine {
  final String id;
  final String name;
  final String url; // %s = query
  const SearchEngine(this.id, this.name, this.url);

  static const all = [
    SearchEngine('ddg', 'DuckDuckGo', 'https://duckduckgo.com/?q=%s'),
    SearchEngine('google', 'Google', 'https://www.google.com/search?q=%s'),
    SearchEngine(
        'brave', 'Brave Search', 'https://search.brave.com/search?q=%s'),
    SearchEngine(
        'startpage', 'Startpage', 'https://www.startpage.com/do/search?q=%s'),
  ];

  static SearchEngine byId(String id) =>
      all.firstWhere((e) => e.id == id, orElse: () => all.first);

  String queryUrl(String q) =>
      url.replaceFirst('%s', Uri.encodeQueryComponent(q));
}

/// DNS-over-HTTPS presets (ids mirrored in Kotlin Doh.PROVIDERS).
class DohProvider {
  final String id;
  final String name;
  final String url;
  const DohProvider(this.id, this.name, this.url);

  static const all = [
    DohProvider('quad9', 'Quad9', 'https://dns.quad9.net/dns-query'),
    DohProvider(
        'cloudflare', 'Cloudflare 1.1.1.1', 'https://cloudflare-dns.com/dns-query'),
    DohProvider('google', 'Google', 'https://dns.google/dns-query'),
    DohProvider('adguard', 'AdGuard', 'https://dns.adguard-dns.com/dns-query'),
    DohProvider('nextdns', 'NextDNS', 'https://dns.nextdns.io/dns-query'),
    DohProvider('mullvad', 'Mullvad', 'https://dns.mullvad.net/dns-query'),
    DohProvider('shecan', 'Shecan (شکن)', 'https://free.shecan.ir/dns-query'),
    DohProvider(
        'electro', 'Electro (الکترو)', 'https://dns.electrotm.org/dns-query'),
    DohProvider('403', '403.online', 'https://dns.403.online/dns-query'),
    DohProvider('begzar', 'Begzar (بگذر)', 'https://dns.begzar.ir/dns-query'),
  ];

  static DohProvider? byId(String id) {
    for (final p in all) {
      if (p.id == id) return p;
    }
    return null;
  }
}

/// App UI font presets (Settings > Display > Font). Latin-only fonts fall
/// back to Vazirmatn for Persian / Arabic glyphs.
class UiFont {
  final String id;
  final String name;
  final String? family; // null = the system font
  final List<String>? fallback;
  const UiFont(this.id, this.name, this.family, [this.fallback]);

  static const all = [
    UiFont('system', '', null),
    UiFont('vazirmatn', 'Vazirmatn', 'Vazirmatn'),
    UiFont('sahel', 'Sahel', 'Sahel'),
    UiFont('shabnam', 'Shabnam', 'Shabnam'),
    UiFont('inter', 'Inter', 'Inter', ['Vazirmatn']),
    UiFont('roboto', 'Roboto', 'Roboto Neon', ['Vazirmatn']),
  ];

  static UiFont byId(String id) =>
      all.firstWhere((f) => f.id == id, orElse: () => all[1]);
}

/// A home page shortcut tile.
class Shortcut {
  final String title;
  final String url;
  const Shortcut(this.title, this.url);

  static const defaults = [
    Shortcut('Google', 'https://www.google.com'),
    Shortcut('YouTube', 'https://www.youtube.com'),
    Shortcut('Wikipedia', 'https://www.wikipedia.org'),
    Shortcut('GitHub', 'https://github.com'),
    Shortcut('X', 'https://x.com'),
    Shortcut('Instagram', 'https://www.instagram.com'),
    Shortcut('Reddit', 'https://www.reddit.com'),
    Shortcut('ChatGPT', 'https://chatgpt.com'),
  ];

  Map<String, String> toJson() => {'t': title, 'u': url};
}

class AppSettings extends ChangeNotifier {
  // --- Look (same model as Neon Message) ---
  ThemeMode themeMode = ThemeMode.system;
  String language = 'en'; // English default; see Strings.languages
  int accentIndex = 0;
  double glass = 0.75;
  String wallpaper = 'img_grey'; // neutral grey liquid glass
  String wallpaperPath = '';
  int skin = 0; // 0 Liquid Glass, 1 Minimal, 2 Neon
  String uiFont = 'vazirmatn'; // see UiFont.all

  // --- Search ---
  String searchEngine = 'ddg';
  bool suggestions = true;

  // --- Privacy (keys mirrored in Kotlin BrowserConfig) ---
  bool blockTrackers = true;
  bool httpsOnly = true;
  bool doh = false;
  bool antiFingerprint = false;
  bool webDark = false;
  bool devTools = false;
  bool blockThirdPartyCookies = true;
  bool javascript = true;
  Set<String> siteAllowlist = {};
  /// Per-site "page below bar" choice (host -> on/off). Missing = auto.
  Map<String, bool> pageBelowSites = {};
  bool appTrackingProtection = false;
  String dohProvider = 'quad9';
  String dohCustom = '';
  bool savePasswords = true;
  bool speedMode = true;
  /// v1.2: page text zoom in percent (50–200; 100 = the WebView default).
  /// Mirrored in Kotlin BrowserConfig.textZoom (settings.textZoom).
  int textZoom = 100;
  /// v1.2: wipe all browsing data when the app is closed / backgrounded.
  /// Default OFF — the app has a private-tab concept, but normal tabs are
  /// not sessions the user "logs out" of, so we don't assume paranoia.
  bool clearOnExit = false;
  /// Feature 10: move the address bar to the bottom of the screen.
  bool addressBarBottom = false;
  /// Feature 7: per-site overrides (host -> {js,cookies,desktop,translate}).
  Map<String, Map<String, bool>> siteSettings = {};

  /// Neon Extensions (userscripts) switched on, by catalog id. Mirrored in
  /// Kotlin BrowserConfig.userScripts.
  Set<String> userScripts = {};

  // --- Page translation (1.0.4; offer/always/never-sites mirrored in
  // Kotlin BrowserConfig) ---
  /// Target language code; '' = the app's UI language.
  String translateTarget = '';
  bool translateOffer = true;
  Set<String> translateAlways = {};
  Set<String> translateNeverLangs = {};
  Set<String> translateNeverSites = {};

  // --- Start-up & home page ---
  String onLaunch = 'last'; // last | home
  List<Shortcut> shortcuts = List.of(Shortcut.defaults);

  static const textZoomSteps = [50, 75, 100, 125, 150, 175, 200];
  static const wallpapers = [
    'img_grey',
    'img_aurora',
    'img_liquid',
    'ios26',
    'white',
    'grey',
    'dark',
    'aurora'
  ];
  static const skinAccents = [0, 3, 5];
  static const accents = <Color>[
    Color(0xFF0A84FF),
    Color(0xFFBF5AF2),
    Color(0xFFFF375F),
    Color(0xFF30D158),
    Color(0xFFFF9F0A),
    Color(0xFF64D2FF),
  ];

  Color get accent => accents[accentIndex % accents.length];
  Strings get t => Strings.of(language);
  SearchEngine get engine => SearchEngine.byId(searchEngine);

  ThemeMode get effectiveThemeMode {
    if (skin == 2) return ThemeMode.dark;
    if (wallpaper == 'white' ||
        wallpaper == 'grey' ||
        wallpaper == 'img_grey') {
      return ThemeMode.light;
    }
    if (wallpaper == 'dark' ||
        wallpaper == 'img_liquid' ||
        wallpaper == 'img_aurora') {
      return ThemeMode.dark;
    }
    return themeMode;
  }

  Future<Map<String, Object?>> load() async {
    final m = await SettingsBridge.loadAll();
    themeMode = switch (m['themeMode']) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
    final lang = m['language'] as String?;
    language = Strings.languages.any((l) => l['code'] == lang)
        ? lang!
        : language;
    accentIndex = (m['accentIndex'] as num?)?.toInt() ?? accentIndex;
    glass = (m['glass'] as num?)?.toDouble() ?? glass;
    wallpaper = (m['wallpaper'] as String?) ?? wallpaper;
    wallpaperPath = (m['wallpaperPath'] as String?) ?? wallpaperPath;
    if (wallpaper == 'custom' && wallpaperPath.isEmpty) wallpaper = 'img_grey';
    skin = ((m['skin'] as num?)?.toInt() ?? skin).clamp(0, 2);
    Skin.id = skin;
    uiFont = UiFont.byId((m['uiFont'] as String?) ?? uiFont).id;
    searchEngine = (m['searchEngine'] as String?) ?? searchEngine;
    suggestions = (m['suggestions'] as bool?) ?? suggestions;
    blockTrackers = (m['blockTrackers'] as bool?) ?? blockTrackers;
    httpsOnly = (m['httpsOnly'] as bool?) ?? httpsOnly;
    doh = (m['doh'] as bool?) ?? doh;
    antiFingerprint = (m['antiFingerprint'] as bool?) ?? antiFingerprint;
    webDark = (m['webDark'] as bool?) ?? webDark;
    devTools = (m['devTools'] as bool?) ?? devTools;
    blockThirdPartyCookies =
        (m['blockThirdPartyCookies'] as bool?) ?? blockThirdPartyCookies;
    javascript = (m['javascript'] as bool?) ?? javascript;
    siteAllowlist = decodeStringList(m['siteAllowlist']).toSet();
    pageBelowSites = _decodeBoolMap(m['pageBelowSites']);
    appTrackingProtection =
        (m['appTrackingProtection'] as bool?) ?? appTrackingProtection;
    dohProvider = (m['dohProvider'] as String?) ?? dohProvider;
    dohCustom = (m['dohCustom'] as String?) ?? dohCustom;
    savePasswords = (m['savePasswords'] as bool?) ?? savePasswords;
    speedMode = (m['speedMode'] as bool?) ?? speedMode;
    textZoom = ((m['textZoom'] as num?)?.toInt() ?? textZoom).clamp(50, 200);
    clearOnExit = (m['clearOnExit'] as bool?) ?? clearOnExit;
    addressBarBottom = (m['addressBarBottom'] as bool?) ?? addressBarBottom;
    siteSettings = _decodeSiteSettings(m['siteSettings']);
    userScripts = decodeStringList(m['userScriptsEnabled']).toSet();
    translateTarget = (m['translateTarget'] as String?) ?? translateTarget;
    translateOffer = (m['translateOffer'] as bool?) ?? translateOffer;
    translateAlways = decodeStringList(m['translateAlways']).toSet();
    translateNeverLangs = decodeStringList(m['translateNeverLangs']).toSet();
    translateNeverSites = decodeStringList(m['translateNeverSites']).toSet();
    onLaunch = (m['onLaunch'] as String?) ?? onLaunch;
    final rawShortcuts = m['shortcuts'];
    if (rawShortcuts is String && rawShortcuts.isNotEmpty) {
      try {
        shortcuts = [
          for (final e in jsonDecode(rawShortcuts) as List)
            if (e is Map && e['u'] is String)
              Shortcut('${e['t'] ?? ''}', e['u'] as String)
        ];
      } catch (_) {}
    }
    notifyListeners();
    return m;
  }

  void _set(String key, Object value, void Function() apply,
      {bool native = false}) {
    apply();
    notifyListeners();
    final saved = SettingsBridge.save(key, value);
    if (native) saved.then((_) => WebBridge.applySettings());
  }

  void setTheme(ThemeMode mode) => _set(
      'themeMode',
      switch (mode) {
        ThemeMode.light => 'light',
        ThemeMode.dark => 'dark',
        ThemeMode.system => 'system',
      },
      () => themeMode = mode);
  void setLanguage(String code) =>
      _set('language', code, () => language = code);
  void setAccent(int i) => _set('accentIndex', i, () => accentIndex = i);
  void setGlass(double v) => _set('glass', v, () => glass = v);
  void setWallpaper(String v) => _set('wallpaper', v, () => wallpaper = v);
  void setCustomWallpaper(String path) {
    _set('wallpaperPath', path, () => wallpaperPath = path);
    setWallpaper('custom');
  }

  void setSkin(int v) {
    final prev = skin;
    _set('skin', v, () {
      skin = v;
      Skin.id = v;
    });
    setAccent(skinAccents[v % skinAccents.length]);
    if (v == 2 && wallpaper != 'custom') setWallpaper('aurora');
    if (prev == 2 && v != 2 && wallpaper == 'aurora') setWallpaper('img_grey');
  }

  void setUiFont(String id) => _set('uiFont', id, () => uiFont = id);
  UiFont get font => UiFont.byId(uiFont);

  void setUserScript(String id, bool on) {
    final next = {...userScripts};
    on ? next.add(id) : next.remove(id);
    _set('userScriptsEnabled', jsonEncode(next.toList()),
        () => userScripts = next,
        native: true);
  }

  void setSearchEngine(String id) =>
      _set('searchEngine', id, () => searchEngine = id);
  void setSuggestions(bool v) => _set('suggestions', v, () => suggestions = v);
  void setBlockTrackers(bool v) =>
      _set('blockTrackers', v, () => blockTrackers = v, native: true);
  void setHttpsOnly(bool v) =>
      _set('httpsOnly', v, () => httpsOnly = v, native: true);
  void setDoh(bool v) => _set('doh', v, () => doh = v, native: true);
  void setAntiFingerprint(bool v) =>
      _set('antiFingerprint', v, () => antiFingerprint = v, native: true);
  void setWebDark(bool v) =>
      _set('webDark', v, () => webDark = v, native: true);
  void setDevTools(bool v) =>
      _set('devTools', v, () => devTools = v, native: true);
  void setBlockThirdPartyCookies(bool v) =>
      _set('blockThirdPartyCookies', v, () => blockThirdPartyCookies = v,
          native: true);
  void setJavascript(bool v) =>
      _set('javascript', v, () => javascript = v, native: true);
  void setAppTrackingProtection(bool v) =>
      _set('appTrackingProtection', v, () => appTrackingProtection = v);
  void setDohProvider(String id, {String? custom}) {
    if (custom != null) _set('dohCustom', custom, () => dohCustom = custom);
    _set('dohProvider', id, () => dohProvider = id, native: true);
  }

  String get dohName => dohProvider == 'custom'
      ? (hostOf(dohCustom).isEmpty ? dohCustom : hostOf(dohCustom))
      : (DohProvider.byId(dohProvider)?.name ?? 'Quad9');
  void setSavePasswords(bool v) =>
      _set('savePasswords', v, () => savePasswords = v, native: true);
  void setSpeedMode(bool v) =>
      _set('speedMode', v, () => speedMode = v, native: true);
  void setAddressBarBottom(bool v) =>
      _set('addressBarBottom', v, () => addressBarBottom = v);

  // ---- v1.2: text size / clear-on-exit ----

  /// Sets the page text zoom (percent, clamped to 50–200). Applied natively
  /// via WebView settings.textZoom for every open tab.
  void setTextZoom(int v) =>
      _set('textZoom', v.clamp(50, 200), () => textZoom = v.clamp(50, 200),
          native: true);
  void setClearOnExit(bool v) =>
      _set('clearOnExit', v, () => clearOnExit = v);

  // ---- Feature 7: per-site settings ----

  /// Sets (or clears, with null) one override for [host]; the value is
  /// persisted as JSON and reloaded natively (BrowserConfig.siteSettings).
  void setSiteSetting(String host, String key, bool? v) {
    if (host.isEmpty) return;
    final next = <String, Map<String, bool>>{};
    siteSettings.forEach((h, m) => next[h] = Map<String, bool>.of(m));
    final cur = next[host] ?? <String, bool>{};
    if (v == null) {
      cur.remove(key);
    } else {
      cur[key] = v;
    }
    if (cur.isEmpty) {
      next.remove(host);
    } else {
      next[host] = cur;
    }
    _set('siteSettings', jsonEncode(next), () => siteSettings = next,
        native: true);
  }
  void setOnLaunch(String v) => _set('onLaunch', v, () => onLaunch = v);
  void setShortcuts(List<Shortcut> list) => _set(
      'shortcuts',
      jsonEncode([for (final e in list) e.toJson()]),
      () => shortcuts = List.of(list));

  // ---- Page translation ----

  /// The language pages are translated into (base code).
  String get translateTo =>
      translateTarget.isNotEmpty ? translateTarget : language;
  void setTranslateTarget(String code) =>
      _set('translateTarget', code, () => translateTarget = code);
  void setTranslateOffer(bool v) =>
      _set('translateOffer', v, () => translateOffer = v, native: true);

  void _setLangSet(String key, Set<String> next, void Function() apply,
      {bool native = false}) =>
      _set(key, jsonEncode(next.toList()), apply, native: native);

  /// "Always translate <lang>": adds it there and removes it from never.
  void setTranslateAlways(String lang, bool on) {
    if (lang.isEmpty) return;
    final next = {...translateAlways};
    on ? next.add(lang) : next.remove(lang);
    _setLangSet('translateAlways', next, () => translateAlways = next,
        native: true);
    if (on && translateNeverLangs.contains(lang)) {
      setTranslateNeverLang(lang, false);
    }
  }

  void setTranslateNeverLang(String lang, bool on) {
    if (lang.isEmpty) return;
    final next = {...translateNeverLangs};
    on ? next.add(lang) : next.remove(lang);
    _setLangSet('translateNeverLangs', next, () => translateNeverLangs = next);
    if (on && translateAlways.contains(lang)) setTranslateAlways(lang, false);
  }

  /// [host] as shown in the pill (no "www."), same as Kotlin's check.
  void setTranslateNeverSite(String host, bool on) {
    final h = host.startsWith('www.') ? host.substring(4) : host;
    if (h.isEmpty) return;
    final next = {...translateNeverSites};
    on ? next.add(h) : next.remove(h);
    _setLangSet('translateNeverSites', next, () => translateNeverSites = next,
        native: true);
  }

  bool translateNeverSite(String host) => translateNeverSites
      .contains(host.startsWith('www.') ? host.substring(4) : host);

  void resetTranslateChoices() {
    _setLangSet('translateAlways', <String>{}, () => translateAlways = {},
        native: true);
    _setLangSet('translateNeverLangs', <String>{},
        () => translateNeverLangs = {});
    _setLangSet('translateNeverSites', <String>{},
        () => translateNeverSites = {},
        native: true);
  }

  /// User's choice for [host], or null to follow auto detection.
  bool? pageBelowFor(String host) => pageBelowSites[host];

  void setPageBelow(String host, bool on) {
    if (host.isEmpty) return;
    final next = {...pageBelowSites, host: on};
    _set('pageBelowSites', jsonEncode(next), () => pageBelowSites = next);
  }

  bool isProtected(String host) => !siteAllowlist.contains(host);

  void setSiteProtected(String host, bool protect) {
    if (host.isEmpty) return;
    final next = {...siteAllowlist};
    protect ? next.remove(host) : next.add(host);
    _set('siteAllowlist', jsonEncode(next.toList()), () => siteAllowlist = next,
        native: true);
  }
}

Map<String, bool> _decodeBoolMap(Object? raw) {
  if (raw is String && raw.isNotEmpty) {
    try {
      final m = jsonDecode(raw) as Map;
      return {
        for (final e in m.entries)
          if (e.value is bool) '${e.key}': e.value as bool
      };
    } catch (_) {
      return {};
    }
  }
  return {};
}

/// Feature 7: {host: {js/cookies/desktop/translate: bool}} from the JSON
/// string written by the Site settings sheet (and read natively, too).
Map<String, Map<String, bool>> _decodeSiteSettings(Object? raw) {
  Object? data = raw;
  if (data is String && data.isNotEmpty) {
    try {
      data = jsonDecode(data);
    } catch (_) {
      return {};
    }
  }
  if (data is! Map) return {};
  return {
    for (final e in data.entries)
      if (e.value is Map)
        '${e.key}': {
          for (final v in (e.value as Map).entries)
            if (v.value is bool) '${v.key}': v.value as bool
        }
  };
}

List<String> decodeStringList(Object? raw) {
  if (raw is String && raw.isNotEmpty) {
    try {
      return (jsonDecode(raw) as List).map((e) => '$e').toList();
    } catch (_) {
      return [];
    }
  }
  return [];
}

// ---------------------------------------------------------------------------
// Browser state: tabs, history, bookmarks
// ---------------------------------------------------------------------------

class BrowserTab {
  final int id;
  final bool incognito;
  String url;
  String title;
  int progress = 100;
  bool loading = false;
  bool canBack = false;
  bool canForward = false;
  int blocked = 0;
  bool desktop = false;
  /// The loaded page does not scroll (auto "page below bar").
  bool fits = false;
  /// Showing the home page over a live page (Home button); [url] keeps
  /// the page underneath so Back returns to it.
  bool home = false;
  Uint8List? thumb;
  /// Userscript menu commands on the current page ({key, name}).
  List<Map<String, String>> usCommands = const [];
  /// Page translation: '' (original), 'translating' or 'translated'.
  String translateState = '';
  /// Detected source language of the translated page ('' if unknown).
  String translateSource = '';
  /// Feature 1: the tab's WebView crashed; the UI shows an error card and
  /// [gen] is bumped when a fresh WebView replaces it (recreate).
  bool crashed = false;
  int gen = 0;
  /// Feature 9: id of the tab group this tab belongs to ('' = none).
  String group = '';

  BrowserTab(
      {required this.id,
      this.incognito = false,
      this.url = '',
      this.title = '',
      this.desktop = false});

  bool get isBlank => url.isEmpty || home;
  String get host => hostOf(url);
  bool get secure => url.startsWith('https://');

  Map<String, Object?> toJson() =>
      {'id': id, 'url': home ? '' : url, 'title': title, 'desktop': desktop, 'group': group};
}

class PageEntry {
  final String url;
  String title;
  int time;
  PageEntry({required this.url, required this.title, required this.time});

  Map<String, Object?> toJson() => {'u': url, 't': title, 'm': time};
  static PageEntry? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final url = raw['u'];
    if (url is! String || url.isEmpty) return null;
    return PageEntry(
        url: url,
        title: (raw['t'] as String?) ?? '',
        time: (raw['m'] as num?)?.toInt() ?? 0);
  }
}

String hostOf(String url) {
  final uri = Uri.tryParse(url);
  return (uri?.host ?? '').toLowerCase();
}

/// "www.example.com" -> "example.com" for the address pill.
String displayHost(String url) {
  final h = hostOf(url);
  return h.startsWith('www.') ? h.substring(4) : h;
}

class TabGroup {
  final String id;
  String name;
  int color; // index into BrowserStore.groupColors
  TabGroup(this.id, this.name, this.color);

  Map<String, Object?> toJson() => {'id': id, 'n': name, 'c': color};
  static TabGroup? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    if (id is! String || id.isEmpty) return null;
    return TabGroup(id, (raw['n'] as String?) ?? id,
        (raw['c'] as num?)?.toInt() ?? 0);
  }
}

class BrowserStore extends ChangeNotifier {
  final List<BrowserTab> tabs = [];
  int currentId = -1;
  int _nextId = 1;
  final List<PageEntry> history = [];
  final List<PageEntry> bookmarks = [];
  int totalBlocked = 0;
  bool privateSupported = true;
  /// Feature 9: tab groups (normal tabs only; private tabs are never
  /// persisted, so they stay ungrouped).
  final Map<String, TabGroup> groups = {};
  int _nextGroupId = 1;
  static const groupColors = [
    Color(0xFF0A84FF),
    Color(0xFF30D158),
    Color(0xFFFF9F0A),
    Color(0xFFBF5AF2),
    Color(0xFFFF375F),
    Color(0xFF64D2FF),
  ];

  /// Per-tab page events the screen reacts to (scroll, find, menus...).
  final events = StreamController<Map<String, Object?>>.broadcast();

  static const maxHistory = 1500;
  Timer? _persistTimer;

  BrowserTab? get current {
    for (final t in tabs) {
      if (t.id == currentId) return t;
    }
    return tabs.isEmpty ? null : tabs.last;
  }

  BrowserTab? byId(int id) {
    for (final t in tabs) {
      if (t.id == id) return t;
    }
    return null;
  }

  List<BrowserTab> get normalTabs => tabs.where((t) => !t.incognito).toList();
  List<BrowserTab> get privateTabs => tabs.where((t) => t.incognito).toList();

  void loadFrom(Map<String, Object?> m) {
    tabs.clear();
    history.clear();
    bookmarks.clear();
    final rawTabs = m['tabs'];
    if (rawTabs is String && rawTabs.isNotEmpty) {
      try {
        for (final e in jsonDecode(rawTabs) as List) {
          if (e is! Map) continue;
          final id = (e['id'] as num?)?.toInt() ?? 0;
          tabs.add(BrowserTab(
              id: id,
              url: (e['url'] as String?) ?? '',
              title: (e['title'] as String?) ?? '',
              desktop: (e['desktop'] as bool?) ?? false));
          final g = e['group'];
          if (g is String) tabs.last.group = g;
        }
      } catch (_) {
        tabs.clear();
      }
    }
    for (final t in tabs) {
      if (t.id >= _nextId) _nextId = t.id + 1;
    }
    groups.clear();
    final rawGroups = m['tabGroups'];
    if (rawGroups is String && rawGroups.isNotEmpty) {
      try {
        for (final e in jsonDecode(rawGroups) as List) {
          final g = TabGroup.fromJson(e);
          if (g != null) groups[g.id] = g;
        }
      } catch (_) {}
    }
    // Drop group memberships whose group no longer exists.
    tabs.forEach((t) {
      if (t.group.isNotEmpty && !groups.containsKey(t.group)) t.group = '';
    });
    _nextGroupId = groups.length + 1;
    currentId = (m['currentTab'] as num?)?.toInt() ?? -1;
    if (byId(currentId) == null) {
      currentId = tabs.isEmpty ? -1 : tabs.last.id;
    }
    history.addAll(_decodeEntries(m['history']));
    bookmarks.addAll(_decodeEntries(m['bookmarks']));
    totalBlocked = (m['blockedTotal'] as num?)?.toInt() ?? 0;
    if (tabs.isEmpty) newTab();
    notifyListeners();
  }

  static List<PageEntry> _decodeEntries(Object? raw) {
    if (raw is! String || raw.isEmpty) return [];
    try {
      return (jsonDecode(raw) as List)
          .map(PageEntry.fromJson)
          .whereType<PageEntry>()
          .toList();
    } catch (_) {
      return [];
    }
  }

  void _persistSoon() {
    _persistTimer?.cancel();
    _persistTimer = Timer(const Duration(milliseconds: 800), persistNow);
  }

  void persistNow() {
    _persistTimer?.cancel();
    // Private tabs are never written to disk.
    SettingsBridge.save(
        'tabs', jsonEncode(normalTabs.map((t) => t.toJson()).toList()));
    SettingsBridge.save('tabGroups',
        jsonEncode(groups.values.map((g) => g.toJson()).toList()));
    final cur = current;
    SettingsBridge.save(
        'currentTab', cur != null && !cur.incognito ? cur.id : -1);
    SettingsBridge.save(
        'history', jsonEncode(history.map((e) => e.toJson()).toList()));
    SettingsBridge.save(
        'bookmarks', jsonEncode(bookmarks.map((e) => e.toJson()).toList()));
    SettingsBridge.save('blockedTotal', totalBlocked);
  }

  BrowserTab newTab({String url = '', bool incognito = false}) {
    final tab = BrowserTab(id: _nextId++, url: url, incognito: incognito);
    tabs.add(tab);
    currentId = tab.id;
    notifyListeners();
    _persistSoon();
    return tab;
  }

  void select(int id) {
    if (byId(id) == null) return;
    currentId = id;
    notifyListeners();
    _persistSoon();
  }

  void closeTab(int id) {
    final i = tabs.indexWhere((t) => t.id == id);
    if (i < 0) return;
    final closed = tabs.removeAt(i);
    WebBridge.close(id);
    if (currentId == id) {
      final same = tabs.where((t) => t.incognito == closed.incognito).toList();
      currentId = same.isNotEmpty
          ? same.last.id
          : (tabs.isNotEmpty ? tabs.last.id : -1);
    }
    if (tabs.isEmpty) newTab();
    notifyListeners();
    _persistSoon();
  }

  void closeAll({required bool incognito}) {
    for (final t in tabs.where((t) => t.incognito == incognito).toList()) {
      tabs.remove(t);
      WebBridge.close(t.id);
    }
    if (byId(currentId) == null) {
      currentId = tabs.isNotEmpty ? tabs.last.id : -1;
    }
    if (tabs.isEmpty) newTab();
    notifyListeners();
    _persistSoon();
  }

  /// Fire button: every tab goes, history goes, bookmarks stay.
  Future<void> clearEverything() async {
    tabs.clear();
    history.clear();
    totalBlocked = 0;
    newTab();
    await WebBridge.clearAll();
    persistNow();
    notifyListeners();
  }

  /// v1.2 "Log out": closes every tab and resets the browsing session —
  /// the native side wipes cookies, cache, localStorage/IndexedDB, form
  /// data, HTTP auth and history (Browser.kt clearAllData; fail-open).
  /// Bookmarks, downloads and settings are kept. Also used by the
  /// "clear data on exit" setting when the app is closed / backgrounded.
  Future<void> logout() => clearEverything();

  void clearHistory() {
    history.clear();
    notifyListeners();
    _persistSoon();
  }

  void removeHistory(PageEntry e) {
    history.remove(e);
    notifyListeners();
    _persistSoon();
  }

  bool isBookmarked(String url) => bookmarks.any((b) => b.url == url);

  void toggleBookmark(String url, String title) {
    final i = bookmarks.indexWhere((b) => b.url == url);
    if (i >= 0) {
      bookmarks.removeAt(i);
    } else {
      bookmarks.insert(
          0,
          PageEntry(
              url: url,
              title: title,
              time: DateTime.now().millisecondsSinceEpoch));
    }
    notifyListeners();
    _persistSoon();
  }

  void removeBookmark(PageEntry e) {
    bookmarks.remove(e);
    notifyListeners();
    _persistSoon();
  }

  // ---- Feature 9: tab groups ----

  /// Creates a group and optionally puts [tabId] in it. Groups only apply
  /// to normal tabs; assigning a private tab is ignored.
  TabGroup newGroup({String? name, int? tabId}) {
    final g = TabGroup('g${_nextGroupId++}', name ?? 'Group ${_nextGroupId - 1}',
        groups.length % groupColors.length);
    groups[g.id] = g;
    if (tabId != null) setTabGroup(tabId, g.id);
    notifyListeners();
    _persistSoon();
    return g;
  }

  void setTabGroup(int tabId, String groupId) {
    final tab = byId(tabId);
    if (tab == null || tab.incognito) return;
    tab.group = (groupId.isEmpty || !groups.containsKey(groupId)) ? '' : groupId;
    notifyListeners();
    _persistSoon();
  }

  void renameGroup(String groupId, String name) {
    final g = groups[groupId];
    if (g == null) return;
    g.name = name.isEmpty ? g.name : name;
    notifyListeners();
    _persistSoon();
  }

  /// Removes the group; its tabs stay open, ungrouped.
  void dissolveGroup(String groupId) {
    if (groups.remove(groupId) == null) return;
    tabs.forEach((t) {
      if (t.group == groupId) t.group = '';
    });
    notifyListeners();
    _persistSoon();
  }

  void _recordHistory(BrowserTab tab) {
    if (tab.incognito) return;
    final url = tab.url;
    if (!url.startsWith('http')) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (history.isNotEmpty && history.first.url == url) {
      history.first
        ..time = now
        ..title = tab.title.isEmpty ? history.first.title : tab.title;
    } else {
      history.removeWhere((e) => e.url == url);
      history.insert(0, PageEntry(url: url, title: tab.title, time: now));
      if (history.length > maxHistory)
        history.removeRange(maxHistory, history.length);
    }
    _persistSoon();
  }

  /// Native WebView events (see BrowserTab.kt / Browser.kt).
  void handleEvent(Map<String, Object?> e) {
    final type = e['type'] as String? ?? '';
    final id = (e['id'] as num?)?.toInt() ?? -1;
    final tab = byId(id);
    void applyState() {
      if (tab == null) return;
      final url = e['url'] as String?;
      if (url != null && url.isNotEmpty && !url.startsWith('about:')) {
        tab.url = url;
      }
      final title = e['title'] as String?;
      if (title != null && title.isNotEmpty) tab.title = title;
      if (e['canBack'] is bool) tab.canBack = e['canBack'] as bool;
      if (e['canForward'] is bool) tab.canForward = e['canForward'] as bool;
    }

    switch (type) {
      case 'usCommands':
        if (tab == null) return;
        final raw = e['commands'];
        tab.usCommands = raw is List
            ? [
                for (final c in raw.whereType<Map<Object?, Object?>>())
                  {'key': '${c['key'] ?? ''}', 'name': '${c['name'] ?? ''}'}
              ]
            : const [];
        return;
      case 'translate':
        if (tab == null) return;
        final st = e['state'] as String? ?? '';
        final src = e['source'] as String? ?? '';
        if (src.isNotEmpty) tab.translateSource = src;
        tab.translateState = switch (st) {
          'translating' => 'translating',
          'translated' => 'translated',
          'failed' => e['translated'] == true ? 'translated' : '',
          _ => '',
        };
        notifyListeners();
        events.add(e);
      case 'started':
        if (tab == null) return;
        final oldHost = tab.host;
        applyState();
        if (tab.host != oldHost) tab.fits = false;
        tab.loading = true;
        tab.progress = 5;
        notifyListeners();
        events.add(e);
      case 'finished':
        if (tab == null) return;
        applyState();
        tab.loading = false;
        tab.progress = 100;
        _recordHistory(tab);
        notifyListeners();
        _persistSoon();
      case 'url':
        if (tab == null) return;
        applyState();
        notifyListeners();
      case 'fits':
        // Sticky per host: once a short page moved below the bar, the
        // smaller viewport must not flip it back (reset on a new host).
        if (tab == null || tab.fits || e['fits'] != true) return;
        tab.fits = true;
        notifyListeners();
      case 'progress':
        if (tab == null) return;
        // Perf: Kotlin already sends only 10% steps; skip no-op updates so
        // the browser screen doesn't rebuild for nothing.
        final p = (e['progress'] as num?)?.toInt() ?? 100;
        if (p == tab.progress && tab.loading == p < 100) return;
        tab.progress = p;
        tab.loading = p < 100;
        notifyListeners();
      case 'title':
        if (tab == null) return;
        final title = e['title'] as String? ?? '';
        if (title.isNotEmpty && !title.startsWith('http')) {
          tab.title = title;
          if (!tab.incognito &&
              history.isNotEmpty &&
              history.first.url == tab.url) {
            history.first.title = title;
          }
          notifyListeners();
        }
      case 'blocked':
        if (tab == null) return;
        final count = (e['count'] as num?)?.toInt() ?? 0;
        if (count > tab.blocked) totalBlocked += count - tab.blocked;
        tab.blocked = count;
        notifyListeners();
        _persistSoon();
      case 'crashed':
        // Feature 1: this tab's renderer died. Only this tab shows an
        // error card; the store keeps every other tab running.
        if (tab == null) return;
        tab.crashed = true;
        tab.loading = false;
        tab.progress = 100;
        notifyListeners();
        events.add(e);
      default:
        events.add(e);
    }
  }
}

final browser = BrowserStore();

// ---------------------------------------------------------------------------
// App
// ---------------------------------------------------------------------------

class NeonBrowserApp extends StatefulWidget {
  const NeonBrowserApp({super.key});
  @override
  State<NeonBrowserApp> createState() => _NeonBrowserAppState();
}

class _NeonBrowserAppState extends State<NeonBrowserApp>
    with WidgetsBindingObserver {
  final settings = AppSettings();
  final _themeCache = <String, ThemeData>{};
  bool _ready = false;
  /// v1.2: guard so "clear data on exit" wipes once per backgrounding.
  bool _wipedOnPause = false;
  /// v1.2-verify: true while a wipe triggered by backgrounding is still
  /// running, so a quick pause→resume→pause can't start a second wipe
  /// while the first is in flight (double-wipe race).
  bool _wipeInProgress = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _boot();
  }

  Future<void> _boot() async {
    final m = await settings.load();
    browser.loadFrom(m);
    if (settings.onLaunch == 'home') {
      final cur = browser.current;
      if (cur == null || !cur.isBlank) browser.newTab();
    }
    browser.privateSupported = await WebBridge.privateSupported();
    if (mounted) setState(() => _ready = true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      browser.persistNow();
      // v1.2 "clear data on exit": the app being killed can't be observed,
      // so the session (cookies, cache, site storage, history, tabs) is
      // wiped when the app goes to the background. Fail-open: any bridge
      // error just means this exit's wipe was skipped.
      if (settings.clearOnExit && !_wipedOnPause && !_wipeInProgress) {
        _wipedOnPause = true;
        _wipeInProgress = true;
        _exitWipe();
      }
    } else if (state == AppLifecycleState.resumed) {
      // v1.2-verify: only re-arm when no wipe is in flight — a resumed
      // signal arriving while the wipe is still running must not allow a
      // second wipe on the next pause.
      if (!_wipeInProgress) _wipedOnPause = false;
    }
  }

  /// v1.2-verify: runs the backgrounding wipe, skipping it while a download
  /// is still in progress (the wipe would not stop the transfer, but it
  /// would clear the session the download belongs to — resume the wipe on
  /// the next backgrounding after the download finishes).
  Future<void> _exitWipe() async {
    try {
      final active = await WebBridge.downloads();
      final busy = active.any((d) =>
          d['status'] == 'running' || d['status'] == 'pending');
      if (busy) {
        // Download in progress: skip this exit's wipe (fail-open).
        _wipeInProgress = false;
        _wipedOnPause = false; // retry on the next backgrounding
        return;
      }
      await browser.logout();
    } catch (_) {
      // Fail-open: skip this exit's wipe.
    } finally {
      _wipeInProgress = false;
    }
  }

  ThemeData _theme(Brightness b) {
    final font = settings.font;
    final key = '${settings.accent.toARGB32()}|$b|${font.id}';
    return _themeCache.putIfAbsent(
        key,
        () => ThemeData(
              useMaterial3: true,
              brightness: b,
              fontFamily: font.family,
              fontFamilyFallback: font.fallback,
              colorScheme: ColorScheme.fromSeed(
                  seedColor: settings.accent, brightness: b),
              scaffoldBackgroundColor: Colors.transparent,
              pageTransitionsTheme: const PageTransitionsTheme(builders: {
                TargetPlatform.android: NeonPageTransitionsBuilder(),
                TargetPlatform.iOS: NeonPageTransitionsBuilder(),
              }),
            ));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) {
        Skin.id = settings.skin;
        return MaterialApp(
          title: 'NeonBrowser',
          debugShowCheckedModeBanner: false,
          theme: _theme(Brightness.light),
          darkTheme: _theme(Brightness.dark),
          themeMode: settings.effectiveThemeMode,
          scrollBehavior: const NeonScrollBehavior(),
          locale: Locale(settings.language),
          supportedLocales: [
            for (final l in Strings.languages) Locale(l['code']!)
          ],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          builder: (context, child) => Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: (e) => lastPointerDown = e.position,
            child: Directionality(
              textDirection:
                  settings.t.isRtl ? TextDirection.rtl : TextDirection.ltr,
              child: child ?? const SizedBox.shrink(),
            ),
          ),
          home: _ready
              ? BrowserScreen(settings: settings)
              : Scaffold(body: Wallpaper(s: settings)),
        );
      },
    );
  }
}

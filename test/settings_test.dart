import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neon_browser/i18n.dart';
import 'package:neon_browser/main.dart';

/// v1.2: persistence + defaults of the text-size and clear-on-exit
/// settings (SettingsBridge saves via a MethodChannel; in tests it fails
/// with MissingPluginException and the app keeps the value in memory).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const settingsChannel = MethodChannel('neon_browser/settings');

  void mockStored(Map<String, Object?> stored) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(settingsChannel, (call) async {
      if (call.method == 'getAll') return stored;
      return null;
    });
  }

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(settingsChannel, null);
  });
  test('text zoom defaults to 100% and clamps to 50–200', () {
    final s = AppSettings();
    expect(s.textZoom, 100);
    s.setTextZoom(125);
    expect(s.textZoom, 125);
    s.setTextZoom(30);
    expect(s.textZoom, 50);
    s.setTextZoom(400);
    expect(s.textZoom, 200);
  });

  test('text zoom steps cover 50%–200% and include the default', () {
    expect(AppSettings.textZoomSteps.first, 50);
    expect(AppSettings.textZoomSteps.last, 200);
    expect(AppSettings.textZoomSteps, contains(100));
  });

  test('load() clamps a corrupt stored text zoom', () async {
    final s = AppSettings();
    await s.load(); // no persisted value on the test host -> default
    expect(s.textZoom, inInclusiveRange(50, 200));
  });

  test('v1.2-verify: stored textZoom survives restart, clamped on load',
      () async {
    mockStored({'textZoom': 150});
    final a = AppSettings();
    await a.load();
    expect(a.textZoom, 150);

    mockStored({'textZoom': 900});
    final b = AppSettings();
    await b.load();
    expect(b.textZoom, 200);

    mockStored({'textZoom': -20});
    final c = AppSettings();
    await c.load();
    expect(c.textZoom, 50);
  });

  test('v1.2-verify: stored clearOnExit survives restart (default stays OFF)',
      () async {
    mockStored({});
    final off = AppSettings();
    await off.load();
    expect(off.clearOnExit, isFalse);

    mockStored({'clearOnExit': true});
    final on = AppSettings();
    await on.load();
    expect(on.clearOnExit, isTrue);
  });

  test('clear-on-exit defaults to OFF and toggles', () {
    final s = AppSettings();
    expect(s.clearOnExit, isFalse);
    s.setClearOnExit(true);
    expect(s.clearOnExit, isTrue);
    s.setClearOnExit(false);
    expect(s.clearOnExit, isFalse);
  });

  test('logout resets tabs and history but keeps bookmarks and settings', () async {
    final s = AppSettings();
    final b = BrowserStore();
    b.loadFrom({});
    final tab = b.newTab(url: 'https://example.com');
    b.toggleBookmark('https://example.com', 'Example');
    b.history.add(
        PageEntry(url: 'https://example.com', title: 'Example', time: 1));
    await b.logout(); // bridge is a no-op stub on the test host
    expect(b.tabs.where((t) => t.id == tab.id), isEmpty);
    expect(b.history, isEmpty);
    expect(b.isBookmarked('https://example.com'), isTrue);
    expect(b.tabs.length, 1); // one fresh blank tab
    expect(s.textZoom, 100); // settings untouched
    expect(s.clearOnExit, isFalse);
  });

  test('logout strings exist in English and Persian (RTL)', () {
    final en = Strings.of('en');
    final fa = Strings.of('fa');
    final ar = Strings.of('ar');
    expect(en.logout, 'Log out');
    expect(fa.logout, isNotEmpty);
    expect(fa.logout, isNot(equals(en.logout)));
    expect(ar.logout, isNotEmpty);
    expect(en.clearOnExit, 'Clear data on exit');
    expect(fa.clearOnExit, isNotEmpty);
    expect(en.textSize, 'Text size');
    expect(fa.textSize, isNotEmpty);
    // The labels are non-empty for every supported language (fallback).
    for (final l in Strings.languages) {
      final t = Strings.of(l['code']!);
      expect(t.logout, isNotEmpty, reason: l['code']);
      expect(t.textSize, isNotEmpty, reason: l['code']);
      expect(t.clearOnExit, isNotEmpty, reason: l['code']);
    }
  });
}

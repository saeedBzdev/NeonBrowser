part of 'main.dart';

// ---------------------------------------------------------------------------
// Settings: a pushed glass page with iOS-style groups (row builders shared
// with Neon Message). `section` root | display.
// ---------------------------------------------------------------------------

class SettingsPage extends StatefulWidget {
  final AppSettings settings;
  final String section;
  const SettingsPage(
      {super.key, required this.settings, this.section = 'root'});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage>
    with WidgetsBindingObserver {
  AppSettings get s => widget.settings;
  String _version = '';
  String _engine = '';
  int _blocklist = 0;
  int _blocklistUpdated = 0;
  bool _darkeningSupported = true;
  Map<String, Object?> _vpn = {};
  Timer? _vpnPoll;
  bool _pollFast = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.section == 'root') {
      SettingsBridge.appInfo().then((info) {
        if (!mounted || info == null) return;
        setState(() {
          _version = '${info['versionName'] ?? ''}';
          _engine = '${info['engine'] ?? ''}';
        });
      });
      WebBridge.blocklistSize().then((n) {
        if (mounted) setState(() => _blocklist = n);
      });
      WebBridge.blocklistInfo().then((info) {
        if (!mounted) return;
        setState(() {
          _blocklist = (info['size'] as num?)?.toInt() ?? _blocklist;
          _blocklistUpdated = (info['lastUpdate'] as num?)?.toInt() ?? 0;
        });
      });
      WebBridge.darkeningSupported().then((v) {
        if (mounted) setState(() => _darkeningSupported = v);
      });
      _refreshVpn();
      // v1.2-verify: adaptive polling — 2s while the VPN runs, 8s when it's
      // off, and nothing while the app is in the background (see
      // didChangeAppLifecycleState / _startVpnPoll).
      _startVpnPoll();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _vpnPoll?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // v1.2-verify: no VPN polling while the settings page is backgrounded.
    if (state == AppLifecycleState.resumed) {
      _refreshVpn();
      _startVpnPoll();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _vpnPoll?.cancel();
      _vpnPoll = null;
    }
  }

  /// v1.2-verify: restarts the VPN poll with an interval that matches the
  /// current state — 2s while the VPN is running (live blocked-count), 8s
  /// when it is off (a status flip is noticed within seconds, without
  /// pinging the service twice a second-day-hour).
  void _startVpnPoll() {
    if (widget.section != 'root') return;
    _vpnPoll?.cancel();
    final fast = _vpn['running'] == true;
    _vpnPoll =
        Timer.periodic(Duration(seconds: fast ? 2 : 8), (_) => _refreshVpn());
  }

  Future<void> _refreshVpn() async {
    final st = await WebBridge.vpnStatus();
    if (!mounted) return;
    setState(() => _vpn = st);
    // v1.2-verify: follow the VPN state — flip the interval when it changes.
    final fast = st['running'] == true;
    if (fast != _pollFast) {
      _pollFast = fast;
      _startVpnPoll();
    }
  }

  void _push(String section) {
    pushPage<void>(context, (_) => SettingsPage(settings: s, section: section));
  }

  @override
  Widget build(BuildContext context) {
    final t = s.t;
    return NeonPage(
      s: s,
      title: widget.section == 'display' ? t.display : t.settings,
      builder: (context, dark) {
        final fg = Skin.fg(dark);
        final children =
            widget.section == 'display' ? _display(dark, fg) : _root(dark, fg);
        return ListView(
          padding: EdgeInsets.fromLTRB(
              14, 6, 14, 28 + MediaQuery.paddingOf(context).bottom),
          children: children,
        );
      },
    );
  }

  // ---- Root ----

  List<Widget> _root(bool dark, Color fg) {
    final t = s.t;
    final vpnRunning = _vpn['running'] == true;
    final vpnBlocked = (_vpn['blocked'] as num?)?.toInt() ?? 0;
    return [
      Glass(
        dark: dark,
        radius: 22,
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(13),
              child: Image.asset('assets/brand/app_icon.png',
                  width: 52, height: 52, filterQuality: FilterQuality.medium),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(t.appName,
                      style: TextStyle(
                          color: fg,
                          fontSize: 17,
                          fontWeight: FontWeight.w800)),
                  Text(
                      '${t.trackersBlocked}: ${t.n(browser.totalBlocked)} · ${t.noTelemetry}',
                      style: TextStyle(
                          color: const Color(0xFF30D158),
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          height: 1.4)),
                ],
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 18),
      _group(null, dark, [
        _navRow(Icons.palette_rounded, t.display, fg, dark, GlassPalette.pink,
            'display',
            value: _skinName(s.skin)),
        _divider(dark),
        _row(Icons.language_rounded, t.language, fg, dark,
            colors: GlassPalette.cyan,
            trailing: _value(
                Strings.languages
                        .firstWhere((l) => l['code'] == s.language)['native'] ??
                    '',
                dark,
                chevron: true),
            onTap: _pickLanguage),
        _divider(dark),
        _row(Icons.rocket_launch_rounded, t.onLaunch, fg, dark,
            colors: GlassPalette.violet,
            trailing: _value(
                s.onLaunch == 'home' ? t.launchHome : t.launchLastTab, dark,
                chevron: true),
            onTap: _pickLaunch),
        _divider(dark),
        _row(Icons.open_in_browser_rounded, t.defaultBrowser, fg, dark,
            colors: GlassPalette.blue,
            trailing: _value('', dark, chevron: true),
            onTap: WebBridge.openDefaultApps),
      ]),
      const SizedBox(height: 16),
      _group(t.searchSection, dark, [
        _row(Icons.search_rounded, t.searchEngine, fg, dark,
            colors: GlassPalette.orange,
            trailing: _value(s.engine.name, dark, chevron: true),
            onTap: _pickEngine),
        _divider(dark),
        _switchRow(Icons.manage_search_rounded, t.suggestions, fg, dark,
            s.suggestions, s.setSuggestions, GlassPalette.amber,
            hint: t.suggestionsHint),
        _divider(dark),
        // Feature 10: optional bottom address bar.
        _switchRow(Icons.swap_vert_rounded, t.addressBarBottom, fg, dark,
            s.addressBarBottom, s.setAddressBarBottom, GlassPalette.blue),
      ]),
      const SizedBox(height: 16),
      _group(t.privacy, dark, [
        _switchRow(Icons.shield_rounded, t.blockTrackers, fg, dark,
            s.blockTrackers, s.setBlockTrackers, GlassPalette.indigo,
            hint: t.blockTrackersHint(_blocklist)),
        _divider(dark),
        // Feature 5: weekly auto-update status of the tracker list.
        _row(Icons.update_rounded, t.blocklistUpdated, fg, dark,
            colors: GlassPalette.teal,
            trailing: _value(
                _blocklistUpdated == 0
                    ? t.never
                    : _formatDate(_blocklistUpdated),
                dark)),
        _divider(dark),
        _switchRow(Icons.https_rounded, t.httpsOnly, fg, dark, s.httpsOnly,
            s.setHttpsOnly, GlassPalette.green,
            hint: t.httpsOnlyHint),
        _divider(dark),
        _switchRow(Icons.dns_rounded, t.doh, fg, dark, s.doh, s.setDoh,
            GlassPalette.teal,
            hint: t.dohHint),
        _divider(dark),
        _row(Icons.router_rounded, t.dnsProvider, fg, dark,
            colors: GlassPalette.cyan,
            trailing: _value(s.dohName, dark, chevron: true),
            onTap: _pickDoh),
        _divider(dark),
        _switchRow(Icons.bolt_rounded, t.speedMode, fg, dark, s.speedMode,
            s.setSpeedMode, GlassPalette.amber,
            hint: t.speedModeHint),
        _divider(dark),
        _switchRow(Icons.fingerprint_rounded, t.antiFingerprint, fg, dark,
            s.antiFingerprint, s.setAntiFingerprint, GlassPalette.violet,
            hint: t.antiFingerprintHint),
        _divider(dark),
        _switchRow(
            Icons.cookie_rounded,
            t.thirdPartyCookies,
            fg,
            dark,
            s.blockThirdPartyCookies,
            s.setBlockThirdPartyCookies,
            GlassPalette.orange),
        _divider(dark),
        _row(
            Icons.local_fire_department_rounded, t.fire, Skin.destructive, dark,
            colors: GlassPalette.red,
            trailing: const SizedBox.shrink(),
            onTap: _fire),
        _divider(dark),
        // v1.2: wipe all browsing data when the app exits / backgrounds.
        _switchRow(Icons.logout_rounded, t.clearOnExit, fg, dark,
            s.clearOnExit, s.setClearOnExit, GlassPalette.red,
            hint: t.clearOnExitHint),
      ]),
      Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(14, 8, 14, 0),
        child: Text(t.noTelemetryHint,
            style: TextStyle(
                color: Skin.secondary(dark), fontSize: 12.5, height: 1.5)),
      ),
      const SizedBox(height: 16),
      _group(t.passwords, dark, [
        _row(Icons.key_rounded, t.savedPasswords, fg, dark,
            colors: GlassPalette.amber,
            trailing: _value('', dark, chevron: true),
            onTap: () =>
                pushPage<void>(context, (_) => PasswordsPage(settings: s))),
        _divider(dark),
        _switchRow(Icons.password_rounded, t.offerSavePasswords, fg, dark,
            s.savePasswords, s.setSavePasswords, GlassPalette.orange,
            hint: t.offerSavePasswordsHint),
      ]),
      const SizedBox(height: 16),
      _group(t.translation, dark, [
        _row(Icons.translate_rounded, t.translateInto, fg, dark,
            colors: GlassPalette.blue,
            trailing: _value(
                s.translateTarget.isEmpty
                    ? t.appLanguageOption(t.langName(s.language))
                    : t.langName(s.translateTarget),
                dark,
                chevron: true),
            onTap: _pickTranslateTarget),
        _divider(dark),
        _switchRow(Icons.g_translate_rounded, t.offerTranslate, fg, dark,
            s.translateOffer, s.setTranslateOffer, GlassPalette.teal,
            hint: t.offerTranslateHint),
        _divider(dark),
        _row(Icons.done_all_rounded, t.alwaysTranslateList, fg, dark,
            colors: GlassPalette.green,
            trailing: _value(_langList(s.translateAlways), dark, chevron: true),
            onTap: () => _editTranslateList('always')),
        _divider(dark),
        _row(Icons.block_rounded, t.neverTranslateLangList, fg, dark,
            colors: GlassPalette.orange,
            trailing:
                _value(_langList(s.translateNeverLangs), dark, chevron: true),
            onTap: () => _editTranslateList('neverLangs')),
        _divider(dark),
        _row(Icons.public_off_rounded, t.neverTranslateSiteList, fg, dark,
            colors: GlassPalette.slate,
            trailing: _value(
                s.translateNeverSites.isEmpty
                    ? t.noneYet
                    : t.n(s.translateNeverSites.length),
                dark,
                chevron: true),
            onTap: () => _editTranslateList('neverSites')),
        _divider(dark),
        _row(Icons.restart_alt_rounded, t.resetTranslateChoices,
            Skin.destructive, dark,
            colors: GlassPalette.red,
            trailing: const SizedBox.shrink(), onTap: () {
          s.resetTranslateChoices();
          _toast(context, t.translateChoicesReset);
        }),
      ]),
      Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(14, 8, 14, 0),
        child: Text(t.translatePrivacyHint,
            style: TextStyle(
                color: Skin.secondary(dark), fontSize: 12.5, height: 1.5)),
      ),
      const SizedBox(height: 16),
      _group(t.websites, dark, [
        _switchRow(Icons.dark_mode_rounded, t.webDark, fg, dark, s.webDark,
            _darkeningSupported ? s.setWebDark : null, GlassPalette.slate,
            hint: _darkeningSupported ? t.webDarkHint : t.webDarkUnsupported),
        _divider(dark),
        _switchRow(Icons.code_rounded, t.javascript, fg, dark, s.javascript,
            s.setJavascript, GlassPalette.amber),
      ]),
      const SizedBox(height: 16),
      _group(null, dark, [
        _switchRow(
            Icons.vpn_lock_rounded,
            t.appTracking,
            fg,
            dark,
            s.appTrackingProtection && vpnRunning,
            _toggleVpn,
            GlassPalette.pink,
            badge: t.beta,
            hint: vpnRunning
                ? '${t.appTrackingBlocked(vpnBlocked)}\n\n${t.appTrackingHint}'
                : t.appTrackingHint),
      ]),
      const SizedBox(height: 16),
      _group(null, dark, [
        _row(Icons.alternate_email_rounded, t.emailProtection, fg, dark,
            colors: GlassPalette.cyan,
            trailing: _badge(t.comingSoon, dark),
            hint: t.emailHint),
      ]),
      const SizedBox(height: 16),
      _group(null, dark, [
        _row(Icons.logout_rounded, t.logout, Skin.destructive, dark,
            colors: GlassPalette.red,
            trailing: const SizedBox.shrink(),
            onTap: _logout),
      ]),
      const SizedBox(height: 16),
      _group(t.developer, dark, [
        _switchRow(Icons.terminal_rounded, t.devTools, fg, dark, s.devTools,
            s.setDevTools, GlassPalette.slate,
            hint: t.devToolsHint),
      ]),
      const SizedBox(height: 16),
      _group(t.about, dark, [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 18),
          child: Column(children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Image.asset('assets/brand/app_icon.png',
                  width: 72, height: 72, fit: BoxFit.cover),
            ),
            const SizedBox(height: 10),
            Text(t.appName,
                style: TextStyle(
                    color: fg, fontSize: 19, fontWeight: FontWeight.w700)),
            if (_version.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text('${t.version} $_version',
                    style: TextStyle(
                        color: Skin.secondary(dark), fontSize: 13.5)),
              ),
          ]),
        ),
        _divider(dark),
        _row(Icons.person_rounded, t.developedBy, fg, dark,
            colors: GlassPalette.cyan, trailing: _value('Saeedbz', dark)),
        _divider(dark),
        _row(Icons.send_rounded, t.telegramChannel, fg, dark,
            colors: GlassPalette.blue,
            trailing: _value('@neonappsupdate', dark),
            onTap: () => _openLink('https://t.me/neonappsupdate')),
        _divider(dark),
        _row(Icons.code_rounded, t.githubRepo, fg, dark,
            colors: GlassPalette.slate,
            trailing: _value('saeedBzdev/NeonBrowser', dark),
            onTap: () =>
                _openLink('https://github.com/saeedBzdev/NeonBrowser')),
        _divider(dark),
        _row(Icons.info_rounded, t.version, fg, dark,
            colors: GlassPalette.slate, trailing: _value(_version, dark)),
        _divider(dark),
        _row(Icons.memory_rounded, t.engine, fg, dark,
            colors: GlassPalette.blue,
            trailing: const SizedBox.shrink(),
            hint:
                _engine.isEmpty ? t.engineValue : '${t.engineValue}\n$_engine'),
        _divider(dark),
        _row(Icons.list_alt_rounded, t.openSource, fg, dark,
            colors: GlassPalette.green, trailing: const SizedBox.shrink()),
      ]),
    ];
  }

  void _openLink(String url) {
    browser.newTab(url: url);
    Navigator.of(context).popUntil((r) => r.isFirst);
  }

  Future<void> _toggleVpn(bool on) async {
    if (on) {
      final ok = await WebBridge.vpnStart();
      if (!mounted) return;
      if (!ok) {
        _toast(context, s.t.vpnDenied);
        return;
      }
      s.setAppTrackingProtection(true);
    } else {
      await WebBridge.vpnStop();
      s.setAppTrackingProtection(false);
    }
    await Future<void>.delayed(const Duration(milliseconds: 500));
    await _refreshVpn();
  }

  Future<void> _fire() async {
    final t = s.t;
    final ok = await showGlassConfirm(context, s,
        title: t.fire, body: t.fireBody, confirmLabel: t.fireConfirm);
    if (!ok) return;
    await browser.clearEverything();
    if (mounted) _toast(context, t.fireDone);
  }

  /// v1.2: log out — closes every tab and resets the browsing session
  /// (cookies, cache, site storage, history); bookmarks / downloads /
  /// settings stay.
  Future<void> _logout() async {
    if (_loggingOut) return;
    final t = s.t;
    final ok = await showGlassConfirm(context, s,
        title: t.logout, body: t.logoutBody, confirmLabel: t.logoutConfirm);
    if (!ok) return;
    // v1.2-verify: ignore re-taps while the wipe is running.
    _loggingOut = true;
    try {
      await browser.logout();
      if (!mounted) return;
      _toast(context, t.logoutDone);
      Navigator.of(context).popUntil((r) => r.isFirst);
    } finally {
      _loggingOut = false;
    }
  }

  /// v1.2-verify: guards against a double logout (double-wipe race).
  bool _loggingOut = false;

  // ---- Translation ----

  String _langList(Set<String> langs) {
    final t = s.t;
    if (langs.isEmpty) return t.noneYet;
    return langs.map(t.langName).join(t.code == 'fa' ? '، ' : ', ');
  }

  void _pickTranslateTarget() {
    final t = s.t;
    showGlassMenu(context, s, items: [
      GlassMenuItem(
          label: t.appLanguageOption(t.langName(s.language)),
          checked: s.translateTarget.isEmpty,
          onTap: () => s.setTranslateTarget('')),
      for (final l in Strings.translateLanguages)
        GlassMenuItem(
            label: l[1],
            trailing: t.code == 'fa' ? l[3] : l[2],
            checked: s.translateTarget == l[0],
            dividerBefore: l == Strings.translateLanguages.first,
            onTap: () => s.setTranslateTarget(l[0])),
    ]);
  }

  /// Shows one of the always / never lists; tapping an entry removes it.
  void _editTranslateList(String kind) {
    final t = s.t;
    final List<String> entries = switch (kind) {
      'always' => s.translateAlways.toList(),
      'neverLangs' => s.translateNeverLangs.toList(),
      _ => s.translateNeverSites.toList(),
    };
    entries.sort();
    if (entries.isEmpty) {
      _toast(context, t.noneYet);
      return;
    }
    showGlassMenu(context, s, title: t.removeFromList, items: [
      for (final e in entries)
        GlassMenuItem(
            icon: Icons.remove_circle_outline_rounded,
            label: kind == 'neverSites' ? e : t.langName(e),
            onTap: () {
              switch (kind) {
                case 'always':
                  s.setTranslateAlways(e, false);
                case 'neverLangs':
                  s.setTranslateNeverLang(e, false);
                default:
                  s.setTranslateNeverSite(e, false);
              }
            }),
    ]);
  }

  void _pickLanguage() {
    showGlassMenu(context, s, items: [
      for (final l in Strings.languages)
        GlassMenuItem(
            label: l['native'] ?? '',
            trailing: l['english'],
            checked: s.language == l['code'],
            onTap: () => s.setLanguage(l['code'] ?? 'en')),
    ]);
  }

  void _pickLaunch() {
    final t = s.t;
    showGlassMenu(context, s, items: [
      GlassMenuItem(
          icon: Icons.tab_rounded,
          label: t.launchLastTab,
          checked: s.onLaunch != 'home',
          onTap: () => s.setOnLaunch('last')),
      GlassMenuItem(
          icon: Icons.home_rounded,
          label: t.launchHome,
          checked: s.onLaunch == 'home',
          onTap: () => s.setOnLaunch('home')),
    ]);
  }

  void _pickDoh() {
    final t = s.t;
    showGlassMenu(context, s, items: [
      for (final p in DohProvider.all)
        GlassMenuItem(
            label: p.name,
            checked: s.dohProvider == p.id,
            onTap: () => s.setDohProvider(p.id)),
      GlassMenuItem(
          label: t.custom,
          dividerBefore: true,
          checked: s.dohProvider == 'custom',
          trailing: s.dohProvider == 'custom' ? s.dohName : null,
          onTap: _customDoh),
    ]);
  }

  Future<void> _customDoh() async {
    final t = s.t;
    final v = await showGlassPrompt(context, s,
        title: t.customDohTitle,
        body: t.customDohHint,
        fields: [
          PromptField('https://example.com/dns-query',
              initial: s.dohCustom, keyboard: TextInputType.url)
        ],
        confirmLabel: t.save);
    if (v == null) return;
    final url = v[0].trim();
    final uri = Uri.tryParse(url);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      if (mounted) _toast(context, t.invalidDohUrl);
      return;
    }
    s.setDohProvider('custom', custom: url);
  }

  void _pickEngine() {
    showGlassMenu(context, s, items: [
      for (final e in SearchEngine.all)
        GlassMenuItem(
            label: e.name,
            checked: s.searchEngine == e.id,
            onTap: () => s.setSearchEngine(e.id)),
    ]);
  }

  // ---- Display ----

  String _skinName(int i) {
    final t = s.t;
    return switch (i) {
      1 => t.skinMinimal,
      2 => t.skinNeon,
      _ => t.skinLiquid,
    };
  }

  String _wallpaperName(String id) {
    final t = s.t;
    return switch (id) {
      'white' => t.wpWhite,
      'dark' => t.wpDark,
      'aurora' => t.wpAurora,
      'custom' => t.wpGallery,
      'img_grey' => t.wpGrey,
      'img_aurora' => t.wpAurora,
      'img_liquid' => t.wpLiquid,
      'grey' => t.wpSoftGrey,
      _ => t.wpIos26,
    };
  }

  Future<void> _pickWallpaperImage() async {
    final path = await SettingsBridge.pickWallpaper();
    if (!mounted || path == null) return;
    PaintingBinding.instance.imageCache.clear();
    s.setCustomWallpaper(path);
  }

  List<Widget> _display(bool dark, Color fg) {
    final t = s.t;
    return [
      _header(t.skin, dark),
      Glass(
        dark: dark,
        radius: 22,
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            for (var i = 0; i < 3; i++) ...[
              if (i > 0) const SizedBox(width: 10),
              Expanded(child: _skinTile(i, dark)),
            ],
          ],
        ),
      ),
      const SizedBox(height: 18),
      _header(t.wallpaper, dark),
      Glass(
        dark: dark,
        radius: 22,
        padding: const EdgeInsets.fromLTRB(12, 14, 2, 12),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final id in AppSettings.wallpapers)
                _wallpaperTile(id, _wallpaperName(id), dark, s.wallpaper == id,
                    () => s.setWallpaper(id)),
              _wallpaperTile('custom', t.wpGallery, dark,
                  s.wallpaper == 'custom', _pickWallpaperImage),
            ],
          ),
        ),
      ),
      const SizedBox(height: 18),
      _group(null, dark, [
        _segRow(
            Icons.brightness_6_rounded, t.theme, fg, dark, GlassPalette.indigo,
            labels: [t.themeSystem, t.themeLight, t.themeDark],
            selected: switch (s.themeMode) {
              ThemeMode.system => 0,
              ThemeMode.light => 1,
              ThemeMode.dark => 2,
            },
            onChanged: (i) => s.setTheme(switch (i) {
                  1 => ThemeMode.light,
                  2 => ThemeMode.dark,
                  _ => ThemeMode.system,
                })),
        _divider(dark),
        _stackRow(
            Icons.color_lens_rounded,
            t.accent,
            fg,
            dark,
            GlassPalette.violet,
            Wrap(spacing: 10, runSpacing: 10, children: [
              for (var i = 0; i < AppSettings.accents.length; i++)
                _swatch(AppSettings.accents[i], s.accentIndex == i,
                    () => s.setAccent(i)),
            ])),
        _divider(dark),
        _stackRow(
            Icons.font_download_rounded,
            t.font,
            fg,
            dark,
            GlassPalette.orange,
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final f in UiFont.all) _fontChip(f, dark),
            ])),
        _divider(dark),
        _sliderRow(
            Icons.blur_on_rounded,
            t.glassIntensity,
            fg,
            dark,
            GlassPalette.cyan,
            s.glass,
            0.2,
            1.0,
            s.setGlass,
            '${(s.glass * 100).round()}%'),
        _divider(dark),
        // v1.2: page text zoom (50%–200%), applied natively via
        // WebView settings.textZoom.
        _sliderRow(
            Icons.format_size_rounded,
            t.textSize,
            fg,
            dark,
            GlassPalette.amber,
            s.textZoom.toDouble(),
            50,
            200,
            (v) => s.setTextZoom(v.round()),
            '${s.textZoom}%'),
      ]),
    ];
  }

  Widget _skinTile(int i, bool dark) {
    final selected = s.skin == i;
    final bg = switch (i) {
      1 => const Color(0xFFF2F2F7),
      2 => const Color(0xFF0B0E24),
      _ => const Color(0xFFDCEBFA),
    };
    final pill = switch (i) {
      1 => Colors.white,
      2 => const Color(0xFF1D2142),
      _ => Colors.white.withValues(alpha: 0.7),
    };
    return GestureDetector(
      onTap: () => s.setSkin(i),
      child: Column(
        children: [
          AnimatedContainer(
            duration: NeonMotion.small,
            curve: Curves.ease,
            height: 96,
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: bg,
              gradient: i == 0
                  ? const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xFFDCEBFA), Color(0xFFE2F3EA)])
                  : null,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                  color: selected ? s.accent : Skin.hairline(dark),
                  width: selected ? 2.4 : 1),
            ),
            child: Column(
              children: [
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: i == 2
                          ? const Color(0xFF141733)
                          : Colors.white.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  height: 18,
                  decoration: BoxDecoration(
                    color: pill,
                    borderRadius: BorderRadius.circular(9),
                    border: i == 2
                        ? Border.all(
                            color: Skin.neonCyan.withValues(alpha: 0.6))
                        : Border.all(color: Colors.white, width: 0.8),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(_skinName(i),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  color: selected ? s.accent : Skin.fg(dark),
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600)),
        ],
      ),
    );
  }

  Widget _wallpaperTile(
      String id, String label, bool dark, bool selected, VoidCallback onTap) {
    final preview = id == 'custom'
        ? (s.wallpaperPath.isNotEmpty
            ? Image.file(io.File(s.wallpaperPath),
                fit: BoxFit.cover,
                cacheWidth: 160,
                gaplessPlayback: true,
                errorBuilder: (_, __, ___) => const SizedBox.shrink())
            : const SizedBox.shrink())
        : Wallpaper.preset(
            id,
            switch (id) {
              'dark' => true,
              'white' || 'grey' => Skin.neon,
              _ => dark,
            },
            accent: s.accent);
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 10),
      child: GestureDetector(
        onTap: onTap,
        child: Column(
          children: [
            Container(
              width: 62,
              height: 100,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                    color: selected ? s.accent : Skin.hairline(dark),
                    width: selected ? 2.4 : 1),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (id == 'custom') ColoredBox(color: Skin.cardFill(dark)),
                    preview,
                    if (id == 'custom')
                      Center(
                        child: Icon(Icons.photo_library_outlined,
                            color: s.wallpaperPath.isNotEmpty
                                ? Colors.white
                                : Skin.secondary(dark)),
                      ),
                    if (selected)
                      Align(
                        alignment: Alignment.bottomCenter,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Container(
                            width: 20,
                            height: 20,
                            decoration: BoxDecoration(
                                color: s.accent, shape: BoxShape.circle),
                            child: const Icon(Icons.check_rounded,
                                size: 14, color: Colors.white),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 6),
            SizedBox(
              width: 66,
              child: Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      color: selected ? s.accent : Skin.secondary(dark),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600)),
            ),
          ],
        ),
      ),
    );
  }

  /// A font preset, previewed in its own face (Latin + Persian sample).
  Widget _fontChip(UiFont f, bool dark) {
    final selected = s.uiFont == f.id;
    final fg = Skin.fg(dark);
    final accent = Skin.neon ? Skin.neonCyan : s.accent;
    final label = f.family == null ? s.t.fontSystem : f.name;
    return GestureDetector(
      onTap: () => s.setUiFont(f.id),
      child: AnimatedContainer(
        duration: NeonMotion.small,
        curve: Curves.ease,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          color: selected
              ? accent.withValues(alpha: 0.14)
              : fg.withValues(alpha: dark ? 0.08 : 0.05),
          border: Border.all(
              color: selected ? accent : Skin.hairline(dark),
              width: selected ? 1.6 : 0.8),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label,
                style: TextStyle(
                    // An explicit family per chip; null + the fallback list
                    // keeps the system face for "System default".
                    fontFamily: f.family ?? '',
                    fontFamilyFallback: f.fallback,
                    color: selected ? accent : fg,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700)),
            Text('Aa · آب',
                style: TextStyle(
                    fontFamily: f.family ?? '',
                    fontFamilyFallback: f.fallback,
                    color: Skin.secondary(dark),
                    fontSize: 12)),
          ],
        ),
      ),
    );
  }

  Widget _swatch(Color color, bool selected, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: NeonMotion.small,
        curve: Curves.ease,
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: color,
          border: Border.all(
              color: selected
                  ? Skin.fg(Theme.of(context).brightness == Brightness.dark)
                  : const Color(0x22000000),
              width: selected ? 2.6 : 1),
        ),
        child: selected
            ? const Icon(Icons.check_rounded, size: 16, color: Colors.white)
            : null,
      ),
    );
  }

  // ---- Row builders (same look as Neon Message settings) ----

  Widget _header(String title, bool dark) => Padding(
        padding: const EdgeInsetsDirectional.only(start: 14, bottom: 7),
        child: Text(title,
            style: TextStyle(
                color: Skin.secondary(dark),
                fontSize: 13,
                fontWeight: FontWeight.w700)),
      );

  Widget _group(String? title, bool dark, List<Widget> children) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title != null) _header(title, dark),
        Glass(
          dark: dark,
          radius: 22,
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Material(
            type: MaterialType.transparency,
            child: Column(children: children),
          ),
        ),
      ],
    );
  }

  Widget _divider(bool dark) => Padding(
        padding: const EdgeInsetsDirectional.only(start: 58),
        child: Container(height: 0.6, color: Skin.hairline(dark)),
      );

  Widget _iconChip(IconData icon, [List<Color> colors = GlassPalette.blue]) {
    return GlassIcon(icon: icon, colors: colors, size: 30);
  }

  Widget _value(String value, bool dark, {bool chevron = false}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 150),
          child: Text(value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  color: Skin.secondary(dark),
                  fontSize: 14.5,
                  fontWeight: FontWeight.w500)),
        ),
        if (chevron)
          Icon(Icons.chevron_right_rounded,
              size: 22, color: Skin.secondary(dark).withValues(alpha: 0.7)),
      ],
    );
  }

  /// Feature 5: "day.month.year" of the last blocklist auto-update.
  String _formatDate(int ms) {
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    final two = (int v) => v.toString().padLeft(2, '0');
    return '${two(d.day)}.${two(d.month)}.${d.year}';
  }

  Widget _badge(String label, bool dark) {
    final c = Skin.neon ? Skin.neonMagenta : s.accent;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        color: c.withValues(alpha: 0.14),
      ),
      child: Text(label,
          style:
              TextStyle(color: c, fontSize: 11.5, fontWeight: FontWeight.w800)),
    );
  }

  Widget _navRow(IconData icon, String label, Color fg, bool dark,
      List<Color> colors, String section,
      {String? value}) {
    return _row(icon, label, fg, dark,
        colors: colors,
        trailing: _value(value ?? '', dark, chevron: true),
        onTap: () => _push(section));
  }

  Widget _row(IconData icon, String label, Color fg, bool dark,
      {required Widget trailing,
      VoidCallback? onTap,
      List<Color> colors = GlassPalette.blue,
      String? badge,
      String? hint}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(22),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 50),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _iconChip(icon, colors),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      children: [
                        Text(label,
                            style: TextStyle(
                                color: fg,
                                fontSize: 15.5,
                                fontWeight: FontWeight.w600)),
                        if (badge != null) _badge(badge, dark),
                      ],
                    ),
                  ),
                  trailing,
                ],
              ),
              if (hint != null)
                Padding(
                  padding: const EdgeInsetsDirectional.only(
                      start: 44, top: 4, bottom: 2),
                  child: Text(hint,
                      style: TextStyle(
                          color: Skin.secondary(dark),
                          fontSize: 12.5,
                          height: 1.5,
                          fontWeight: FontWeight.w500)),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _stackRow(IconData icon, String label, Color fg, bool dark,
      List<Color> colors, Widget below) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _iconChip(icon, colors),
              const SizedBox(width: 14),
              Expanded(
                child: Text(label,
                    style: TextStyle(
                        color: fg,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 44),
            child: below,
          ),
        ],
      ),
    );
  }

  Widget _segRow(
      IconData icon, String label, Color fg, bool dark, List<Color> colors,
      {required List<String> labels,
      required int selected,
      required ValueChanged<int> onChanged}) {
    return _stackRow(
        icon,
        label,
        fg,
        dark,
        colors,
        _segmented(
            labels: labels,
            selected: selected,
            dark: dark,
            onChanged: onChanged));
  }

  Widget _sliderRow(
      IconData icon,
      String label,
      Color fg,
      bool dark,
      List<Color> colors,
      double value,
      double min,
      double max,
      ValueChanged<double> onChanged,
      String valueLabel) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
      child: Column(
        children: [
          Row(
            children: [
              _iconChip(icon, colors),
              const SizedBox(width: 14),
              Expanded(
                child: Text(label,
                    style: TextStyle(
                        color: fg,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600)),
              ),
              Text(valueLabel,
                  textDirection: TextDirection.ltr,
                  style: TextStyle(
                      color: s.accent,
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5)),
            ],
          ),
          Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            activeColor: s.accent,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }

  Widget _switchRow(IconData icon, String label, Color fg, bool dark,
      bool value, ValueChanged<bool>? onChanged, List<Color> colors,
      {String? hint, String? badge}) {
    return _row(icon, label, fg, dark,
        colors: colors,
        hint: hint,
        badge: badge,
        onTap: onChanged == null ? null : () => onChanged(!value),
        trailing: Switch(
          value: value,
          activeThumbColor: Colors.white,
          activeTrackColor: Skin.neon ? Skin.neonCyan : s.accent,
          onChanged: onChanged,
        ));
  }

  Widget _segmented({
    required List<String> labels,
    required int selected,
    required bool dark,
    required ValueChanged<int> onChanged,
  }) {
    final fg = Skin.fg(dark);
    return Container(
      padding: const EdgeInsets.all(2.5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        color: Skin.neon
            ? const Color(0xFF0B0E24)
            : (dark ? const Color(0xFF2C2C2E) : const Color(0xFFE6E6EB)),
      ),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(i),
                child: AnimatedContainer(
                  duration: NeonMotion.small,
                  curve: Curves.ease,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    color: selected == i
                        ? (Skin.neon
                            ? const Color(0xFF1D2142)
                            : (dark ? const Color(0xFF636366) : Colors.white))
                        : null,
                  ),
                  child: Text(labels[i],
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          color: selected == i
                              ? (Skin.neon ? Skin.neonCyan : fg)
                              : fg.withValues(alpha: 0.7),
                          fontSize: 12.5,
                          fontWeight: selected == i
                              ? FontWeight.w700
                              : FontWeight.w500)),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

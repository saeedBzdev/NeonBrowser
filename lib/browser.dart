part of 'main.dart';

// ---------------------------------------------------------------------------
// Browser screen: the live page (or the home page) under one liquid-glass
// top bar — [home] [address pill] [tabs] [⋯]. Scrolling the page down
// collapses the bar to a small pill with just the domain (Safari, iOS 26);
// scrolling up or tapping it springs it back. The pill itself shows page
// progress (a soft green fill from start to end). On the home page the
// search box is the same pill: tapping it springs it up into the bar.
// ---------------------------------------------------------------------------

class BrowserScreen extends StatefulWidget {
  final AppSettings settings;
  const BrowserScreen({super.key, required this.settings});
  @override
  State<BrowserScreen> createState() => _BrowserScreenState();
}

class _BrowserScreenState extends State<BrowserScreen>
    with TickerProviderStateMixin {
  AppSettings get s => widget.settings;

  final _address = TextEditingController();
  final _addressFocus = FocusNode();
  Timer? _warmTimer;
  final _find = TextEditingController();
  final _findFocus = FocusNode();
  final _menuKey = GlobalKey();
  final _fieldKey = GlobalKey();
  final _tabsKey = GlobalKey();
  final _slotKey = GlobalKey();
  final _homeSearchKey = GlobalKey();

  /// Home search pill -> top bar (0 = on the home page, 1 = in the bar).
  late final AnimationController _hero = AnimationController.unbounded(
      vsync: this, value: 0);
  static final _heroSpring =
      SpringDescription.withDampingRatio(mass: 1, stiffness: 340, ratio: 0.8);
  bool _heroPending = false;

  /// 0 = full dock, 1 = compact domain pill.
  late final AnimationController _collapse =
      AnimationController(vsync: this, value: 0);
  static final _spring =
      SpringDescription.withDampingRatio(mass: 1, stiffness: 420, ratio: 0.92);

  bool _editing = false;
  bool _finding = false;
  int _findActive = 0;
  int _findTotal = 0;
  bool _fullscreen = false;

  /// Saved logins offered for the current page of a tab: a chip the user
  /// taps to fill (nothing is filled without that tap).
  _PwSuggestion? _pwSuggest;

  /// "Translate this page?" offer for the current page of a tab.
  _TrOffer? _trOffer;
  /// Feature 8: the launcher supports pinned home-screen shortcuts.
  bool _shortcutOk = false;
  double _scrollAcc = 0;
  StreamSubscription<Map<String, Object?>>? _events;

  @override
  void initState() {
    super.initState();
    _addressFocus.addListener(_onFocus);
    _events = browser.events.stream.listen(_onEvent);
    browser.addListener(_onBrowser);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final url = await WebBridge.initialUrl();
      if (url != null && mounted) _openIncoming(url);
      if (s.appTrackingProtection) {
        final st = await WebBridge.vpnStatus();
        if (st['running'] != true && st['prepared'] == true) {
          await WebBridge.vpnStart();
        }
      }
    });
    WebBridge.shortcutSupported().then((v) {
      if (mounted) setState(() => _shortcutOk = v);
    });
    // A restored session can start on a private tab.
    WebBridge.setSecure(_tab?.incognito == true);
  }

  @override
  void dispose() {
    _warmTimer?.cancel();
    _events?.cancel();
    browser.removeListener(_onBrowser);
    _addressFocus.removeListener(_onFocus);
    _address.dispose();
    _addressFocus.dispose();
    _find.dispose();
    _findFocus.dispose();
    _collapse.dispose();
    _hero.dispose();
    super.dispose();
  }

  BrowserTab? get _tab => browser.current;

  void _onBrowser() {
    if (!mounted) return;
    setState(() {});
    // Feature 3: FLAG_SECURE only while the active tab is private, so the
    // recents thumbnail / screenshots of private browsing show the app's
    // neutral cover instead of the page. Fail-open: the call is a no-op
    // when the channel is unavailable.
    WebBridge.setSecure(_tab?.incognito == true);
  }

  void _onFocus() {
    final focused = _addressFocus.hasFocus;
    if (focused == _editing) return;
    setState(() => _editing = focused);
    if (_tab?.isBlank ?? false) _animateHero(focused ? 1 : 0);
    if (focused) {
      _expand();
      final url = (_tab?.isBlank ?? true) ? '' : _tab!.url;
      _address.value = TextEditingValue(
          text: url,
          selection: TextSelection(baseOffset: 0, extentOffset: url.length));
    }
  }

  // ---- Dock collapse (spring) ----

  void _animateDock(double target) {
    if (_collapse.value == target && !_collapse.isAnimating) return;
    if (NeonMotion.reduced(context)) {
      _collapse.value = target;
      return;
    }
    _collapse
        .animateWith(SpringSimulation(_spring, _collapse.value, target, 0));
  }

  void _animateHero(double target) {
    if (NeonMotion.reduced(context)) {
      _hero.value = target;
      return;
    }
    _hero.animateWith(SpringSimulation(_heroSpring, _hero.value, target, 0));
  }

  void _expand() => _animateDock(0);
  void _collapseDock() {
    if (_editing || _finding) return;
    _animateDock(1);
  }

  /// The page sits below the bar instead of under it (menu toggle per
  /// site, or automatically for pages that don't scroll).
  bool _pageBelow(BrowserTab? tab) {
    if (tab == null || tab.isBlank || _fullscreen) return false;
    return s.pageBelowFor(tab.host) ?? tab.fits;
  }

  void _onScroll(double y, double dy) {
    if (_editing || _finding) return;
    if (_pageBelow(_tab)) return;
    if (y <= 2) {
      _scrollAcc = 0;
      _expand();
      return;
    }
    if (dy == 0) return;
    _scrollAcc = (dy.sign == _scrollAcc.sign) ? _scrollAcc + dy : dy;
    if (_scrollAcc > 28) {
      _collapseDock();
    } else if (_scrollAcc < -28) {
      _expand();
    }
  }

  // ---- Native events ----

  void _onEvent(Map<String, Object?> e) {
    if (!mounted) return;
    final type = e['type'] as String? ?? '';
    final id = (e['id'] as num?)?.toInt() ?? -1;
    final t = s.t;
    final isCurrent = id == _tab?.id;
    switch (type) {
      case 'scroll':
        if (isCurrent) {
          _onScroll((e['y'] as num?)?.toDouble() ?? 0,
              (e['dy'] as num?)?.toDouble() ?? 0);
        }
      case 'find':
        if (isCurrent) {
          setState(() {
            final total = (e['total'] as num?)?.toInt() ?? 0;
            _findTotal = total;
            _findActive =
                total == 0 ? 0 : ((e['active'] as num?)?.toInt() ?? 0) + 1;
          });
        }
      case 'longPress':
        if (isCurrent) _linkMenu(e['link'] as String?, e['image'] as String?);
      case 'httpsFailed':
        _httpsFailed(id, e['url'] as String? ?? '');
      case 'sslError':
        if (isCurrent) _toast(context, t.sslError);
      case 'download':
        _toast(context, t.downloadStarted(e['name'] as String? ?? ''));
      case 'downloadFailed':
        _toast(context, t.downloadFailed);
      case 'noApp':
        if (isCurrent) _toast(context, t.noApp);
      case 'crashed':
        setState(() {});
      case 'fullscreen':
        setState(() => _fullscreen = e['on'] == true);
      case 'openUrl':
        _openIncoming(e['url'] as String? ?? '');
      case 'usOpenTab':
        final url = e['url'] as String? ?? '';
        if (url.isEmpty) return;
        final cur = browser.currentId;
        browser.newTab(url: url, incognito: e['incognito'] == true);
        if (e['background'] == true) {
          browser.select(cur);
          _toast(context, t.openInNewTab);
        }
      case 'usNotice':
        if (isCurrent) _toast(context, e['text'] as String? ?? '');
      case 'pwOffer':
        if (isCurrent) {
          _offerPassword(id, e['site'] as String? ?? '',
              e['username'] as String? ?? '', e['update'] == true);
        }
      case 'pwSuggest':
        final accounts = e['accounts'];
        if (accounts is List && accounts.isNotEmpty) {
          setState(() => _pwSuggest = _PwSuggestion(
              id, e['site'] as String? ?? '', accounts));
        }
      case 'pwSuggestClear':
        if (_pwSuggest?.tabId == id) setState(() => _pwSuggest = null);
      case 'started':
        if (_trOffer?.tabId == id) setState(() => _trOffer = null);
      case 'translateOffer':
        _onTranslateOffer(
            id, e['lang'] as String? ?? '', e['url'] as String? ?? '');
      case 'translate':
        final st = e['state'] as String? ?? '';
        if (st == 'translating' && _trOffer?.tabId == id) {
          setState(() => _trOffer = null);
        }
        if (!isCurrent) return;
        if (st == 'failed') {
          final err = e['error'] as String? ?? '';
          _toast(
              context,
              switch (err) {
                'unavailable' => t.translateUnavailable,
                'javascript' => t.translateNeedsJs,
                _ => t.translateFailed,
              });
        } else if (st == 'translated') {
          final src = e['source'] as String? ?? '';
          final to = t.langName(e['target'] as String? ?? s.translateTo);
          _toast(
              context,
              src.isEmpty
                  ? t.translatedTo(to)
                  : t.translatedFromTo(t.langName(src), to));
        }
    }
  }

  // ---- Page translation ----

  /// Kotlin found the page's language: offer, auto-translate or stay
  /// quiet, following the user's choices.
  void _onTranslateOffer(int tabId, String lang, String url) {
    final target = s.translateTo;
    if (lang.isEmpty || lang == target) return;
    if (s.translateNeverLangs.contains(lang)) return;
    if (s.translateNeverSite(hostOf(url))) return;
    if (s.translateAlways.contains(lang)) {
      WebBridge.translate(tabId, target, manual: false);
      return;
    }
    if (!s.translateOffer) return;
    setState(() => _trOffer = _TrOffer(tabId, lang, url));
  }

  void _translateNow(BrowserTab tab, {bool manual = true}) {
    if (_trOffer?.tabId == tab.id) setState(() => _trOffer = null);
    if (tab.translateState.isNotEmpty) {
      WebBridge.translateRestore(tab.id);
    } else {
      if (tab.id == _tab?.id) _toast(context, s.t.translating);
      WebBridge.translate(tab.id, s.translateTo, manual: manual);
    }
  }

  void _trOptions() {
    final offer = _trOffer;
    if (offer == null) return;
    final t = s.t;
    final lang = t.langName(offer.lang);
    showGlassMenu(context, s, anchor: rectOf(_slotKey), items: [
      GlassMenuItem(
          icon: Icons.translate_rounded,
          label: t.alwaysTranslate(lang),
          onTap: () {
            s.setTranslateAlways(offer.lang, true);
            final tab = browser.byId(offer.tabId);
            if (tab != null) _translateNow(tab, manual: false);
          }),
      GlassMenuItem(
          icon: Icons.block_rounded,
          label: t.neverTranslateLang(lang),
          onTap: () {
            s.setTranslateNeverLang(offer.lang, true);
            setState(() => _trOffer = null);
          }),
      GlassMenuItem(
          icon: Icons.public_off_rounded,
          label: t.neverTranslateSite,
          onTap: () {
            s.setTranslateNeverSite(hostOf(offer.url), true);
            setState(() => _trOffer = null);
          }),
    ]);
  }

  Widget _trChip(bool dark, double topInset) {
    final offer = _trOffer!;
    final t = s.t;
    final fg = Skin.fg(dark);
    final accent = Skin.neon ? Skin.neonCyan : s.accent;
    return Positioned(
      top: topInset + 8,
      left: 0,
      right: 0,
      child: Center(
        child: GlassChrome(
          dark: dark,
          intensity: s.glass,
          padding: const EdgeInsetsDirectional.fromSTEB(12, 4, 4, 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.translate_rounded, size: 18, color: fg),
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 170),
                child: Text(t.translateOfferQ(t.langName(s.translateTo)),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: fg,
                        fontSize: 13.5,
                        height: 1.25,
                        fontWeight: FontWeight.w600)),
              ),
              const SizedBox(width: 8),
              Pressable(
                semanticLabel: t.translateAction,
                onTap: () {
                  final tab = browser.byId(offer.tabId);
                  if (tab != null) _translateNow(tab);
                },
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    color: accent,
                  ),
                  child: Text(t.translateAction,
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700)),
                ),
              ),
              Pressable(
                semanticLabel: t.more,
                onTap: _trOptions,
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Icon(Icons.more_vert_rounded,
                      size: 18, color: fg.withValues(alpha: 0.8)),
                ),
              ),
              Pressable(
                semanticLabel: t.notNow,
                onTap: () => setState(() => _trOffer = null),
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Icon(Icons.close_rounded,
                      size: 18, color: fg.withValues(alpha: 0.7)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openIncoming(String raw) {
    final url = resolveInput(raw, s.engine);
    if (url.isEmpty) return;
    final cur = _tab;
    if (cur != null && cur.isBlank && !cur.incognito) {
      _navigate(url);
    } else {
      browser.newTab(url: url);
    }
    _expand();
  }

  Future<void> _offerPassword(
      int tabId, String site, String user, bool update) async {
    final t = s.t;
    final save = await showGlassSheet<bool>(context, builder: (ctx, dark) {
      final fg = Skin.fg(dark);
      Widget button(String label, bool primary) => Expanded(
            child: Pressable(
              onTap: () => Navigator.of(ctx).pop(primary),
              child: Container(
                height: 46,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(23),
                  color: primary
                      ? (Skin.neon ? Skin.neonCyan : s.accent)
                      : fg.withValues(alpha: 0.08),
                ),
                child: Text(label,
                    style: TextStyle(
                        color: primary ? Colors.white : fg,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700)),
              ),
            ),
          );
      return Padding(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                GlassIcon(
                    icon: Icons.key_rounded,
                    colors: GlassPalette.amber,
                    size: 42),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(update ? t.updatePasswordQ : t.savePasswordQ,
                          style: TextStyle(
                              color: fg,
                              fontSize: 17,
                              fontWeight: FontWeight.w800)),
                      Text(user.isEmpty ? site : '$user · $site',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textDirection: TextDirection.ltr,
                          style: TextStyle(
                              color: Skin.secondary(dark), fontSize: 13.5)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                button(t.notNow, false),
                const SizedBox(width: 10),
                button(update ? t.update : t.save, true),
              ],
            ),
          ],
        ),
      );
    });
    if (save == true) {
      final ok = await PasswordBridge.saveOffered(tabId);
      if (ok && mounted) _toast(context, t.passwordSaved);
    } else {
      PasswordBridge.dismissOffered(tabId);
    }
  }

  /// The user tapped the fill chip: one account fills at once, several
  /// open a picker first.
  void _onPwSuggestTap() {
    final sug = _pwSuggest;
    if (sug == null) return;
    setState(() => _pwSuggest = null);
    final list = sug.accounts.whereType<Map<Object?, Object?>>().toList();
    if (list.length == 1) {
      PasswordBridge.fill(sug.tabId, (list.first['id'] as num?)?.toInt() ?? 0);
    } else {
      _chooseAccount(sug.tabId, sug.site, list);
    }
  }

  Widget _pwChip(bool dark, double topInset) {
    final sug = _pwSuggest!;
    final fg = Skin.fg(dark);
    final list = sug.accounts.whereType<Map<Object?, Object?>>().toList();
    final who = list.length == 1 && '${list.first['username'] ?? ''}'.isNotEmpty
        ? '${list.first['username']}'
        : sug.site;
    return Positioned(
      top: topInset + 8,
      left: 0,
      right: 0,
      child: Center(
        child: GlassChrome(
          dark: dark,
          intensity: s.glass,
          padding: const EdgeInsetsDirectional.fromSTEB(6, 4, 4, 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Pressable(
                semanticLabel: s.t.fillPassword,
                onTap: _onPwSuggestTap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.key_rounded, size: 18, color: fg),
                    const SizedBox(width: 8),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 220),
                      child: Text('${s.t.fillPassword} · $who',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: fg,
                              fontSize: 14,
                              fontWeight: FontWeight.w600)),
                    ),
                  ]),
                ),
              ),
              Pressable(
                semanticLabel: s.t.notNow,
                onTap: () => setState(() => _pwSuggest = null),
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Icon(Icons.close_rounded,
                      size: 18, color: fg.withValues(alpha: 0.7)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _chooseAccount(int tabId, String site, Object? accounts) {
    if (accounts is! List) return;
    showGlassMenu(context, s,
        anchor: rectOf(_slotKey),
        title: '${s.t.chooseAccount} · $site',
        items: [
          for (final a in accounts.whereType<Map<Object?, Object?>>())
            GlassMenuItem(
                icon: Icons.person_rounded,
                label: '${a['username'] ?? ''}'.isEmpty
                    ? '•••'
                    : '${a['username']}',
                onTap: () => PasswordBridge.fill(
                    tabId, (a['id'] as num?)?.toInt() ?? 0)),
        ]);
  }

  Future<void> _httpsFailed(int id, String httpUrl) async {
    if (httpUrl.isEmpty) return;
    final ok = await showGlassConfirm(context, s,
        title: s.t.httpsFailedTitle,
        body: s.t.httpsFailedBody(hostOf(httpUrl)),
        confirmLabel: s.t.loadInsecure);
    if (ok) await WebBridge.loadInsecure(id, httpUrl);
  }

  // ---- Navigation ----

  void _submit(String text) {
    final url = resolveInput(text, s.engine);
    _addressFocus.unfocus();
    if (url.isEmpty) return;
    _navigate(url);
  }

  void _navigate(String url) {
    final tab = _tab;
    if (tab == null) return;
    _hero.value = 0;
    if (tab.home && tab.url.isNotEmpty) {
      // Leaving the home page of a tab whose WebView is still alive.
      tab.home = false;
      tab.url = url;
      tab.loading = true;
      tab.progress = 5;
      setState(() {});
      WebBridge.load(tab.id, url);
    } else if (tab.isBlank) {
      // The WebView is created with this URL (see WebSurface).
      tab.url = url;
      tab.loading = true;
      tab.progress = 5;
      setState(() {});
    } else {
      WebBridge.load(tab.id, url);
    }
    _expand();
  }

  Future<void> _handleBack() async {
    if (_editing) {
      _addressFocus.unfocus();
      return;
    }
    if (_finding) {
      _closeFind();
      return;
    }
    if (await WebBridge.exitFullscreen()) return;
    final tab = _tab;
    if (tab != null && tab.home && tab.url.isNotEmpty) {
      setState(() => tab.home = false);
      browser.persistNow();
      return;
    }
    if (tab != null && !tab.isBlank && tab.canBack) {
      await WebBridge.goBack(tab.id);
      return;
    }
    if (tab != null && browser.tabs.length > 1 && tab.isBlank) {
      browser.closeTab(tab.id);
      return;
    }
    await WebBridge.moveToBack();
  }

  // ---- Menus ----

  void _goHome() {
    final tab = _tab;
    if (tab == null) return;
    _addressFocus.unfocus();
    if (tab.isBlank) return;
    WebBridge.stop(tab.id);
    WebBridge.snapshot(tab.id).then((b) => tab.thumb = b);
    setState(() {
      tab.home = true;
      tab.loading = false;
      tab.progress = 100;
    });
    _hero.value = 0;
    _expand();
    browser.persistNow();
  }

  Future<void> _openTabs() async {
    final tab = _tab;
    if (tab != null && !tab.isBlank) {
      tab.thumb = await WebBridge.snapshot(tab.id);
    }
    if (!mounted) return;
    _addressFocus.unfocus();
    await pushPage<void>(context, (_) => TabSwitcherPage(settings: s));
    if (mounted) setState(() {});
  }

  void _openMenu() {
    final t = s.t;
    final tab = _tab ?? BrowserTab(id: -1);
    final page = tab.id >= 0 && !tab.isBlank;
    final bookmarked = page && browser.isBookmarked(tab.url);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final homeOverPage = tab.home && tab.url.isNotEmpty;
    showGlassMenu(context, s, anchor: rectOf(_menuKey), actions: [
      GlassMenuAction(
          icon: rtl ? Icons.arrow_forward_rounded : Icons.arrow_back_rounded,
          label: t.back,
          enabled: (page && tab.canBack) || homeOverPage,
          onTap: _handleBack),
      GlassMenuAction(
          icon: rtl ? Icons.arrow_back_rounded : Icons.arrow_forward_rounded,
          label: t.forward,
          enabled: page && tab.canForward,
          onTap: () => WebBridge.goForward(tab.id)),
      GlassMenuAction(
          icon: bookmarked ? Icons.star_rounded : Icons.star_outline_rounded,
          label: bookmarked ? t.removeBookmark : t.addBookmark,
          enabled: page,
          active: bookmarked,
          onTap: () {
            browser.toggleBookmark(tab.url, tab.title);
            _toast(context, bookmarked ? t.bookmarkRemoved : t.bookmarkAdded);
          }),
      GlassMenuAction(
          icon: _pageBelow(tab)
              ? Icons.vertical_align_top_rounded
              : Icons.vertical_align_bottom_rounded,
          label: t.pageBelowBar,
          enabled: page,
          active: _pageBelow(tab),
          onTap: () {
            final on = !_pageBelow(tab);
            s.setPageBelow(tab.host, on);
            if (on) _expand();
            setState(() {});
          }),
      GlassMenuAction(
          icon: Icons.download_rounded,
          label: t.downloads,
          onTap: () =>
              pushPage<void>(context, (_) => DownloadsPage(settings: s))),
      GlassMenuAction(
          icon: page && tab.loading
              ? Icons.close_rounded
              : Icons.refresh_rounded,
          label: page && tab.loading ? t.stop : t.reload,
          enabled: page,
          onTap: () => tab.loading
              ? WebBridge.stop(tab.id)
              : WebBridge.reload(tab.id)),
    ], items: [
      GlassMenuItem(
          icon: Icons.add_rounded,
          label: t.newTab,
          onTap: _newTab),
      GlassMenuItem(
          icon: Icons.visibility_off_rounded,
          label: t.newPrivateTab,
          onTap: () => _newTab(incognito: true)),
      if (page) ...[
        GlassMenuItem(
            icon: Icons.find_in_page_rounded,
            label: t.findInPage,
            dividerBefore: true,
            onTap: _startFind),
        GlassMenuItem(
            icon: Icons.chrome_reader_mode_rounded,
            label: t.readerMode,
            onTap: () => _openReader(tab)),
        if (translatableUrl(tab.url))
          GlassMenuItem(
              icon: Icons.translate_rounded,
              label: tab.translateState.isEmpty
                  ? t.translatePage
                  : t.showOriginal,
              trailing: tab.translateState == 'translating'
                  ? t.translating
                  : null,
              onTap: () => _translateNow(tab)),
        GlassMenuItem(
            icon: Icons.desktop_windows_rounded,
            label: t.desktopSite,
            checked: tab.desktop,
            onTap: () {
              tab.desktop = !tab.desktop;
              WebBridge.setDesktop(tab.id, tab.desktop);
              browser.persistNow();
            }),
        // Feature 8: pin the site as a home-screen web app (hidden when
        // the launcher doesn't support pinned shortcuts — fail-open).
        if (_shortcutOk)
          GlassMenuItem(
              icon: Icons.add_to_home_screen_rounded,
              label: t.addToHome,
              onTap: () async {
                final ok = await WebBridge.addToHomeScreen(tab.url, tab.title);
                if (mounted) _toast(context, ok ? t.addedHome : t.addToHome);
              }),
        GlassMenuItem(
            icon: Icons.ios_share_rounded,
            label: t.share,
            onTap: () => WebBridge.share(tab.url, tab.title)),
        if (s.devTools)
          GlassMenuItem(
              icon: Icons.terminal_rounded,
              label: t.devToolsConsole,
              onTap: () => WebBridge.eruda(tab.id)),
      ],
      GlassMenuItem(
          icon: Icons.extension_rounded,
          label: t.neonExtensions,
          dividerBefore: true,
          onTap: () =>
              pushPage<void>(context, (_) => ExtensionsPage(settings: s))),
      if (page && tab.usCommands.isNotEmpty)
        GlassMenuItem(
            icon: Icons.terminal_rounded,
            label: t.extensionCommands,
            trailing: t.n(tab.usCommands.length),
            onTap: () => _extensionCommands(tab)),
      GlassMenuItem(
          icon: Icons.bookmarks_rounded,
          label: t.bookmarks,
          dividerBefore: true,
          onTap: () => _openList('bookmarks')),
      GlassMenuItem(
          icon: Icons.history_rounded,
          label: t.history,
          onTap: () => _openList('history')),
      GlassMenuItem(
          icon: Icons.key_rounded,
          label: t.savedPasswords,
          onTap: () =>
              pushPage<void>(context, (_) => PasswordsPage(settings: s))),
      GlassMenuItem(
          icon: Icons.local_fire_department_rounded,
          label: t.fire,
          destructive: true,
          dividerBefore: true,
          onTap: _fire),
      // v1.2: quick text-size control (50%–200%, same setting as
      // Settings > Display > Text size).
      GlassMenuItem(
          icon: Icons.format_size_rounded,
          label: t.textSize,
          trailing: '${s.textZoom}%',
          onTap: _textSizeMenu),
      GlassMenuItem(
          icon: Icons.logout_rounded,
          label: t.logout,
          destructive: true,
          onTap: _logout),
      GlassMenuItem(
          icon: Icons.settings_rounded,
          label: t.settings,
          onTap: () =>
              pushPage<void>(context, (_) => SettingsPage(settings: s))),
    ]);
  }

  /// Menu commands registered by the page's userscripts.
  void _extensionCommands(BrowserTab tab) {
    // Opened right after the ⋯ menu closes (it pops first).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showGlassMenu(context, s,
          anchor: rectOf(_menuKey),
          title: s.t.extensionCommands,
          items: [
            for (final c in tab.usCommands)
              GlassMenuItem(
                  icon: Icons.play_arrow_rounded,
                  label: c['name'] ?? '',
                  onTap: () => WebBridge.usRun(tab.id, c['key'] ?? '')),
          ]);
    });
  }

  void _newTab({bool incognito = false}) {
    browser.newTab(incognito: incognito);
    _expand();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _addressFocus.requestFocus();
    });
  }

  Future<void> _openList(String kind) async {
    final url = await pushPage<String>(
        context,
        (_) => kind == 'history'
            ? HistoryPage(settings: s)
            : BookmarksPage(settings: s));
    if (url != null && mounted) _navigate(url);
  }

  Future<void> _openReader(BrowserTab tab) async {
    final raw = await WebBridge.reader(tab.id);
    if (!mounted) return;
    ReaderArticle? article;
    if (raw != null) article = ReaderArticle.parse(raw);
    if (article == null || article.blocks.isEmpty) {
      _toast(context, s.t.readerEmpty);
      return;
    }
    await pushPage<void>(
        context, (_) => ReaderPage(settings: s, article: article!));
  }

  Future<void> _fire() async {
    final t = s.t;
    final ok = await showGlassConfirm(context, s,
        title: t.fire, body: t.fireBody, confirmLabel: t.fireConfirm);
    if (!ok) return;
    _addressFocus.unfocus();
    _closeFind();
    await browser.clearEverything();
    if (mounted) {
      HapticFeedback.mediumImpact();
      _toast(context, t.fireDone);
      _expand();
    }
  }

  /// v1.2: quick text-size picker from the ⋯ menu (same persisted setting
  /// as the Display slider; applied natively via WebView textZoom).
  void _textSizeMenu() {
    showGlassMenu(context, s,
        title: s.t.textSize,
        items: [
          for (final z in AppSettings.textZoomSteps)
            GlassMenuItem(
                label: '$z%',
                checked: s.textZoom == z,
                onTap: () => s.setTextZoom(z)),
        ]);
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
      _addressFocus.unfocus();
      _closeFind();
      await browser.logout();
      if (mounted) {
        HapticFeedback.mediumImpact();
        _toast(context, t.logoutDone);
        _expand();
      }
    } finally {
      _loggingOut = false;
    }
  }

  /// v1.2-verify: guards against a double logout (double-wipe race).
  bool _loggingOut = false;

  void _linkMenu(String? link, String? image) {
    final t = s.t;
    final l = link ?? '';
    final img = image ?? '';
    final hasLink = l.startsWith('http');
    final hasImage = img.startsWith('http');
    if (!hasLink && !hasImage) return;
    final tab = _tab;
    showGlassMenu(context, s, title: hasLink ? l : img, items: [
      if (hasLink) ...[
        GlassMenuItem(
            icon: Icons.add_box_rounded,
            label: t.openInNewTab,
            onTap: () {
              final cur = browser.currentId;
              browser.newTab(url: l, incognito: tab?.incognito ?? false);
              browser.select(cur); // opens in the background, like Safari
              _toast(context, t.openInNewTab);
            }),
        GlassMenuItem(
            icon: Icons.visibility_off_rounded,
            label: t.openInPrivateTab,
            onTap: () => browser.newTab(url: l, incognito: true)),
        GlassMenuItem(
            icon: Icons.copy_rounded,
            label: t.copyLink,
            onTap: () {
              Clipboard.setData(ClipboardData(text: l));
              _toast(context, t.linkCopied);
            }),
        GlassMenuItem(
            icon: Icons.ios_share_rounded,
            label: t.shareLink,
            onTap: () => WebBridge.share(l, '')),
      ],
      if (hasImage) ...[
        GlassMenuItem(
            icon: Icons.image_rounded,
            label: t.openImage,
            dividerBefore: hasLink,
            onTap: () =>
                browser.newTab(url: img, incognito: tab?.incognito ?? false)),
        if (tab != null)
          GlassMenuItem(
              icon: Icons.download_rounded,
              label: t.downloadImage,
              onTap: () => WebBridge.download(tab.id, img)),
      ],
    ]);
  }

  /// Privacy report (home page card): all-time blocked trackers.
  void _privacySheet() {
    showGlassSheet<void>(context, builder: (ctx, dark) {
      return ListenableBuilder(
        listenable: Listenable.merge([s, browser]),
        builder: (ctx, _) {
          final t = s.t;
          final fg = Skin.fg(dark);
          return Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 5,
                    decoration: BoxDecoration(
                        color: Skin.secondary(dark).withValues(alpha: 0.4),
                        borderRadius: BorderRadius.circular(3)),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    GlassIcon(
                        icon: Icons.shield_rounded,
                        colors: GlassPalette.indigo,
                        size: 42),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(t.privacyReport,
                              style: TextStyle(
                                  color: fg,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800)),
                          Text(t.trackersBlockedCount(browser.totalBlocked),
                              style: const TextStyle(
                                  color: Color(0xFF30D158),
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700)),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Glass(
                  dark: dark,
                  radius: 20,
                  padding: const EdgeInsetsDirectional.only(start: 14, end: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(t.blockTrackers,
                            style: TextStyle(
                                color: fg,
                                fontSize: 15,
                                fontWeight: FontWeight.w600)),
                      ),
                      Switch(
                        value: s.blockTrackers,
                        activeThumbColor: Colors.white,
                        activeTrackColor: s.accent,
                        onChanged: s.setBlockTrackers,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Text('${t.allTime} · ${t.noTelemetry}',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        color: Skin.secondary(dark),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600)),
              ],
            ),
          );
        },
      );
    });
  }

  void _siteSheet() {
    final tab = _tab;
    if (tab == null || tab.isBlank) return;
    final host = tab.host;
    showGlassSheet<void>(context, builder: (ctx, dark) {
      return ListenableBuilder(
        listenable: Listenable.merge([s, browser]),
        builder: (ctx, _) {
          final t = s.t;
          final fg = Skin.fg(dark);
          final protectedHere = s.isProtected(host);
          final secure = tab.secure;
          return Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 5,
                    decoration: BoxDecoration(
                        color: Skin.secondary(dark).withValues(alpha: 0.4),
                        borderRadius: BorderRadius.circular(3)),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    GlassIcon(
                        icon: secure
                            ? Icons.lock_rounded
                            : Icons.lock_open_rounded,
                        colors:
                            secure ? GlassPalette.green : GlassPalette.orange,
                        size: 42),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(displayHost(tab.url),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textDirection: TextDirection.ltr,
                              style: TextStyle(
                                  color: fg,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800)),
                          Text(secure ? t.secure : t.notSecure,
                              style: TextStyle(
                                  color: secure
                                      ? const Color(0xFF30D158)
                                      : const Color(0xFFFF9F0A),
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Glass(
                  dark: dark,
                  radius: 20,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Row(
                    children: [
                      GlassIcon(
                          icon: Icons.shield_rounded,
                          colors: GlassPalette.indigo,
                          size: 32),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                            protectedHere
                                ? t.trackersOnPage(tab.blocked)
                                : t.siteProtectionOffHint,
                            style: TextStyle(
                                color: fg,
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Glass(
                  dark: dark,
                  radius: 20,
                  padding: const EdgeInsetsDirectional.only(start: 14, end: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(t.siteProtection,
                            style: TextStyle(
                                color: fg,
                                fontSize: 15,
                                fontWeight: FontWeight.w600)),
                      ),
                      Switch(
                        value: protectedHere,
                        activeThumbColor: Colors.white,
                        activeTrackColor: s.accent,
                        onChanged: (v) {
                          s.setSiteProtected(host, v);
                          WebBridge.reload(tab.id);
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                    '${t.trackersBlocked}: ${t.n(browser.totalBlocked)} · ${t.allTime}',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        color: Skin.secondary(dark),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600)),
                // Feature 7: per-site overrides for the CURRENT site.
                const SizedBox(height: 12),
                _siteRow(dark, t.siteJs, 'js', host,
                    global: s.javascript, on: () => WebBridge.reload(tab.id)),
                _siteRow(dark, t.thirdPartyCookies, 'cookies', host,
                    global: !s.blockThirdPartyCookies,
                    on: () => WebBridge.reload(tab.id)),
                _siteRow(dark, t.desktopSite, 'desktop', host,
                    global: false, on: () => WebBridge.reload(tab.id)),
                _siteRow(dark, t.translatePage, 'translate', host,
                    global: s.translateOffer, on: null),
                if ((s.siteSettings[host] ?? {}).isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Pressable(
                      semanticLabel: t.siteReset,
                      onTap: () {
                        final keys =
                            (s.siteSettings[host] ?? {}).keys.toList();
                        for (final k in keys) {
                          s.setSiteSetting(host, k, null);
                        }
                        WebBridge.applySettings();
                        WebBridge.reload(tab.id);
                      },
                      child: Glass(
                        dark: dark,
                        radius: 16,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 10),
                        child: Center(
                          child: Text(t.siteReset,
                              style: TextStyle(
                                  color: Skin.secondary(dark),
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700)),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      );
    });
  }

  /// One per-site override row: tap cycles default -> on -> off -> default.
  /// [on] (optional) refreshes the page after a change that needs a reload.
  Widget _siteRow(bool dark, String label, String key, String host,
      {required bool global, VoidCallback? on}) {
    final t = s.t;
    final fg = Skin.fg(dark);
    final cur = s.siteSettings[host]?[key];
    final value = cur ?? global;
    final status = cur == null
        ? '${t.siteDefault} · ${value ? t.on : t.off}'
        : (value ? t.on : t.off);
    return Glass(
      dark: dark,
      radius: 20,
      padding: const EdgeInsetsDirectional.only(start: 14, end: 8),
      child: InkWell(
        onTap: () {
          // default -> true -> false -> default
          s.setSiteSetting(host, key,
              cur == null ? true : (cur ? false : null));
          on?.call();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Text(label,
                    style: TextStyle(
                        color: fg, fontSize: 15, fontWeight: FontWeight.w600)),
              ),
              Text(status,
                  style: TextStyle(
                      color: cur == null
                          ? Skin.secondary(dark)
                          : (Skin.neon ? Skin.neonCyan : s.accent),
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700)),
            ],
          ),
        ),
      ),
    );
  }

  // ---- Feature 1: crashed tab ----

  Future<void> _recreateTab(BrowserTab tab) async {
    final st = await WebBridge.recreate(tab.id, tab.url);
    if (!mounted) return;
    setState(() {
      tab.crashed = false;
      tab.gen++;
      tab.loading = st != null;
      tab.progress = st == null ? 100 : 5;
    });
    if (st == null) _toast(context, s.t.reloadFailed);
  }

  Widget _crashCard(bool dark, BrowserTab tab) {
    final t = s.t;
    final fg = Skin.fg(dark);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Glass(
          dark: dark,
          radius: 24,
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              GlassIcon(icon: Icons.error_outline_rounded,
                  colors: GlassPalette.red, size: 46),
              const SizedBox(height: 12),
              Text(t.tabCrashed,
                  style: TextStyle(
                      color: fg, fontSize: 17, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Text(t.tabCrashedBody,
                  style: TextStyle(
                      color: Skin.secondary(dark),
                      fontSize: 13.5,
                      height: 1.4,
                      fontWeight: FontWeight.w500)),
              const SizedBox(height: 14),
              Pressable(
                semanticLabel: t.reload,
                onTap: () => _recreateTab(tab),
                child: Container(
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(22),
                    color: Skin.neon ? Skin.neonCyan : s.accent,
                  ),
                  child: Text(t.reload,
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w800)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---- Find in page ----

  void _startFind() {
    setState(() {
      _finding = true;
      _findActive = 0;
      _findTotal = 0;
    });
    _find.clear();
    _expand();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _findFocus.requestFocus();
    });
  }

  void _closeFind() {
    if (!_finding) return;
    final tab = _tab;
    if (tab != null) WebBridge.clearFind(tab.id);
    _findFocus.unfocus();
    setState(() => _finding = false);
  }

  // ---- Build ----

  static const _barFull = 58.0; // 6 + 44 + 8

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final tab = _tab;
    final mq = MediaQuery.of(context);
    final top = mq.padding.top;
    final blank = tab == null || tab.isBlank;
    // Perf: built once per screen build, not on every frame of the dock
    // spring (the AnimatedBuilder below only re-lays them out).
    final wallpaper = RepaintBoundary(child: Wallpaper(s: s));
    final Widget page = tab == null
        ? const SizedBox.shrink()
        : blank
            ? HomePage(
                key: ValueKey('home-${tab.id}'),
                settings: s,
                tab: tab,
                searchKey: _homeSearchKey,
                topInset: top + _barFull,
                onOpen: _navigate,
                onPrivacy: _privacySheet,
                onMoved: () {
                  if (mounted) setState(() {});
                })
            : tab.crashed
                // Feature 1: this tab's WebView died — an in-tab glass error
                // card; every other tab and the app keep running.
                ? _crashCard(dark, tab)
                : RepaintBoundary(
                    child: WebSurface(
                        key: ValueKey('surface-${tab.id}-${tab.gen}'),
                        tab: tab));
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: dark
          ? SystemUiOverlayStyle.light.copyWith(
              statusBarColor: Colors.transparent,
              systemNavigationBarColor: Colors.transparent)
          : SystemUiOverlayStyle.dark.copyWith(
              statusBarColor: Colors.transparent,
              systemNavigationBarColor: Colors.transparent),
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _handleBack();
        },
        child: Scaffold(
          resizeToAvoidBottomInset: false,
          body: GlassScope(
            child: AnimatedBuilder(
              animation: Listenable.merge([_collapse, _hero]),
              builder: (context, _) {
                final below = _pageBelow(tab);
                final c = (_editing || _finding || blank || below)
                    ? 0.0
                    : _collapse.value.clamp(0.0, 1.0);
                // Feature 10: with the address bar at the bottom, "page below
                // bar" shortens the page from the bottom edge instead.
                final bottomBar = s.addressBarBottom && !blank && !_fullscreen;
                final pageTop = below && !bottomBar ? top + _barFull : 0.0;
                final pageBottom =
                    below && bottomBar ? _barFull + mq.padding.bottom : 0.0;
                // The page keeps one height and slides under the bar as it
                // collapses (no WebView resize per frame).
                // Edge to edge: the page runs under the status bar and the
                // floating glass bar (no opaque strip behind the buttons).
                final pageH = mq.size.height -
                    (_editing || _finding ? 0 : mq.viewInsets.bottom);
                return Stack(
                  // Expand: a non-positioned empty child (no suggestions)
                  // must never shrink the whole screen.
                  fit: StackFit.expand,
                  children: [
                    Positioned.fill(child: wallpaper),
                    if (blank)
                      Positioned.fill(child: page)
                    else
                      Positioned(
                        left: 0,
                        right: 0,
                        top: pageTop,
                        height: pageH - pageTop - pageBottom < 0
                            ? 0
                            : pageH - pageTop - pageBottom,
                        child: page,
                      ),
                    if (!blank && !_fullscreen)
                      Positioned(
                        left: 0,
                        right: 0,
                        top: 0,
                        height: top + 8,
                        child: IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Colors.black
                                      .withValues(alpha: dark ? 0.28 : 0.12),
                                  Colors.transparent,
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (_editing)
                      Positioned.fill(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => _addressFocus.unfocus(),
                          child: ColoredBox(
                              color: Colors.black
                                  .withValues(alpha: dark ? 0.35 : 0.12)),
                        ),
                      ),
                    if (_editing && s.suggestions)
                      _suggestions(dark, top + _barFull),
                    if (!_fullscreen)
                      Positioned(
                        left: 0,
                        right: 0,
                        // Feature 10: the bar docks at the bottom when the
                        // setting is on; while editing it rides above the
                        // keyboard (no overlap).
                        top: bottomBar && !_finding ? null : 0,
                        bottom: bottomBar && !_finding
                            ? (_editing
                                ? mq.viewInsets.bottom
                                : mq.padding.bottom)
                            : null,
                        child: _finding
                            ? _findBar(dark)
                            : _topBar(dark, tab, top, c, blank),
                      ),
                    if (blank && !_fullscreen && !_finding) _heroPill(dark, tab),
                    if (_pwSuggest != null &&
                        _pwSuggest!.tabId == tab?.id &&
                        !blank &&
                        !_fullscreen &&
                        !_editing &&
                        !_finding)
                      _pwChip(dark, top + _barFull),
                    if (_trOffer != null &&
                        _trOffer!.tabId == tab?.id &&
                        !blank &&
                        !_fullscreen &&
                        !_editing &&
                        !_finding)
                      _trChip(
                          dark,
                          top +
                              _barFull +
                              (_pwSuggest != null && _pwSuggest!.tabId == tab.id
                                  ? 50
                                  : 0)),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  double get _keyboard => MediaQuery.viewInsetsOf(context).bottom;

  /// The home page's search box, flying between the page and the bar.
  Widget _heroPill(bool dark, BrowserTab? tab) {
    final from = rectOf(_homeSearchKey);
    final to = rectOf(_slotKey);
    if (from == null || to == null) {
      if (!_heroPending) {
        _heroPending = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _heroPending = false;
          if (mounted) setState(() {});
        });
      }
      // Keep the field mounted so focus always has its TextField.
      return Positioned(
          left: 0,
          top: 0,
          width: 200,
          height: 44,
          child: Offstage(child: _pill(dark, tab, 0)));
    }
    final v = _hero.value;
    final r = Rect.lerp(from, to, v)!;
    return Positioned.fromRect(
      rect: r,
      child: _pill(dark, tab, 0, onHome: !_editing && v < 0.5),
    );
  }

  Widget _topBar(
      bool dark, BrowserTab? tab, double top, double c, bool blank) {
    final t = s.t;
    final rowH = ui.lerpDouble(44, 30, c)!;
    return Padding(
      padding: EdgeInsets.fromLTRB(
          12, top + ui.lerpDouble(6, 4, c)!, 12, ui.lerpDouble(8, 6, c)!),
      child: LayoutBuilder(builder: (context, box) {
        if (box.maxWidth < 240) return SizedBox(height: rowH);
        const side = 52.0; // 44 button + 8 gap
        final sideW = _editing ? 0.0 : side * (1 - c);
        final full = box.maxWidth - (_editing ? 0 : 3 * side);
        final compact = (box.maxWidth * 0.56).clamp(150.0, 230.0);
        final pillW = ui.lerpDouble(full, compact, c)!;
        Widget bar = SizedBox(
          height: rowH,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _sideSlot(
                width: sideW,
                progress: c,
                alignment: AlignmentDirectional.centerStart,
                child: GlassCircleButton(
                  icon: Icons.home_rounded,
                  size: 44,
                  iconSize: 23,
                  dark: dark,
                  intensity: s.glass,
                  tooltip: t.home,
                  onTap: _goHome,
                ),
              ),
              SizedBox(
                key: _slotKey,
                width: pillW,
                height: rowH,
                child: blank ? null : _pill(dark, tab, c),
              ),
              _sideSlot(
                width: sideW,
                progress: c,
                alignment: AlignmentDirectional.centerEnd,
                child: _tabsButton(dark),
              ),
              _sideSlot(
                width: sideW,
                progress: c,
                alignment: AlignmentDirectional.centerEnd,
                child: GlassCircleButton(
                  key: _menuKey,
                  icon: Icons.more_horiz_rounded,
                  size: 44,
                  iconSize: 23,
                  dark: dark,
                  intensity: s.glass,
                  tooltip: t.more,
                  onTap: _openMenu,
                ),
              ),
            ],
          ),
        );
        // Feature 11: horizontal swipe on the bar switches to the
        // previous / next tab, swipe down reloads. Only when the address
        // field is NOT focused, so text editing is never affected (the
        // field's own gestures win while editing).
        if (!_editing && !blank) {
          bar = GestureDetector(
            behavior: HitTestBehavior.translucent,
            onHorizontalDragEnd: (d) => _barSwipeTab(d.primaryVelocity ?? 0),
            onVerticalDragEnd: (d) {
              final dy = d.velocity.pixelsPerSecond.dy;
              if (dy > 500 &&
                  dy.abs() >
                      (d.velocity.pixelsPerSecond.dx.abs() * 1.2)) {
                final t2 = _tab;
                if (t2 != null && !t2.isBlank) WebBridge.reload(t2.id);
              }
            },
            child: bar,
          );
        }
        return bar;
      }),
    );
  }

  /// Feature 11a: a quick horizontal fling on the bar moves to the
  /// previous / next tab (RTL aware).
  void _barSwipeTab(double velocity) {
    if (velocity.abs() < 250 || browser.tabs.length < 2) return;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final forward = rtl ? velocity < 0 : velocity > 0;
    final i = browser.tabs.indexWhere((t) => t.id == browser.currentId);
    if (i < 0) return;
    final next = forward ? i + 1 : i - 1;
    if (next < 0 || next >= browser.tabs.length) return;
    browser.select(browser.tabs[next].id);
  }

  Widget _sideSlot(
      {required double width,
      required double progress,
      required AlignmentDirectional alignment,
      required Widget child}) {
    if (width <= 0.5) return const SizedBox.shrink();
    return SizedBox(
      width: width,
      height: 44,
      child: OverflowBox(
        minWidth: 0,
        maxWidth: 52,
        maxHeight: 44,
        alignment: alignment,
        child: Opacity(
          opacity: (1 - progress * 1.6).clamp(0.0, 1.0),
          child: Transform.scale(
            scale: 1 - 0.35 * progress,
            child: Padding(
              padding: EdgeInsetsDirectional.only(
                  start: alignment == AlignmentDirectional.centerEnd ? 8 : 0,
                  end: alignment == AlignmentDirectional.centerStart ? 8 : 0),
              child: child,
            ),
          ),
        ),
      ),
    );
  }

  Widget _tabsButton(bool dark) {
    final count = browser.tabs.length;
    final fg = Skin.chromeIcon(dark);
    final priv = _tab?.incognito ?? false;
    return Pressable(
      key: _tabsKey,
      onTap: _openTabs,
      onLongPress: () =>
          showGlassMenu(context, s, anchor: rectOf(_tabsKey), items: [
        GlassMenuItem(
            icon: Icons.add_rounded, label: s.t.newTab, onTap: _newTab),
        GlassMenuItem(
            icon: Icons.visibility_off_rounded,
            label: s.t.newPrivateTab,
            onTap: () => _newTab(incognito: true)),
        if (_tab != null)
          GlassMenuItem(
              icon: Icons.close_rounded,
              label: s.t.closeTab,
              destructive: true,
              dividerBefore: true,
              onTap: () => browser.closeTab(_tab!.id)),
      ]),
      semanticLabel: s.t.tabs,
      child: SizedBox(
        width: 44,
        height: 44,
        child: GlassChrome(
          dark: dark,
          intensity: s.glass,
          radius: 22,
          fill: priv ? const Color(0xFF2A1F4D).withValues(alpha: 0.72) : null,
          child: Center(
            child: Container(
              width: 21,
              height: 21,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: priv ? Colors.white : fg, width: 1.8),
              ),
              child: Text(count > 99 ? '∞' : s.t.n(count),
                  style: TextStyle(
                      color: priv ? Colors.white : fg,
                      fontSize: count > 9 ? 10 : 12,
                      height: 1.1,
                      fontWeight: FontWeight.w800)),
            ),
          ),
        ),
      ),
    );
  }

  Widget _pill(bool dark, BrowserTab? tab, double c, {bool onHome = false}) {
    final t = s.t;
    final grey = Skin.secondary(dark);
    final fg = Skin.fg(dark);
    final blank = tab == null || tab.isBlank;
    final url = tab?.url ?? '';
    final tabId = tab?.id ?? -1;
    final secure = tab?.secure ?? false;
    final loading = !blank && tab.loading;
    final progress = tab == null ? 1.0 : tab.progress / 100.0;
    final priv = tab?.incognito ?? false;

    Widget leading() {
      final IconData icon;
      final Color color;
      if (blank || _editing) {
        icon = priv ? Icons.visibility_off_rounded : Icons.search_rounded;
        color = grey;
      } else if (secure) {
        icon = Icons.lock_rounded;
        color = grey;
      } else {
        icon = Icons.lock_open_rounded;
        color = const Color(0xFFFF9F0A);
      }
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: blank || _editing ? null : _siteSheet,
        child: Padding(
          padding: const EdgeInsetsDirectional.only(end: 8),
          child: Icon(icon, size: ui.lerpDouble(20, 15, c), color: color),
        ),
      );
    }

    final field = TextField(
      key: _fieldKey,
      controller: _address,
      focusNode: _addressFocus,
      keyboardType: TextInputType.url,
      textInputAction: TextInputAction.go,
      autocorrect: false,
      enableSuggestions: false,
      textDirection: _address.text.isEmpty ? null : TextDirection.ltr,
      style: TextStyle(color: fg, fontSize: 16),
      cursorColor: s.accent,
      decoration: InputDecoration(
        hintText: t.searchOrUrl,
        hintStyle: TextStyle(color: grey, fontSize: 16),
        border: InputBorder.none,
        isDense: true,
        contentPadding: EdgeInsets.zero,
      ),
      onChanged: (_) {
        setState(() {});
        _scheduleWarm();
      },
      onSubmitted: _submit,
    );

    Widget content;
    if (_editing) {
      content = Row(
        children: [
          leading(),
          Expanded(child: field),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: _address,
            builder: (context, v, _) => v.text.isEmpty
                ? const SizedBox.shrink()
                : GestureDetector(
                    onTap: () {
                      _address.clear();
                      setState(() {});
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: Icon(Icons.cancel_rounded, size: 18, color: grey),
                    ),
                  ),
          ),
        ],
      );
    } else {
      final label = blank
          ? t.searchOrUrl
          : (displayHost(url).isEmpty ? url : displayHost(url));
      content = Row(
        children: [
          leading(),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                if (c > 0.5) {
                  _expand();
                } else {
                  _addressFocus.requestFocus();
                }
              },
              child: Align(
                alignment:
                    blank ? AlignmentDirectional.centerStart : Alignment.center,
                child: Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textDirection: blank ? null : TextDirection.ltr,
                    style: TextStyle(
                        color: blank ? grey : fg,
                        fontSize: ui.lerpDouble(16, 13.5, c),
                        fontWeight: blank ? FontWeight.w400 : FontWeight.w600)),
              ),
            ),
          ),
          if (!blank && c < 0.5)
            Opacity(
              opacity: (1 - c * 2).clamp(0.0, 1.0),
              child: GestureDetector(
                onTap: () =>
                    loading ? WebBridge.stop(tabId) : WebBridge.reload(tabId),
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Icon(
                      loading ? Icons.close_rounded : Icons.refresh_rounded,
                      size: 20,
                      color: grey),
                ),
              ),
            ),
        ],
      );
      // The field stays mounted so the focus node always has it.
      content = Stack(
        children: [
          Positioned.fill(child: content),
          Offstage(child: field),
        ],
      );
    }

    return LayoutBuilder(builder: (context, box) {
      final h = box.maxHeight.isFinite ? box.maxHeight : 44.0;
      final radius = h / 2;
      return Stack(
        children: [
          Positioned.fill(
            child: GlassChrome(
              dark: dark,
              intensity: s.glass,
              radius: radius,
              fill: priv
                  ? const Color(0xFF2A1F4D).withValues(alpha: 0.60)
                  : (onHome ? Skin.popupFill(dark) : null),
              child: const SizedBox.expand(),
            ),
          ),
          if (!blank)
            Positioned.fill(
              child: LoadFill(
                  progress: progress, loading: loading, radius: radius),
            ),
          Positioned.fill(
            child: Padding(
              padding: EdgeInsetsDirectional.only(
                  start: ui.lerpDouble(onHome ? 18 : 14, 12, c)!,
                  end: ui.lerpDouble(8, 12, c)!),
              child: content,
            ),
          ),
        ],
      );
    });
  }

  Widget _findBar(bool dark) {
    final t = s.t;
    final grey = Skin.secondary(dark);
    final tab = _tab;
    return Padding(
      padding:
          EdgeInsets.fromLTRB(12, MediaQuery.paddingOf(context).top + 6, 12, 8),
      child: Row(
        children: [
          Expanded(
            child: SizedBox(
              height: 44,
              child: GlassChrome(
                dark: dark,
                intensity: s.glass,
                padding: const EdgeInsetsDirectional.only(start: 14, end: 12),
                child: Row(
                  children: [
                    Icon(Icons.find_in_page_rounded, size: 21, color: grey),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _find,
                        focusNode: _findFocus,
                        textInputAction: TextInputAction.search,
                        style: TextStyle(color: Skin.fg(dark), fontSize: 16),
                        cursorColor: s.accent,
                        decoration: InputDecoration(
                          hintText: t.findHint,
                          hintStyle: TextStyle(color: grey, fontSize: 16),
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: EdgeInsets.zero,
                        ),
                        onChanged: (q) {
                          if (tab != null) WebBridge.find(tab.id, q);
                          if (q.isEmpty) {
                            setState(() {
                              _findActive = 0;
                              _findTotal = 0;
                            });
                          }
                        },
                        onSubmitted: (_) {
                          if (tab != null) WebBridge.findNext(tab.id, true);
                          _findFocus.requestFocus();
                        },
                      ),
                    ),
                    if (_find.text.isNotEmpty)
                      Text(t.matches(_findActive, _findTotal),
                          style: TextStyle(
                              color: grey,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          GlassCircleButton(
            icon: Icons.keyboard_arrow_up_rounded,
            size: 44,
            dark: dark,
            intensity: s.glass,
            onTap: tab == null ? null : () => WebBridge.findNext(tab.id, false),
          ),
          const SizedBox(width: 6),
          GlassCircleButton(
            icon: Icons.keyboard_arrow_down_rounded,
            size: 44,
            dark: dark,
            intensity: s.glass,
            onTap: tab == null ? null : () => WebBridge.findNext(tab.id, true),
          ),
          const SizedBox(width: 6),
          GlassCircleButton(
            icon: Icons.close_rounded,
            size: 44,
            dark: dark,
            intensity: s.glass,
            tooltip: t.done,
            onTap: _closeFind,
          ),
        ],
      ),
    );
  }

  /// Speed: while typing, warm DNS / preconnect the top local suggestion
  /// (and prefetch it when the typed text is the start of its host).
  /// Never in private tabs.
  void _scheduleWarm() {
    _warmTimer?.cancel();
    final tab = _tab;
    if (!s.speedMode || tab == null || tab.incognito) return;
    final q = _address.text.trim().toLowerCase();
    if (q.length < 2) return;
    _warmTimer = Timer(const Duration(milliseconds: 280), () {
      PageEntry? top;
      for (final e in [...browser.bookmarks, ...browser.history]) {
        if (e.url.toLowerCase().contains(q) ||
            e.title.toLowerCase().contains(q)) {
          top = e;
          break;
        }
      }
      if (top == null) {
        final url = resolveInput(q, s.engine);
        if (url.startsWith('https://') && !url.contains(' ') &&
            q.contains('.')) {
          WebBridge.warm(url);
        }
        return;
      }
      final host = displayHost(top.url).toLowerCase();
      final strong = q.length >= 3 &&
          (host.startsWith(q) || host.startsWith('www.$q'));
      WebBridge.warm(top.url, prefetch: strong);
    });
  }

  /// Local suggestions (history + bookmarks), never sent anywhere.
  Widget _suggestions(bool dark, double top) {
    final t = s.t;
    final q = _address.text.trim().toLowerCase();
    final seen = <String>{};
    final items = <(PageEntry, bool)>[];
    void addFrom(List<PageEntry> list, bool bookmark) {
      for (final e in list) {
        if (items.length >= 6) return;
        if (seen.contains(e.url)) continue;
        final hit = q.isEmpty ||
            e.url.toLowerCase().contains(q) ||
            e.title.toLowerCase().contains(q);
        if (!hit) continue;
        seen.add(e.url);
        items.add((e, bookmark));
      }
    }

    addFrom(browser.bookmarks, true);
    addFrom(browser.history, false);
    final searchRow = q.isNotEmpty;
    if (items.isEmpty && !searchRow) return const SizedBox.shrink();
    final fg = Skin.fg(dark);
    final grey = Skin.secondary(dark);
    Widget row(IconData icon, List<Color> colors, String title, String sub,
        VoidCallback onTap) {
      return InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: Row(
            children: [
              GlassIcon(icon: icon, colors: colors, size: 30),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textDirection: textDirOf(title),
                        style: TextStyle(
                            color: fg,
                            fontSize: 15,
                            fontWeight: FontWeight.w600)),
                    if (sub.isNotEmpty)
                      Text(sub,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textDirection: TextDirection.ltr,
                          style: TextStyle(color: grey, fontSize: 12.5)),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    final room = MediaQuery.sizeOf(context).height -
        top -
        (_keyboard > 0 ? _keyboard : MediaQuery.paddingOf(context).bottom) -
        16;
    return Positioned(
      left: 12,
      right: 12,
      top: top,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: room.clamp(80.0, 520.0)),
        child: GlassChrome(
          dark: dark,
          radius: 24,
          sigma: GlassChrome.popupSigma,
          fill: Skin.popupFill(dark),
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Material(
            type: MaterialType.transparency,
            child: ListView(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              physics: const ClampingScrollPhysics(),
              children: [
                if (searchRow)
                  row(
                      Icons.search_rounded,
                      GlassPalette.blue,
                      _address.text.trim(),
                      t.searchWith(s.engine.name),
                      () => _submit(_address.text)),
                for (final (e, bm) in items)
                  row(
                      bm ? Icons.bookmark_rounded : Icons.history_rounded,
                      bm ? GlassPalette.amber : GlassPalette.slate,
                      e.title.isEmpty ? displayHost(e.url) : e.title,
                      e.url, () {
                    _addressFocus.unfocus();
                    _navigate(e.url);
                  }),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Page progress inside the address pill: a soft green fill that grows from
// the start edge (RTL aware), never runs backwards, and fades out when the
// page has loaded.
// ---------------------------------------------------------------------------

class LoadFill extends StatefulWidget {
  final double progress;
  final bool loading;
  final double radius;
  const LoadFill(
      {super.key,
      required this.progress,
      required this.loading,
      required this.radius});
  @override
  State<LoadFill> createState() => _LoadFillState();
}

class _LoadFillState extends State<LoadFill> with TickerProviderStateMixin {
  static const _color = Color(0x4034C759); // #34C759 at 25%
  late final AnimationController _w = AnimationController(
      vsync: this, value: widget.loading ? widget.progress : 0);
  late final AnimationController _o =
      AnimationController(vsync: this, value: widget.loading ? 1 : 0);

  @override
  void didUpdateWidget(LoadFill old) {
    super.didUpdateWidget(old);
    if (widget.loading) {
      if (!old.loading || _o.value < 0.05) {
        _w.value = 0;
      }
      _o.animateTo(1,
          duration: const Duration(milliseconds: 160), curve: Curves.easeOut);
      final target = widget.progress.clamp(0.04, 1.0);
      if (target > _w.value) {
        _w.animateTo(target,
            duration: const Duration(milliseconds: 380),
            curve: Curves.easeOutCubic);
      }
    } else if (old.loading) {
      _w.animateTo(1,
          duration: const Duration(milliseconds: 260), curve: Curves.easeOut);
      _o.animateTo(0,
          duration: const Duration(milliseconds: 700),
          curve: const Interval(0.35, 1, curve: Curves.easeOut));
    }
  }

  @override
  void dispose() {
    _w.dispose();
    _o.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: Listenable.merge([_w, _o]),
        builder: (context, _) {
          if (_o.value <= 0.001) return const SizedBox.shrink();
          return Opacity(
            opacity: _o.value.clamp(0.0, 1.0),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(widget.radius),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: FractionallySizedBox(
                  widthFactor: _w.value.clamp(0.0, 1.0),
                  heightFactor: 1,
                  child: const DecoratedBox(
                    decoration: BoxDecoration(color: _color),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Saved logins offered for one page of one tab (usernames and ids only).
class _PwSuggestion {
  final int tabId;
  final String site;
  final List<Object?> accounts;
  const _PwSuggestion(this.tabId, this.site, this.accounts);
}

/// A pending "Translate this page?" offer (page language [lang]).
class _TrOffer {
  final int tabId;
  final String lang;
  final String url;
  const _TrOffer(this.tabId, this.lang, this.url);
}

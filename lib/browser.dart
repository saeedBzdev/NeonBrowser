part of 'main.dart';

// ---------------------------------------------------------------------------
// Browser screen: the live page (or the start page) under one floating
// liquid-glass dock — the same dock as Neon Message's home (GlassChrome
// pill, height 48, search icon + field + clear, next to a 48 glass circle
// button) with a menu button on the other side. Scrolling the page down
// collapses the dock to a small pill with just the domain (Safari, iOS 26);
// scrolling up or tapping it springs it back.
// ---------------------------------------------------------------------------

class BrowserScreen extends StatefulWidget {
  final AppSettings settings;
  const BrowserScreen({super.key, required this.settings});
  @override
  State<BrowserScreen> createState() => _BrowserScreenState();
}

class _BrowserScreenState extends State<BrowserScreen>
    with SingleTickerProviderStateMixin {
  AppSettings get s => widget.settings;

  final _address = TextEditingController();
  final _addressFocus = FocusNode();
  final _find = TextEditingController();
  final _findFocus = FocusNode();
  final _menuKey = GlobalKey();
  final _fieldKey = GlobalKey();
  final _tabsKey = GlobalKey();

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
  }

  @override
  void dispose() {
    _events?.cancel();
    browser.removeListener(_onBrowser);
    _addressFocus.removeListener(_onFocus);
    _address.dispose();
    _addressFocus.dispose();
    _find.dispose();
    _findFocus.dispose();
    _collapse.dispose();
    super.dispose();
  }

  BrowserTab? get _tab => browser.current;

  void _onBrowser() {
    if (mounted) setState(() {});
  }

  void _onFocus() {
    final focused = _addressFocus.hasFocus;
    if (focused == _editing) return;
    setState(() => _editing = focused);
    if (focused) {
      _expand();
      final url = _tab?.url ?? '';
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

  void _expand() => _animateDock(0);
  void _collapseDock() {
    if (_editing || _finding) return;
    _animateDock(1);
  }

  void _onScroll(double y, double dy) {
    if (_editing || _finding) return;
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
      case 'fullscreen':
        setState(() => _fullscreen = e['on'] == true);
      case 'openUrl':
        _openIncoming(e['url'] as String? ?? '');
    }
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
    if (tab.isBlank) {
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
    showGlassMenu(context, s, anchor: rectOf(_menuKey), items: [
      if (page && tab.canBack)
        GlassMenuItem(
            icon: Icons.arrow_back_rounded,
            label: t.back,
            onTap: () => WebBridge.goBack(tab.id)),
      if (page && tab.canForward)
        GlassMenuItem(
            icon: Icons.arrow_forward_rounded,
            label: t.forward,
            onTap: () => WebBridge.goForward(tab.id)),
      GlassMenuItem(
          icon: Icons.add_rounded,
          label: t.newTab,
          dividerBefore: page && (tab.canBack || tab.canForward),
          onTap: _newTab),
      GlassMenuItem(
          icon: Icons.visibility_off_rounded,
          label: t.newPrivateTab,
          onTap: () => _newTab(incognito: true)),
      if (page) ...[
        GlassMenuItem(
            icon: bookmarked
                ? Icons.bookmark_remove_rounded
                : Icons.bookmark_add_rounded,
            label: bookmarked ? t.removeBookmark : t.addBookmark,
            dividerBefore: true,
            onTap: () {
              browser.toggleBookmark(tab.url, tab.title);
              _toast(context, bookmarked ? t.bookmarkRemoved : t.bookmarkAdded);
            }),
        GlassMenuItem(
            icon: Icons.find_in_page_rounded,
            label: t.findInPage,
            onTap: _startFind),
        GlassMenuItem(
            icon: Icons.chrome_reader_mode_rounded,
            label: t.readerMode,
            onTap: () => _openReader(tab)),
        GlassMenuItem(
            icon: Icons.desktop_windows_rounded,
            label: t.desktopSite,
            checked: tab.desktop,
            onTap: () {
              tab.desktop = !tab.desktop;
              WebBridge.setDesktop(tab.id, tab.desktop);
              browser.persistNow();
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
          icon: Icons.bookmarks_rounded,
          label: t.bookmarks,
          dividerBefore: true,
          onTap: () => _openList('bookmarks')),
      GlassMenuItem(
          icon: Icons.history_rounded,
          label: t.history,
          onTap: () => _openList('history')),
      GlassMenuItem(
          icon: Icons.download_rounded,
          label: t.downloads,
          onTap: () =>
              pushPage<void>(context, (_) => DownloadsPage(settings: s))),
      GlassMenuItem(
          icon: Icons.local_fire_department_rounded,
          label: t.fire,
          destructive: true,
          dividerBefore: true,
          onTap: _fire),
      GlassMenuItem(
          icon: Icons.settings_rounded,
          label: t.settings,
          onTap: () =>
              pushPage<void>(context, (_) => SettingsPage(settings: s))),
    ]);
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
              ],
            ),
          );
        },
      );
    });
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

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final tab = _tab;
    final top = MediaQuery.paddingOf(context).top;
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
            child: Stack(
              children: [
                Positioned.fill(child: Wallpaper(s: s)),
                Positioned.fill(
                  top: top,
                  // A web form field gets the space above the keyboard (the
                  // address and find bars float over the page instead).
                  bottom: _editing || _finding ? 0 : _keyboard,
                  child: tab == null
                      ? const SizedBox.shrink()
                      : tab.isBlank
                          ? StartPage(
                              key: ValueKey('start-${tab.id}'),
                              settings: s,
                              tab: tab,
                              onOpen: _navigate)
                          : WebSurface(
                              key: ValueKey('surface-${tab.id}'), tab: tab),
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
                if (_editing && s.suggestions) _suggestions(dark),
                if (!_fullscreen)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: _finding ? _findBar(dark) : _dock(dark),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  double get _keyboard => MediaQuery.viewInsetsOf(context).bottom;

  Widget _dock(bool dark) {
    final t = s.t;
    final tab = _tab;
    final bottomSafe = MediaQuery.paddingOf(context).bottom;
    return AnimatedBuilder(
      animation: _collapse,
      builder: (context, _) {
        final c = _editing ? 0.0 : _collapse.value.clamp(0.0, 1.0);
        final kb = _keyboard;
        final bottom = (kb > 0 ? kb : bottomSafe) + ui.lerpDouble(10, 4, c)!;
        return Padding(
          padding: EdgeInsets.fromLTRB(14, 6, 14, bottom),
          child: LayoutBuilder(builder: (context, box) {
            const side = 58.0; // 48 button + 10 gap
            final sideW = _editing ? 0.0 : side * (1 - c);
            final full = box.maxWidth - (_editing ? 0 : 2 * side);
            final compact = (box.maxWidth * 0.56).clamp(150.0, 230.0);
            final pillW = ui.lerpDouble(full, compact, c)!;
            final pillH = ui.lerpDouble(48, 34, c)!;
            return SizedBox(
              height: 48,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  _sideSlot(
                    width: sideW,
                    progress: c,
                    alignment: AlignmentDirectional.centerStart,
                    child: GlassCircleButton(
                      key: _menuKey,
                      icon: Icons.more_horiz_rounded,
                      size: 48,
                      iconSize: 24,
                      dark: dark,
                      intensity: s.glass,
                      tooltip: t.more,
                      onTap: _openMenu,
                    ),
                  ),
                  SizedBox(
                    width: pillW,
                    height: pillH,
                    child: _pill(dark, tab, c),
                  ),
                  _sideSlot(
                    width: sideW,
                    progress: c,
                    alignment: AlignmentDirectional.centerEnd,
                    child: _tabsButton(dark),
                  ),
                ],
              ),
            );
          }),
        );
      },
    );
  }

  Widget _sideSlot(
      {required double width,
      required double progress,
      required AlignmentDirectional alignment,
      required Widget child}) {
    if (width <= 0.5) return const SizedBox.shrink();
    return SizedBox(
      width: width,
      height: 48,
      child: OverflowBox(
        minWidth: 0,
        maxWidth: 58,
        alignment: alignment,
        child: Opacity(
          opacity: (1 - progress * 1.6).clamp(0.0, 1.0),
          child: Transform.scale(
            scale: 1 - 0.35 * progress,
            child: Padding(
              padding: EdgeInsetsDirectional.only(
                  start: alignment == AlignmentDirectional.centerEnd ? 10 : 0,
                  end: alignment == AlignmentDirectional.centerStart ? 10 : 0),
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
        width: 48,
        height: 48,
        child: GlassChrome(
          dark: dark,
          intensity: s.glass,
          radius: 24,
          fill: priv ? const Color(0xFF2A1F4D).withValues(alpha: 0.72) : null,
          child: Center(
            child: Container(
              width: 22,
              height: 22,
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

  Widget _pill(bool dark, BrowserTab? tab, double c) {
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
    final radius = ui.lerpDouble(24, 17, c)!;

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
          child: Icon(icon, size: ui.lerpDouble(21, 15, c), color: color),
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
      onChanged: (_) => setState(() {}),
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
    }

    // Field directly mounted (not behind a label) whenever we edit, so the
    // focus node always has its TextField.
    if (!_editing) {
      content = Stack(
        children: [
          Positioned.fill(child: content),
          Offstage(child: field),
        ],
      );
    }

    return Stack(
      children: [
        Positioned.fill(
          child: GlassChrome(
            dark: dark,
            intensity: s.glass,
            radius: radius,
            fill: priv ? const Color(0xFF2A1F4D).withValues(alpha: 0.60) : null,
            padding: EdgeInsetsDirectional.only(
                start: ui.lerpDouble(14, 12, c)!,
                end: ui.lerpDouble(8, 12, c)!),
            child: content,
          ),
        ),
        if (loading)
          Positioned(
            left: radius * 0.6,
            right: radius * 0.6,
            bottom: 1.5,
            height: 2.5,
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: FractionallySizedBox(
                widthFactor: progress.clamp(0.05, 1.0),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(2),
                    gradient: LinearGradient(
                        colors: Skin.neon
                            ? const [Skin.neonCyan, Skin.neonMagenta]
                            : [s.accent, s.accent.withValues(alpha: 0.7)]),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _findBar(bool dark) {
    final t = s.t;
    final grey = Skin.secondary(dark);
    final tab = _tab;
    final bottom =
        (_keyboard > 0 ? _keyboard : MediaQuery.paddingOf(context).bottom) + 10;
    return Padding(
      padding: EdgeInsets.fromLTRB(14, 6, 14, bottom),
      child: Row(
        children: [
          Expanded(
            child: SizedBox(
              height: 48,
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

  /// Local suggestions (history + bookmarks), never sent anywhere.
  Widget _suggestions(bool dark) {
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
    final bottom =
        (_keyboard > 0 ? _keyboard : MediaQuery.paddingOf(context).bottom) + 68;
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

    return Positioned(
      left: 14,
      right: 14,
      bottom: bottom,
      child: ConstrainedBox(
        constraints:
            BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.45),
        child: GlassChrome(
          dark: dark,
          radius: 24,
          sigma: GlassChrome.maxSigma,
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
// Start page (blank tab): privacy report + favorites over the wallpaper.
// ---------------------------------------------------------------------------

class StartPage extends StatelessWidget {
  final AppSettings settings;
  final BrowserTab tab;
  final ValueChanged<String> onOpen;
  const StartPage(
      {super.key,
      required this.settings,
      required this.tab,
      required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final s = settings;
    final t = s.t;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final fg = Skin.fg(dark);
    final grey = Skin.secondary(dark);
    final favs = browser.bookmarks.take(8).toList();
    return ListView(
      padding: EdgeInsets.fromLTRB(
          18, 28, 18, 120 + MediaQuery.paddingOf(context).bottom),
      children: [
        Center(
          child: GlassIcon(
            icon: tab.incognito
                ? Icons.visibility_off_rounded
                : Icons.public_rounded,
            colors: tab.incognito
                ? GlassPalette.violet
                : [s.accent, const Color(0xFFBF5AF2)],
            size: 74,
          ),
        ),
        const SizedBox(height: 14),
        Text(tab.incognito ? t.privateTab : t.appName,
            textAlign: TextAlign.center,
            style: TextStyle(
                color: fg, fontSize: 26, fontWeight: FontWeight.w800)),
        const SizedBox(height: 2),
        Text(t.tagline,
            textAlign: TextAlign.center,
            style: TextStyle(
                color: grey, fontSize: 14, fontWeight: FontWeight.w600)),
        const SizedBox(height: 22),
        if (tab.incognito) ...[
          Glass(
            dark: dark,
            radius: 22,
            padding: const EdgeInsets.all(16),
            child: Text(
                browser.privateSupported
                    ? t.privateIntro
                    : '${t.privateIntro}\n\n${t.privateLimited}',
                style: TextStyle(color: fg, fontSize: 14, height: 1.6)),
          ),
          const SizedBox(height: 16),
        ],
        Glass(
          dark: dark,
          radius: 22,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  GlassIcon(
                      icon: Icons.shield_rounded,
                      colors: GlassPalette.indigo,
                      size: 30),
                  const SizedBox(width: 10),
                  Text(t.privacyReport,
                      style: TextStyle(
                          color: fg,
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700)),
                ],
              ),
              const SizedBox(height: 12),
              Text(t.n(browser.totalBlocked),
                  style: TextStyle(
                      color: Skin.neon ? Skin.neonCyan : s.accent,
                      fontSize: 34,
                      fontWeight: FontWeight.w800)),
              Text('${t.trackersBlocked} · ${t.allTime}',
                  style: TextStyle(
                      color: grey, fontSize: 13, fontWeight: FontWeight.w600)),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _chip(t.httpsUpgraded, s.httpsOnly, dark),
                  _chip(t.blockTrackers, s.blockTrackers, dark),
                  _chip(t.noTelemetry, true, dark),
                  if (s.doh) _chip('DoH · Quad9', true, dark),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 6, bottom: 10),
          child: Text(t.favorites,
              style: TextStyle(
                  color: grey, fontSize: 13, fontWeight: FontWeight.w700)),
        ),
        if (favs.isEmpty)
          Glass(
            dark: dark,
            radius: 22,
            padding: const EdgeInsets.all(16),
            child: Text(t.noFavorites,
                style: TextStyle(color: grey, fontSize: 13.5, height: 1.5)),
          )
        else
          Wrap(
            spacing: 10,
            runSpacing: 14,
            alignment: WrapAlignment.start,
            children: [
              for (var i = 0; i < favs.length; i++)
                SizedBox(
                  width: (MediaQuery.sizeOf(context).width - 36 - 30) / 4,
                  child: Pressable(
                    onTap: () => onOpen(favs[i].url),
                    child: Column(
                      children: [
                        GlassIcon(
                          icon: Icons.language_rounded,
                          colors: _favColors[i % _favColors.length],
                          size: 54,
                        ),
                        const SizedBox(height: 6),
                        Text(
                            favs[i].title.isEmpty
                                ? displayHost(favs[i].url)
                                : favs[i].title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                                color: fg,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                ),
            ],
          ),
      ],
    );
  }

  static const _favColors = [
    GlassPalette.blue,
    GlassPalette.pink,
    GlassPalette.green,
    GlassPalette.orange,
    GlassPalette.violet,
    GlassPalette.teal,
    GlassPalette.red,
    GlassPalette.indigo,
  ];

  Widget _chip(String label, bool on, bool dark) {
    final c = on ? const Color(0xFF30D158) : Skin.secondary(dark);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        color: c.withValues(alpha: 0.14),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
              on
                  ? Icons.check_circle_rounded
                  : Icons.remove_circle_outline_rounded,
              size: 14,
              color: c),
          const SizedBox(width: 5),
          Text(label,
              style: TextStyle(
                  color: c, fontSize: 12, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

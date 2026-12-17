part of 'main.dart';

// ---------------------------------------------------------------------------
// Home page (blank tab): the "Neon Browser" wordmark, the search box (a
// placeholder here — the real pill is drawn by BrowserScreen so it can fly
// up into the top bar), shortcut tiles and a background picker.
// ---------------------------------------------------------------------------

class HomePage extends StatelessWidget {
  final AppSettings settings;
  final BrowserTab tab;
  final GlobalKey searchKey;
  final double topInset;
  final ValueChanged<String> onOpen;
  final VoidCallback onPrivacy;
  final VoidCallback onMoved;
  const HomePage(
      {super.key,
      required this.settings,
      required this.tab,
      required this.searchKey,
      required this.topInset,
      required this.onOpen,
      required this.onPrivacy,
      required this.onMoved});

  static const _maxShortcuts = 16;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([settings, browser]),
      builder: (context, _) => _build(context),
    );
  }

  Widget _build(BuildContext context) {
    final s = settings;
    final t = s.t;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final fg = Skin.fg(dark);
    final mq = MediaQuery.of(context);
    final width = mq.size.width;
    final cols = width > 560 ? 6 : 4;
    final tileW = ((width.clamp(0, 520) - 40 - (cols - 1) * 12) / cols)
        .floorToDouble();
    final list = s.shortcuts;
    final gap = (mq.size.height * 0.11).clamp(24.0, 120.0);
    return Stack(
      children: [
        NotificationListener<ScrollNotification>(
          onNotification: (_) {
            onMoved();
            return false;
          },
          child: SingleChildScrollView(
            physics: const ClampingScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
                20, topInset + 10, 20, mq.padding.bottom + 90),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Top-left on purpose (also in RTL layouts).
                    Align(
                      alignment: Alignment.centerLeft,
                      child: _PrivacyCard(
                          settings: s, dark: dark, onTap: onPrivacy),
                    ),
                    SizedBox(height: (gap - 52).clamp(14.0, 80.0)),
                    _Wordmark(dark: dark, accent: s.accent, private: tab.incognito),
                    if (tab.incognito) ...[
                      const SizedBox(height: 8),
                      Text(t.privateTab,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              color: Skin.secondary(dark),
                              fontSize: 14,
                              fontWeight: FontWeight.w700)),
                    ],
                    const SizedBox(height: 28),
                    SizedBox(key: searchKey, height: 52),
                    const SizedBox(height: 28),
                    Wrap(
                      spacing: 12,
                      runSpacing: 16,
                      alignment: WrapAlignment.center,
                      children: [
                        for (var i = 0; i < list.length; i++)
                          SizedBox(
                            width: tileW,
                            child: _tile(context, s, list[i], i, dark, fg),
                          ),
                        if (list.length < _maxShortcuts)
                          SizedBox(
                            width: tileW,
                            child: _addTile(context, s, dark, fg),
                          ),
                      ],
                    ),
                    if (tab.incognito) ...[
                      const SizedBox(height: 24),
                      Glass(
                        dark: dark,
                        radius: 22,
                        padding: const EdgeInsets.all(16),
                        child: Text(
                            browser.privateSupported
                                ? t.privateIntro
                                : '${t.privateIntro}\n\n${t.privateLimited}',
                            style: TextStyle(
                                color: fg, fontSize: 14, height: 1.6)),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
        PositionedDirectional(
          end: 16,
          bottom: mq.padding.bottom + 16,
          child: GlassCircleButton(
            icon: Icons.wallpaper_rounded,
            size: 44,
            iconSize: 21,
            dark: dark,
            intensity: s.glass,
            tooltip: t.background,
            onTap: () => showBackgroundPicker(context, s),
          ),
        ),
      ],
    );
  }

  Widget _tile(BuildContext context, AppSettings s, Shortcut sc, int index,
      bool dark, Color fg) {
    final t = s.t;
    final brand = _Brand.of(sc);
    return Pressable(
      onTap: () => onOpen(sc.url),
      onLongPress: () => showGlassMenu(context, s, title: sc.title, items: [
        GlassMenuItem(
            icon: Icons.edit_rounded,
            label: t.edit,
            onTap: () => _edit(context, s, index)),
        GlassMenuItem(
            icon: Icons.delete_rounded,
            label: t.remove,
            destructive: true,
            onTap: () {
              final next = List.of(s.shortcuts)..removeAt(index);
              s.setShortcuts(next);
            }),
      ]),
      semanticLabel: sc.title,
      child: Column(
        children: [
          SizedBox(
            width: 58,
            height: 58,
            child: GlassChrome(
              dark: dark,
              intensity: s.glass,
              radius: 19,
              backdrop: false,
              child: Center(child: brand.glyph(dark)),
            ),
          ),
          const SizedBox(height: 7),
          Text(sc.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                  color: fg, fontSize: 12, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Widget _addTile(BuildContext context, AppSettings s, bool dark, Color fg) {
    return Pressable(
      onTap: () => _edit(context, s, -1),
      semanticLabel: s.t.addShortcut,
      child: Column(
        children: [
          SizedBox(
            width: 58,
            height: 58,
            child: GlassChrome(
              dark: dark,
              intensity: s.glass,
              radius: 19,
              backdrop: false,
              child: Center(
                child: Icon(Icons.add_rounded,
                    size: 28, color: Skin.secondary(dark)),
              ),
            ),
          ),
          const SizedBox(height: 7),
          Text(s.t.addShortcut,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                  color: Skin.secondary(dark),
                  fontSize: 12,
                  fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Future<void> _edit(BuildContext context, AppSettings s, int index) async {
    final t = s.t;
    final cur = index >= 0 ? s.shortcuts[index] : null;
    final values = await showGlassPrompt(context, s,
        title: cur == null ? t.addShortcut : t.edit,
        fields: [
          PromptField(t.name, initial: cur?.title ?? ''),
          PromptField(t.address,
              initial: cur?.url ?? '', keyboard: TextInputType.url),
        ],
        confirmLabel: t.save);
    if (values == null) return;
    final url = resolveInput(values[1], s.engine);
    if (url.isEmpty) return;
    var title = values[0].trim();
    if (title.isEmpty) title = displayHost(url);
    final next = List.of(s.shortcuts);
    if (index >= 0) {
      next[index] = Shortcut(title, url);
    } else {
      next.add(Shortcut(title, url));
    }
    s.setShortcuts(next);
  }
}

/// Compact liquid-glass "Privacy report" card: all-time blocked trackers.
class _PrivacyCard extends StatelessWidget {
  final AppSettings settings;
  final bool dark;
  final VoidCallback onTap;
  const _PrivacyCard(
      {required this.settings, required this.dark, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = settings.t;
    final count = t.trackersBlockedCount(browser.totalBlocked);
    return Pressable(
      onTap: onTap,
      semanticLabel: '${t.privacyReport}: $count',
      child: GlassChrome(
        dark: dark,
        intensity: settings.glass,
        radius: 18,

        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(8, 7, 14, 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              GlassIcon(
                  icon: Icons.shield_rounded,
                  colors: GlassPalette.indigo,
                  size: 32),
              const SizedBox(width: 10),
              ConstrainedBox(
                constraints: BoxConstraints(
                    maxWidth: MediaQuery.sizeOf(context).width * 0.55),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t.privacyReport,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: Skin.secondary(dark),
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            height: 1.2)),
                    Text(count,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: Skin.fg(dark),
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            height: 1.25)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Large "Neon Browser" wordmark (Outfit, OFL): gradient fill + soft glow.
class _Wordmark extends StatelessWidget {
  final bool dark;
  final Color accent;
  final bool private;
  const _Wordmark(
      {required this.dark, required this.accent, required this.private});

  @override
  Widget build(BuildContext context) {
    final size = (MediaQuery.sizeOf(context).width * 0.118).clamp(34.0, 56.0);
    final glowColor = private
        ? const Color(0xFFBF5AF2)
        : (Skin.neon ? Skin.neonCyan : accent);
    Widget text(Color? color) => Text.rich(
          TextSpan(children: [
            TextSpan(
                text: 'Neon',
                style: TextStyle(fontWeight: FontWeight.w800, color: color)),
            TextSpan(
                text: ' Browser',
                style: TextStyle(fontWeight: FontWeight.w300, color: color)),
          ]),
          textAlign: TextAlign.center,
          textDirection: TextDirection.ltr,
          maxLines: 1,
          style: TextStyle(
              fontFamily: 'Outfit',
              fontSize: size,
              letterSpacing: -0.5,
              height: 1.1),
        );
    final colors = Skin.neon
        ? const [Skin.neonCyan, Skin.neonMagenta]
        : private
            ? const [Color(0xFFE3C6FF), Color(0xFF9F7BFF)]
            : dark
                ? const [Color(0xFFFFFFFF), Color(0xFFC9CEDA)]
                : const [Color(0xFF1C1C1E), Color(0xFF5B6070)];
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Stack(
        alignment: Alignment.center,
        children: [
          ImageFiltered(
            imageFilter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: text(glowColor.withValues(alpha: dark ? 0.45 : 0.30)),
          ),
          ShaderMask(
            blendMode: BlendMode.srcIn,
            shaderCallback: (r) => LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: colors,
            ).createShader(r),
            child: text(Colors.white),
          ),
        ],
      ),
    );
  }
}

/// Letter / glyph tile colours for well-known sites (no network favicons).
class _Brand {
  final String letter;
  final IconData? icon;
  final List<Color> colors;
  const _Brand(this.letter, this.colors, [this.icon]);

  static _Brand of(Shortcut sc) {
    final h = displayHost(sc.url);
    if (h.contains('google.')) return const _Brand('G', [Color(0xFF4285F4)]);
    if (h.contains('youtube.')) {
      return const _Brand('', [Color(0xFFFF0033)], Icons.play_arrow_rounded);
    }
    if (h.contains('wikipedia.')) {
      return const _Brand('W', [Color(0xFF636366)]);
    }
    if (h.contains('github.')) return const _Brand('GH', [Color(0xFF6E5494)]);
    if (h == 'x.com' || h.contains('twitter.')) {
      return const _Brand('X', [Color(0xFF8E8E93)]);
    }
    if (h.contains('instagram.')) {
      return const _Brand(
          '', [Color(0xFFF58529), Color(0xFFDD2A7B), Color(0xFF8134AF)],
          Icons.camera_alt_rounded);
    }
    if (h.contains('reddit.')) return const _Brand('r', [Color(0xFFFF4500)]);
    if (h.contains('chatgpt.') || h.contains('openai.')) {
      return const _Brand('', [Color(0xFF10A37F)], Icons.auto_awesome_rounded);
    }
    final name = sc.title.trim().isEmpty ? h : sc.title.trim();
    final letter = name.isEmpty ? '?' : name.characters.first.toUpperCase();
    const palette = [
      Color(0xFF0A84FF),
      Color(0xFFBF5AF2),
      Color(0xFFFF375F),
      Color(0xFF30D158),
      Color(0xFFFF9F0A),
      Color(0xFF64D2FF),
      Color(0xFF5E5CE6),
    ];
    return _Brand(letter, [palette[h.hashCode.abs() % palette.length]]);
  }

  Widget glyph(bool dark) {
    final base = colors.first;
    final c = colors.length == 1
        ? (base == const Color(0xFF8E8E93) || base == const Color(0xFF636366)
            ? (dark ? Colors.white : const Color(0xFF1C1C1E))
            : base)
        : Colors.white;
    final child = icon != null
        ? Icon(icon, size: 28, color: c)
        : Text(letter,
            style: TextStyle(
                fontFamily: 'Outfit',
                fontSize: letter.length > 1 ? 19 : 26,
                fontWeight: FontWeight.w800,
                color: c,
                height: 1));
    if (colors.length == 1) return child;
    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (r) => LinearGradient(
              begin: Alignment.bottomLeft,
              end: Alignment.topRight,
              colors: colors)
          .createShader(r),
      child: child,
    );
  }
}

/// Bottom sheet: the three bundled backgrounds plus a photo from the phone.
Future<void> showBackgroundPicker(BuildContext context, AppSettings s) {
  return showGlassSheet<void>(context, builder: (ctx, dark) {
    final t = s.t;
    Widget tile(String id, String label, Widget preview, VoidCallback onTap) {
      final selected = s.wallpaper == id;
      return Expanded(
        child: Pressable(
          onTap: onTap,
          child: Column(
            children: [
              AspectRatio(
                aspectRatio: 0.56,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                        color: selected
                            ? (Skin.neon ? Skin.neonCyan : s.accent)
                            : Skin.hairline(dark),
                        width: selected ? 2.4 : 1),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: preview,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: Skin.fg(dark),
                      fontSize: 12.5,
                      fontWeight:
                          selected ? FontWeight.w800 : FontWeight.w600)),
            ],
          ),
        ),
      );
    }

    Widget asset(String name) => Image.asset('assets/wallpapers/$name.webp',
        fit: BoxFit.cover, cacheWidth: 240);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 4, bottom: 12),
            child: Text(t.background,
                style: TextStyle(
                    color: Skin.fg(dark),
                    fontSize: 17,
                    fontWeight: FontWeight.w800)),
          ),
          Row(
            children: [
              tile('img_grey', t.wpGrey, asset('grey'), () {
                s.setWallpaper('img_grey');
                Navigator.of(ctx).pop();
              }),
              const SizedBox(width: 10),
              tile('img_aurora', t.wpAurora, asset('aurora'), () {
                s.setWallpaper('img_aurora');
                Navigator.of(ctx).pop();
              }),
              const SizedBox(width: 10),
              tile('img_liquid', t.wpLiquid, asset('liquid'), () {
                s.setWallpaper('img_liquid');
                Navigator.of(ctx).pop();
              }),
              const SizedBox(width: 10),
              tile(
                  'custom',
                  t.wpGallery,
                  s.wallpaperPath.isNotEmpty
                      ? Image.file(io.File(s.wallpaperPath),
                          fit: BoxFit.cover,
                          cacheWidth: 240,
                          errorBuilder: (_, __, ___) => const SizedBox())
                      : ColoredBox(
                          color: Skin.fg(dark).withValues(alpha: 0.06),
                          child: Icon(Icons.add_photo_alternate_rounded,
                              color: Skin.secondary(dark), size: 28)), () async {
                Navigator.of(ctx).pop();
                final path = await SettingsBridge.pickWallpaper();
                if (path == null) return;
                PaintingBinding.instance.imageCache.clear();
                s.setCustomWallpaper(path);
              }),
            ],
          ),
        ],
      ),
    );
  });
}

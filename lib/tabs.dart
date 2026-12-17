part of 'main.dart';

// ---------------------------------------------------------------------------
// Tab switcher: glass grid of tab cards (snapshot + title + close), a
// Tabs / Private segmented switch in the header and a floating glass dock
// with New tab / Close all / Done.
// ---------------------------------------------------------------------------

class TabSwitcherPage extends StatefulWidget {
  final AppSettings settings;
  const TabSwitcherPage({super.key, required this.settings});
  @override
  State<TabSwitcherPage> createState() => _TabSwitcherPageState();
}

class _TabSwitcherPageState extends State<TabSwitcherPage> {
  AppSettings get s => widget.settings;
  late bool _private = browser.current?.incognito ?? false;

  @override
  void initState() {
    super.initState();
    browser.addListener(_changed);
  }

  @override
  void dispose() {
    browser.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _open(BrowserTab tab) {
    browser.select(tab.id);
    Navigator.of(context).pop();
  }

  void _new() {
    browser.newTab(incognito: _private);
    Navigator.of(context).pop();
  }

  Future<void> _closeAll() async {
    final t = s.t;
    final ok = await showGlassConfirm(context, s,
        title: t.closeAllTabs,
        body: _private ? t.privateTabs : t.tabs,
        confirmLabel: t.closeAllTabs);
    if (!ok) return;
    browser.closeAll(incognito: _private);
    if (_private) setState(() => _private = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = s.t;
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) {
        final dark = Theme.of(context).brightness == Brightness.dark;
        final list = _private ? browser.privateTabs : browser.normalTabs;
        final bottomSafe = MediaQuery.paddingOf(context).bottom;
        return Scaffold(
          body: GlassScope(
            child: Stack(
              children: [
                Positioned.fill(child: Wallpaper(s: s)),
                if (_private)
                  Positioned.fill(
                      child: ColoredBox(
                          color: const Color(0xFF1A1036)
                              .withValues(alpha: dark ? 0.45 : 0.25))),
                SafeArea(
                  bottom: false,
                  child: Column(
                    children: [
                      NeonHeader(
                        s: s,
                        title: t.tabs,
                        showBack: false,
                        titleWidget: SizedBox(
                          width: 220,
                          height: 40,
                          child: GlassChrome(
                            dark: dark,
                            intensity: s.glass,
                            padding: const EdgeInsets.all(3),
                            child: Row(
                              children: [
                                _seg(
                                    '${t.tabs} · ${t.n(browser.normalTabs.length)}',
                                    !_private,
                                    dark,
                                    () => setState(() => _private = false)),
                                _seg(
                                    '${t.privateTabs} · ${t.n(browser.privateTabs.length)}',
                                    _private,
                                    dark,
                                    () => setState(() => _private = true)),
                              ],
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: list.isEmpty
                            ? emptyState(
                                _private
                                    ? Icons.visibility_off_rounded
                                    : Icons.tab_rounded,
                                _private ? t.noPrivateTabs : t.noTabs,
                                dark)
                            : GridView.builder(
                                padding: EdgeInsets.fromLTRB(
                                    14, 8, 14, 96 + bottomSafe),
                                gridDelegate:
                                    const SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: 2,
                                  mainAxisSpacing: 14,
                                  crossAxisSpacing: 12,
                                  childAspectRatio: 0.70,
                                ),
                                itemCount: list.length,
                                itemBuilder: (context, i) =>
                                    _card(list[i], dark),
                              ),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
                      child: Row(
                        children: [
                          SizedBox(
                            height: 48,
                            child: Pressable(
                              onTap: list.isEmpty ? null : _closeAll,
                              child: GlassChrome(
                                dark: dark,
                                intensity: s.glass,
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 18),
                                child: Center(
                                  child: Text(t.closeAllTabs,
                                      style: TextStyle(
                                          color: list.isEmpty
                                              ? Skin.secondary(dark)
                                              : Skin.destructive,
                                          fontSize: 15,
                                          fontWeight: FontWeight.w700)),
                                ),
                              ),
                            ),
                          ),
                          const Spacer(),
                          GlassCircleButton(
                            icon: Icons.add_rounded,
                            size: 48,
                            iconSize: 26,
                            dark: dark,
                            intensity: s.glass,
                            tooltip: _private ? t.newPrivateTab : t.newTab,
                            onTap: _new,
                          ),
                          const Spacer(),
                          SizedBox(
                            height: 48,
                            child: Pressable(
                              onTap: () => Navigator.of(context).maybePop(),
                              child: GlassChrome(
                                dark: dark,
                                intensity: s.glass,
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 22),
                                child: Center(
                                  child: Text(t.done,
                                      style: TextStyle(
                                          color: Skin.neon
                                              ? Skin.neonCyan
                                              : s.accent,
                                          fontSize: 15,
                                          fontWeight: FontWeight.w800)),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _seg(String label, bool selected, bool dark, VoidCallback onTap) {
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: NeonMotion.small,
          curve: NeonMotion.easeOut,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            color: selected
                ? (dark
                    ? Colors.white.withValues(alpha: 0.16)
                    : Colors.white.withValues(alpha: 0.9))
                : Colors.transparent,
          ),
          child: Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  color: selected
                      ? Skin.fg(dark)
                      : Skin.fg(dark).withValues(alpha: 0.6),
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600)),
        ),
      ),
    );
  }

  Widget _card(BrowserTab tab, bool dark) {
    final t = s.t;
    final fg = Skin.fg(dark);
    final current = tab.id == browser.currentId;
    final title = tab.isBlank
        ? t.blankTab
        : (tab.title.isEmpty ? displayHost(tab.url) : tab.title);
    final thumb = tab.thumb;
    return Pressable(
      onTap: () => _open(tab),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          border: current
              ? Border.all(
                  color: Skin.neon ? Skin.neonCyan : s.accent, width: 2.4)
              : null,
        ),
        child: Glass(
          dark: dark,
          radius: 22,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 4, 6),
                  child: Row(
                    children: [
                      Icon(
                          tab.incognito
                              ? Icons.visibility_off_rounded
                              : (tab.secure
                                  ? Icons.lock_rounded
                                  : Icons.public_rounded),
                          size: 14,
                          color: Skin.secondary(dark)),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textDirection: textDirOf(title),
                            style: TextStyle(
                                color: fg,
                                fontSize: 13,
                                fontWeight: FontWeight.w700)),
                      ),
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => browser.closeTab(tab.id),
                        child: Padding(
                          padding: const EdgeInsets.all(6),
                          child: Icon(Icons.close_rounded,
                              size: 18, color: Skin.secondary(dark)),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: thumb != null
                      ? Image.memory(thumb,
                          fit: BoxFit.cover,
                          alignment: Alignment.topCenter,
                          gaplessPlayback: true)
                      : Container(
                          color: Skin.secondary(dark).withValues(alpha: 0.08),
                          alignment: Alignment.center,
                          child: GlassIcon(
                            icon: tab.isBlank
                                ? Icons.add_rounded
                                : Icons.language_rounded,
                            colors: tab.incognito
                                ? GlassPalette.violet
                                : GlassPalette.blue,
                            size: 46,
                          ),
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

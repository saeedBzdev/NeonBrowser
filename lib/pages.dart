part of 'main.dart';

// ---------------------------------------------------------------------------
// Pushed glass pages: bookmarks, history, downloads, reader mode.
// ---------------------------------------------------------------------------

/// A tappable glass row (site title + URL).
Widget pageRow({
  required bool dark,
  required IconData icon,
  required List<Color> colors,
  required String title,
  required String subtitle,
  String? trailing,
  VoidCallback? onTap,
  VoidCallback? onLongPress,
}) {
  final fg = Skin.fg(dark);
  final grey = Skin.secondary(dark);
  return InkWell(
    onTap: onTap,
    onLongPress: onLongPress,
    borderRadius: BorderRadius.circular(22),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          GlassIcon(icon: icon, colors: colors, size: 34),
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
                        color: fg, fontSize: 15, fontWeight: FontWeight.w600)),
                if (subtitle.isNotEmpty)
                  Text(subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textDirection: TextDirection.ltr,
                      style: TextStyle(color: grey, fontSize: 12.5)),
              ],
            ),
          ),
          if (trailing != null)
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 8),
              child: Text(trailing,
                  style: TextStyle(
                      color: grey,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600)),
            ),
        ],
      ),
    ),
  );
}

Widget glassGroup(bool dark, List<Widget> rows) {
  final children = <Widget>[];
  for (var i = 0; i < rows.length; i++) {
    if (i > 0) {
      children.add(Padding(
        padding: const EdgeInsetsDirectional.only(start: 60),
        child: Container(height: 0.6, color: Skin.hairline(dark)),
      ));
    }
    children.add(rows[i]);
  }
  return Glass(
    dark: dark,
    radius: 22,
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Material(
      type: MaterialType.transparency,
      child: Column(children: children),
    ),
  );
}

String _clock(int millis) {
  final d = DateTime.fromMillisecondsSinceEpoch(millis);
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(d.hour)}:${two(d.minute)}';
}

// ---- Bookmarks ----

class BookmarksPage extends StatelessWidget {
  final AppSettings settings;
  const BookmarksPage({super.key, required this.settings});

  @override
  Widget build(BuildContext context) {
    final s = settings;
    final t = s.t;
    return NeonPage(
      s: s,
      title: t.bookmarks,
      builder: (context, dark) => ListenableBuilder(
        listenable: browser,
        builder: (context, _) {
          final list = browser.bookmarks;
          if (list.isEmpty) {
            return emptyState(Icons.bookmarks_rounded, t.noBookmarks, dark);
          }
          return ListView(
            padding: EdgeInsets.fromLTRB(
                14, 6, 14, 28 + MediaQuery.paddingOf(context).bottom),
            children: [
              glassGroup(dark, [
                for (final b in list)
                  pageRow(
                    dark: dark,
                    icon: Icons.bookmark_rounded,
                    colors: GlassPalette.amber,
                    title: b.title.isEmpty ? displayHost(b.url) : b.title,
                    subtitle: b.url,
                    onTap: () => Navigator.of(context).pop(b.url),
                    onLongPress: () => showGlassMenu(context, s, items: [
                      GlassMenuItem(
                          icon: Icons.add_box_rounded,
                          label: t.openInNewTab,
                          onTap: () {
                            browser.newTab(url: b.url);
                            Navigator.of(context).pop();
                          }),
                      GlassMenuItem(
                          icon: Icons.copy_rounded,
                          label: t.copyLink,
                          onTap: () =>
                              Clipboard.setData(ClipboardData(text: b.url))),
                      GlassMenuItem(
                          icon: Icons.delete_rounded,
                          label: t.removeBookmark,
                          destructive: true,
                          dividerBefore: true,
                          onTap: () => browser.removeBookmark(b)),
                    ]),
                  ),
              ]),
            ],
          );
        },
      ),
    );
  }
}

// ---- History ----

class HistoryPage extends StatefulWidget {
  final AppSettings settings;
  const HistoryPage({super.key, required this.settings});
  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  AppSettings get s => widget.settings;
  final _q = TextEditingController();

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> _clear() async {
    final t = s.t;
    final ok = await showGlassConfirm(context, s,
        title: t.clearHistory, body: t.clearHistoryBody);
    if (ok) browser.clearHistory();
  }

  @override
  Widget build(BuildContext context) {
    final t = s.t;
    return NeonPage(
      s: s,
      title: t.history,
      actions: (context, dark) => [
        GlassCircleButton(
          icon: Icons.delete_sweep_rounded,
          dark: dark,
          intensity: s.glass,
          iconSize: 21,
          tooltip: t.clearHistory,
          onTap: _clear,
        ),
      ],
      builder: (context, dark) => ListenableBuilder(
        listenable: Listenable.merge([browser, _q]),
        builder: (context, _) {
          final q = _q.text.trim().toLowerCase();
          final list = browser.history
              .where((e) =>
                  q.isEmpty ||
                  e.url.toLowerCase().contains(q) ||
                  e.title.toLowerCase().contains(q))
              .toList();
          final now = DateTime.now();
          final today = DateTime(now.year, now.month, now.day);
          final yesterday = today.subtract(const Duration(days: 1));
          final groups = <String, List<PageEntry>>{};
          for (final e in list) {
            final d = DateTime.fromMillisecondsSinceEpoch(e.time);
            final key = !d.isBefore(today)
                ? t.today
                : (!d.isBefore(yesterday) ? t.yesterday : t.earlier);
            groups.putIfAbsent(key, () => []).add(e);
          }
          final grey = Skin.secondary(dark);
          return ListView(
            padding: EdgeInsets.fromLTRB(
                14, 6, 14, 28 + MediaQuery.paddingOf(context).bottom),
            children: [
              SizedBox(
                height: 46,
                child: GlassChrome(
                  dark: dark,
                  intensity: s.glass,
                  padding: const EdgeInsetsDirectional.only(start: 14, end: 8),
                  child: Row(
                    children: [
                      Icon(Icons.search_rounded, size: 20, color: grey),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _q,
                          style:
                              TextStyle(color: Skin.fg(dark), fontSize: 15.5),
                          cursorColor: s.accent,
                          decoration: InputDecoration(
                            hintText: t.searchHistory,
                            hintStyle: TextStyle(color: grey, fontSize: 15.5),
                            border: InputBorder.none,
                            isDense: true,
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              if (list.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 60),
                  child: emptyState(Icons.history_rounded, t.noHistory, dark),
                ),
              for (final entry in groups.entries) ...[
                Padding(
                  padding:
                      const EdgeInsetsDirectional.only(start: 14, bottom: 7),
                  child: Text(entry.key,
                      style: TextStyle(
                          color: grey,
                          fontSize: 13,
                          fontWeight: FontWeight.w700)),
                ),
                glassGroup(dark, [
                  for (final e in entry.value.take(300))
                    pageRow(
                      dark: dark,
                      icon: Icons.history_rounded,
                      colors: GlassPalette.slate,
                      title: e.title.isEmpty ? displayHost(e.url) : e.title,
                      subtitle: e.url,
                      trailing: entry.key == t.earlier ? null : _clock(e.time),
                      onTap: () => Navigator.of(context).pop(e.url),
                      onLongPress: () => showGlassMenu(context, s, items: [
                        GlassMenuItem(
                            icon: Icons.add_box_rounded,
                            label: t.openInNewTab,
                            onTap: () {
                              browser.newTab(url: e.url);
                              Navigator.of(context).pop();
                            }),
                        GlassMenuItem(
                            icon: Icons.copy_rounded,
                            label: t.copyLink,
                            onTap: () =>
                                Clipboard.setData(ClipboardData(text: e.url))),
                        GlassMenuItem(
                            icon: Icons.delete_rounded,
                            label: t.delete,
                            destructive: true,
                            dividerBefore: true,
                            onTap: () => browser.removeHistory(e)),
                      ]),
                    ),
                ]),
                const SizedBox(height: 16),
              ],
            ],
          );
        },
      ),
    );
  }
}

// ---- Downloads ----

class DownloadsPage extends StatefulWidget {
  final AppSettings settings;
  const DownloadsPage({super.key, required this.settings});
  @override
  State<DownloadsPage> createState() => _DownloadsPageState();
}

class _DownloadsPageState extends State<DownloadsPage> {
  AppSettings get s => widget.settings;
  List<Map<String, Object?>> _items = [];
  bool _loaded = false;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _refresh();
    _poll = Timer.periodic(const Duration(milliseconds: 700), (_) {
      if (_items
          .any((d) => d['status'] == 'running' || d['status'] == 'pending')) {
        _refresh();
      }
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    final list = await WebBridge.downloads();
    if (!mounted) return;
    setState(() {
      _items = list;
      _loaded = true;
    });
  }

  String _size(num bytes) {
    if (bytes < 0) return '';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
    }
    return '${(bytes / 1024 / 1024 / 1024).toStringAsFixed(2)} GB';
  }

  @override
  Widget build(BuildContext context) {
    final t = s.t;
    return NeonPage(
      s: s,
      title: t.downloads,
      builder: (context, dark) {
        if (!_loaded) return const SizedBox.shrink();
        if (_items.isEmpty) {
          return emptyState(Icons.download_rounded, t.noDownloads, dark);
        }
        return ListView(
          padding: EdgeInsets.fromLTRB(
              14, 6, 14, 28 + MediaQuery.paddingOf(context).bottom),
          children: [
            glassGroup(dark, [
              for (final d in _items) _row(d, dark),
            ]),
          ],
        );
      },
    );
  }

  String _speed(num bps) => bps <= 0 ? '' : '${_size(bps)}/s';

  Widget _row(Map<String, Object?> d, bool dark) {
    final t = s.t;
    final id = (d['id'] as num?)?.toInt() ?? 0;
    final status = d['status'] as String? ?? '';
    final done = (d['done'] as num?) ?? 0;
    final total = (d['total'] as num?) ?? -1;
    final speed = (d['speed'] as num?) ?? 0;
    final title = (d['title'] as String?) ?? '';
    final running = status == 'running' || status == 'pending';
    final sizes = '${_size(done)}${total > 0 ? ' / ${_size(total)}' : ''}';
    final label = switch (status) {
      'done' => '${t.dlDone} · ${_size(total)}',
      'failed' => '${t.dlFailed} · $sizes',
      'paused' => '${t.dlPaused} · $sizes',
      'pending' => t.dlPending,
      _ => [sizes, _speed(speed)].where((e) => e.isNotEmpty).join(' · '),
    };
    final accent = Skin.neon ? Skin.neonCyan : s.accent;
    Widget action(IconData icon, String tip, VoidCallback onTap,
            {bool danger = false}) =>
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 6),
          child: GlassCircleButton(
            icon: icon,
            size: 34,
            iconSize: 18,
            dark: dark,
            intensity: s.glass,
            tooltip: tip,
            iconColor: danger ? Skin.destructive : null,
            onTap: () async {
              onTap();
              await Future<void>.delayed(const Duration(milliseconds: 250));
              _refresh();
            },
          ),
        );
    final buttons = <Widget>[
      if (running)
        action(Icons.pause_rounded, t.pause, () => WebBridge.pauseDownload(id)),
      if (status == 'paused' || status == 'failed')
        action(Icons.play_arrow_rounded, t.resume,
            () => WebBridge.resumeDownload(id)),
      if (status != 'done')
        action(Icons.close_rounded, t.cancel,
            () => WebBridge.cancelDownload(id),
            danger: true),
    ];
    final fraction =
        total > 0 ? (done / total).clamp(0.0, 1.0).toDouble() : null;
    return InkWell(
      borderRadius: BorderRadius.circular(22),
      onTap: status == 'done'
          ? () async {
              final ok = await WebBridge.openDownload(id);
              if (!ok && mounted) _toast(this.context, t.cantOpen);
            }
          : null,
      onLongPress: () => showGlassMenu(context, s, title: title, items: [
        if (status == 'done')
          GlassMenuItem(
              icon: Icons.open_in_new_rounded,
              label: t.open,
              onTap: () => WebBridge.openDownload(id)),
        GlassMenuItem(
            icon: Icons.delete_rounded,
            label: t.remove,
            destructive: true,
            onTap: () async {
              await WebBridge.removeDownload(id);
              _refresh();
            }),
      ]),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
        child: Column(
          children: [
            Row(
              children: [
                GlassIcon(
                    icon: switch (status) {
                      'done' => Icons.insert_drive_file_rounded,
                      'failed' => Icons.error_rounded,
                      'paused' => Icons.pause_circle_rounded,
                      _ => Icons.downloading_rounded,
                    },
                    colors: switch (status) {
                      'done' => GlassPalette.green,
                      'failed' => GlassPalette.red,
                      'paused' => GlassPalette.amber,
                      _ => GlassPalette.blue,
                    },
                    size: 34),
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
                              color: Skin.fg(dark),
                              fontSize: 15,
                              fontWeight: FontWeight.w600)),
                      Text(label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: Skin.secondary(dark), fontSize: 12.5)),
                    ],
                  ),
                ),
                ...buttons,
              ],
            ),
            if (status != 'done')
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(46, 8, 6, 0),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    value: running && fraction == null ? null : (fraction ?? 0),
                    minHeight: 4,
                    color: status == 'failed'
                        ? Skin.destructive
                        : (status == 'paused'
                            ? const Color(0xFFFF9F0A)
                            : accent),
                    backgroundColor: Skin.hairline(dark),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ---- Reader mode ----

class ReaderBlock {
  final String type; // h | p | q | li | pre | cap | img
  final String value;
  const ReaderBlock(this.type, this.value);
}

class ReaderArticle {
  final String title;
  final String site;
  final String byline;
  final List<ReaderBlock> blocks;
  const ReaderArticle(
      {required this.title,
      required this.site,
      required this.byline,
      required this.blocks});

  /// evaluateJavascript returns the JSON-encoded return value, and the
  /// script itself returns JSON.stringify(...) — so decode twice.
  static ReaderArticle? parse(String raw) {
    try {
      Object? v = jsonDecode(raw);
      if (v is String) v = jsonDecode(v);
      if (v is! Map) return null;
      final blocks = <ReaderBlock>[];
      final rawBlocks = v['blocks'];
      if (rawBlocks is List) {
        for (final b in rawBlocks) {
          if (b is Map && b['t'] is String && b['v'] is String) {
            blocks.add(ReaderBlock(b['t'] as String, b['v'] as String));
          }
        }
      }
      return ReaderArticle(
        title: '${v['title'] ?? ''}',
        site: '${v['site'] ?? ''}',
        byline: '${v['byline'] ?? ''}',
        blocks: blocks,
      );
    } catch (_) {
      return null;
    }
  }
}

class ReaderPage extends StatefulWidget {
  final AppSettings settings;
  final ReaderArticle article;
  const ReaderPage({super.key, required this.settings, required this.article});
  @override
  State<ReaderPage> createState() => _ReaderPageState();
}

class _ReaderPageState extends State<ReaderPage> {
  double _scale = 1.0;
  static const _scales = [0.9, 1.0, 1.15, 1.3];

  @override
  Widget build(BuildContext context) {
    final s = widget.settings;
    final a = widget.article;
    return NeonPage(
      s: s,
      title: a.site,
      subtitle: s.t.readerMode,
      actions: (context, dark) => [
        GlassCircleButton(
          icon: Icons.text_fields_rounded,
          dark: dark,
          intensity: s.glass,
          iconSize: 21,
          tooltip: s.t.textSize,
          onTap: () => setState(() {
            final i = _scales.indexOf(_scale);
            _scale = _scales[(i + 1) % _scales.length];
          }),
        ),
      ],
      builder: (context, dark) {
        final fg = Skin.fg(dark);
        final grey = Skin.secondary(dark);
        final children = <Widget>[
          Text(a.title,
              textDirection: textDirOf(a.title),
              style: TextStyle(
                  color: fg,
                  fontSize: 24 * _scale,
                  height: 1.35,
                  fontWeight: FontWeight.w800)),
          if (a.byline.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(a.byline,
                textDirection: textDirOf(a.byline),
                style: TextStyle(color: grey, fontSize: 13.5 * _scale)),
          ],
          const SizedBox(height: 18),
        ];
        for (final b in a.blocks) {
          final dir = textDirOf(b.value);
          switch (b.type) {
            case 'img':
              children.add(Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Image.network(b.value,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const SizedBox.shrink()),
                ),
              ));
            case 'h':
              children.add(Padding(
                padding: const EdgeInsets.only(top: 14, bottom: 6),
                child: Text(b.value,
                    textDirection: dir,
                    style: TextStyle(
                        color: fg,
                        fontSize: 19 * _scale,
                        height: 1.4,
                        fontWeight: FontWeight.w800)),
              ));
            case 'q':
              children.add(Container(
                margin: const EdgeInsets.symmetric(vertical: 8),
                padding: const EdgeInsetsDirectional.only(start: 12),
                decoration: BoxDecoration(
                  border: BorderDirectional(
                      start: BorderSide(color: s.accent, width: 3)),
                ),
                child: Text(b.value,
                    textDirection: dir,
                    style: TextStyle(
                        color: fg.withValues(alpha: 0.85),
                        fontSize: 16.5 * _scale,
                        height: 1.8,
                        fontStyle: FontStyle.italic)),
              ));
            case 'li':
              children.add(Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  textDirection: dir,
                  children: [
                    Text('•  ',
                        style: TextStyle(
                            color: s.accent, fontSize: 16.5 * _scale)),
                    Expanded(
                      child: Text(b.value,
                          textDirection: dir,
                          style: TextStyle(
                              color: fg, fontSize: 16.5 * _scale, height: 1.8)),
                    ),
                  ],
                ),
              ));
            case 'pre':
              children.add(Container(
                margin: const EdgeInsets.symmetric(vertical: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Skin.hairline(dark),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Text(b.value,
                      textDirection: TextDirection.ltr,
                      style: TextStyle(
                          color: fg,
                          fontSize: 13.5 * _scale,
                          fontFamily: 'monospace')),
                ),
              ));
            case 'cap':
              children.add(Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(b.value,
                    textDirection: dir,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: grey, fontSize: 12.5 * _scale)),
              ));
            default:
              children.add(Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Text(b.value,
                    textDirection: dir,
                    style: TextStyle(
                        color: fg, fontSize: 16.5 * _scale, height: 1.9)),
              ));
          }
        }
        return ListView(
          padding: EdgeInsets.fromLTRB(
              14, 6, 14, 28 + MediaQuery.paddingOf(context).bottom),
          children: [
            Glass(
              dark: dark,
              radius: 24,
              padding: const EdgeInsets.fromLTRB(18, 20, 18, 20),
              child: SelectionArea(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: children,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

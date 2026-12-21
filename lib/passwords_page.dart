part of 'main.dart';

// ---------------------------------------------------------------------------
// Saved passwords: local only, encrypted with an Android Keystore key
// (Kotlin Passwords.kt). Viewing or copying a password needs biometrics or
// the screen lock first.
// ---------------------------------------------------------------------------

class PasswordsPage extends StatefulWidget {
  final AppSettings settings;
  const PasswordsPage({super.key, required this.settings});
  @override
  State<PasswordsPage> createState() => _PasswordsPageState();
}

class _PasswordsPageState extends State<PasswordsPage> {
  AppSettings get s => widget.settings;
  List<Map<String, Object?>> _items = [];
  bool _loaded = false;
  final _query = TextEditingController();

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    final list = await PasswordBridge.list();
    list.sort((a, b) => '${a['site']}'.compareTo('${b['site']}'));
    if (!mounted) return;
    setState(() {
      _items = list;
      _loaded = true;
    });
  }

  /// Device auth (fingerprint / face / screen lock) unless a successful one
  /// happened in the last ~30 s. Shows a short message when there is no
  /// screen lock or the check is canceled / fails.
  Future<bool> _authorize() async {
    final t = s.t;
    if (await PasswordBridge.authValid()) return true;
    final r = await PasswordBridge.deviceAuth(t.authTitle);
    if (!mounted) return false;
    switch (r) {
      case 'ok':
        return true;
      case 'noLock':
        _toast(context, t.noScreenLock);
      case 'cancel':
        _toast(context, t.authCanceled);
      default:
        _toast(context, t.authFailed);
    }
    return false;
  }

  /// Device auth, then the password (null if refused / no screen lock).
  Future<String?> _unlock(int id) async {
    if (!await _authorize()) return null;
    final p = await PasswordBridge.reveal(id);
    if (p == null && mounted) _toast(context, s.t.authFailed);
    return p;
  }

  Future<void> _copyPassword(int id) async {
    if (!await _authorize()) return;
    var ok = await PasswordBridge.copy(id);
    if (!ok) {
      // Fallback: the native copy refused (e.g. the window just closed).
      final p = await PasswordBridge.reveal(id);
      if (p != null) {
        await Clipboard.setData(ClipboardData(text: p));
        ok = true;
      }
    }
    if (!mounted) return;
    _toast(context, ok ? s.t.passwordCopied : s.t.authFailed);
  }

  @override
  Widget build(BuildContext context) {
    final t = s.t;
    return NeonPage(
      s: s,
      title: t.savedPasswords,
      builder: (context, dark) {
        final grey = Skin.secondary(dark);
        final q = _query.text.trim().toLowerCase();
        final shown = _items
            .where((e) =>
                q.isEmpty ||
                '${e['site']}'.toLowerCase().contains(q) ||
                '${e['username']}'.toLowerCase().contains(q))
            .toList();
        return ListView(
          padding: EdgeInsets.fromLTRB(
              14, 6, 14, 28 + MediaQuery.paddingOf(context).bottom),
          children: [
            SizedBox(
              height: 44,
              child: GlassChrome(
                dark: dark,
                intensity: s.glass,
                padding: const EdgeInsetsDirectional.only(start: 14, end: 10),
                child: Row(
                  children: [
                    Icon(Icons.search_rounded, size: 20, color: grey),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _query,
                        style: TextStyle(color: Skin.fg(dark), fontSize: 15.5),
                        cursorColor: s.accent,
                        decoration: InputDecoration(
                          hintText: t.searchPasswords,
                          hintStyle: TextStyle(color: grey, fontSize: 15.5),
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: EdgeInsets.zero,
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (_loaded && shown.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 40),
                child: emptyState(Icons.key_rounded,
                    _items.isEmpty ? t.noPasswords : t.noResults, dark),
              )
            else if (shown.isNotEmpty)
              glassGroup(dark, [
                for (final e in shown)
                  pageRow(
                    dark: dark,
                    icon: Icons.key_rounded,
                    colors: GlassPalette.amber,
                    title: '${e['site'] ?? ''}',
                    subtitle: '${e['username'] ?? ''}',
                    onTap: () => _details(e),
                  ),
              ]),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(14, 10, 14, 0),
              child: Text(t.passwordsHint,
                  style: TextStyle(color: grey, fontSize: 12.5, height: 1.5)),
            ),
          ],
        );
      },
    );
  }

  Future<void> _details(Map<String, Object?> e) async {
    final t = s.t;
    final id = (e['id'] as num?)?.toInt() ?? 0;
    final site = '${e['site'] ?? ''}';
    final user = '${e['username'] ?? ''}';
    String? revealed;
    await showGlassSheet<void>(context, builder: (ctx, dark) {
      return StatefulBuilder(builder: (ctx, setSheet) {
        final fg = Skin.fg(dark);
        final grey = Skin.secondary(dark);
        Widget field(String label, String value, List<Widget> actions,
                {bool ltr = true}) =>
            Glass(
              dark: dark,
              radius: 18,
              padding: const EdgeInsetsDirectional.fromSTEB(14, 8, 6, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(label,
                            style: TextStyle(
                                color: grey,
                                fontSize: 12,
                                fontWeight: FontWeight.w600)),
                        const SizedBox(height: 2),
                        Text(value.isEmpty ? '—' : value,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textDirection: ltr ? TextDirection.ltr : null,
                            style: TextStyle(
                                color: fg,
                                fontSize: 15.5,
                                fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                  ...actions,
                ],
              ),
            );
        Widget iconBtn(IconData icon, String tip, VoidCallback onTap,
                {Color? color}) =>
            IconButton(
                tooltip: tip,
                onPressed: onTap,
                icon: Icon(icon, size: 21, color: color ?? fg));
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  GlassIcon(
                      icon: Icons.key_rounded,
                      colors: GlassPalette.amber,
                      size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(site,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textDirection: TextDirection.ltr,
                        style: TextStyle(
                            color: fg,
                            fontSize: 17,
                            fontWeight: FontWeight.w800)),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              field(t.username, user, [
                iconBtn(Icons.copy_rounded, t.copyUsername, () {
                  Clipboard.setData(ClipboardData(text: user));
                  _toast(context, t.copied);
                }),
              ]),
              const SizedBox(height: 8),
              field(t.password, revealed ?? '••••••••••', [
                iconBtn(
                    revealed == null
                        ? Icons.visibility_rounded
                        : Icons.visibility_off_rounded,
                    t.show, () async {
                  if (revealed != null) {
                    setSheet(() => revealed = null);
                    return;
                  }
                  final p = await _unlock(id);
                  if (p != null) setSheet(() => revealed = p);
                }),
                iconBtn(Icons.copy_rounded, t.copyPassword,
                    () => _copyPassword(id)),
              ]),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _sheetButton(dark, Icons.edit_rounded, t.edit,
                        fg, () async {
                      final p = revealed ?? await _unlock(id);
                      if (p == null || !ctx.mounted) return;
                      final v = await showGlassPrompt(ctx, s,
                          title: t.edit,
                          fields: [
                            PromptField(t.username, initial: user),
                            PromptField(t.password,
                                initial: p,
                                keyboard: TextInputType.visiblePassword),
                          ],
                          confirmLabel: t.save);
                      if (v == null) return;
                      await PasswordBridge.update(
                          id, v[0], v[1].isEmpty ? null : v[1]);
                      if (ctx.mounted) Navigator.of(ctx).pop();
                      _refresh();
                    }),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _sheetButton(dark, Icons.delete_rounded, t.delete,
                        Skin.destructive, () async {
                      final ok = await showGlassConfirm(ctx, s,
                          title: t.deletePasswordQ,
                          body: '$user · $site',
                          confirmLabel: t.delete);
                      if (!ok) return;
                      await PasswordBridge.delete(id);
                      if (ctx.mounted) Navigator.of(ctx).pop();
                      _refresh();
                    }),
                  ),
                ],
              ),
            ],
          ),
        );
      });
    });
  }

  Widget _sheetButton(bool dark, IconData icon, String label, Color color,
      VoidCallback onTap) {
    return Pressable(
      onTap: onTap,
      child: Container(
        height: 46,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(23),
          color: Skin.fg(dark).withValues(alpha: 0.07),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 19, color: color),
            const SizedBox(width: 8),
            Text(label,
                style: TextStyle(
                    color: color, fontSize: 15, fontWeight: FontWeight.w700)),
          ],
        ),
      ),
    );
  }
}

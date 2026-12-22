part of 'main.dart';

// ---------------------------------------------------------------------------
// Neon Extensions («نئون اکستنشن»): nineteen Greasy Fork userscripts the
// user can switch on (nine more in 1.0.4). Nothing is bundled: switching
// one on downloads its
// .user.js (Kotlin UserScripts.kt), which is cached on the device and
// refreshed weekly; switching it off deletes the cached copy.
// ---------------------------------------------------------------------------

class NeonExtension {
  final String id;
  final int greasyForkId;
  final String name;
  final IconData icon;
  final List<Color> colors;
  final String Function(Strings t) description;
  final String Function(Strings t) sites;
  final bool desktopHint;
  const NeonExtension({
    required this.id,
    required this.greasyForkId,
    required this.name,
    required this.icon,
    required this.colors,
    required this.description,
    required this.sites,
    this.desktopHint = false,
  });

  /// Greasy Fork's code URL (the file name part is not checked).
  String get codeUrl =>
      'https://update.greasyfork.org/scripts/$greasyForkId/${Uri.encodeComponent(name)}.user.js';

  static final all = <NeonExtension>[
    NeonExtension(
        id: 'remove-web-limits',
        greasyForkId: 14146,
        name: 'Remove web limits',
        icon: Icons.lock_open_rounded,
        colors: GlassPalette.green,
        description: (t) => t.extDescWebLimits,
        sites: (t) => t.allSites),
    NeonExtension(
        id: 'html5-video-tools',
        greasyForkId: 30545,
        name: 'HTML5 Video Playing Tools',
        icon: Icons.slow_motion_video_rounded,
        colors: GlassPalette.red,
        description: (t) => t.extDescVideo,
        sites: (t) => t.extSitesVideo,
        desktopHint: true),
    NeonExtension(
        id: 'autopager',
        greasyForkId: 419215,
        name: 'AutoPager',
        icon: Icons.auto_stories_rounded,
        colors: GlassPalette.indigo,
        description: (t) => t.extDescAutoPager,
        sites: (t) => t.allSites),
    NeonExtension(
        id: 'bypass-all-shortlinks',
        greasyForkId: 431691,
        name: 'Bypass All Shortlinks',
        icon: Icons.link_rounded,
        colors: GlassPalette.orange,
        description: (t) => t.extDescShortlinks,
        sites: (t) => t.extSitesShortlinks),
    NeonExtension(
        id: 'youtube-adb',
        greasyForkId: 459541,
        name: 'youtube-adb',
        icon: Icons.smart_display_rounded,
        colors: GlassPalette.pink,
        description: (t) => t.extDescYoutubeAdb,
        sites: (t) => 'youtube.com'),
    NeonExtension(
        id: 'image-downloader',
        greasyForkId: 419894,
        name: 'Image Downloader',
        icon: Icons.photo_library_rounded,
        colors: GlassPalette.teal,
        description: (t) => t.extDescImages,
        sites: (t) => t.allSites),
    NeonExtension(
        id: 'telegram-media-downloader',
        greasyForkId: 446342,
        name: 'Telegram Media Downloader',
        icon: Icons.send_rounded,
        colors: GlassPalette.blue,
        description: (t) => t.extDescTelegram,
        sites: (t) => 'web.telegram.org'),
    NeonExtension(
        id: 'instagram-download-button',
        greasyForkId: 406535,
        name: 'Instagram Download Button',
        icon: Icons.camera_alt_rounded,
        colors: GlassPalette.violet,
        description: (t) => t.extDescInstagram,
        sites: (t) => 'instagram.com',
        desktopHint: true),
    NeonExtension(
        id: 'dark-mode',
        greasyForkId: 426377,
        name: 'Dark Mode',
        icon: Icons.dark_mode_rounded,
        colors: GlassPalette.slate,
        description: (t) => t.extDescDark,
        sites: (t) => t.allSites),
    NeonExtension(
        id: 'google-play-direct-download',
        greasyForkId: 33005,
        name: 'Direct download from Google Play',
        icon: Icons.shop_rounded,
        colors: GlassPalette.cyan,
        description: (t) => t.extDescPlay,
        sites: (t) => 'play.google.com',
        desktopHint: true),
    // ---- 1.0.4 ----
    NeonExtension(
        id: 'picviewer-ce-plus',
        greasyForkId: 24204,
        name: 'Picviewer CE+',
        icon: Icons.zoom_in_rounded,
        colors: GlassPalette.teal,
        description: (t) => t.extDescPicviewer,
        sites: (t) => t.allSites),
    NeonExtension(
        id: 'adsbypasser',
        greasyForkId: 4881,
        name: 'AdsBypasser',
        icon: Icons.fast_forward_rounded,
        colors: GlassPalette.orange,
        description: (t) => t.extDescAdsBypasser,
        sites: (t) => t.extSitesAdsBypasser),
    NeonExtension(
        id: 'youtube-tools-aio',
        greasyForkId: 460680,
        name: 'Youtube Tools All in one',
        icon: Icons.video_library_rounded,
        colors: GlassPalette.pink,
        description: (t) => t.extDescYoutubeTools,
        sites: (t) => 'www.youtube.com',
        desktopHint: true),
    NeonExtension(
        id: 'download-all-content',
        greasyForkId: 25068,
        name: 'DownloadAllContent',
        icon: Icons.article_rounded,
        colors: GlassPalette.indigo,
        description: (t) => t.extDescDownloadAll,
        sites: (t) => t.allSites),
    NeonExtension(
        id: 'twitter-media-downloader',
        greasyForkId: 423001,
        name: 'Twitter Media Downloader',
        icon: Icons.download_for_offline_rounded,
        colors: GlassPalette.slate,
        description: (t) => t.extDescTwitter,
        sites: (t) => 'x.com · twitter.com'),
    NeonExtension(
        id: 'searchjumper',
        greasyForkId: 445274,
        name: 'SearchJumper',
        icon: Icons.travel_explore_rounded,
        colors: GlassPalette.blue,
        description: (t) => t.extDescSearchJumper,
        sites: (t) => t.allSites),
    NeonExtension(
        id: 'auto-close-youtube-ads',
        greasyForkId: 9165,
        name: 'Auto Close YouTube Ads',
        icon: Icons.skip_next_rounded,
        colors: GlassPalette.amber,
        description: (t) => t.extDescAutoCloseAds,
        sites: (t) => 'youtube.com',
        desktopHint: true),
    NeonExtension(
        id: 'youtube-subtitle-downloader',
        greasyForkId: 5368,
        name: 'Youtube Subtitle Downloader',
        icon: Icons.closed_caption_rounded,
        colors: GlassPalette.violet,
        description: (t) => t.extDescSubtitles,
        sites: (t) => 'youtube.com',
        desktopHint: true),
    NeonExtension(
        id: 'download-original-picture',
        greasyForkId: 396746,
        name: 'Download Original Picture',
        icon: Icons.high_quality_rounded,
        colors: GlassPalette.green,
        description: (t) => t.extDescOriginalPic,
        sites: (t) => t.extSitesOriginalPic),
  ];
}

class ExtensionsPage extends StatefulWidget {
  final AppSettings settings;
  const ExtensionsPage({super.key, required this.settings});
  @override
  State<ExtensionsPage> createState() => _ExtensionsPageState();
}

class _ExtensionsPageState extends State<ExtensionsPage> {
  AppSettings get s => widget.settings;
  final _busy = <String>{};
  Map<String, Map<String, Object?>> _status = {};

  @override
  void initState() {
    super.initState();
    _loadStatus();
  }

  Future<void> _loadStatus() async {
    final st = await WebBridge.usStatus();
    if (mounted) setState(() => _status = st);
  }

  Future<void> _toggle(NeonExtension e, bool on) async {
    final t = s.t;
    if (_busy.contains(e.id)) return;
    if (!on) {
      s.setUserScript(e.id, false);
      await WebBridge.usRemove(e.id);
      await _loadStatus();
      return;
    }
    setState(() => _busy.add(e.id));
    final r = await WebBridge.usInstall(e.id, e.codeUrl);
    if (!mounted) return;
    setState(() => _busy.remove(e.id));
    if (r['ok'] == true) {
      s.setUserScript(e.id, true);
      _toast(context, t.extEnabled(e.name));
      await _loadStatus();
    } else {
      // The switch stays off.
      _toast(context, t.extFailed(e.name));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = s.t;
    return NeonPage(
      s: s,
      title: t.neonExtensions,
      builder: (context, dark) {
        final fg = Skin.fg(dark);
        final grey = Skin.secondary(dark);
        return ListView(
          padding: EdgeInsets.fromLTRB(
              14, 6, 14, 28 + MediaQuery.paddingOf(context).bottom),
          children: [
            Glass(
              dark: dark,
              radius: 22,
              padding: const EdgeInsets.all(16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  GlassIcon(
                      icon: Icons.extension_rounded,
                      colors: GlassPalette.violet,
                      size: 46),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(t.neonExtensions,
                            style: TextStyle(
                                color: fg,
                                fontSize: 17,
                                fontWeight: FontWeight.w800)),
                        const SizedBox(height: 4),
                        Text(t.extensionsIntro,
                            style: TextStyle(
                                color: grey, fontSize: 13, height: 1.5)),
                        if (!s.javascript)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(t.extJsOff,
                                style: const TextStyle(
                                    color: Color(0xFFFF9F0A),
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    height: 1.5)),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            for (final e in NeonExtension.all) ...[
              _card(e, dark, fg, grey),
              const SizedBox(height: 10),
            ],
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(14, 4, 14, 0),
              child: Text(t.extensionsWarning,
                  style: TextStyle(color: grey, fontSize: 12.5, height: 1.5)),
            ),
          ],
        );
      },
    );
  }

  Widget _card(NeonExtension e, bool dark, Color fg, Color grey) {
    final t = s.t;
    final on = s.userScripts.contains(e.id);
    final busy = _busy.contains(e.id);
    final version = '${_status[e.id]?['version'] ?? ''}';
    return RepaintBoundary(
      child: Glass(
        dark: dark,
        radius: 22,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: busy ? null : () => _toggle(e, !on),
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 8, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  GlassIcon(icon: e.icon, colors: e.colors, size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(e.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textDirection: TextDirection.ltr,
                                  style: TextStyle(
                                      color: fg,
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w700)),
                            ),
                            if (on && version.isNotEmpty)
                              Padding(
                                padding:
                                    const EdgeInsetsDirectional.only(start: 6),
                                child: Text('v$version',
                                    textDirection: TextDirection.ltr,
                                    style: TextStyle(
                                        color: grey,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600)),
                              ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(e.description(t),
                            style: TextStyle(
                                color: fg.withValues(alpha: 0.78),
                                fontSize: 13,
                                height: 1.45)),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Icon(Icons.public_rounded, size: 14, color: grey),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(t.runsOn(e.sites(t)),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      color: grey,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600)),
                            ),
                          ],
                        ),
                        if (e.desktopHint)
                          Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Row(
                              children: [
                                Icon(Icons.desktop_windows_rounded,
                                    size: 13, color: grey),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(t.extDesktopHint,
                                      style: TextStyle(
                                          color: grey, fontSize: 12)),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  SizedBox(
                    width: 60,
                    height: 40,
                    child: Center(
                      child: busy
                          ? SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2.4,
                                  color: Skin.neon ? Skin.neonCyan : s.accent),
                            )
                          : Switch(
                              value: on,
                              activeThumbColor: Colors.white,
                              activeTrackColor:
                                  Skin.neon ? Skin.neonCyan : s.accent,
                              onChanged: (v) => _toggle(e, v),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

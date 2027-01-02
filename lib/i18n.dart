import 'i18n_tables.dart';

/// UI strings for NeonBrowser. Every string is written as English +
/// Persian here; the ten other languages are looked up by the English text
/// in i18n_tables.dart (falling back to English). English is the default;
/// Persian and Arabic are RTL.
/// Same pattern as Neon Message: `final t = Strings.of(code); t.newTab`.
class Strings {
  final String code;
  const Strings(this.code);

  static Strings of(String code) => Strings(code);

  /// Supported languages: code, native name, English name.
  static const List<Map<String, String>> languages = [
    {'code': 'en', 'native': 'English', 'english': 'English'},
    {'code': 'fa', 'native': 'فارسی', 'english': 'Persian'},
    {'code': 'ar', 'native': 'العربية', 'english': 'Arabic'},
    {'code': 'tr', 'native': 'Türkçe', 'english': 'Turkish'},
    {'code': 'de', 'native': 'Deutsch', 'english': 'German'},
    {'code': 'fr', 'native': 'Français', 'english': 'French'},
    {'code': 'es', 'native': 'Español', 'english': 'Spanish'},
    {'code': 'ru', 'native': 'Русский', 'english': 'Russian'},
    {'code': 'zh', 'native': '简体中文', 'english': 'Chinese (Simplified)'},
    {'code': 'hi', 'native': 'हिन्दी', 'english': 'Hindi'},
    {'code': 'pt', 'native': 'Português', 'english': 'Portuguese'},
    {'code': 'ja', 'native': '日本語', 'english': 'Japanese'},
  ];

  bool get isRtl => code == 'fa' || code == 'ar';

  String _p(String en, String fa) {
    if (code == 'en') return en;
    if (code == 'fa') return fa;
    return kTranslations[code]?[en] ?? en;
  }

  /// Like [_p] for templates with {name} placeholders.
  String _f(String en, String fa, Map<String, String> args) {
    var s = _p(en, fa);
    args.forEach((k, v) => s = s.replaceAll('{$k}', v));
    return s;
  }

  /// Native digits for counters in Persian / Arabic UI.
  String n(num value) {
    final s = value.toString();
    final digits = switch (code) {
      'fa' => '۰۱۲۳۴۵۶۷۸۹',
      'ar' => '٠١٢٣٤٥٦٧٨٩',
      _ => '',
    };
    if (digits.isEmpty) return s;
    return s.replaceAllMapped(
        RegExp(r'[0-9]'), (m) => digits[int.parse(m.group(0)!)]);
  }

  /// [n] with thousands separators ("1,284" / "۱٬۲۸۴").
  String nGroup(int value) {
    final raw = value.abs().toString();
    final sep = switch (code) {
      'fa' || 'ar' => '٬',
      'de' || 'es' || 'pt' || 'tr' => '.',
      'fr' || 'ru' => '\u202F',
      _ => ',',
    };
    final b = StringBuffer(value < 0 ? '-' : '');
    for (var i = 0; i < raw.length; i++) {
      if (i > 0 && (raw.length - i) % 3 == 0) b.write(sep);
      b.write(raw[i]);
    }
    return n(0) == '0' ? b.toString() : b.toString().replaceAllMapped(
        RegExp(r'[0-9]'), (m) => n(int.parse(m.group(0)!)));
  }

  String get appName => _p('NeonBrowser', 'نئون براوزر');
  String get tagline => _p('Private by design', 'حریم خصوصی، از پایه');

  // Common
  String get cancel => _p('Cancel', 'لغو');
  String get confirm => _p('Confirm', 'تأیید');
  String get done => _p('Done', 'تمام');
  String get on => _p('On', 'روشن');
  String get off => _p('Off', 'خاموش');
  String get more => _p('More', 'بیشتر');
  String get delete => _p('Delete', 'حذف');

  // Address bar
  String get searchOrUrl =>
      _p('Search or enter address', 'جستجو یا وارد کردن آدرس');
  String get reload => _p('Reload', 'بارگذاری دوباره');
  String get stop => _p('Stop', 'توقف');
  String get clear => _p('Clear', 'پاک کردن');
  String get secure => _p('Connection is secure', 'اتصال امن است');
  String get notSecure => _p('Connection is not secure', 'اتصال امن نیست');
  String get suggestionHistory => _p('History', 'تاریخچه');
  String get suggestionBookmark => _p('Bookmark', 'نشانک');
  String searchWith(String engine) =>
      _f('Search with {e}', 'جستجو با {e}', {'e': engine});

  // Tabs
  String get tabs => _p('Tabs', 'زبانه‌ها');
  String get privateTabs => _p('Private', 'خصوصی');
  String get newTab => _p('New tab', 'زبانه جدید');
  String get newPrivateTab => _p('New private tab', 'زبانه خصوصی جدید');
  String get closeTab => _p('Close tab', 'بستن زبانه');
  String get closeAllTabs => _p('Close all', 'بستن همه');
  String get noTabs => _p('No open tabs', 'زبانه‌ای باز نیست');
  String get noPrivateTabs =>
      _p('No private tabs open', 'زبانه خصوصی بازی نیست');
  String get blankTab => _p('Start page', 'صفحه شروع');
  String get privateTab => _p('Private tab', 'زبانه خصوصی');
  String get privateIntro => _p(
      'Pages you open in private tabs leave no history, and their cookies, cache and site data are deleted when you close the last private tab.',
      'صفحه‌هایی که در زبانه خصوصی باز می‌کنی در تاریخچه نمی‌مانند و کوکی، کش و داده‌های سایت با بستن آخرین زبانه خصوصی پاک می‌شوند.');
  String get privateLimited => _p(
      'This Android WebView is too old to keep private-tab cookies separate. History and cache are still not kept.',
      'این نسخه از WebView اندروید نمی‌تواند کوکی‌های زبانه خصوصی را جدا نگه دارد؛ ولی تاریخچه و کش ذخیره نمی‌شوند.');

  // Menu
  String get back => _p('Back', 'عقب');
  String get forward => _p('Forward', 'جلو');
  String get bookmarks => _p('Bookmarks', 'نشانک‌ها');
  String get history => _p('History', 'تاریخچه');
  String get downloads => _p('Downloads', 'دانلودها');
  String get addBookmark => _p('Add bookmark', 'افزودن نشانک');
  String get removeBookmark => _p('Remove bookmark', 'حذف نشانک');
  String get bookmarkAdded => _p('Bookmark added', 'نشانک اضافه شد');
  String get bookmarkRemoved => _p('Bookmark removed', 'نشانک حذف شد');
  String get findInPage => _p('Find in page', 'جستجو در صفحه');
  String get readerMode => _p('Reader mode', 'حالت مطالعه');
  String get desktopSite => _p('Desktop site', 'نسخه دسکتاپ');
  String get pageBelowBar => _p('Page below bar', 'صفحه زیر نوار');
  String get share => _p('Share', 'اشتراک‌گذاری');
  String get settings => _p('Settings', 'تنظیمات');
  String get devToolsConsole => _p('DevTools console', 'کنسول DevTools');
  String get fire => _p('Clear all data', 'پاک‌کردن همه داده‌ها');
  String get fireBody => _p(
      'Closes every tab and deletes cookies, cache, history and site storage. Bookmarks stay.',
      'همه زبانه‌ها بسته می‌شوند و کوکی‌ها، کش، تاریخچه و داده‌های سایت‌ها پاک می‌شوند. نشانک‌ها می‌مانند.');
  String get fireConfirm => _p('Clear', 'پاک کن');
  String get fireDone => _p('All data cleared', 'همه داده‌ها پاک شد');
  String get logout => _p('Log out', 'خروج از حساب');
  String get logoutBody => _p(
      'Closes every tab and resets the browsing session: cookies, cache, site storage and history are wiped. Bookmarks, downloads and settings stay.',
      'همه زبانه‌ها بسته می‌شوند و نشست مرور بازنشانی می‌شود: کوکی‌ها، کش، داده‌های سایت‌ها و تاریخچه پاک می‌شوند. نشانک‌ها، دانلودها و تنظیمات می‌مانند.');
  String get logoutConfirm => _p('Log out', 'خروج');
  String get logoutDone => _p('Session reset', 'نشست بازنشانی شد');

  // Find
  String get findHint => _p('Find in page', 'جستجو در صفحه');
  String matches(int active, int total) =>
      total == 0 ? n(0) : '${n(active)}/${n(total)}';

  // Site sheet / privacy
  String get trackersBlocked => _p('Trackers blocked', 'ردیاب مسدودشده');
  String trackersOnPage(int count) => count == 0
      ? _p('No trackers found on this page', 'ردیابی در این صفحه پیدا نشد')
      : _f('{n} trackers blocked on this page',
          '{n} ردیاب در این صفحه مسدود شد', {'n': n(count)});
  String get siteProtection =>
      _p('Tracker protection on this site', 'محافظت از ردیاب در این سایت');
  String get siteProtectionOffHint => _p(
      'Turned off for this site. Trackers and ads here are allowed.',
      'برای این سایت خاموش است؛ ردیاب‌ها و تبلیغات اینجا مجازند.');
  String get httpsUpgraded => _p('HTTPS by default', 'HTTPS پیش‌فرض');
  String trackersBlockedCount(int count) => _f(
      '{n} trackers blocked', '{n} ردیاب مسدود شد', {'n': nGroup(count)});
  String get privacyReport => _p('Privacy report', 'گزارش حریم خصوصی');
  String get allTime => _p('since you started', 'از ابتدا تاکنون');
  String get noTelemetry => _p('No telemetry', 'بدون تله‌متری');
  String get favorites => _p('Favorites', 'برگزیده‌ها');
  String get noFavorites => _p(
      'Bookmark pages from the menu and they show up here.',
      'صفحه‌ها را از منو نشانک کن تا اینجا دیده شوند.');

  // HTTPS fallback / errors
  String get httpsFailedTitle => _p('No secure version', 'نسخه امن پیدا نشد');
  String httpsFailedBody(String host) => _f(
      'HTTPS did not work for {h}. Load the insecure http:// page anyway?',
      'اتصال HTTPS برای {h} کار نکرد. صفحه ناامن http:// را باز کنم؟',
      {'h': host});
  String get loadInsecure => _p('Load anyway', 'باز کن');
  String get sslError => _p(
      'The site\'s certificate is not valid, so the page was blocked.',
      'گواهی امنیتی سایت معتبر نیست، برای همین صفحه مسدود شد.');
  String get noApp =>
      _p('No app can open this link', 'برنامه‌ای برای باز کردن این پیوند نیست');

  // Long-press menu
  String get openInNewTab => _p('Open in new tab', 'باز کردن در زبانه جدید');
  String get openInPrivateTab =>
      _p('Open in private tab', 'باز کردن در زبانه خصوصی');
  String get copyLink => _p('Copy link', 'کپی پیوند');
  String get linkCopied => _p('Link copied', 'پیوند کپی شد');
  String get shareLink => _p('Share link', 'اشتراک پیوند');
  String get openImage => _p('Open image', 'باز کردن تصویر');
  String get downloadImage => _p('Download image', 'دانلود تصویر');

  // Downloads
  String downloadStarted(String name) =>
      _f('Downloading {f}', 'در حال دانلود {f}', {'f': name});
  String get downloadFailed =>
      _p('This file can\'t be downloaded', 'این فایل قابل دانلود نیست');
  String get noDownloads => _p('No downloads yet', 'هنوز دانلودی نیست');
  String get dlDone => _p('Completed', 'کامل شد');
  String get dlFailed => _p('Failed', 'ناموفق');
  String get dlPaused => _p('Paused', 'متوقف');
  String get dlPending => _p('Waiting', 'در صف');
  String get dlRunning => _p('Downloading', 'در حال دانلود');
  String get open => _p('Open', 'باز کردن');
  String get remove => _p('Remove', 'حذف');
  String get cantOpen =>
      _p('No app can open this file', 'برنامه‌ای برای باز کردن این فایل نیست');

  // History / bookmarks
  String get noHistory => _p('No history yet', 'تاریخچه‌ای نیست');
  String get noBookmarks => _p('No bookmarks yet', 'هنوز نشانکی نیست');
  String get clearHistory => _p('Clear history', 'پاک کردن تاریخچه');
  String get clearHistoryBody => _p(
      'Every visited page is removed from history.',
      'همه صفحه‌های بازدیدشده از تاریخچه حذف می‌شوند.');
  String get searchHistory => _p('Search history', 'جستجو در تاریخچه');
  String get today => _p('Today', 'امروز');
  String get yesterday => _p('Yesterday', 'دیروز');
  String get earlier => _p('Earlier', 'قبل‌تر');

  // Reader
  String get readerEmpty => _p(
      'Reader mode could not find an article on this page.',
      'حالت مطالعه مقاله‌ای در این صفحه پیدا نکرد.');
  String get textSize => _p('Text size', 'اندازه متن');
  String get textSizeHint => _p(
      'Zooms the text of web pages (applies to every site, 50%–200%).',
      'متن صفحات وب بزرگ‌نمایی می‌شود (برای همه سایت‌ها، ٪۵۰ تا ٪۲۰۰).');

  // Settings
  String get display => _p('Appearance', 'ظاهر');
  String get language => _p('Language', 'زبان');
  String get theme => _p('Theme', 'حالت نمایش');
  String get themeSystem => _p('System', 'سیستم');
  String get themeLight => _p('Light', 'روشن');
  String get themeDark => _p('Dark', 'تیره');
  String get skin => _p('Skin', 'پوسته');
  String get skinLiquid => _p('Liquid Glass', 'شیشه مایع');
  String get skinMinimal => _p('Minimal', 'مینیمال');
  String get skinNeon => _p('Neon', 'نئون');
  String get wallpaper => _p('Wallpaper', 'پس‌زمینه');
  String get wpIos26 => _p('iOS 26', 'iOS 26');
  String get wpWhite => _p('White', 'سفید');
  String get wpGrey => _p('Grey', 'خاکستری');
  String get wpDark => _p('Dark', 'تیره');
  String get wpAurora => _p('Aurora', 'شفق');
  String get wpGallery => _p('Gallery', 'گالری');
  String get accent => _p('Accent color', 'رنگ اصلی');
  String get glassIntensity => _p('Glass intensity', 'شدت شیشه');
  String get clearOnExit => _p('Clear data on exit', 'پاک‌سازی داده‌ها هنگام خروج');
  String get clearOnExitHint => _p(
      'When the app is closed or sent to the background, cookies, cache, site storage and history are wiped automatically. Bookmarks, downloads and settings stay.',
      'وقتی برنامه بسته یا به پس‌زمینه فرستاده شود، کوکی‌ها، کش، داده‌های سایت‌ها و تاریخچه خودکار پاک می‌شوند. نشانک‌ها، دانلودها و تنظیمات می‌مانند.');

  String get searchSection => _p('Search', 'جستجو');
  String get searchEngine => _p('Search engine', 'موتور جستجو');
  String get suggestions => _p(
      'Suggestions from history & bookmarks', 'پیشنهاد از تاریخچه و نشانک‌ها');
  String get suggestionsHint => _p(
      'Suggestions are made on your phone; nothing you type is sent anywhere until you press Go.',
      'پیشنهادها روی همین گوشی ساخته می‌شوند؛ تا «برو» را نزنی چیزی ارسال نمی‌شود.');

  String get privacy => _p('Privacy & security', 'حریم خصوصی و امنیت');
  String get blockTrackers =>
      _p('Block trackers & ads', 'مسدودسازی ردیاب‌ها و تبلیغات');
  String blockTrackersHint(int size) => _f(
      'Stops {n}known tracker and ad domains (EasyList + EasyPrivacy) before they load.',
      '{n}دامنه شناخته‌شده ردیاب و تبلیغات (EasyList و EasyPrivacy) پیش از بارگذاری مسدود می‌شوند.',
      {'n': size > 0 ? '${n(size)} ' : ''});
  String get httpsOnly => _p('HTTPS by default', 'HTTPS به‌صورت پیش‌فرض');
  String get httpsOnlyHint => _p(
      'Upgrades http:// links to https:// and asks before opening an insecure page.',
      'پیوندهای http:// را به https:// ارتقا می‌دهد و پیش از باز کردن صفحه ناامن می‌پرسد.');
  String get doh => _p('DNS over HTTPS', 'DNS روی HTTPS');
  String get dohHint => _p(
      'Looks every site up through the encrypted resolver chosen below, while pages still load through the fast built-in engine (cache, HTTP/2).',
      'نام همه سایت‌ها از طریق سرور رمزنگاری‌شده‌ای که پایین انتخاب می‌کنی پیدا می‌شود و صفحه‌ها همچنان با موتور سریع داخلی (کش، HTTP/2) باز می‌شوند.');
  String get speedMode => _p('Speed mode', 'حالت سرعت');
  String get speedModeHint => _p(
      'Skips heavy third-party web fonts and social widgets, and warms up the connection to the page you are typing.',
      'فونت‌های وب سنگین و ابزارک‌های شبکه‌های اجتماعی سایت‌های دیگر را رد می‌کند و اتصال به صفحه‌ای که تایپ می‌کنی را از قبل آماده می‌کند.');
  String get dnsProvider => _p('DNS provider', 'ارائه‌دهنده DNS');
  String get custom => _p('Custom…', 'سفارشی…');
  String get customDohTitle => _p('Custom DoH server', 'سرور DoH سفارشی');
  String get customDohHint => _p(
      'Enter the full DNS-over-HTTPS address, e.g. https://dns.example.com/dns-query',
      'آدرس کامل DNS روی HTTPS را وارد کن، مثلاً https://dns.example.com/dns-query');
  String get invalidDohUrl =>
      _p('That is not a valid https:// address', 'این آدرس https:// معتبر نیست');
  String get antiFingerprint => _p('Anti-fingerprinting', 'ضد انگشت‌نگاری');
  String get antiFingerprintHint => _p(
      'Generic user agent and hardware values, noise on canvas reads, generic WebGL, WebRTC off. Some sites may break.',
      'شناسه مرورگر و مشخصات سخت‌افزار عمومی، نویز روی خواندن canvas، WebGL عمومی و خاموش‌کردن WebRTC. ممکن است بعضی سایت‌ها درست کار نکنند.');
  String get thirdPartyCookies =>
      _p('Block third-party cookies', 'مسدودسازی کوکی‌های شخص ثالث');
  String get javascript => _p('JavaScript', 'جاوااسکریپت');
  String get noTelemetryHint => _p(
      'NeonBrowser has no analytics or crash reporting, and opts its WebView out of Google usage metrics.',
      'نئون براوزر هیچ آمارگیر یا گزارش خطایی ندارد و WebView خود را از ارسال آمار به گوگل خارج می‌کند.');

  String get websites => _p('Websites', 'وب‌سایت‌ها');
  String get webDark => _p('Dark mode for websites', 'حالت تیره برای سایت‌ها');
  String get webDarkHint => _p(
      'Darkens pages that have no dark theme of their own. Applies to new tabs.',
      'صفحه‌هایی را که حالت تیره ندارند تیره می‌کند. روی زبانه‌های جدید اعمال می‌شود.');
  String get webDarkUnsupported => _p('Needs a newer Android System WebView.',
      'به نسخه جدیدتر Android System WebView نیاز دارد.');
  String get defaultBrowser => _p('Set as default browser', 'مرورگر پیش‌فرض');

  String get appTracking =>
      _p('App Tracking Protection', 'محافظت از ردیابی برنامه‌ها');
  String get beta => _p('BETA', 'آزمایشی');
  String get appTrackingHint => _p(
      'A local VPN that only sees DNS lookups and blocks tracker domains inside your other apps. Other lookups are sent encrypted to your chosen DNS provider. Apps with their own secure DNS, and Private DNS in strict mode, bypass it.',
      'یک VPN محلی که فقط درخواست‌های DNS را می‌بیند و دامنه‌های ردیاب را در برنامه‌های دیگر مسدود می‌کند. بقیه پرسش‌ها رمزنگاری‌شده به ارائه‌دهنده DNS انتخابی تو فرستاده می‌شوند. برنامه‌هایی با DNS امن اختصاصی و «DNS خصوصی» در حالت سخت‌گیرانه از آن عبور می‌کنند.');
  String appTrackingBlocked(int count) => _f(
      '{n} tracking attempts blocked in apps',
      '{n} تلاش ردیابی در برنامه‌ها مسدود شد', {'n': n(count)});
  String get vpnDenied =>
      _p('VPN permission was not granted', 'مجوز VPN داده نشد');

  String get emailProtection => _p('Email Protection', 'محافظت از ایمیل');
  String get comingSoon => _p('Coming soon', 'به‌زودی');
  String get emailHint => _p(
      'Private forwarding addresses that strip trackers from your email. It needs a relay server and arrives in a later version.',
      'آدرس‌های ایمیل خصوصی که ردیاب‌ها را از ایمیل‌هایت حذف می‌کنند. به یک سرور واسط نیاز دارد و در نسخه‌های بعدی می‌آید.');

  String get developer => _p('Developer', 'توسعه‌دهنده');
  String get devTools => _p('Web DevTools', 'ابزار توسعه وب');
  String get devToolsHint => _p(
      'Enables remote debugging (chrome://inspect on a computer) and the in-page console in the menu.',
      'اشکال‌زدایی از راه دور (chrome://inspect روی کامپیوتر) و کنسول درون صفحه در منو فعال می‌شود.');

  String get about => _p('About', 'درباره');
  String get developedBy => _p('Developer', 'توسعه‌دهنده');
  String get telegramChannel => _p('Telegram channel', 'کانال تلگرام');
  String get githubRepo => _p('GitHub', 'گیت‌هاب');
  String get version => _p('Version', 'نسخه');
  String get engine => _p('Engine', 'موتور');
  String get engineValue => _p(
      'Chromium (Android System WebView)', 'کرومیوم (Android System WebView)');
  String get openSource => _p('Tracker lists: EasyList & EasyPrivacy',
      'فهرست ردیاب‌ها: EasyList و EasyPrivacy');

  // Top bar / home page
  String get home => _p('Home', 'خانه');
  String get addShortcut => _p('Add', 'افزودن');
  String get edit => _p('Edit', 'ویرایش');
  String get save => _p('Save', 'ذخیره');
  String get name => _p('Name', 'نام');
  String get address => _p('Address', 'آدرس');
  String get background => _p('Background', 'پس‌زمینه');
  String get wpLiquid => _p('Liquid', 'مایع');
  String get wpSoftGrey => _p('Soft grey', 'خاکستری روشن');
  String get onLaunch => _p('On app launch', 'هنگام باز شدن برنامه');
  String get launchLastTab => _p('Show last tab', 'نمایش آخرین زبانه');
  String get launchHome => _p('Show home page', 'نمایش صفحه خانه');

  // Downloads
  String get pause => _p('Pause', 'توقف موقت');
  String get resume => _p('Resume', 'ادامه');

  // Passwords
  String get passwords => _p('Passwords', 'گذرواژه‌ها');
  String get savedPasswords => _p('Saved passwords', 'گذرواژه‌های ذخیره‌شده');
  String get offerSavePasswords =>
      _p('Save & fill passwords', 'ذخیره و پرکردن گذرواژه‌ها');
  String get offerSavePasswordsHint => _p(
      'Offers to save a password after you sign in. Next time on the same site it suggests it, and fills it only when you tap.',
      'پس از ورود به سایت پیشنهاد ذخیره گذرواژه می‌دهد و دفعه بعد در همان سایت پیشنهاد پرکردن می‌دهد؛ فقط با لمس شما پر می‌شود.');
  String get savePasswordQ => _p('Save password?', 'گذرواژه ذخیره شود؟');
  String get updatePasswordQ =>
      _p('Update password?', 'گذرواژه به‌روز شود؟');
  String get update => _p('Update', 'به‌روزرسانی');
  String get notNow => _p('Not now', 'الان نه');
  String get passwordSaved => _p('Password saved', 'گذرواژه ذخیره شد');
  String get chooseAccount => _p('Sign in as', 'ورود با');
  String get fillPassword => _p('Fill password', 'پرکردن گذرواژه');
  String get username => _p('Username', 'نام کاربری');
  String get password => _p('Password', 'گذرواژه');
  String get copyUsername => _p('Copy username', 'کپی نام کاربری');
  String get copyPassword => _p('Copy password', 'کپی گذرواژه');
  String get copied => _p('Copied', 'کپی شد');
  String get show => _p('Show', 'نمایش');
  String get noPasswords =>
      _p('No saved passwords yet', 'هنوز گذرواژه‌ای ذخیره نشده');
  String get noResults => _p('No results', 'نتیجه‌ای نیست');
  String get searchPasswords => _p('Search passwords', 'جستجوی گذرواژه‌ها');
  String get deletePasswordQ =>
      _p('Delete this password?', 'این گذرواژه حذف شود؟');
  String get noScreenLock => _p(
      'Set a screen lock on your phone to view saved passwords',
      'برای دیدن گذرواژه‌ها یک قفل صفحه روی گوشی تنظیم کن');
  String get authTitle => _p('Verify it\'s you', 'تأیید هویت');
  String get authCanceled =>
      _p('Verification canceled', 'تأیید هویت لغو شد');
  String get authFailed =>
      _p('Couldn\'t verify it\'s you', 'تأیید هویت انجام نشد');
  String get passwordCopied => _p('Password copied', 'گذرواژه کپی شد');
  String get passwordsHint => _p(
      'Passwords never leave this phone: no sync, no cloud. They are encrypted with a key kept in Android\'s secure hardware, and viewing or copying one asks for your fingerprint, face or screen lock.',
      'گذرواژه‌ها هرگز از این گوشی خارج نمی‌شوند: بدون همگام‌سازی و بدون فضای ابری. با کلیدی در سخت‌افزار امن اندروید رمزنگاری می‌شوند و دیدن یا کپی کردنشان اثر انگشت، چهره یا قفل صفحه را می‌خواهد.');

  // 1.0.3: Neon Extensions, font
  String get neonExtensions =>
      _p('Neon Extensions',
          'نئون اکستنشن');
  String get extensionsIntro =>
      _p('Userscripts from Greasy Fork. A script is downloaded when you switch it on, kept on this device and refreshed weekly.',
          'اسکریپت‌های کاربری از Greasy Fork. هر اسکریپت با روشن کردنش دانلود می‌شود، روی همین دستگاه می‌ماند و هر هفته به‌روز می‌شود.');
  String get extensionsWarning =>
      _p('Extensions are third-party code that runs on the sites listed. Turn on only what you need.',
          'افزونه‌ها کد شخص ثالث‌اند و روی سایت‌های ذکرشده اجرا می‌شوند. فقط آن‌هایی را که لازم داری روشن کن.');
  String runsOn(String s) => _f('Runs on: {s}',
      'اجرا روی: {s}', {'s': s});
  String get allSites =>
      _p('All sites',
          'همه سایت‌ها');
  String extFailed(String n) => _f('Couldn\'t download {n}. Check your connection and try again.',
      'دانلود {n} انجام نشد. اتصال را بررسی کن و دوباره امتحان کن.', {'n': n});
  String extEnabled(String n) => _f('{n} is on. Reload a page to use it.',
      '{n} روشن شد. برای استفاده صفحه را دوباره بارگذاری کن.', {'n': n});
  String get extDownloading =>
      _p('Downloading…',
          'در حال دانلود…');
  String get extJsOff =>
      _p('JavaScript is off in Settings, so extensions can\'t run.',
          'جاوااسکریپت در تنظیمات خاموش است، پس افزونه‌ها اجرا نمی‌شوند.');
  String get extensionCommands =>
      _p('Extension commands',
          'فرمان‌های افزونه');
  String get font =>
      _p('Font',
          'فونت');
  String get fontSystem =>
      _p('System default',
          'پیش‌فرض سیستم');
  String get extDescWebLimits =>
      _p('Unlocks copy, text selection and right-click on sites that block them.',
          'قفل کپی، انتخاب متن و کلیک راست را در سایت‌هایی که آن را بسته‌اند باز می‌کند.');
  String get extDescVideo =>
      _p('Playback speed, picture-in-picture, screenshots and shortcuts for web videos.',
          'سرعت پخش، تصویر در تصویر، اسکرین‌شات و میان‌برها برای ویدیوهای وب.');
  String get extSitesVideo =>
      _p('YouTube, Twitch, Bilibili and other video sites',
          'یوتیوب، توییچ، بیلیبیلی و دیگر سایت‌های ویدیو');
  String get extDescAutoPager =>
      _p('Loads the next page at the bottom as you scroll, so you never tap "Next".',
          'با اسکرول، صفحه بعد را خودکار به پایین اضافه می‌کند؛ دیگر لازم نیست «بعدی» را بزنی.');
  String get extDescShortlinks =>
      _p('Skips link shorteners, countdowns and ad gateways to reach the real link.',
          'از لینک‌کوتاه‌کن‌ها، شمارش معکوس‌ها و صفحه‌های تبلیغاتی رد می‌شود و به لینک اصلی می‌رسد.');
  String get extSitesShortlinks =>
      _p('Link shortener sites',
          'سایت‌های لینک‌کوتاه‌کن');
  String get extDescYoutubeAdb =>
      _p('Removes YouTube ads, including video ads.',
          'تبلیغات یوتیوب، از جمله تبلیغات ویدیویی، را حذف می‌کند.');
  String get extDescImages =>
      _p('Finds every image on a page and saves them one by one or as a ZIP.',
          'همه تصاویر صفحه را پیدا می‌کند و تک‌تک یا به‌صورت ZIP ذخیره می‌کند.');
  String get extDescTelegram =>
      _p('Download photos, videos and voice messages in Telegram Web, even from restricted channels.',
          'دانلود عکس، ویدیو و پیام صوتی در تلگرام وب، حتی از کانال‌های محدودشده.');
  String get extDescInstagram =>
      _p('Adds download buttons to Instagram posts, stories and profile photos.',
          'به پست‌ها، استوری‌ها و عکس پروفایل اینستاگرام دکمه دانلود اضافه می‌کند.');
  String get extDescDark =>
      _p('A dark, easy-on-the-eyes mode for every website.',
          'حالت تیره و راحت برای چشم، برای همه وب‌سایت‌ها.');
  String get extDescPlay =>
      _p('Adds APK download buttons (APKPure, APKMirror…) to Google Play app pages.',
          'به صفحه برنامه‌ها در گوگل‌پلی دکمه‌های دانلود مستقیم APK (APKPure، APKMirror و…) اضافه می‌کند.');
  String get extDesktopHint =>
      _p('Works best with Desktop site on.',
          'با «نسخه دسکتاپ» بهتر کار می‌کند.');

  // 1.0.4: nine more Neon Extensions
  String get extDescPicviewer =>
      _p('Opens images large with zoom and rotate, and saves all images of a page.',
          'تصاویر را بزرگ با زوم و چرخش نشان می‌دهد و همه تصاویر صفحه را ذخیره می‌کند.');
  String get extDescAdsBypasser =>
      _p('Skips countdowns and ad pages on link and image hosts.',
          'از شمارش معکوس و صفحه‌های تبلیغاتی سایت‌های لینک و میزبان تصویر رد می‌شود.');
  String get extSitesAdsBypasser =>
      _p('Ad link and image host sites',
          'سایت‌های لینک تبلیغاتی و میزبان تصویر');
  String get extDescYoutubeTools =>
      _p('Download buttons (MP3 / MP4 through an online converter) and Return YouTube Dislike counts.',
          'دکمه‌های دانلود (MP3 / MP4 از طریق مبدل آنلاین) و نمایش تعداد دیس‌لایک‌ها.');
  String get extDescDownloadAll =>
      _p('Saves the main text of a page, or a whole online novel chapter by chapter, as a TXT file.',
          'متن اصلی صفحه یا یک رمان آنلاین را فصل به فصل به‌صورت فایل TXT ذخیره می‌کند.');
  String get extDescTwitter =>
      _p('Adds a download button to images and videos in X (Twitter) posts.',
          'به عکس‌ها و ویدیوهای پست‌های ایکس (توییتر) دکمه دانلود اضافه می‌کند.');
  String get extDescSearchJumper =>
      _p('Search the selected text or the current query on many other search engines.',
          'متن انتخاب‌شده یا عبارت جستجو را با یک لمس در موتورهای جستجوی دیگر جستجو می‌کند.');
  String get extDescAutoCloseAds =>
      _p('Skips YouTube video ads as soon as possible and mutes them meanwhile.',
          'تبلیغات ویدیویی یوتیوب را در اولین فرصت رد می‌کند و تا آن موقع بی‌صدا می‌کند.');
  String get extDescSubtitles =>
      _p('Downloads YouTube subtitles and auto captions as SRT files.',
          'زیرنویس‌ها و زیرنویس خودکار یوتیوب را به‌صورت فایل SRT دانلود می‌کند.');
  String get extDescOriginalPic =>
      _p('Opens or downloads images in their original quality on social sites.',
          'تصاویر را در سایت‌های اجتماعی با کیفیت اصلی باز یا دانلود می‌کند.');
  String get extSitesOriginalPic =>
      _p('X, Instagram, TikTok, Weibo, Bing, Medium and more',
          'ایکس، اینستاگرام، تیک‌تاک، ویبو، بینگ، مدیوم و بیشتر');

  // 1.0.4: Page translation
  /// Languages pages can be translated into: code, native, English, Persian.
  static const List<List<String>> translateLanguages = [
    ['en', 'English', 'English', 'انگلیسی'],
    ['fa', 'فارسی', 'Persian', 'فارسی'],
    ['ar', 'العربية', 'Arabic', 'عربی'],
    ['tr', 'Türkçe', 'Turkish', 'ترکی'],
    ['de', 'Deutsch', 'German', 'آلمانی'],
    ['fr', 'Français', 'French', 'فرانسوی'],
    ['es', 'Español', 'Spanish', 'اسپانیایی'],
    ['it', 'Italiano', 'Italian', 'ایتالیایی'],
    ['pt', 'Português', 'Portuguese', 'پرتغالی'],
    ['ru', 'Русский', 'Russian', 'روسی'],
    ['uk', 'Українська', 'Ukrainian', 'اوکراینی'],
    ['zh', '中文', 'Chinese', 'چینی'],
    ['ja', '日本語', 'Japanese', 'ژاپنی'],
    ['ko', '한국어', 'Korean', 'کره‌ای'],
    ['hi', 'हिन्दी', 'Hindi', 'هندی'],
    ['ur', 'اردو', 'Urdu', 'اردو'],
    ['he', 'עברית', 'Hebrew', 'عبری'],
    ['nl', 'Nederlands', 'Dutch', 'هلندی'],
    ['pl', 'Polski', 'Polish', 'لهستانی'],
    ['sv', 'Svenska', 'Swedish', 'سوئدی'],
    ['id', 'Bahasa Indonesia', 'Indonesian', 'اندونزیایی'],
    ['ms', 'Bahasa Melayu', 'Malay', 'مالایی'],
    ['vi', 'Tiếng Việt', 'Vietnamese', 'ویتنامی'],
    ['th', 'ไทย', 'Thai', 'تایلندی'],
    ['el', 'Ελληνικά', 'Greek', 'یونانی'],
    ['ps', 'پښتو', 'Pashto', 'پشتو'],
    ['ku', 'Kurdî', 'Kurdish', 'کردی'],
    ['az', 'Azərbaycan', 'Azerbaijani', 'آذربایجانی'],
    ['hy', 'Հայերեն', 'Armenian', 'ارمنی'],
    ['ka', 'ქართული', 'Georgian', 'گرجی'],
  ];

  /// Name of language [lang] in this UI language (Persian names for fa,
  /// English names elsewhere; the code itself when unknown).
  String langName(String lang) {
    for (final l in translateLanguages) {
      if (l[0] == lang) return code == 'fa' ? l[3] : l[2];
    }
    return lang.toUpperCase();
  }

  String get translatePage => _p('Translate page', 'ترجمهٔ صفحه');
  String get showOriginal => _p('Show original', 'نمایش متن اصلی');
  String get translating => _p('Translating…', 'در حال ترجمه…');
  String translateOfferQ(String lang) => _f('Translate this page to {l}?',
      'این صفحه به {l} ترجمه شود؟', {'l': lang});
  String get translateAction => _p('Translate', 'ترجمه');
  String translatedTo(String lang) =>
      _f('Translated to {l}', 'ترجمه‌شده به {l}', {'l': lang});
  String translatedFromTo(String from, String to) => _f(
      'Translated from {f} to {t}',
      'ترجمه از {f} به {t}',
      {'f': from, 't': to});
  String alwaysTranslate(String lang) =>
      _f('Always translate {l}', 'همیشه {l} را ترجمه کن', {'l': lang});
  String neverTranslateLang(String lang) =>
      _f('Never translate {l}', 'هرگز {l} را ترجمه نکن', {'l': lang});
  String get neverTranslateSite =>
      _p('Never translate this site', 'هرگز این سایت را ترجمه نکن');
  String get translateFailed => _p(
      'Couldn\'t translate this page. Check your connection and try again.',
      'ترجمهٔ این صفحه انجام نشد. اتصال را بررسی کن و دوباره امتحان کن.');
  String get translateUnavailable => _p(
      'Translation isn\'t available on this page.',
      'ترجمه برای این صفحه در دسترس نیست.');
  String get translateNeedsJs => _p(
      'Translation needs JavaScript, which is off in Settings.',
      'ترجمه به جاوااسکریپت نیاز دارد که در تنظیمات خاموش است.');
  String get translation => _p('Translation', 'ترجمه');
  String get translateInto => _p('Translate into', 'ترجمه به');
  String appLanguageOption(String lang) =>
      _f('App language ({l})', 'زبان برنامه ({l})', {'l': lang});
  String get offerTranslate =>
      _p('Offer to translate', 'پیشنهاد ترجمه');
  String get offerTranslateHint => _p(
      'Suggests translating pages written in another language. If a page doesn\'t say which language it is in, a short sample of its text is sent to Google to find out.',
      'برای صفحه‌هایی که به زبان دیگری هستند پیشنهاد ترجمه می‌دهد. اگر صفحه زبانش را مشخص نکرده باشد، نمونهٔ کوتاهی از متنش برای تشخیص زبان به گوگل فرستاده می‌شود.');
  String get alwaysTranslateList =>
      _p('Always translate', 'همیشه ترجمه شود');
  String get neverTranslateLangList =>
      _p('Never translate languages', 'زبان‌هایی که ترجمه نشوند');
  String get neverTranslateSiteList =>
      _p('Never translate sites', 'سایت‌هایی که ترجمه نشوند');
  String get resetTranslateChoices =>
      _p('Reset translation choices', 'بازنشانی انتخاب‌های ترجمه');
  String get translateChoicesReset =>
      _p('Translation choices reset', 'انتخاب‌های ترجمه بازنشانی شد');
  String get noneYet => _p('None', 'هیچ');
  String get removeFromList => _p('Tap one to remove it', 'برای حذف، رویش بزن');
  String get translatePrivacyHint => _p(
      'Translation uses Google Translate. Page text is sent to Google only when a page is translated (when you tap Translate, or for a language you set to always translate). Private tabs are never translated automatically; YouTube pages are not translated.',
      'ترجمه با Google Translate انجام می‌شود. متن صفحه فقط هنگام ترجمه به گوگل فرستاده می‌شود (وقتی «ترجمه» را بزنی یا برای زبانی که همیشه ترجمه می‌شود). زبانه‌های خصوصی هیچ‌وقت خودکار ترجمه نمی‌شوند و صفحه‌های یوتیوب ترجمه نمی‌شوند.');

  // ---- 1.1.0 features ----
  /// Feature 1: crashed tab error card (Reload reuses the common [reload]).
  String get tabCrashed => _p('This page crashed', 'این صفحه خراب شد');
  String get tabCrashedBody => _p(
      'Only this tab was affected; your other tabs are still running.',
      'فقط همین زبانه دچار مشکل شده؛ بقیه زبانه‌ها به کار خود ادامه می‌دهند.');
  String get reloadFailed => _p('Could not reload', 'بارگذاری دوباره ممکن نشد');
  /// Feature 5: tracker list auto-update status.
  String get blocklistUpdated =>
      _p('Tracker list updated', 'به‌روزرسانی فهرست ردیاب‌ها');
  String get never => _p('Never', 'هرگز');
  /// Feature 7: per-site settings sheet (JS / cookies / desktop / translate).
  String get siteJs => _p('JavaScript', 'جاوااسکریپت');
  String get siteDefault => _p('Default', 'پیش‌فرض');
  String get siteReset => _p('Reset for this site', 'بازنشانی برای این سایت');
  /// Feature 8: "Add to Home screen".
  String get addToHome => _p('Add to Home screen', 'افزودن به صفحه اصلی');
  String get addedHome => _p('Added to Home screen', 'به صفحه اصلی اضافه شد');
  /// Feature 9: tab groups.
  String get addToGroup => _p('Add to group', 'افزودن به گروه');
  String get newGroup => _p('New group', 'گروه جدید');
  String get removeFromGroup => _p('Remove from group', 'حذف از گروه');
  String get groupName => _p('Group name', 'نام گروه');
  String get dissolveGroup => _p('Dissolve group', 'منحل کردن گروه');
  String get openGroupTabs => _p('Open group tabs', 'بازکردن زبانه‌های گروه');
  /// Feature 10: bottom address bar.
  String get addressBarBottom =>
      _p('Address bar at bottom', 'نوار آدرس در پایین');
}
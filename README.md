# NeonBrowser — Private Browser for Android · نئون براوزر

<p align="center"><img src="assets/icon.png" width="128" alt="NeonBrowser icon"></p>

<p align="center">
  <img src="assets/screenshots/home.jpg" width="30%" alt="Home">
  <img src="assets/screenshots/menu.jpg" width="30%" alt="Menu">
  <img src="assets/screenshots/settings.jpg" width="30%" alt="Settings">
</p>

**English** · [فارسی](#فارسی)

**Version 1.0.4** (build 11)

🌐 **Website / وبسایت:** [saeedbzdev.cv/neon-browser](https://saeedbzdev.cv/neon-browser/) · [saeedbzdev.github.io](https://saeedbzdev.github.io/)

**NeonBrowser — Private Browser for Android:** a private Android browser on the **Chromium engine** (Android System WebView), dressed in the same iOS 26 **liquid glass** design as Neon Message and Neon Dialer. Flutter UI + Kotlin native core.

## Features

### New in 1.0.4
- **Page translation** (⋯ › Translate page / «ترجمهٔ صفحه»): translates the page's text in place with Google Translate's free endpoint. Requests are made by the app (Kotlin), never by page JavaScript; the page only hands its visible text over in batches and gets the translations written back into the same text nodes and `placeholder` / `title` / `alt` / `aria-label` attributes, so layout, links and scripts keep working. New text added later (infinite feeds, SPA navigation) is picked up by a MutationObserver. **Show original** puts every string back. Persian and other RTL targets get `dir="auto"` on translated blocks. A chip offers to translate pages written in another language (Translate · Always translate *language* · Never translate *language* · Never translate this site). Settings › Translation: target language (default: the app language), offer on/off, the always / never lists and a reset. Not available on YouTube (compatibility mode), `file://` and app pages; private tabs are never offered or auto-translated.
- **Neon Extensions**: nine more userscripts (19 in total), all off by default and downloaded only when switched on: Picviewer CE+, AdsBypasser, YouTube Tools All in one, DownloadAllContent, Twitter Media Downloader (also runs on x.com), SearchJumper, Auto Close YouTube Ads, YouTube Subtitle Downloader and Download Original Picture. The GM layer now supports `@resource` (`GM_getResourceText` / `GM_getResourceURL`, downloaded with the script) and `GM_getValues` / `GM_setValues` / `GM_deleteValues`. Script downloads go through the app's download manager.

### New in 1.0.3
- **Neon Extensions** (⋯ menu): ten popular Greasy Fork userscripts you can switch on — Remove web limits, HTML5 Video Playing Tools, AutoPager, Bypass All Shortlinks, youtube-adb, Image Downloader, Telegram Media Downloader, Instagram Download Button, Dark Mode and Direct download from Google Play. Each card shows what it does and which sites it runs on; all are off by default. No third-party code ships in the app: a script is downloaded from Greasy Fork when you switch it on (with its `@require` libraries), cached on the device, refreshed weekly and deleted when you switch it off. Scripts run at their `@run-at` time (document-start scripts through `WebViewCompat.addDocumentStartJavaScript`) on the pages their `@match` / `@include` / `@exclude` rules select, with a Greasemonkey/Tampermonkey-compatible API (`GM_*` and `GM.*`: values, `GM_xmlhttpRequest` through the app's network stack, `GM_download` into Downloads, `GM_addStyle`, `GM_openInTab`, `GM_setClipboard`, `GM_notification`, `unsafeWindow`, `window.onurlchange`, menu commands in ⋯ › Extension commands). The bridge is protected by a per-tab secret so pages cannot use it.
- **Font** setting (Settings › Appearance): System default, Vazirmatn (default), Sahel, Shabnam, Inter or Roboto, previewed in place and applied app-wide instantly (Latin-only fonts fall back to Vazirmatn for Persian).
- **Smoother scrolling and a faster menu**: the WebView only tells Flutter when the bar should collapse or expand (instead of ~20 messages per second), page progress is sent in 10% steps, page console messages are no longer copied to logcat, the wallpaper and page are kept out of the bar's animation rebuilds, the glass blur is lighter (bar sigma 22 → 17, popups 24 → 12) and the ⋯ menu skips the blur while it animates in. The menu's top button row now fits any screen width (it overflowed on 412 dp phones).
- `blob:` / `data:` downloads (files a page or script builds itself) are now saved too.
- **Password autofill hardening** (build 10): no autofill on page load (tap the Fill password chip), main frame only, exact-origin matching, and the bridge is a Chromium WebMessageListener that checks the sender frame/origin plus a per-page secret.
- **YouTube compatibility mode** (build 9): on youtube.com, m.youtube.com, youtu.be, youtube-nocookie.com and youtubekids.com (and YouTube frames embedded in other sites) the tab behaves like a stock WebView: no tracker blocking, Speed-mode skipping or request handling, third-party cookies allowed, the stock WebView user agent, and none of the app's own scripts. Neon Extensions you switched on still run. Other sites keep every privacy feature.

### Browsing
- **Glass top bar**: `[home] [address pill] [tabs] [⋯]`. The pill itself shows page loading: a soft translucent green fill grows from start to end (RTL aware) and fades out when the page is done.
- **Collapses on scroll** like Safari on iOS 26: scroll down and the bar shrinks to a small pill with just the domain; scroll up or tap it and it springs back. The page slides under it (no WebView resize per frame).
- **Home page**: a compact glass **Privacy report** card in the top-left corner (all-time trackers blocked, tap for details), a large “Neon Browser” wordmark (Outfit, OFL), the search box and shortcut tiles (Google, YouTube, Wikipedia, GitHub, X, Instagram, Reddit, ChatGPT — add, edit, remove). Tapping the search box springs it up into the top bar and opens the keyboard. Background picker: three bundled wallpapers (soft grey — the default —, aurora, liquid dark) or a photo from the gallery. The Home button shows it over the current page; Back returns to the page.
- **Overflow menu** with a Chrome-style row of round buttons: Back, Forward (greyed out when not possible), Bookmark star (filled when bookmarked), Page below bar, Downloads, Reload/Stop.
- Setting **On app launch**: show the last tab or the home page. Open tabs (URL + title) are restored across restarts; private tabs never are.
- Address bar takes a URL or a search; search engine: **DuckDuckGo** (default), Google, Brave Search, Startpage. Local suggestions from history and bookmarks (nothing is sent while typing). Lock icon, reload / stop.
- **Tabs and private tabs** with a glass tab-switcher grid (page snapshots, Tabs / Private switch). Private tabs use a separate WebView profile (Android WebView multi-profile) that is deleted when the last private tab closes.
- Bookmarks, history (searchable, grouped by day), favorites on the start page.
- **Downloads with pause / resume / cancel**: NeonBrowser's own downloader (HttpURLConnection with `Range` requests, resumes from the partial file, foreground service with a progress notification). Finished files go to the public Downloads folder through MediaStore (Android 10+). Glass downloads page with progress, speed and per-file buttons.
- **Saved passwords**: offers to save after you sign in (detected by a script in the page's main frame on form submit). Next time a **Fill password** chip appears on a login page and the login is filled only when you tap it (chooser when there are several accounts); nothing is filled on page load. Logins are matched to the exact origin (scheme, host, port) of the main frame; frames and other origins never see the bridge or a password (Chromium-verified frame/origin check plus a per-page secret). Vault encrypted with AES-256-GCM using an Android Keystore key, never synced or logged. Settings › Saved passwords: search, view (fingerprint / face / screen lock first), copy, edit, delete.
- **Reader mode** (readability-style extraction, rendered natively in glass with Vazirmatn, adjustable text size).
- **Find in page**, **desktop site** toggle, **share**, long-press link/image menu (open in new / private tab, copy, share, download image), file uploads, fullscreen video, open-with-app links (`intent:`, `mailto:` …).
- Can be set as the **default browser**.

### Privacy & security
- **No telemetry**: no analytics or crash SDKs; the WebView is opted out of Google usage metrics.
- **HTTPS by default**: http:// is upgraded to https://; if the site has no HTTPS you are asked before the insecure page loads. Certificate errors are never bypassed. Mixed content is blocked.
- **Tracker & ad blocking before load**: ~98,000 domains from EasyList + EasyPrivacy, blocked in `shouldInterceptRequest` before the request leaves the phone. Per-site on/off switch, per-page and total counters.
- **One-tap Fire button**: closes every tab and wipes cookies, cache, history, site storage (WebStorage), form data, permissions and the private profile. Bookmarks stay.
- **Speed mode** (on by default): skips heavy third-party web fonts (icon fonts excepted) and social widgets, warms DNS and preconnects to the top suggestion while you type (prefetches it via androidx.webkit when the WebView supports it), keeps a pre-warmed WebView ready for the next tab, and serves cached pages when offline.
- **DNS over HTTPS** for every request: choose Quad9 (default), Cloudflare, Google, AdGuard, NextDNS, Mullvad, Shecan, Electro, 403.online, Begzar or your own DoH URL. The WebView is routed (androidx.webkit `ProxyController`) through a tiny in-app proxy on 127.0.0.1 that only resolves host names over DoH (cached for 5 minutes) and tunnels the encrypted bytes with `CONNECT`, so TLS, HTTP/2, the HTTP cache and cookies stay inside Chromium — no slowdown, and POST, redirects, media and WebSockets are covered too. On old WebViews without proxy override it falls back to fetching main-frame GETs with one shared OkHttp client (disk cache, HTTP/2, connection pool). Off by default.
- **Anti-fingerprinting** – *partial*: generic user agent, fixed `hardwareConcurrency`/`deviceMemory`/languages, empty plugins, noise on canvas reads, generic WebGL vendor/renderer, WebRTC removed. Injected at document start in every frame.
- Third-party cookies blocked (toggle), JavaScript toggle, camera/mic/location never granted to sites.
- **App Tracking Protection (beta)**: a local DNS-only VPN (`VpnService`) that blocks tracker domains in all your other apps (answers them with 0.0.0.0 / ::) and forwards everything else over DNS-over-HTTPS to the chosen provider (plain UDP to Quad9 as a fallback). Apps with their own DoH/DoT and Private DNS in strict mode bypass it.
- **Email Protection**: settings section only — *coming soon* (needs a relay server).

### Look & feel
- Liquid glass everywhere (`Glass`, `GlassChrome`, liquid glass painter, glass menus, sheets and alerts — the shared Neon UI kit). Three skins: Liquid Glass, Minimal, Neon. Wallpapers (soft grey — default —, aurora and liquid dark images, iOS 26, white, grey, dark, aurora, your own photo), dark / light / system theme, accent colors, glass intensity.
- **Dark mode for websites** (Chromium algorithmic darkening, needs a recent WebView).
- **Web DevTools**: remote debugging (`chrome://inspect`) and an in-page console (Eruda) from the menu.
- **12 languages**: English (default), Persian, Arabic (both RTL), Turkish, German, French, Spanish, Russian, Chinese (Simplified), Hindi, Portuguese, Japanese. Vazirmatn font by default, five other presets.

### Not possible with a WebView app
Chrome extensions / Manifest V2 (userscripts are supported through Neon Extensions instead), turning off JIT, site-isolation control and Google account sync need a full Chromium fork and are not part of this app.

## Build
GitHub Actions builds a release arm64 APK (debug-signed) on every push to `main`; download the `neon-browser-apk` artifact from the run.

```bash
flutter pub get
flutter build apk --release --target-platform android-arm64
```

Package: `com.saeedbz.neonbrowser` · min Android 7.0 (API 24).

Wordmark font: [Outfit](https://github.com/Outfitio/Outfit-Fonts) (SIL OFL 1.1, `assets/fonts/Outfit-OFL.txt`). UI fonts: Vazirmatn, [Sahel](https://github.com/rastikerdar/sahel-font) and [Shabnam](https://github.com/rastikerdar/shabnam-font) (SIL OFL 1.1), [Inter](https://github.com/rsms/inter) and [Roboto](https://github.com/googlefonts/roboto-3-classic) (SIL OFL 1.1, Latin subsets via Fontsource); license texts in `assets/fonts/`. Neon Extensions are third-party userscripts under their authors' own licenses; they are downloaded from Greasy Fork on the user's device and are not part of this repository. Wallpapers in `assets/wallpapers/` are generated for this app.

Tracker list: [EasyList / EasyPrivacy](https://easylist.to) (GPLv3 / CC BY-SA 3.0), domain-only rules, in `android/app/src/main/assets/blocklist.txt`.

---

<div dir="rtl">

## نئون براوزر (NeonBrowser) — مرورگر خصوصی اندروید

**نئون براوزر (NeonBrowser) — مرورگر خصوصی اندروید:** مرورگری خصوصی برای اندروید روی **موتور کرومیوم** (Android System WebView)، با همان طراحی **شیشه مایع** iOS 26 که در نئون مسیج و نئون دایلر هست. رابط کاربری با Flutter و هسته بومی با Kotlin.

🌐 **صفحهٔ برنامه:** [saeedbzdev.cv/neon-browser](https://saeedbzdev.cv/neon-browser/) · [saeedbzdev.github.io](https://saeedbzdev.github.io/)

### تازه‌های نسخه ۱.۰.۳
- **نئون اکستنشن** (در منوی ⋯): ده اسکریپت کاربری محبوب Greasy Fork که می‌توانی روشنشان کنی — Remove web limits، HTML5 Video Playing Tools، AutoPager، Bypass All Shortlinks، youtube-adb، Image Downloader، Telegram Media Downloader، Instagram Download Button، Dark Mode و Direct download from Google Play. هر کارت کار اسکریپت و سایت‌هایی را که رویشان اجرا می‌شود نشان می‌دهد؛ همه به‌طور پیش‌فرض خاموش‌اند. هیچ کد شخص ثالثی همراه برنامه نیست: اسکریپت با روشن کردن از Greasy Fork دانلود می‌شود، روی گوشی می‌ماند، هر هفته به‌روز می‌شود و با خاموش کردن پاک می‌شود. رابط سازگار با Tampermonkey (GM_* و GM.*) با یک کلید مخفی برای هر زبانه محافظت می‌شود.
- تنظیم **فونت** (تنظیمات › ظاهر): پیش‌فرض سیستم، وزیرمتن (پیش‌فرض)، ساحل، شبنم، Inter یا Roboto — فوری در کل برنامه.
- **اسکرول روان‌تر و منوی سریع‌تر**: پیام‌های کمتر بین WebView و Flutter، بلور سبک‌تر، منوی ⋯ بدون بلور در حین باز شدن؛ ردیف دکمه‌های بالای منو حالا در هر عرض صفحه جا می‌شود.
- دانلود فایل‌های `blob:` و `data:` هم ذخیره می‌شود.

### امکانات مرور
- **نوار شیشه‌ای بالا**: خانه، نوار آدرس، زبانه‌ها و منو. خود نوار آدرس پیشرفت بارگذاری را با یک پرشدگی سبز ملایم نشان می‌دهد.
- **جمع‌شدن هنگام اسکرول**: با اسکرول به پایین، نوار به یک قرص کوچک با نام دامنه تبدیل می‌شود؛ با اسکرول به بالا یا لمس باز می‌شود.
- **صفحه خانه جدید**: نوشته بزرگ «Neon Browser»، نوار جستجو (با لمس، با انیمیشن فنری به نوار بالا می‌رود) و میان‌برهای سایت‌های محبوب؛ انتخاب پس‌زمینه (سه تصویر آماده یا عکس گالری).
- **کارت گزارش حریم خصوصی** در گوشه بالا چپ صفحه خانه: تعداد کل ردیاب‌های مسدودشده با ارقام فارسی؛ با لمس، جزئیات باز می‌شود.
- منوی «⋯» با ردیف دکمه‌های گرد شیشه‌ای: عقب، جلو، ستاره نشانک، دانلودها، بارگذاری دوباره.
- تنظیم «هنگام باز شدن برنامه»: آخرین زبانه یا صفحه خانه.
- **دانلود با توقف موقت / ادامه / لغو** (دانلودکننده اختصاصی با درخواست Range و اعلان پیشرفت).
- **گذرواژه‌های ذخیره‌شده**: ذخیره پس از ورود، پیشنهاد پرکردن که فقط با لمس شما پر می‌کند (فقط قاب اصلی صفحه و دقیقاً همان مبدأ؛ هیچ‌وقت در iframe یا سایت دیگر)، رمزنگاری با کلید Android Keystore، نمایش فقط پس از اثر انگشت یا قفل صفحه.
- ورود آدرس یا جستجو؛ موتور جستجو: **DuckDuckGo** (پیش‌فرض)، گوگل، Brave Search، Startpage. پیشنهاد محلی از تاریخچه و نشانک‌ها (هنگام تایپ چیزی ارسال نمی‌شود). نوار پیشرفت، آیکون قفل، بارگذاری دوباره/توقف.
- **زبانه‌ها و زبانه‌های خصوصی** با صفحه شیشه‌ای مرور زبانه‌ها. زبانه خصوصی پروفایل جداگانه WebView دارد که با بستن آخرین زبانه خصوصی پاک می‌شود.
- نشانک‌ها، تاریخچه (قابل جستجو، گروه‌بندی روزانه)، برگزیده‌ها در صفحه شروع.
- **حالت مطالعه**، **جستجو در صفحه**، **نسخه دسکتاپ**، **اشتراک‌گذاری**، منوی لمس طولانی روی پیوند و تصویر، بارگذاری فایل، ویدیوی تمام‌صفحه، باز کردن پیوند در برنامه‌ها.
- قابل انتخاب به‌عنوان **مرورگر پیش‌فرض**.

### حریم خصوصی و امنیت
- **بدون تله‌متری**: هیچ آمارگیر یا گزارش خطایی ندارد و WebView از ارسال آمار به گوگل خارج شده است.
- **HTTPS به‌صورت پیش‌فرض**: http:// به https:// ارتقا می‌یابد و اگر سایت HTTPS نداشت، پیش از باز کردن صفحه ناامن پرسیده می‌شود. خطای گواهی هرگز نادیده گرفته نمی‌شود.
- **مسدودسازی ردیاب‌ها و تبلیغات پیش از بارگذاری**: حدود ۹۸ هزار دامنه از EasyList و EasyPrivacy، با کلید روشن/خاموش برای هر سایت و شمارنده.
- **دکمه آتش (پاک‌کردن یک‌لمسی)**: همه زبانه‌ها، کوکی‌ها، کش، تاریخچه، داده‌های ذخیره‌شده سایت‌ها و پروفایل خصوصی پاک می‌شوند. نشانک‌ها می‌مانند.
- **DNS روی HTTPS برای همه درخواست‌ها** با انتخاب ارائه‌دهنده (Quad9، Cloudflare، Google، AdGuard، NextDNS، Mullvad، شکن، الکترو، ۴۰۳، بگذر یا آدرس دلخواه). WebView از طریق یک پروکسی کوچک داخل برنامه (127.0.0.1) کار می‌کند که فقط نام‌ها را با DoH پیدا می‌کند و بایت‌های رمزنگاری‌شده را تونل می‌کند؛ کش، HTTP/2 و کوکی‌ها در خود Chromium می‌مانند و مرور کند نمی‌شود. پیش‌فرض خاموش.
- **حالت سرعت** (پیش‌فرض روشن): فونت‌های وب سنگین و ابزارک‌های شبکه‌های اجتماعی سایت‌های دیگر رد می‌شوند، اتصال به پیشنهاد اول هنگام تایپ از قبل آماده می‌شود و یک WebView آماده برای زبانه بعدی نگه داشته می‌شود.
- **ضد انگشت‌نگاری** — جزئی: شناسه مرورگر عمومی، مشخصات سخت‌افزار ثابت، نویز روی canvas، WebGL عمومی و حذف WebRTC.
- مسدودسازی کوکی شخص ثالث، کلید جاوااسکریپت؛ دوربین، میکروفون و موقعیت به سایت‌ها داده نمی‌شود.
- **محافظت از ردیابی برنامه‌ها (آزمایشی)**: VPN محلی که فقط DNS را می‌بیند و دامنه‌های ردیاب را در بقیه برنامه‌ها مسدود می‌کند.
- **محافظت از ایمیل**: فقط بخش تنظیمات — *به‌زودی* (به سرور واسط نیاز دارد).

### ظاهر
- شیشه مایع در همه‌جا، سه پوسته (شیشه مایع، مینیمال، نئون)، پس‌زمینه‌ها، حالت تیره/روشن، رنگ اصلی و شدت شیشه.
- **حالت تیره برای سایت‌ها**، **ابزار توسعه وب** (اشکال‌زدایی از راه دور و کنسول Eruda).
- ۱۲ زبان (انگلیسی پیش‌فرض، فارسی و عربی راست‌به‌چپ، ترکی، آلمانی، فرانسوی، اسپانیایی، روسی، چینی، هندی، پرتغالی، ژاپنی)، فونت وزیرمتن و پنج فونت دیگر.

### غیرممکن در مرورگر مبتنی بر WebView
افزونه‌های کروم / Manifest V2، خاموش کردن JIT، کنترل ایزوله‌سازی سایت‌ها و همگام‌سازی حساب گوگل به یک نسخه کامل از کرومیوم نیاز دارند و در این برنامه نیستند.

### ساخت
GitHub Actions با هر push روی `main` یک APK نسخه release برای arm64 می‌سازد؛ فایل `neon-browser-apk` را از صفحه اجرا دانلود کنید.

</div>

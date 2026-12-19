# NeonBrowser · نئون براوزر

<p align="center"><img src="assets/icon.png" width="128" alt="NeonBrowser icon"></p>

<p align="center">
  <img src="assets/screenshots/home.jpg" width="30%" alt="Home">
  <img src="assets/screenshots/menu.jpg" width="30%" alt="Menu">
  <img src="assets/screenshots/settings.jpg" width="30%" alt="Settings">
</p>

**English** · [فارسی](#فارسی)

**Version 1.0.0** (build 3)

A private Android browser on the **Chromium engine** (Android System WebView), dressed in the same iOS 26 **liquid glass** design as Neon Message and Neon Dialer. Flutter UI + Kotlin native core.

## Features

### Browsing
- **Glass top bar**: `[home] [address pill] [tabs] [⋯]`. The pill itself shows page loading: a soft translucent green fill grows from start to end (RTL aware) and fades out when the page is done.
- **Collapses on scroll** like Safari on iOS 26: scroll down and the bar shrinks to a small pill with just the domain; scroll up or tap it and it springs back. The page slides under it (no WebView resize per frame).
- **Home page**: a compact glass **Privacy report** card in the top-left corner (all-time trackers blocked, tap for details), a large “Neon Browser” wordmark (Outfit, OFL), the search box and shortcut tiles (Google, YouTube, Wikipedia, GitHub, X, Instagram, Reddit, ChatGPT — add, edit, remove). Tapping the search box springs it up into the top bar and opens the keyboard. Background picker: three bundled wallpapers (soft grey — the default —, aurora, liquid dark) or a photo from the gallery. The Home button shows it over the current page; Back returns to the page.
- **Overflow menu** with a Chrome-style row of round glass buttons: Back, Forward (greyed out when not possible), Bookmark star (filled when bookmarked), Downloads, Reload/Stop.
- Setting **On app launch**: show the last tab or the home page. Open tabs (URL + title) are restored across restarts; private tabs never are.
- Address bar takes a URL or a search; search engine: **DuckDuckGo** (default), Google, Brave Search, Startpage. Local suggestions from history and bookmarks (nothing is sent while typing). Lock icon, reload / stop.
- **Tabs and private tabs** with a glass tab-switcher grid (page snapshots, Tabs / Private switch). Private tabs use a separate WebView profile (Android WebView multi-profile) that is deleted when the last private tab closes.
- Bookmarks, history (searchable, grouped by day), favorites on the start page.
- **Downloads with pause / resume / cancel**: NeonBrowser's own downloader (HttpURLConnection with `Range` requests, resumes from the partial file, foreground service with a progress notification). Finished files go to the public Downloads folder through MediaStore (Android 10+). Glass downloads page with progress, speed and per-file buttons.
- **Saved passwords**: offers to save after you sign in (detected by an injected script on form submit), fills the login automatically next time (chooser when there are several accounts). Vault encrypted with AES-256-GCM using an Android Keystore key, never synced or logged. Settings › Saved passwords: search, view (fingerprint / face / screen lock first), copy, edit, delete.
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
- **12 languages**: English (default), Persian, Arabic (both RTL), Turkish, German, French, Spanish, Russian, Chinese (Simplified), Hindi, Portuguese, Japanese. Vazirmatn font.

### Not possible with a WebView app
Chrome extensions / Manifest V2, turning off JIT, site-isolation control and Google account sync need a full Chromium fork and are not part of this app.

## Build
GitHub Actions builds a release arm64 APK (debug-signed) on every push to `main`; download the `neon-browser-apk` artifact from the run.

```bash
flutter pub get
flutter build apk --release --target-platform android-arm64
```

Package: `com.saeedbz.neonbrowser` · min Android 7.0 (API 24).

Wordmark font: [Outfit](https://github.com/Outfitio/Outfit-Fonts) (SIL OFL 1.1, `assets/fonts/Outfit-OFL.txt`). Wallpapers in `assets/wallpapers/` are generated for this app.

Tracker list: [EasyList / EasyPrivacy](https://easylist.to) (GPLv3 / CC BY-SA 3.0), domain-only rules, in `android/app/src/main/assets/blocklist.txt`.

---

<div dir="rtl">

## فارسی

مرورگری خصوصی برای اندروید روی **موتور کرومیوم** (Android System WebView)، با همان طراحی **شیشه مایع** iOS 26 که در نئون مسیج و نئون دایلر هست. رابط کاربری با Flutter و هسته بومی با Kotlin.

### امکانات مرور
- **نوار شیشه‌ای بالا**: خانه، نوار آدرس، زبانه‌ها و منو. خود نوار آدرس پیشرفت بارگذاری را با یک پرشدگی سبز ملایم نشان می‌دهد.
- **جمع‌شدن هنگام اسکرول**: با اسکرول به پایین، نوار به یک قرص کوچک با نام دامنه تبدیل می‌شود؛ با اسکرول به بالا یا لمس باز می‌شود.
- **صفحه خانه جدید**: نوشته بزرگ «Neon Browser»، نوار جستجو (با لمس، با انیمیشن فنری به نوار بالا می‌رود) و میان‌برهای سایت‌های محبوب؛ انتخاب پس‌زمینه (سه تصویر آماده یا عکس گالری).
- **کارت گزارش حریم خصوصی** در گوشه بالا چپ صفحه خانه: تعداد کل ردیاب‌های مسدودشده با ارقام فارسی؛ با لمس، جزئیات باز می‌شود.
- منوی «⋯» با ردیف دکمه‌های گرد شیشه‌ای: عقب، جلو، ستاره نشانک، دانلودها، بارگذاری دوباره.
- تنظیم «هنگام باز شدن برنامه»: آخرین زبانه یا صفحه خانه.
- **دانلود با توقف موقت / ادامه / لغو** (دانلودکننده اختصاصی با درخواست Range و اعلان پیشرفت).
- **گذرواژه‌های ذخیره‌شده**: ذخیره پس از ورود، پرکردن خودکار، رمزنگاری با کلید Android Keystore، نمایش فقط پس از اثر انگشت یا قفل صفحه.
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
- ۱۲ زبان (انگلیسی پیش‌فرض، فارسی و عربی راست‌به‌چپ، ترکی، آلمانی، فرانسوی، اسپانیایی، روسی، چینی، هندی، پرتغالی، ژاپنی)، فونت وزیرمتن.

### غیرممکن در مرورگر مبتنی بر WebView
افزونه‌های کروم / Manifest V2، خاموش کردن JIT، کنترل ایزوله‌سازی سایت‌ها و همگام‌سازی حساب گوگل به یک نسخه کامل از کرومیوم نیاز دارند و در این برنامه نیستند.

### ساخت
GitHub Actions با هر push روی `main` یک APK نسخه release برای arm64 می‌سازد؛ فایل `neon-browser-apk` را از صفحه اجرا دانلود کنید.

</div>

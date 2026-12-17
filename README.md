# NeonBrowser · نئون براوزر

<p align="center"><img src="assets/icon.png" width="128" alt="NeonBrowser icon"></p>

**English** · [فارسی](#فارسی)

A private Android browser on the **Chromium engine** (Android System WebView), dressed in the same iOS 26 **liquid glass** design as Neon Message and Neon Dialer. Flutter UI + Kotlin native core.

## Features

### Browsing
- **Floating glass dock** (same dock as Neon Message): a 48 dp glass search pill with the address/search field, next to a glass tab button showing the tab count, and a menu button.
- **Collapses on scroll** like Safari on iOS 26: scroll down and the dock shrinks to a small pill with just the domain; scroll up or tap it and it springs back (critically damped spring from the shared motion system).
- Address bar takes a URL or a search; search engine: **DuckDuckGo** (default), Google, Brave Search, Startpage. Local suggestions from history and bookmarks (nothing is sent while typing). Progress bar, lock icon, reload / stop.
- **Tabs and private tabs** with a glass tab-switcher grid (page snapshots, Tabs / Private switch). Private tabs use a separate WebView profile (Android WebView multi-profile) that is deleted when the last private tab closes.
- Bookmarks, history (searchable, grouped by day), favorites on the start page.
- **Downloads** through Android DownloadManager, with a glass downloads page.
- **Reader mode** (readability-style extraction, rendered natively in glass with Vazirmatn, adjustable text size).
- **Find in page**, **desktop site** toggle, **share**, long-press link/image menu (open in new / private tab, copy, share, download image), file uploads, fullscreen video, open-with-app links (`intent:`, `mailto:` …).
- Can be set as the **default browser**.

### Privacy & security
- **No telemetry**: no analytics or crash SDKs; the WebView is opted out of Google usage metrics.
- **HTTPS by default**: http:// is upgraded to https://; if the site has no HTTPS you are asked before the insecure page loads. Certificate errors are never bypassed. Mixed content is blocked.
- **Tracker & ad blocking before load**: ~98,000 domains from EasyList + EasyPrivacy, blocked in `shouldInterceptRequest` before the request leaves the phone. Per-site on/off switch, per-page and total counters.
- **One-tap Fire button**: closes every tab and wipes cookies, cache, history, site storage (WebStorage), form data, permissions and the private profile. Bookmarks stay.
- **DNS over HTTPS (Quad9)** – *partial*: intercepted GET requests are fetched with OkHttp over `https://dns.quad9.net/dns-query`; requests WebView doesn't let apps intercept (POST, redirects, media range requests, WebSockets) still use the system resolver.
- **Anti-fingerprinting** – *partial*: generic user agent, fixed `hardwareConcurrency`/`deviceMemory`/languages, empty plugins, noise on canvas reads, generic WebGL vendor/renderer, WebRTC removed. Injected at document start in every frame.
- Third-party cookies blocked (toggle), JavaScript toggle, camera/mic/location never granted to sites.
- **App Tracking Protection (beta)**: a local DNS-only VPN (`VpnService`) that blocks tracker domains in all your other apps (answers them with 0.0.0.0 / ::) and forwards everything else to Quad9. Apps with their own DoH/DoT and Private DNS in strict mode bypass it.
- **Email Protection**: settings section only — *coming soon* (needs a relay server).

### Look & feel
- Liquid glass everywhere (`Glass`, `GlassChrome`, liquid glass painter, glass menus, sheets and alerts — the shared Neon UI kit). Three skins: Liquid Glass, Minimal, Neon. Wallpapers (iOS 26, white, grey, dark, aurora, your own photo), dark / light / system theme, accent colors, glass intensity.
- **Dark mode for websites** (Chromium algorithmic darkening, needs a recent WebView).
- **Web DevTools**: remote debugging (`chrome://inspect`) and an in-page console (Eruda) from the menu.
- Persian (default, RTL) and English, Vazirmatn font.

### Not possible with a WebView app
Chrome extensions / Manifest V2, turning off JIT, site-isolation control and Google account sync need a full Chromium fork and are not part of this app.

## Build
GitHub Actions builds a release arm64 APK (debug-signed) on every push to `main`; download the `neon-browser-apk` artifact from the run.

```bash
flutter pub get
flutter build apk --release --target-platform android-arm64
```

Package: `com.saeedbz.neonbrowser` · min Android 7.0 (API 24).

Tracker list: [EasyList / EasyPrivacy](https://easylist.to) (GPLv3 / CC BY-SA 3.0), domain-only rules, in `android/app/src/main/assets/blocklist.txt`.

---

<div dir="rtl">

## فارسی

مرورگری خصوصی برای اندروید روی **موتور کرومیوم** (Android System WebView)، با همان طراحی **شیشه مایع** iOS 26 که در نئون مسیج و نئون دایلر هست. رابط کاربری با Flutter و هسته بومی با Kotlin.

### امکانات مرور
- **داک شیشه‌ای شناور** (همان داک نئون مسیج): نوار جستجو/آدرس شیشه‌ای به ارتفاع ۴۸، کنار دکمه شیشه‌ای زبانه‌ها با شمارنده، و دکمه منو.
- **جمع‌شدن هنگام اسکرول** مثل سافاری iOS 26: با اسکرول به پایین، داک به یک قرص کوچک با نام دامنه تبدیل می‌شود؛ با اسکرول به بالا یا لمس، با انیمیشن فنری باز می‌شود.
- ورود آدرس یا جستجو؛ موتور جستجو: **DuckDuckGo** (پیش‌فرض)، گوگل، Brave Search، Startpage. پیشنهاد محلی از تاریخچه و نشانک‌ها (هنگام تایپ چیزی ارسال نمی‌شود). نوار پیشرفت، آیکون قفل، بارگذاری دوباره/توقف.
- **زبانه‌ها و زبانه‌های خصوصی** با صفحه شیشه‌ای مرور زبانه‌ها. زبانه خصوصی پروفایل جداگانه WebView دارد که با بستن آخرین زبانه خصوصی پاک می‌شود.
- نشانک‌ها، تاریخچه (قابل جستجو، گروه‌بندی روزانه)، برگزیده‌ها در صفحه شروع.
- **دانلود** با DownloadManager اندروید و صفحه شیشه‌ای دانلودها.
- **حالت مطالعه**، **جستجو در صفحه**، **نسخه دسکتاپ**، **اشتراک‌گذاری**، منوی لمس طولانی روی پیوند و تصویر، بارگذاری فایل، ویدیوی تمام‌صفحه، باز کردن پیوند در برنامه‌ها.
- قابل انتخاب به‌عنوان **مرورگر پیش‌فرض**.

### حریم خصوصی و امنیت
- **بدون تله‌متری**: هیچ آمارگیر یا گزارش خطایی ندارد و WebView از ارسال آمار به گوگل خارج شده است.
- **HTTPS به‌صورت پیش‌فرض**: http:// به https:// ارتقا می‌یابد و اگر سایت HTTPS نداشت، پیش از باز کردن صفحه ناامن پرسیده می‌شود. خطای گواهی هرگز نادیده گرفته نمی‌شود.
- **مسدودسازی ردیاب‌ها و تبلیغات پیش از بارگذاری**: حدود ۹۸ هزار دامنه از EasyList و EasyPrivacy، با کلید روشن/خاموش برای هر سایت و شمارنده.
- **دکمه آتش (پاک‌کردن یک‌لمسی)**: همه زبانه‌ها، کوکی‌ها، کش، تاریخچه، داده‌های ذخیره‌شده سایت‌ها و پروفایل خصوصی پاک می‌شوند. نشانک‌ها می‌مانند.
- **DNS روی HTTPS (Quad9)** — جزئی: درخواست‌های GET قابل رهگیری از طریق Quad9 رمزنگاری می‌شوند؛ درخواست‌هایی که WebView اجازه رهگیری‌شان را نمی‌دهد از DNS سیستم استفاده می‌کنند.
- **ضد انگشت‌نگاری** — جزئی: شناسه مرورگر عمومی، مشخصات سخت‌افزار ثابت، نویز روی canvas، WebGL عمومی و حذف WebRTC.
- مسدودسازی کوکی شخص ثالث، کلید جاوااسکریپت؛ دوربین، میکروفون و موقعیت به سایت‌ها داده نمی‌شود.
- **محافظت از ردیابی برنامه‌ها (آزمایشی)**: VPN محلی که فقط DNS را می‌بیند و دامنه‌های ردیاب را در بقیه برنامه‌ها مسدود می‌کند.
- **محافظت از ایمیل**: فقط بخش تنظیمات — *به‌زودی* (به سرور واسط نیاز دارد).

### ظاهر
- شیشه مایع در همه‌جا، سه پوسته (شیشه مایع، مینیمال، نئون)، پس‌زمینه‌ها، حالت تیره/روشن، رنگ اصلی و شدت شیشه.
- **حالت تیره برای سایت‌ها**، **ابزار توسعه وب** (اشکال‌زدایی از راه دور و کنسول Eruda).
- فارسی (پیش‌فرض، راست‌به‌چپ) و انگلیسی، فونت وزیرمتن.

### غیرممکن در مرورگر مبتنی بر WebView
افزونه‌های کروم / Manifest V2، خاموش کردن JIT، کنترل ایزوله‌سازی سایت‌ها و همگام‌سازی حساب گوگل به یک نسخه کامل از کرومیوم نیاز دارند و در این برنامه نیستند.

### ساخت
GitHub Actions با هر push روی `main` یک APK نسخه release برای arm64 می‌سازد؛ فایل `neon-browser-apk` را از صفحه اجرا دانلود کنید.

</div>

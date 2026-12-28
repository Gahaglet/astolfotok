# Astolfotok 1.0.0 — статус конвейера

## Этап 2 (ТЗ `2_ТТ_мод.txt`) — готов

- [x] Отдельный проект и репозиторий `https://github.com/Gahaglet/astolfotok` (ветка `main`, HEAD `9afd489`).
- [x] Оригинал WebP 640 × 640 с альфа-каналом. SHA-256 `9e3560a4c1568f097dbaf67495898b7910a90080b7d890518d31bf2e55e41035` (сверяется в CI и `package_app.py`).
- [x] Полный исходник твика: `Tweak/ObjC/*` (регион, загрузчик, share sheet, настройки, FAB, жесты, аватарки, безопасный режим, логи), `Tweak/Swift/ASTMenuBridge.swift`, bridging header, `Tweak/Astolfotok.plist`.
- [x] Ядро `core/` с тестами (`RegionTable`, `RegionHookDecision`, `RegionCacheReset`, `TweakConfig`, `DownloadRules`, палитра/темы/аккаунты/очередь).
- [x] `tools/generate_astolfo.py` + атлас `Tools/out` / `Resources`: `astolfo-atlas.png` (911 924 Б), `astolfo-atlas.json`, `pat.wav`.
- [x] `PreviewApp` + `src/` (M3-кит, все экраны, онбординг, темы, профили `.astf`, загрузки, астольфики, о моде/диагностика).
- [x] `swift test`: **TOTAL: 1514, PASS: 1514, FAIL: 0** (артефакт `CoreTests`, `Dist/tests.log`).
- [x] Сборка твика в CI (Xcode 26.3 + iOS 26.5 simulator на `macos-26`, прогон **`52345846925`**, 11m06s, зелёный):
  - `Astolfotok-rootless.deb` (2 050 466 Б, `iphoneos-arm64`, `var/jb/Library/MobileSubstrate/DynamicLibraries/Astolfotok.dylib` + `.plist` + бандл в `var/jb/Library/Application Support/Astolfotok/`);
  - `Astolfotok.deb` (2 050 426 Б, `iphoneos-arm`, rootful);
  - `Astolfotok.dylib` (4 156 112 Б), `Astolfotok.plist`, `Astolfotok.bundle/`;
  - приложение-компаньон: `Astolfotok-unsigned.ipa` (3 803 585 Б, `ru.astolfotok.app` 1.0.0, min iOS 15.0), `AstolfotokApp*.deb`, `AstolfotokKit.dylib`.
  - Проверки в CI: `plutil`, `lipo`, `otool`, `ar t`, SHA-256 WebP, `verification.txt` — все прошли.
- [x] Артефакты скачаны в `Dist/` (включая `tests.log`, `preview.log`, `SHA256SUMS.txt`, `verification.txt`).
- [x] Скриншоты M3 из симулятора: **14 PNG**, 1206 × 2622, в `Docs/Shots/`:
  `home`, `onboarding`, `features`, `design_light`, `design_dark`, `gray`, `tickers`, `accounts`, `downloads`, `stickers`, `about`, `sheet`, `ticker_on_feed`, `tiktok`.
  `SIM CHECKS: 54 PASS: 54 FAIL: 0` (проверки готовности: WebP, 6 демо-сэмплов, профили, серый акцент `#808080`, heart/buttons/tabs/view, диагностика, переключение профилей, лайк/навигация ленты). Просмотрены глазами: Material You 3, без сырых алертов.
- [x] README_RU.md: что это, установка (Sideloadly / TrollFools / jailbreak), вход в меню, регион, загрузки, астольфики, таблица «фича — как реализовано — статус», сборка, ограничения.
- [x] Исправлено по пути к зелёному прогону: `unsafeBitCast` замыкания в `Files.bundleURL` (краш на старте симулятора) → `@convention(c)` указатель; `preview.py` ждёт `bootstatus -b`, ретраит `simctl launch`, проверяет живость pid, снимает логи/crash-репорты; Xcode 26 по умолчанию; шаг скриншотов больше не `continue-on-error`.

### Что честно требует проверки на iPhone / не сделано в твике

- Реальные хуки TikTok на живой версии приложения: строка в настройках TikTok, перехват кнопки «Скачать», Share Sheet, долгий тап по аватарке, хуки PNS/BDRegion/сетевых параметров (видны в «Диагностике» как OK / нет хука). Ни один хук не проверялся на устройстве — в репозитории нет TikTok IPA и iOS-устройства, только симулятор приложения-компаньона.
- Инжект в IPA (`tools/inject_ipa.py`) не запускался: `input/TikTok.ipa` пуст (App Store IPA зашифрован).
- В твике нет отдельного оффлайн-плеера и авто-скачивания аватарок/стикеров — это есть в приложении-компаньоне; в твике «Загрузки» показывают список задач.
- Тумблеры ленты/приватности (реклама, чистый режим, невидимка, телеметрия, обновления, HQ-аватарки, скорость ленты) сохраняются в `ast.*`, но их хуки не ставятся — эффекта в TikTok нет, так и написано в README.
- Водяной знак Astolfotok рисуется только на изображениях, видео не перекодируется.

## Этап 3 (ТЗ `3_Руф_РБ.txt`, Roblox-игра «Руфинг») — закрыт ранее

- [x] Выполнен отдельным проектом вне Astolfotok (не входит в этот репозиторий и не пересекается с ним). В `D:\Astolfotok` файлов этапа 3 нет.

## Ожидание

- Расшифрованный `input/TikTok.ipa` для локальной сборки инжекта (или Sideloadly Tweak Injection из `Dist/Astolfotok-rootless.deb`).
- Проверка на физическом iPhone 16 / iOS 27.2 через lara-f2 + Sideloadly (7 дней бесплатной подписи).
- Выбор таргета чита (COD Mobile / Warzone Mobile / др.) и расшифрованный IPA — отдельная задача, не начата.
- Larp / lara-f2: юзер скидывает `Larp-v2-unsigned.ipa` в `D:\LarpCustom\input` — форк Lara-F2 с понятным русским UI и фичами Larp (FlexClock, Dynamic Island glow, статус-бар, Gravitation lite, снег, iPad-док) после Astolfotok и чита.

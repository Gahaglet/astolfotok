# Astolfotok 1.0 — твик для TikTok и приложение-компаньон

[Последний релиз](https://github.com/Gahaglet/astolfotok/releases/latest) · [Коммиты](https://github.com/Gahaglet/astolfotok/commits/main/) · [Статус сборки](https://github.com/Gahaglet/astolfotok/actions/workflows/build.yml) · [Протокол проверки](CONVEYOR_STATUS.md)

**Astolfotok** (`ru.astolfotok.tweak`, 1.0.0) — твик для TikTok (iOS 15+, arm64/arm64e) с меню в стиле Material You 3: спуф региона, загрузка видео/фото/звука без вотермарки, мини-астольфики поверх ленты, быстрый вход из настроек TikTok, плавающая кнопка, жесты и долгий тап по аватаркам. В комплекте — самостоятельное приложение-компаньон (медиатека, профили, темы, редактор настроек) и набор скриптов сборки.

Твик написан с нуля. Сторонние мод-твики и их исходники не включены и не копировались; использованы только публичные системные API Apple и селекторы классов TikTok как справочная информация.

## Что где лежит

| Путь | Что это |
|---|---|
| `Tweak/ObjC/` | Хуки на ObjC/runtime: регион, загрузчик, share sheet, настройки, FAB, жесты, аватарки, защита от крашей, логи |
| `Tweak/Swift/ASTMenuBridge.swift` | Мост ObjC ↔ SwiftUI: меню (`pageSheet`), быстрый лист (`.overFullScreen`), оверлей астольфиков |
| `Tweak/Astolfotok-Bridging-Header.h` | Заголовки C-API для Swift |
| `Tweak/Astolfotok.plist` | Фильтр MobileSubstrate/ElleKit (`com.zhiliaoapp.musically`, `com.ss.iphone.ugc.Ame`, `com.zhiliaoapp.musically.tiktok`) |
| `core/` | SwiftPM-ядро: `RegionTable`, `RegionHookDecision`, `RegionCacheReset`, `TweakConfig`, `DownloadRules` (`WatermarkRules`, `QualityPicker`, `DownloadNames`) и тесты |
| `src/` | SwiftUI-интерфейс: страница TikTok, меню M3, темы, астольфики, диагностика |
| `PreviewApp/` | Приложение-компаньон и витрина экранов для скриншотов |
| `tools/` | `package_tweak.py`, `inject_ipa.py`, `package_app.py`, `build-device.sh`, `preview.py`, `generate_astolfo.py` |
| `Dist/` | Артефакты CI: `Astolfotok-rootless.deb`, `Astolfotok.deb`, `Astolfotok.dylib`, `Astolfotok.bundle/`, `Astolfotok.plist` |

## Установка твика

Все готовые файлы лежат в `Dist/` (артефакт `iPhone-IPA` зелёного прогона CI или релиз):

- `Astolfotok-rootless.deb` — `var/jb/…`, для rootless (Dopamine и др.)
- `Astolfotok.deb` — rootful `Library/…`
- `Astolfotok.dylib`, `Astolfotok.plist`, `Astolfotok.bundle/` — сырой payload

### Sideloadly (Tweak Injection)

1. Скачайте TikTok IPA (подойдёт расшифрованный; стоковый из App Store зашифрован и твик в него не загрузится).
2. Откройте Sideloadly, перетащите IPA, введите Apple ID.
3. **Advanced Options → Tweak Injection** → добавьте `Dist/Astolfotok-rootless.deb` (или сырой `Astolfotok.dylib`; рядом положите `Astolfotok.bundle`).
4. Установите на iPhone (iOS 27.2 подходит). Бесплатный Apple ID — 7 дней на подпись, дальше переподписать тем же способом.

Твик входит в IPA только если Sideloadly инжектит rootless deb с `@executable_path/Astolfotok.dylib` — в нашем deb так и есть (`LD_DYLIB_INSTALL_NAME`).

### TrollStore / TrollFools

1. Установите TrollFools (или TrollStore).
2. Выберите TikTok → **Inject Tweaks** → добавьте `Dist/Astolfotok.dylib` (и `Astolfotok.bundle` рядом, если инструмент это умеет).
3. Перезапустите TikTok. Для фильтра приложения используется `Astolfotok.plist`.

### Dopamine / rootless jailbreak

```sh
# на iPhone через NewTerm/Filza или по SSH
dpkg -i Astolfotok-rootless.deb
# rootful-джейлбрейк:
# dpkg -i Astolfotok.deb
```

Затем перезапустите TikTok (убить из свитчера и открыть заново). Для rootless файлы встают в `/var/jb/Library/MobileSubstrate/DynamicLibraries/Astolfotok.dylib` и `/var/jb/Library/Application Support/Astolfotok/Astolfotok.bundle/`.

### Свой IPA скриптом

```sh
python3 tools/package_tweak.py .tweak-build      # собрать Dist/*.deb, Dist/Astolfotok.dylib и бандл
python3 tools/inject_ipa.py input/TikTok.ipa Dist/Astolfotok.dylib Dist/TikTok-Astolfotok.ipa
```

`inject_ipa.py` добавляет в IPA `Astolfotok.dylib`, `Astolfotok.bundle` и `LC_LOAD_DYLIB @executable_path/Astolfotok.dylib`. Нужен **расшифрованный** TikTok IPA; если в заголовке Mach-O нет свободного места под новую load-команду или бинарник зашифрован, скрипт скажет использовать Sideloadly Tweak Injection. Папка `input/` пустая и в `.gitignore` — IPA в репозиторий не кладётся.

## Вход в меню

- **Настройки TikTok → строка «Astolfotok»** (иконка-нота на розово-фиолетовом градиенте, подпись «ТТ-мод, скачивание, темы»). Это обычная карточка поверх списка настроек, открывает полное меню.
- **Плавающая кнопка (FAB)** — 48 pt, включена по умолчанию, перетаскивается за пальцем и прилипает к ближнему краю; позиция запоминается (`ast.fabEdge`, `ast.fabY`). Тап — полное меню, долгий тап — M3 bottom sheet быстрых действий. Отключается тумблером `ast.fab`.
- **Долгий тап по аватарке** (0.55 с) в ленте/комментариях — открывает меню, не отменяя обычные тапы (жест распознаётся одновременно с родными жестами TikTok). Тумблер `ast.entryAvatar`.
- **Двумя пальцами** (включено, `ast.gestures`): двойной тап по верхней трети экрана или свайп слева направо — открывает меню. Жесты только наблюдают за событиями `UIWindow sendEvent:` и не поглощают касания.
- Всё это можно выключить по отдельности в разделе «Фишки и вход» меню и в `PreviewApp`.

## Регион

- В меню выбери страну: **RU, KZ, BY, UA, US, TR, DE, PL, AE, KR, JP, GB** (обязательные 12) + FR, BR, CA, IN и «Авто (не менять)». Для каждой — MCC/MNC (3/2–3 цифры), оператор, таймзона, смещение.
- Подмена идёт по нескольким слоям: `CTCarrier` (`mobileCountryCode`, `mobileNetworkCode`, `isoCountryCode`, `setIsoCountryCode:`, `carrierName`), `NSLocale` (`currentLocale`, `autoupdatingCurrentLocale`, `countryCode`, `regionCode`, `localeIdentifier`, `objectForKey:`), `NSTimeZone` (`systemTimeZone`, `localTimeZone`, `defaultTimeZone`), `NSUserDefaults` (только ключи региона/страны/оператора; аккаунт, паспорт, логин, токены, сессии и `ast.*` не трогаются), динамический скан классов `PNSRegion*` / `PNSPrivacyData*` (`getTTNetHeaders`, `getHeaderWithKey:`, `getHeadersWithKeys:`), `BDRegion*` (`_deviceRegionParamsDict`, `countryCode`/`regionCode`/`country`/`region`), сетевые общие параметры (`commonParams`, `pickCommonParams:`, `pickCommonParams:commonParamLevel:`, `p_customedParameter:`) и гео-гейты (`isProhibited`, `isGeoBlockedProfile`, `+[AWEUserDetailHelper isGeoBlocked:]` → NO).
- Список «никогда не подменять»: `account_region`, `user_region`, `home_region`, `device_region`, `passport`, `passport_region`, `register_region` (в `RegionHookDecision.neverList` и в ObjC-фильтре).
- **Сброс кэша региона** удаляет ключи региона/гео из `NSUserDefaults` и файлы `*region*`/`*geo*` в `Library/Caches` (не трогая аккаунт).
- В меню есть предупреждение: TikTok может проверить регион аккаунта и попросить перезайти; совет — менять регион **до входа**, а если лента опустела — перелогиниться. Статус каждого хука (OK / нет хука) виден в разделе «Регион» и в логе.
- Тесты ядра: `RegionTable.validate()`, `RegionHookDecision` (never-list, переписывание параметров, `AUTO`, выключенный тумблер), `RegionCacheReset` (`plan`, `planFiles`), проверки ключей `TweakConfig`.

## Загрузки без вотермарки

- **Share Sheet**: пункт **«Скачать без вотермарки (Astolfotok)»** (`UIActivity`, тип `ru.astolfotok.download`) добавляется в системное меню «Поделиться»; если в items есть файл — копирует в `Documents/Astolfotok/Downloads` и сохраняет в Фото.
- **Перехват кнопки «Скачать» TikTok**: хуки на `AWEDownloadShareChannel`, `AWEDownloadPhotoAlbumShareChannel`, `TTKDownloadNowShareChannel` (`shareWithCompletion:`) вытаскивают `aweme` из `context.target`/`downloadOptions.awemeModel` и запускают наш загрузчик. Снятие запретов: `allowDownload`, `allowShare`, `preventDownload*`, `disableDownload`, `needClientWaterMark`, `isForbidDownload`, `serverWaterMarkURL`.
- **Качество**: ссылки из `video.bitrateModels` (`playAddr.URLList`, `downloadNoWatermarkURL`, `playAddrH264`), выбор **Оригинал / 1080 / 720 / 480**, предпочтение H.264, при «спрашивать» — action sheet со списком реально доступных высот. Ссылки с признаками вотермарки (`watermark`, `wm`, `logo`, `with_watermark` и т.п.) отбрасываются или чистятся от параметров запроса (тумблер `ast.noWatermark`).
- **Фото-карусели**: все картинки из `images[].originURLList` / `downloadURLList` / `URLList` как `@nick_YYYY-MM-DD_<id>_N.jpg`. **Звук**: `@nick_звук_<music_id>.m4a` из `audioBitrateModels[].audioMeta.urlMap` (или `music.playURL`); **обложка** — `@nick_звук_<music_id>.jpg` из `music.cover*`.
- **Очередь**: менеджер на `NSURLSessionDownloadTask` с лимитом одновременных 1–3 (`ast.concurrent`), прогресс/скорость/ETA в HUD и в меню, пауза/возобновление, отмена, повтор, очистка завершённых. Список последних 12 задач виден в разделе «Загрузки» меню.
- **Сохранение**: в Фото (`ast.savePhotos`) и в `Documents/Astolfotok/Downloads` (`ast.saveFiles`), опциональный `.json`-сайдкар с метаданными (`ast.metadata`), опциональный водяной знак-подпись `@Astolfotok` на изображениях (`ast.logoStamp`, по умолчанию выкл.).
- Имена и правила вотермарки/качества вынесены в `core/Sources/AstolfotokCore/DownloadRules.swift` и покрыты тестами (`WatermarkRules`, `QualityPicker`, `DownloadNames`, `estimateBytes`).

## Фишки меню и астольфики

- **Астольфики поверх TikTok**: отдельное pass-through окно уровня `UIWindowLevelNormal + 3`, внутри SwiftUI `Track` (тот же движок и атлас из `Astolfotok.bundle`). Настройки количества (0–20), размера, скорости 0.2–3×, направления, прозрачности 20–100%, поведения, пресетов «Праздник / Спокойно / Ноль», «Погладить всех» — в разделе «Астольфики» меню. В разделе «Астольфики поверх TikTok» меню твика: вкл/выкл (`ast.tickersOverlay`), «Везде / Только лента / Кроме ленты / Скрыто» (`ast.tickerPlacement`), пауза в режиме энергосбережения (`ast.lowPowerPause`). Пауза по бездействию и при клавиатуре — из настроек астольфиков; спрайты кликабельны (их можно гладить), остальная площадь окна пропускает касания в TikTok.
- **Лента и приватность**: в странице TikTok есть тумблеры скрытия рекламы, чистого режима, невидимки, блокировки телеметрии, пропуска обновлений, HQ-аватарок, скорости ленты 0.5–3× и куча переключателей входа. Честно: в текущей сборке это только сохранённые настройки (`ast.hideAds`, `ast.cleanFeed`, `ast.invisible`, `ast.noTelemetry`, `ast.noUpdates`, `ast.avatarHQ`, `ast.feedSpeed`) — их хуки не устанавливаются, потому что без живой версии TikTok нельзя безопасно привязаться к селекторам; диагностика показывает реально установленные хуки. См. таблицу ниже.
- **Безопасный режим**: конструктор твика считает запуски (`ast.starts`); после 2 запусков без чистой сессии (8 секунд) включается `ast.safeModeForced` — хуки региона/загрузок не ставятся, оверлей выключен, но меню и FAB работают, чтобы можно было выйти из безопасного режима. Тумблер «Безопасный режим» в настройках синхронизируется с `ast.safeModeForced` (снятие — со следующего запуска TikTok).
- **Журнал и диагностика**: кольцо из 300 строк в памяти + ротация файла `Documents/Astolfotok/Logs/astolfotok.log` по 1 МБ (`.1`, `.2`) — кнопка «Поделиться логом» в меню. `ASTHookList` отдаёт статус каждого хука (OK / нет хука / отключён / ошибка) в раздел «Регион» и в журнал.
- **Настройки по умолчанию** регистрируются в `NSUserDefaults` под префиксом `ast.*`; «Сбросить настройки твика» возвращает значения по умолчанию.

## Таблица «фича — как реализовано — статус»

| Фича | Как реализовано | Статус |
|---|---|---|
| Бренд, пакет, iOS 15+, arm64/arm64e | `ru.astolfotok.tweak`, `project.yml` цель `AstolfotokTweak` (`library.dynamic`, `LD_DYLIB_INSTALL_NAME=@executable_path/Astolfotok.dylib`), deb rootless+rootful | Готово, собрано в CI (прогон `52345846925`) |
| Фильтр приложений | `Astolfotok.plist` (`com.zhiliaoapp.musically`, `com.ss.iphone.ugc.Ame`, `com.zhiliaoapp.musically.tiktok`) + `ast.extraBundles` | Готово |
| Вход: строка в настройках TikTok | `ASTSettingsBanner` поверх `TTKSettings*` в `viewDidLayoutSubviews`/`viewDidAppear:` + сдвиг contentInset | Готово (селекторы подобраны динамически; статус `Entry.SettingsRow` в диагностике) |
| Вход: FAB 48 pt с перетаскиванием | Pass-through окно `+2`, кнопка с тегом `0xA57`, pan + snap к краю, долгий тап → quick sheet | Готово |
| Вход: долгий тап по аватарке | `ASTAvatarPressRecognizer` на `TTKAvatar*`/`AWEPlayInteractionUserAvatar*`, одновременное распознавание | Готово |
| Вход: жесты двумя пальцами | `-[UIWindow sendEvent:]`: двойной тап по верху, свайп слева направо | Готово |
| Быстрый лист M3 | `QuickSheet` в `UIHostingController` `.overFullScreen`, закрытие по `s.menu = false` | Готово |
| Меню M3 | SwiftUI `Root`/`TikTokPage` в `pageSheet` (.large), общий `Studio` с оверлеем | Готово |
| Регион: таблица 16 стран | `RegionTable`, `validate()` | Готово, тесты |
| Регион: `CTCarrier` ×4 (+carrierName) | runtime swizzle методов `CTCarrier` | Готово |
| Регион: `NSLocale`, `NSTimeZone`, `NSUserDefaults` | runtime swizzle, never-list и фильтр аккаунтов | Готово |
| Регион: PNS/BDRegion/сетевые параметры/модели/гео-гейты | динамический скан `objc_getClassList` и свизлинг найденных методов | Готово, зависит от наличия классов в версии TikTok (видно в диагностике) |
| Сброс кэша региона | `ASTRegionResetCache` + юнит-тесты `RegionCacheReset` | Готово |
| Загрузки: перехват «Скачать» | хуки share-каналов + снятие запретов | Готово, статус `Download.*` в диагностике |
| Загрузки: качество/вотермарка/имена | `DownloadRules` + выбор URL в `ASTDownloadAweme` | Готово, тесты |
| Загрузки: очередь, прогресс, пауза/отмена/повтор, HUD | `ASTDownloadManager` (`NSURLSessionDownloadTask`), лимит 1–3 | Готово |
| Загрузки: Фото/Файлы/`.json`/подпись | `PHPhotoLibrary`, `Documents/Astolfotok/Downloads`, `ASTWriteJobMetadata`, `ASTApplyStamp` (только изображения) | Готово (подпись видео не перекодируется) |
| Share Sheet: «Скачать без вотермарки» | `ASTDownloadActivity` через хук `UIActivityViewController initWithActivityItems:applicationActivities:` | Готово |
| Фото-карусели, звук `.m4a`, обложка | `images[].originURLList`, `audioBitrateModels`/`music.playURL`, `music.cover*` | Готово |
| Массовое скачивание, оффлайн-плеер в твике, «Загрузки» с плеером | В `PreviewApp` есть медиатека/лента/очередь; в твике отдельного оффлайн-плеера нет | Частично (в приложении), в твике — список задач |
| Аватарки/стикеры в твике | Коллекции есть в `PreviewApp`; в твике авто-сохранение стикеров/аватарок не подключено | Нет в твике (есть в приложении) |
| Скрытие рекламы, чистый режим, невидимка, телеметрия, обновления, HQ-аватарки, скорость ленты | Тумблеры и ключи `ast.*` в меню; хуки TikTok не устанавливаются | Настройки есть, эффекта в TikTok нет |
| Астольфики поверх TikTok | Pass-through окно `+3`, SwiftUI `Track`, настройки/пресеты, low power/клавиатура/idle-пауза | Готово |
| Журнал 1 МБ × 3, диагностика хуков | `ASTLogger`, `ASTHookList` | Готово |
| Безопасный режим после 2 крашей | `ast.starts` + `ast.safeModeForced` в `ASTTweak.m`, синхронизация из меню | Готово |
| Онбординг, темы/пресеты, профили `.astf`, экспорт/импорт настроек, сброс | В `PreviewApp`/`src` (меню «Настройки», «Стиль», «Профили»); в твике доступны через меню, сброс настроек твика — на странице TikTok | Готово (общее ядро) |
| Ядро и тесты ≥150 проверок | `swift test --package-path core -c release`, `RegionTests.swift`, `StudioTests` | Готово: `TOTAL: 1514, PASS: 1514, FAIL: 0` (прогон `52345846925`) |
| PreviewApp и 10–14 скриншотов M3 | `PreviewApp`, `tools/preview.py` (14 экранов: `home onboarding features design_light design_dark gray tickers accounts downloads stickers about sheet ticker_on_feed tiktok`) | 14 PNG сняты в симуляторе iPhone 17 Pro / iOS 26.5, `SIM CHECKS: 54 PASS: 54 FAIL: 0`, лежат в `Docs/Shots/` |
| CI: сборка твика + deb/dylib в `Dist/` | `.github/workflows/build.yml`, шаг «Build Astolfotok tweak», `tools/package_tweak.py` | Готово, зелёный прогон `52345846925` (11m06s), артефакты скачаны в `Dist/` |
| IPA-инжект | `tools/inject_ipa.py` (Mach-O `LC_LOAD_DYLIB` + copy dylib/bundle) | Готово; без `input/TikTok.ipa` не запускается |
| README_RU, CONVEYOR_STATUS, CREDITS | Этот файл и соседние | Готово |

## Сборка и проверки

```sh
swift test --package-path core -c release          # тесты ядра (≥150 проверок)
xcodegen generate
xcodebuild -project Astolfotok.xcodeproj -target AstolfotokTweak -configuration Release \
  -sdk iphoneos CONFIGURATION_BUILD_DIR="$PWD/.tweak-build" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build
python3 tools/package_tweak.py .tweak-build        # Dist/*.deb, Dist/Astolfotok.dylib, Astolfotok.bundle
bash tools/build-device.sh                         # приложение-компаньон: IPA + AstolfotokApp*.deb
```

На GitHub Actions (`.github/workflows/build.yml`) один Mac-раннер (`macos-26`, Xcode 26.3 + iOS 26 simulator) последовательно делает: выбор Xcode 26, проверку типов iPhone-исходников, `swift test`, XcodeGen, сборку `AstolfotokTweak` + `package_tweak.py` + `plutil`/`lipo`/`otool`/`ar t`, сборку симулятора, съёмку 14 экранов через `tools/preview.py` (падение скриншотов теперь валит джоб), сборку и упаковку приложения (`build-device.sh`). Артефакты: `iPhone-IPA` (`Dist/` с `Astolfotok-rootless.deb`, `Astolfotok.deb`, `Astolfotok.dylib`, `Astolfotok.bundle`, `Astolfotok-unsigned.ipa`), `CoreTests`, `SimShots` (14 PNG), `Simulator-log` (`sim.log`, `preview.log`).

## Ограничения и предупреждения

- Твик работает только внутри TikTok (`com.zhiliaoapp.musically` и др.); селекторы TikTok меняются от версии к версии, поэтому статус каждого хука выводится в меню/логе, а отсутствие хука тихо отключает соответствующую фичу без падений.
- Публичные API `CTCarrier` в iOS уже отдают ограниченные данные, но TikTok может использовать свои кэши и серверные проверки региона. Предупреждение в меню и совет перезайти — не формальность.
- Водяной знак «Astolfotok» ставится только на изображения (JPEG-перерисовка); для видео перекодирования нет — если выбрана ссылка без вотермарки, вода TikTok не появится, но и наша подпись на видео не рисуется.
- Сохранение в Фото требует доступа к галерее (системный запрос при первом сохранении).
- Сборка iOS-таргета возможна только на macOS/Xcode; локально на Windows проверяются только Python-скрипты и синтаксис YAML.

Сведения о графике — в [CREDITS.md](CREDITS.md), текущий статус конвейера — в [CONVEYOR_STATUS.md](CONVEYOR_STATUS.md).

# Кастомные патчи для Nova Video Player (aos-AVP)

В этой папке хранятся минимальные доработки Nova в виде патчей, чтобы быстро переносить их на новые версии.
Каждый патч — это разница между upstream-ревизией (см. `export_patches.sh`) и рабочим деревом соответствующего репозитория.

Полный прежний набор доработок под v6.6.9 (остальные правки `native/avos` и `FileCoreLibrary`, `PauseScreensaver`, `VideoQualityBadge`, `ExternalBookmarks`, `StreamTitleResolver`, `next_previous_keys_action`) сохранён локально в `.git/sync-20261202/full-6.6.9-patches/` на случай, если какие-то функции понадобится вернуть.

## Список патчей

### 1. `01_medialib.patch` (MediaLib)
- **Коды языков** (`ISO639codes.java`): `getEnglishLanguageNameForLetterCode` не падает на некорректных кодах дорожек (`5.1`, `..`) — раньше `Locale.Builder` бросал `IllformedLocaleException`.
- **Путь на сетевом сервере** (`UriUtils.isValidPath`): проверяется как строка (абсолютный, без `//`, `.` и `..`), а не через `File.getCanonicalPath()` локальной файловой системы — та отклоняла пути, совпадающие с символическими ссылками устройства (`/etc/...`, `/sdcard/...`), а под Windows — любые пути.
- **Зависание при переключении на следующую серию по SMB** (`IndexHelper.java`, `XmlDb.java`): если чтение сетевого `.archos.resume.xml` не уложилось в 7-секундный таймаут, `IndexHelper.XmlObserver.onParseFail` возвращает локальную информацию (`onVideoDbInfo(null, true)`) вместо зависания плеера; ответ одного разбора в `XmlDb` снимает только свой `MSG_PARSE_TIMEOUT`.
- **Обратная транслитерация и скрапинг**
  - `TransliterateUtils.java`: обратная транслитерация (`Kholop` → `Холоп`, `Moya` → `Моя`, `Ekipazh` → `Экипаж`, `Otchayanie` → `Отчаяние`). Однозначно не восстановимое (`ts` — «ц» или «тс», пропущенный мягкий знак: `nelzya` → «нелзя») оставляется нечёткому поиску TMDb и оценке совпадений. Единственный дополнительный вариант — разделительный мягкий знак перед йотированной гласной после согласной (`Druzja` → «Друзя», затем «Друзья»); берётся вариант, для которого TMDb находит точное совпадение названия. Русские правила включаются только при русском языке скрапинга (или русской системной локали, если язык не задан). В `MovieScraper3` транслит запрашивается в TMDb только если остальные варианты ничего не нашли; в `SearchShow` — при нулевом результате.
  - Немецкий транслит (`ae` → `ä`) включается по языку скрапинга, а системная локаль учитывается только если язык не задан.
  - `ParseUtils.java`: `splitBilingualTitle` разделяет склеенные русско-английские названия; нумерация вида `01.Название` (с ведущим нулём) отрезается, а `21.Jump.Street`, `2.Fast.2.Furious`, `007.Skyfall` — нет; расширен список релизного мусора (`webdl`, `camrip`, `telecine`...).
  - `MovieScraper3.java` / `ShowScraper4.java`: поиск по частям двуязычного названия. В `MovieScraper3` расстояние результата — лучшее расстояние Левенштейна до любого написания названия (имя файла, его транслит, части двуязычного названия). При равном расстоянии учитывается близость года выпуска к году из имени файла (год в начале имени не учитывается) и (при русском транслите) совпадение оригинального названия с транслитом; затем порядок upstream.
  - `TvShowPathMatcher.java`: сериал по пути `<папка сериала>/<сезон>/<серия>` распознаётся при любом имени папки — `The Orville (2017)`, `Shameless (US) (2011)`, `The.Orville.AV1.WEB-DLRip(1080p).8 bit.Djon`; релизный мусор отрезается, страна и год берутся из скобок или года в конце имени, путь декодируется (`%20`), папка из одного мусора отклоняется.
- **Сборка и тесты**: `build.gradle` — настройки юнит-тестов под Windows/JDK; добавлены тесты `TransliterateUtilsTest`, `TvShowPathMatcherTest`, `UriUtilsPathTest` и тест в `TrackNamingTest`.

### 2. `02_video.patch` (Video)
- **Плейлисты M3U/M3U8 и автоплейлист TorrServe** (`M3uParser.java`, `AndroidManifest.xml`, `PlayerActivity.java`, `PlayerService.java`)
  - `AndroidManifest.xml`: intent-фильтр для `.m3u`/`.m3u8` (с MIME-типом и без).
  - `M3uParser.java`: разбор `#EXTINF` (включая атрибуты с запятыми в кавычках), BOM, CRLF, UTF-8 и windows-1251, относительные пути, ограничение размера, проверка HTTP-ответа. HLS-потоки (`#EXT-X-...`) передаются плееру как есть. Поддержка extra `videoList`/`titleList` (MX Player API).
  - При просмотре одного файла торрента (`/stream/<файл>?link=<hash>...`) плеер в фоне запрашивает плейлист по тому же пути с `.m3u` (`/stream/<файл>.m3u?link=<hash>&m3u`) и заряжает список серий в `PlayerService`. При открытии нового видео без плейлиста старый плейлист сбрасывается.
- **Переключение серий и медиа-клавиши** (`PlayerController.java`, `PlayerService.java`, `UpdateNextTask.java`)
  - Клавиши `Channel Up/Down`, `Page Up/Down`, `Media Next/Previous`, `G`/`H` в `PlayerController` вызывают `PlayerService.playPrevious()` / `PlayerService.playNext()`, объединяясь с `MediaSession` callbacks из upstream.
  - `isMediaSessionKey`: медиаклавиши всегда поглощаются плеером во время загрузки/переключения, чтобы система не передала их другому приложению.
  - `UpdateNextTask.java` + `PlayerService.java`: поиск следующего и предыдущего элемента (включая удалённый M3U/TorrServe-плейлист, папку и серии; для «предыдущего» — также история `mPreviousStack`), сохранение и сброс исходного заголовка элемента при переключении (`switchVideo`, `prepareIntentForNextItem`).
- **Точная перемотка шагом и накопление быстрых нажатий** (`PlayerController.java`, `VideoPreferencesCommon.java`, `res/layout*/player_controller_inside.xml`, `res/values/arrays.xml`, `res/values/strings.xml`, `res/values-ru/strings.xml`, `res/xml/preferences_video.xml`)
  - Настраиваемый шаг перемотки `seek_step` (2–60 с, по умолчанию 10 с) для кнопок влево/вправо и двойного тапа (`onSeek`). Шаги копятся от цели `mNextSeek`, а не от позиции, возвращаемой плеером во время сика; порог удержания `SEEK_LONG_INIT_DELAY` увеличен до 400 мс.
  - Настраиваемая задержка перемотки `seek_delay` («Выкл.» / 300 / 500 / 750 / 1000 мс, по умолчанию 300 мс): быстрые нажатия накапливаются через `MSG_SEEK_COMMIT` в один сик, а суммарный сдвиг (`+1:00` / `−0:45`) показывается в `osd_seek_offset` над панелью перемотки.
- **Русская локализация** (`res/values-ru/strings.xml`, `res/values/strings.xml`, `res/xml/preferences_more_leanback.xml`): переведены все видимые пользователю строки и настройки (включая бэкап/восстановление медиатеки, встроенный обновлятор, алгоритмы скорости звука, IntroDB, расширенные настройки ТВ-интерфейса, Trakt, OpenSubtitles, масштаб/растяжение, время окончания, Watch Next, задержку звука, сетевые папки).
- **Сборка и тесты под Windows / JDK 17+**: `build.gradle` (подпись release debug-ключом при отсутствии `keystore.properties`, `--add-opens` для Robolectric), `gradlew.bat`, тест `M3uParserTest`.

### 3. `03_root_core_mk.patch` (корень проекта)
- Сборка нативной части под Windows (`make` из w64devkit): пути с обратными слэшами, `ndk-build.cmd`, `$(MAKE)` вместо `make`, убрана пустая строка в `define make_avos` (чтобы GNU Make 4.4.1 не передавал `@if` буквально в `sh`).

### 4. `04_native_avos.patch` (native/avos)
- **Точная перемотка на заданный шаг**:
  - `avos_mp_video.c` (`avos_mp_video_seek`): поиск ключевого кадра всегда выполняется НАЗАД от цели (`STREAM_SEEK_BACKWARD`), чтобы перемотка вперёд не перескакивала цель на длину GOP.
  - `stream_video.c`: уточняющий проход (`_stream_play_n_frames`) выполняется также при перемотке вперёд (убрано условие `old_time > target_ts &&`).

*(Подмодуль `FileCoreLibrary` возвращён к чистому состоянию upstream — патч для него не требуется.)*

---

## Синхронизация 2 декабря 2026 (минимизация патчей)

Рабочая ветка — `nova-6.6.9-mod`. Корень объединён с `origin/nova` (`0a089ba8`, включая теги `v6.6.6`–`v6.6.9`), а `FileCoreLibrary` (`5933df19`), `MediaLib` (`30d779eb`), `Video` (`0dadd6e0`, `v6.6.9`) и `native/avos` (`ae2bd49a`) — с актуальной веткой `origin/v6.6`.

Резервные копии:
- до синхронизации с upstream: ветки `backup/pre-sync-20261202` и `refs/backup/pre-sync-20261202-stash` (плюс копии в `.git/sync-20261202/`);
- полный набор объединённых патчей под `v6.6.9` до минимизации: `.git/sync-20261202/full-6.6.9-patches/`.

Текущий минимизированный состав оставляет в `Video` и `native/avos` обратную транслитерацию, автоплейлист TorrServe/M3U, переключение серий и точную перемотку на заданный шаг с накоплением быстрых нажатий, при максимальном приближении остальной базы к чистому upstream.

## Обновление Nova до новой версии

1. Обновите upstream (`git pull`, новый тег/ветка) в корне и сабмодулях.
2. Примените патчи (скрипт идемпотентен и пропускает уже применённые):
   ```powershell
   .\apply_patches.ps1
   ```
   *(или в bash: `./apply_patches.sh`)*
3. Если патч не применился, разрешите конфликты в соответствующем репозитории.
4. Обновите upstream-ревизии (`*_BASE`) в `patches/export_patches.sh` и перегенерируйте патчи:
   ```bash
   bash patches/export_patches.sh
   ```
   Не сохраняйте `git diff` через `>` в PowerShell: получится UTF-16, который `git apply` не читает. Скрипт пишет патчи средствами git (UTF-8, LF), а `.gitattributes` запрещает git менять в них концы строк.
5. Соберите APK:
   ```powershell
   $env:JAVA_HOME = "C:\Program Files\Android\Android Studio\jbr"
   $env:ANDROID_HOME = "$env:LOCALAPPDATA\Android\Sdk"
   $env:ANDROID_SDK_ROOT = "$env:LOCALAPPDATA\Android\Sdk"
   $env:Path = "e:\_SOFT\w64devkit\bin;$env:JAVA_HOME\bin;$env:Path"
   cd Video
   .\gradlew.bat assembleNoamazonRelease
   ```
   Готовый APK для ТВ (`armeabi-v7a`) появится в `Video\build\outputs\apk\noamazon\release\`.

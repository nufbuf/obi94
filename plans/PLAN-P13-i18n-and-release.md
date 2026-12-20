# PLAN-P13-i18n-and-release.md — Графика, карты, перевод EN/RU и релиз на английском

- **Протокол:** см. `.agents/skills/vibe-protocol/SKILL.md`
- **Основание:** запрос пользователя от 2026-12-19 (порядок: Фотки → Карты → Перевод всей игры EN по умолчанию + RU → Релиз и документы GitHub на английском)
- **Статус:** Одобрен пользователем (2026-12-19)
- **Зависимости:** П0–П11 (выполнены), П12 Этапы 1–2 (аудит и чистка репо выполнены; Этапы 3–4 П12 поглощены этим планом)
- **Ограничения:**
  - Не трогать без отдельного согласия: `export_presets.cfg`, порядок автолоадов в `project.godot`, `tests/`, формулы `core/flight_model.gd` и `autoload/game_rules.gd`, сетевые RPC `NetworkManager`, формат `.obimap`, ключи `user://settings.cfg` (для `language` — только миграция).
  - `project.godot` правится только при прямом «ок» пользователя (замена `config/icon` на Этапе 1).
  - Перед правкой `drone.gd` обязательно прочитать `core/GEMINI.md`.
  - Файлы `>40 КБ` не читать целиком — работать через `tools/obi.py outline` / `StartLine`/`EndLine`.

## Принятые решения (по умолчанию, 2026-12-19)
1. **Иконки `ui/icons/modes/*.png`:** на Этапе 1 заменяем те из 9 исходников, которые подготовит пользователь (и пересобираем `_64`/`_128`). Неиспользуемые `football_5v5*.png` можно удалить; для оставшихся старых фиксируем статус в `CREDITS.md`.
2. **Объём английской документации:** на Этапе 4.1 переводим все публичные документы для GitHub (`README.md`, `CONTRIBUTING.md`, `CREDITS.md`, `docs/GITHUB_RELEASE_CHECKLIST.md`, `docs/cloudflare_worker/README_DEPLOY.md`, `docs/BENCHMARK.md`, `docs/NETWORKING_ARCHITECTURE.md`, `docs/MAP_PROTECTION_FORMAT.md`, `docs/STYLE.md` и пр. публичные гайды). Внутренние инструкции для ИИ (`GEMINI.md`, `CLAUDE.md`, `CODEMAP.md`, `codemap/`, `plans/`) остаются на русском.
3. **Масштаб локализации (замер 2026-12-19):** 0 следов существующей i18n; **112 файлов `.gd` (~4 183 строки кода с кириллицей)** и **6 сцен `.tscn` (36 строк)**. Шрифты `Oswald-Bold.ttf` и `RobotoCondensed-Medium.ttf` поддерживают и латиницу, и кириллицу.
4. **Инвариант безопасности:** по сети и в конфиги передаются машинные ID/ключи, **не** переведённые строки. Английский (`"en"`) — язык по умолчанию, переключение на русский (`"ru"`) доступно в настройках.

---

# Фаза 1 — Графика и бренд

### Этап 1. Логотип, иконка, баннер и иконки режимов — Сделано и подтверждено человеком (подробности в архиве: plans/PLAN-P13-i18n-and-release-archive.md)

---

# Фаза 2 — Карты

## Этап 2. Доводка стандартных карт, превью и двуязычные метаданные
- **Статус:** Геометрия, барьеры, фиксы и превью всех 4 карт выполнены (перенос EN-метаданных карт объединяется с Фазой 3 — Этап 3.1 / 3.8)
- **[Модель: Helium (Medium)] [Спор: нет]**
- **Задачи:**
  1. Проработать каждую из 4 встроенных карт по отдельному плану и референсам пользователя:
     - **MAP-01 (Футбол, `builtin`)** — `plans/maps/MAP-01-football.md` — **сделано** (396 объектов, границы `62×28×98 м`, `Y = -4..24 м`, ворота `Y = 10 м`, фикс серого экрана в `custom_map_player.gd`, чистый ракурс превью `SHOT_VIEWS[0..1]`).
     - **MAP-02 (Дуэль, `builtin:duel`)** — `plans/maps/MAP-02-duel.md` — **сделано** (187 объектов, цилиндр `r=46→7 м`, `Y = -4..32 м`, 4 корпуса-туннеля, эстакады, 4 ролевые двери, разнесены центральные кольца без Z-fighting).
     - **MAP-03 (Заморозка, `builtin:freeze`)** — `plans/maps/MAP-03-freeze.md` — **сделано** (180 объектов, коробка `84×34×112 м`, `Y = -4..30 м`, базы `Z=±44 м`, ледяное кольцо на А-опорах без Z-fighting, 4 модуля, арочные фланги со стеклом).
     - **MAP-04 (Свободный полёт, `builtin:free_flight`)** — `plans/maps/MAP-04-free-flight.md` — **сделано** (243 объекта, полигон `240×124×240 м`, `Y = -4..120 м`, трасса с одиночными кольцами без Z-fighting, 3 башни дайвинга, слалом, фристайл-парк; авто-режим `FREE_FLIGHT` без мяча и ворот).
     - *Готово, когда:* пользователь подтвердил геометрию и состав всех 4 стандартных карт.
  2. Перевести названия и описания всех встроенных карт в `scripts/maps/builtin_maps.gd` (и `builtin_map_meta()` в `scripts/maps/custom_map_io.gd`) на английский (основные значения по умолчанию) и подготовить ключи/строки для русского перевода — **перенесено в Фазу 3 (Этап 3.1 / 3.8)**.
     - *Готово, когда:* без локализации карты показываются по-английски и готовы к переключению на RU.
  3. Исправлен рендер превью встроенных карт в `scripts/ui/preview_trash_helper.gd` (`SHOT_VIEWS[0..1]` сдвинуты в `(0, 14.5, ±36)`, отключены ворота на `builtin:free_flight`, масштаб обзора для `240×240 м`) и перерендерены по 5 свежих картинок для всех 4 карт (`user://preview_cache/sha_OBI*`).
     - *Готово, когда:* превью отображаются чисто.
- **Чек-лист проверки (для человека):**
  1. Запустить каждую стандартную карту (Футбол, Дуэль, Заморозка, Свободный полёт) и облететь арену/трассу.
  2. Проверить границы/сужение зоны, ворота, спавны и видимость препятствий.
  3. Убедиться, что названия и описания карт выглядят аккуратно на карточках выбора.

---

# Фаза 3 — Перевод всей игры (EN по умолчанию + переключатель EN/RU)

### Этап 3.1. Архитектура локализации и переключатель языка — Сделано и подтверждено человеком (подробности в архиве: plans/PLAN-P13-i18n-and-release-archive.md)

### Этап 3.2. Главное меню, пауза, запуск режимов и общие UI-компоненты (+ `.tscn`) — Сделано и подтверждено человеком (подробности в архиве: plans/PLAN-P13-i18n-and-release-archive.md)

### Этап 3.3. Настройки, HUD-панель, контроллер, калибровка, рейты и клавомышь — Сделано и подтверждено человеком (подробности в архиве: plans/PLAN-P13-i18n-and-release-archive.md)

### Этап 3.4. Сеть, лобби, таблица счёта, чат и килл-фид — Сделано и подтверждено человеком (подробности в архиве: plans/PLAN-P13-i18n-and-release-archive.md)

### Этап 3.5. Игровой HUD, дрон, Заморозка, мяч и системные автолоады — Сделано и подтверждено человеком (подробности в архиве: plans/PLAN-P13-i18n-and-release-archive.md)

### Этап 3.6. Мастерская, повторы и статистика — Сделано и подтверждено человеком (подробности в архиве: plans/PLAN-P13-i18n-and-release-archive.md)

### Этап 3.7а. Редактор карт — панели сборки, меню и шаблоны — Сделано и подтверждено человеком (подробности в архиве: plans/PLAN-P13-i18n-and-release-archive.md)

### Этап 3.7б. Редактор карт — ядро, выделение, трансформы, гизмо и слои — Сделано и подтверждено человеком (подробности в архиве: plans/PLAN-P13-i18n-and-release-archive.md)

### Этап 3.8. Цех покраски, библиотеки деталей/текстур и I/O карт — Сделано и подтверждено человеком (подробности в архиве: plans/PLAN-P13-i18n-and-release-archive.md)

### Этап 3.9. Аудит перевода и полировка — Сделано и подтверждено человеком (подробности в архиве: plans/PLAN-P13-i18n-and-release-archive.md)

---

# Фаза 4 — Релиз и документы GitHub на английском

### Этап 4.1. Перевод публичных документов и ссылок для GitHub — Сделано и подтверждено человеком (подробности в архиве: plans/PLAN-P13-i18n-and-release-archive.md)

### Этап 4.2. Экспорт, скриншоты, чистый клон и финализация релиза — Сделано и подтверждено человеком (подробности в архиве: plans/PLAN-P13-i18n-and-release-archive.md)

---

# Фаза 5 — Комьюнити, публикация и моддинг (Discord, itch.io, mod.io)

### Этап 5.1. Дискорд-сервер и ссылки комьюнити — Сделано и подтверждено человеком (подробности в архиве: plans/PLAN-P13-i18n-and-release-archive.md)

## Этап 5.2. Страница itch.io и план публикации карт/модов на mod.io
- **Статус:** Сделано и проверено ИИ (Статус 3) — itch.io опубликован (`https://obi94.itch.io/obi94`), mod.io создан как Hidden (`https://mod.io/g/obi944`), все ссылки в `README.md`; ждёт финальной проверки человеком и нажатия Publish на mod.io (добавлено по запросу пользователя 2026-12-19)
- **[Модель: Orchestrator Neon (Medium)] [Спор: да]**
- **Роли спора:**
  1. *Релиз-продюсер (itch.io)* (страница, обложки/размеры, описание EN, теги, раздача Windows-билда `obi94.exe` и обновлений через `butler` vs ручная загрузка).
  2. *Архитектор моддинга (mod.io)* (публикация карт `.obimap` и скинов: стартовать ли с веб-каталога mod.io + ссылки из игры, или сразу планировать API/подписку в Мастерской; ограничения безопасности и `MAP_PROTECTION_FORMAT.md`).
  3. *Риск-инженер (лицензии, модерация, квоты)* (совместимость AGPL-3.0 с правилами itch.io/mod.io, проверка пользовательских карт, отсутствие секретов/API-ключей в открытом репо).
- **Задачи:**
  1. Провести обсуждение/спор и зафиксировать решения по `itch.io` и `mod.io` (объём v1 vs будущий раунд) — **сделано** (см. `## Решения по публикации`).
     - **itch.io:** тексты страницы на EN, список медиа (обложка `630×500`, баннер, скриншоты `16:9` из Этапа 4.2, GIF геймплея), настройки страницы (цена Free / Pay what you want, теги, системные требования, ссылки на GitHub/Discord/mod.io).
     - **mod.io:** какие типы контента публикуем (карты `.obimap`, позже — паки/текстуры), формат архива и превью, ручная загрузка в v1 vs интеграция в игру через API в отдельном плане (ключи только вне репозитория!).
  2. Подготовить готовые черновики описаний и чек-листы публикации для обеих площадок (`docs/PUBLISHING_GUIDE.md`) — **сделано**.
  3. Добавить ссылки на `itch.io` и `mod.io` в `README.md` (после создания страниц пользователем) — **сделано** (`https://obi94.itch.io/obi94` и `https://mod.io/g/obi944`).
  - *Готово, когда:* решения по обеим площадкам согласованы, подготовлены черновики страниц/гайдов, ссылки готовы к вставке в `README.md` (и при желании — в меню игры).
- **Чек-лист проверки (для человека):**
  1. Проверить черновик страницы `itch.io` (обложка `630×500`, скриншоты, описание, отметка Generative AI, скачивание чистого `.zip` с лицензиями).
  2. Проверить страницу игры на `mod.io` (тестовая загрузка одной `.obimap`-карты с превью, Author ID и Map Code).
  3. Убедиться, что все ссылки (`GitHub` ↔ `Discord` ↔ `itch.io` ↔ `mod.io`) работают и ведут куда надо.

---

## Решения по публикации (зафиксировано на Этапе 5.2 после спора 3 ролей)
- **itch.io (v0.1.0):** ручная загрузка чистого `.zip` (`obi94-v0.1.0-win64.zip`, без `build/maps/` и `*.TMP`; `butler` отложен до частых патчей). Обязательно доложить в архив `libwebrtc_native.windows.template_release.x86_64.dll`, `LICENSE`, `CREDITS.md`, `ui/fonts/OFL-*.txt` и все 7 `addons/webrtc_native/LICENSE.*` (так как `export_presets.cfg` исключает `*.md,*.txt` из `.pck`). Цена: Free / Pay what you want (`$0` мин.), статус Prototype. Обязательно заполнить форму **Generative AI disclosure** (`Code`, `Graphics` / Google Flow, `Sound` / Lumina SFX) и предупреждение про unsigned `.exe` (SmartScreen). Отклонённые варианты: платный пейволл (конфликт с AGPL-3.0 / ожиданиями прототипа), CLI `butler` на старте (лишняя сложность для непрограммиста).
- **mod.io (v1):** **только веб-каталог + ручной импорт** (`.obimap` через уже готовые кнопку `IMPORT MAP (.obimap)` и drag-and-drop в `workshop_screen.gd`). Подпись `OBI2` (Author ID `XXXX-XXXX-XXXX` и Map Code `XXXX-XXXX`) и превью указываются в карточке и архиве `<name>.zip`. `.obipart`/`.obipack` — позже (фильтр диалога сейчас только `*.obimap`). Отклонённые варианты: API/автоподписка в игре на Этапе 5.2 (требует OAuth, HTTP-клиента, внешнего хранения ключей, GDPR-экрана согласия и доработки проверок импорта).
- **Найденные задачи в бэклог (не меняем код на 5.2):** политика отклонения `unsigned`/`invalid` в `custom_map_io.gd:import_file`, проверка размера JSON-ветки `read_map()`, учёт возврата `TextureLib.validate()` в `_opt2_read_obi`, фильтр `.obipart`/`.obipack` в `workshop_screen.gd:2355`, текст лицензии `Lumina Open Game Audio License 1.0`, проверка условий Google Flow для AGPL-3.0, заполнение `application/icon` и `file_version` в `export_presets.cfg`, плейсхолдер `<repository-url>` в `README.md:60` и `docs/DISCORD_SETUP.md`.
- **Красные линии:** не коммитить API-ключи mod.io, `BUTLER_API_KEY`, `COTURN_SECRET`, `author_private.key`; не выкладывать бинарник без комплекта лицензий и ссылки на `worker.js`; не скрывать использование ИИ.

---

## Решения по i18n (зафиксировано на Этапе 3.1 после спора 3 ролей)
- **Формат и структура словарей:** модульные файлы GNU gettext `.po` в `translations/ru/ru_*.po` (на Этапе 3.1 создан `translations/ru/ru_core.po`; в Этапах 3.2–3.8 добавляются доменные файлы `ru_menu.po`, `ru_settings.po`, `ru_net.po`, `ru_hud.po`, `ru_workshop.po`, `ru_editor.po`, `ru_painter.po` < 40 КБ каждый). Отклонённые варианты: `.csv` (зависит от `.import`/`.translation` на чистом `git clone` и хрупок в одном большом файле), `.json` (требует ручного парсера и не поддерживает `msgctxt`).
- **Загрузка и хелпер:** `scripts/core/i18n.gd` (`class_name I18n`, не автолоад) грузит явный константный список `RU_PO_FILES` через `ResourceLoader.load()` в `SettingsService._ready()` до загрузки `main_menu.tscn`, без правки `project.godot` и `export_presets.cfg` (работает в headless, на чистом клоне и в embedded PCK).
- **Схема ключей:** английские строки как `msgid` (+ `msgctxt` для омонимов); в `Node`/`Control` — нативный `tr(...)`, в `static func` и `RefCounted` — `I18n.t(...)`. Отклонённый вариант: искусственные ключи `UI_*` (двойная работа для моделей Helium и риск увидеть сырые ключи при пропуске).
- **Миграция `settings.cfg`:** `SETTINGS_SCHEMA_VERSION` оставлен `3` (чтобы не ломать 9 проверок в `tests/test_settings_migration.gd` и `tests/test_p9_stage4_presets_potato.gd:72`). Ключ `[ui] language` (`"en"` по умолчанию, поддерживаются `"en"` и `"ru"`), сигнал `SettingsService.language_changed(locale: String)`, `set_language()`, сброс в `"en"` в `reset_all_settings()`, чтение старых профилей v0–v3 с дефолтом `"en"` без перезаписи файла на диске.
- **Живое обновление UI и поиск:** доставка через `NOTIFICATION_TRANSLATION_CHANGED` + отложенный (`call_deferred`) `_rebuild_for_language()` в `SettingsScreen` (с сохранением контекста, активной секции, подвкладок и поиска; без `reload_current_scene()` и без сдвига индексов `0..3` в `SystemSubTabs`). Переключатель `LanguageOptionButton` (`English` / `Русский` — нативные названия) размещён в карточке `LanguageCard` над `SystemSubTabs`; поиск `SettingsSearchIndex` пересобирается с двуязычными `keywords` (`EN` + `RU`).
- **Красные флаги безопасности для Этапов 3.2–3.8:**
  1. Протокольный ключ `"Система"` в чате (`network_manager.gd:2997`, `demo_recorder.gd:327`, `drone_chat.gd:158,168`, `demo_hud.gd:1438`) — принимать оба (`"Система"` / `"System"` / `team == "system"`), переводить только при рендере.
  2. Сентинелы `"Стандартная арена"` и `BuiltinMaps.NAME_FOOTBALL` (`custom_map_io.gd:1713-1727,1849`, `stats_service.gd`, `demo_recorder.gd`, `demo_viewer.gd`, `demos_screen.gd`, `network_manager.gd`) — распознавать по `builtin*` ID и легаси-имени, переводить только отображение в UI.
  3. Сравнение `sc_name == "Вы"` в `drone.gd:6371,6666,6670` — переводить безопасно (лучше опираться на `peer_id`/локальный флаг).
  4. Диспетчер комнат (`network_manager.gd:865-880`): в браузере комнат отображать режим по машинному `mode_key`, а не по строковому `mode_title` хоста.
  5. Не переводить внутренний технический формат отчётов `GameLog` (завязан на `tests/test_game_log.gd`).
  6. Осторожность с `GameRules.get_anti_bus_mode_title()` (проверяется в `tests/test_p3_stage3_anti_bus.gd`, правила `game_rules.gd` запрещают менять формулы/константы).
  7. В `confirm_dialog.gd` переводить дефолты и `cancel_text` на лету, а перевод применять до `.to_upper()`.
- **Реестр автотестов `tests/`:** на Этапе 3.1 сломано **0** существующих тестов (`test_i18n_stage1.gd`, `test_settings_migration.gd`, `test_settings_isolation.gd`, `test_p6_settings_screen.gd`, `test_p9_stage4_presets_potato.gd` — все зелёные). На Этапах 3.2–3.8 **37 файлов тестов** проверяют захардкоженные русские строки и потребуют согласия пользователя на обновление ассёртов:
  - *Этап 3.2 (3):* `test_fpv_sound_and_mechanics_v11.gd`, `test_p6_settings_screen.gd`, `test_p6_stage2_ui_foundation.gd`.
  - *Этап 3.3 (5):* `test_p5_stage3_wizard_mode_and_range.gd`, `test_p5_stage4_controller_tabs_kbm_ui.gd`, `test_p6_controls_visuals.gd`, `test_p6_stage7_wizard_and_regress.gd`, `test_p7_stage2_hud_editor.gd`.
  - *Этап 3.4 (5):* `test_p3_stage3_anti_bus.gd`, `test_p5b_freeze_stage51.gd`, `test_p5b_freeze_tag_net_sync.gd`, `test_stage3_ping.gd`, `test_stage6_network_ui.gd`.
  - *Этап 3.5 (8):* `test_controller_and_spawn.gd`, `test_system_panel.gd`, `test_game_log.gd`, `test_p5b_freeze_stage46.gd`, `test_p5b_freeze_stage47.gd`, `test_p5b_freeze_stage48.gd`, `test_p5b_freeze_visual_hud.gd`, `test_stage5_simple_flight_hud.gd`.
  - *Этап 3.6 (8):* `test_demo_chat.gd`, `test_demo_preview_stage1.gd`, `test_p7_stage3_demos_filters.gd`, `test_p7_stage4_demo_hud.gd`, `test_p7_stage5_stats_data.gd`, `test_p7_stage6_stats_ui.gd`, `test_player_stats_calculator.gd`, `test_stage1_serious_mode.gd`.
  - *Этап 3.7 (5):* `test_p8_stage2_glass.gd`, `test_p8_stage4_menu_tabs_hierarchy.gd`, `test_stage2_selection_overhaul.gd`, `test_stage3_open_env.gd`, `test_stage4_ruler_and_bounds.gd`.
  - *Этап 3.8 (3):* `test_paint_shop_stage4.gd`, `test_paint_shop_stage5.gd`, `test_template_and_multi_paint.gd`.

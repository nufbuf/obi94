# PLAN-P13-i18n-and-release-archive.md — Архив завершённых этапов П13

## Завершённые этапы

### Этап 1. Логотип, иконка, баннер и иконки режимов (Статус 4 — 2026-12-19)
- **Модель:** `Helium (Medium)` | **Спор:** нет
- **Выполнено:**
  1. Обработаны 3 новые картинки из Google Flow (`фотки/`):
     - `docs/brand/logo.png` и `ui/textures/logo_title.png` (`1024×369`, прозрачный фон, кроп + поля 24 px);
     - `docs/brand/app_icon.png` (`1024×1024`, PNG) — прописан в `project.godot` (`config/icon="res://docs/brand/app_icon.png"`);
     - `docs/brand/banner.png` (`1280×640`, 2:1, PNG).
  2. В `scripts/ui/main_menu.gd:318` скорректирован `logo_rect.custom_minimum_size` с `Vector2(360, 82)` на `Vector2(340, 122)` под пропорции нового логотипа.
  3. Восстановлено белое тело мяча и единое лаймовое кольцо с прозрачным зазором в `ui/icons/modes/football_4v4.png` (+ пересобраны `_64` и `_128`) по геометрии `football_1v1.png` / `football_2v2.png`.
  4. Удалены неиспользуемые `ui/icons/modes/football_5v5.png`, `_64.png`, `_128.png` и их `.import`.
  5. Принудительно переимпортированы все обновлённые текстуры через Godot 4.7 `--headless --import --quit`.
  6. Обновлён `CREDITS.md` (добавлены бренд-ассеты, закрыта пометка `[ПРОВЕРИТЬ / НА ЗАМЕНУ]` для `ui/icons/modes/*.png`).
- **Проверка:**
  - `py -3 -X utf8 tools/obi.py check scripts/ui/main_menu.gd` → `OK: 1 scripts compiled cleanly`.
  - `py -3 -X utf8 tools/obi.py test --match p6_stage2_ui_foundation` → `PASS=1 FAIL=0`.
  - Подтверждено человеком в Godot после перезапуска (`F5`).
- **Примечание:** папка `фотки/` осталась на диске (исходники `.jpg`); пользователь может удалить её вручную, чтобы не коммитить в репозиторий.

### Этап 3.1. Архитектура локализации и переключатель языка (Статус 4 — 2026-12-19)
- **Модель:** `Orchestrator Neon (Medium)` | **Спор:** да
- **Выполнено:**
  1. Проведён спор 3 ролей (*Архитектор Godot i18n*, *UI/UX динамической смены языка*, *Риск-инженер*); решения, 7 красных флагов и реестр из 37 тестов с русскими строками зафиксированы в `plans/PLAN-P13-i18n-and-release.md` (`## Решения по i18n`).
  2. Созданы `scripts/core/i18n.gd` (`class_name I18n`, `DEFAULT_LOCALE = "en"`, `RU_PO_FILES`, `normalize_locale()`, `load_translations()`, `apply_locale()`, `t()`) и `translations/ru/ru_core.po` (стартовые строки выбора языка). Без правки `project.godot` и `export_presets.cfg`.
  3. В `scripts/autoload/settings_service.gd` добавлены `DEFAULT_LANGUAGE = "en"`, `language`, `signal language_changed(locale: String)`, `set_language()`, сохранение/чтение `[ui] language` без повышения `SETTINGS_SCHEMA_VERSION` (`3`), загрузка `.po` в `_ready()` и сброс в `"en"` в `reset_all_settings()`.
  4. В `ui/settings/tabs/system_tab.gd` над `SystemSubTabs` добавлена карточка `LanguageCard` с `LanguageOptionButton` (`English` / `Русский`) и двуязычным поиском (`"language"` / `"язык"`), без сдвига индексов `0..3`.
  5. В `ui/settings/settings_screen.gd` добавлены обработка `NOTIFICATION_TRANSLATION_CHANGED`, отложенная пересборка `_flush_language_rebuild()` и `_rebuild_for_language()` с сохранением контекста, активного раздела, подвкладок и поиска.
  6. Добавлен автотест `tests/test_i18n_stage1.gd`.
- **Проверка:**
  - `py -3 -X utf8 tools/obi.py check` по `i18n.gd`, `settings_service.gd`, `system_tab.gd`, `settings_screen.gd`, `test_i18n_stage1.gd` → все `OK`.
  - `py -3 -X utf8 tools/obi.py test --files tests/test_i18n_stage1.gd tests/test_settings_migration.gd tests/test_settings_isolation.gd tests/test_p6_settings_screen.gd tests/test_p9_stage4_presets_potato.gd -j 1 --timeout 60 --no-batch` → `PASS=5 FAIL=0 TOTAL=5 (36.70s)`.
  - Пользователь подтвердил переход («Делай как считаешь нужным» — также разрешено обновлять затронутые русскоязычные тесты на Этапах 3.2–3.8).

### Этап 3.2. Главное меню, пауза, запуск режимов и общие UI-компоненты (+ `.tscn`) (Статус 4 — 2026-12-19)
- **Модель:** `Helium (Medium)` | **Спор:** нет
- **Выполнено:**
  1. Создан словарь `translations/ru/ru_menu.po` (211 записей, `0` дублей, `0` битых блоков) и зарегистрирован в `I18n.RU_PO_FILES` (`scripts/core/i18n.gd`).
  2. Переведены на английский 6 сцен `.tscn`: `ui/test/ui_kit_test.tscn`, `scenes/player_drone.tscn`, `ui/components/confirm_dialog.tscn`, `ui/components/menu_button.tscn`, `ui/components/labeled_toggle.tscn`, `ui/components/labeled_slider.tscn`.
  3. Переведены через `tr()` / `I18nScript.t()` 17 целевых `.gd` + `ui/components/mode_card_button.gd` (`set_title()`): `main_menu.gd` (плюс живое обновление по `NOTIFICATION_TRANSLATION_CHANGED` через `call_deferred("_refresh_menu_locale")` и легаси-матч `"дуэл"` / `"duel"`), `pause_menu.gd`, `solo_setup_screen.gd`, `freeze_setup_screen.gd`, `duel_setup_screen.gd`, `free_flight_setup_screen.gd`, `confirm_dialog.gd` (перевод до `.to_upper()` + `NOTIFICATION_TRANSLATION_CHANGED`), `loading_overlay.gd`, `hitbox_preview_widget.gd`, `collapsible_section.gd`, `labeled_toggle.gd`, `labeled_slider.gd`, `ui_kit_test.gd`, `ui_icons.gd`, `spawn_pitch_preview.gd`, `radar_chart.gd`, `stick_visualizer.gd`.
  4. В `ui_icons.gd` и `loading_overlay.gd` подключён `const I18nScript = preload("res://scripts/core/i18n.gd")` для стабильной работы в статических функциях и headless-проверке.
- **Проверка:**
  - Повторный скан кириллицы: `0` оставшихся видимых строк (только легаси-поиск `"дуэл"` в `main_menu.gd:1442`).
  - `py -3 -X utf8 tools/obi.py check` по 19 изменённым `.gd` → `OK: 19 scripts compiled cleanly (7.65s)`.
  - Автотесты (`-j 1 --timeout 60 --no-batch`): `test_i18n_stage1` **PASS**, `test_p6_settings_screen` **PASS**, `test_p6_stage2_ui_foundation` **PASS**. (`test_fpv_sound_and_mechanics_v11` — старый несвязанный сбой на L41: `ui_hover default volume must be 0.5`.)
  - Подтверждено человеком («ок»).

### Этап 3.3. Настройки, HUD-панель, контроллер, калибровка, рейты и клавомышь (Статус 4 — 2026-12-19)
- **Модель:** `Helium (High)` | **Спор:** нет
- **Выполнено:**
  1. Создан словарь `translations/ru/ru_settings.po` (718 записей, `0` дублей с `ru_core.po`/`ru_menu.po`, `0` несовпадений `%`-плейсхолдеров), подключён в `I18n.RU_PO_FILES` (`scripts/core/i18n.gd`).
  2. Переведены на английский с `I18nScript.t(...)` 25 файлов настроек, HUD-панели, контроллера, калибровки, рейтов, клавомыши и сервисов: `settings_screen.gd` (включая `RADMIN_GUIDE_EN`/`DRONE_FACTS_EN` + ключи `RADMIN_GUIDE_BBCODE`/`DRONE_FACTS_BBCODE`), `camera_hud_tab.gd`, `graphics_tab.gd`, `audio_tab.gd`, `gameplay_tab.gd`, `system_tab.gd` (двуязычные keywords в `_register_search`), `hud_settings_panel.gd`, `crosshair_settings_panel.gd`, `flight_sound_settings_panel.gd` (`PRESET_DISPLAY_NAMES` для сохранения ключей пресетов), `sound_settings_panel.gd`, `log_settings_panel.gd`, `avatar_settings_panel.gd`, `avatar_crop_dialog.gd`, `display_settings_section.gd`, `controller_panel.gd`, `calibration_wizard.gd`, `rates_view.gd`, `kbm_tab_builder.gd`, `button_binding_manager.gd`, `live_input_strip.gd`, `device_visual_widget.gd`, `rate_profiles_helper.gd`, `axis_normalizer.gd`, `drone_calibration.gd`, `settings_service.gd`.
  3. Сохранены ключи `user://settings.cfg`, ключи `FACTORY_FLIGHT_SOUND_PRESETS`, переключатель `Русский`, легаси-ветки в `rate_profile.gd`/`drone_calibration.gd` (`"Кастом"`), нормализация `ё->е` в `settings_search_index.gd` и `input_router.gd`. Файлы `tests/` не трогались.
- **Проверка:**
  - `py -3 -X utf8 tools/obi.py check` по 26 изменённым `.gd` → `OK: 26 scripts compiled cleanly (6.45s)`.
  - Headless-проверка `verify_stage33.gd` → `VERIFY_STAGE33 en_ok=true ru_ok=true`.
  - Автотесты (`-j 1 --timeout 60 --no-batch`): **8 PASS** (`test_i18n_stage1`, `test_p6_rates_ui`, `test_p6_stage4_settings_tabs`, `test_p6_stage2_ui_foundation`, `test_settings_isolation`, `test_settings_migration`, `test_stage5_avatar_crop`, `test_throttle_half_range_guard`); **6 ожидаемых FAIL** (жёстко зашитые русские строки в `tests/`: `test_p6_settings_screen.gd`, `test_p5_stage3_wizard_mode_and_range.gd`, `test_p5_stage4_controller_tabs_kbm_ui.gd`, `test_p6_controls_visuals.gd`, `test_p6_stage7_wizard_and_regress.gd`, `test_p7_stage2_hud_editor.gd`).
  - Подтверждено человеком («ок»).

### Этап 3.4. Сеть, лобби, таблица счёта, чат и килл-фид (Статус 4 — 2026-12-19)
- **Модель:** `Helium (High)` | **Спор:** нет
- **Выполнено:**
  1. Создан словарь `translations/ru/ru_net.po` (368 новых записей, 27 переиспользованы из `ru_core.po`/`ru_menu.po`/`ru_settings.po`, `0` дублей, `0` несовпадений `%`-плейсхолдеров), подключён в `I18n.RU_PO_FILES` (`scripts/core/i18n.gd`).
  2. Переведены на английский (по умолчанию) + русский (через `.po`) 8 файлов этапа без изменения RPC-сигнатур и сигналов: `scripts/ui/net_connect_dialog.gd` (включая маппер `_localize_room_mode_title` по машинному ключу `mode_key`), `scripts/ui/lobby_screen.gd`, `scripts/ui/net_scoreboard.gd`, `scripts/autoload/network_manager.gd`, `scripts/net/online_dispatcher_client.gd`, `scripts/drone/drone_chat.gd`, `ui/kill_feed.gd`, `scripts/ui/stage4_options_helper.gd`.
  3. Сохранены внутренние маркеры `"Система"` (в `network_manager.gd:L2999`, отображается как `System` / `Система` в `drone_chat.gd`) и `"Стандартная арена"` (`current_map_name` и `set_lobby_map`, отображается как `Standard Arena` / `Стандартная арена` в UI) для совместимости с `demo_recorder`, `demo_hud`, `stats_service` и `custom_map_io`. Файлы `tests/` не трогались.
- **Проверка:**
  - `py -3 -X utf8 tools/obi.py check` по 9 изменённым `.gd` → `OK: 9 scripts compiled cleanly (4.97s)`.
  - Headless-проверка `verify_stage34.gd` → `VERIFY_STAGE34: po_checked=368 fails=0` (`RC: 0`).
  - Целевые тесты: **10 PASS** (`test_match_flow_phases`, `test_multiplayer_5v5`, `test_p10_stage4_net_latency`, `test_p3_stage3_anti_bus`, `test_p5b_free_flight_rules`, `test_p5b_freeze_stage52`, `test_scoreboard_layout`, `test_stage1_serious_mode`, `test_stage2_room_browser`, `test_demo_chat`).
  - Ожидаемые сбои в `tests/` из-за захардкоженных русских строк (обновить на Этапе 3.9): `test_p5b_freeze_stage47.gd`, `test_p5b_freeze_stage51.gd`, `test_stage3_ping.gd`, `test_stage6_network_ui.gd`.
  - Старые/несвязанные сбои: `test_kill_feed.gd` (`MAX_ENTRIES == 10 (got 8)`), `test_p5b_freeze_tag_net_sync.gd` (таймаут — известный сбой из `STATE.md`).
  - Подтверждено человеком («ок»).

### Этап 3.5. Игровой HUD, дрон, Заморозка, мяч и системные автолоады (Статус 4 — 2026-12-19)
- **Модель:** `Helium (High)` | **Спор:** нет
- **Выполнено:**
  1. Создан словарь `translations/ru/ru_gameplay.po` (280 новых записей, 21 переиспользована из предыдущих `.po`, `0` конфликтов, `0` несовпадений `%`-плейсхолдеров), подключён в `I18n.RU_PO_FILES` (`scripts/core/i18n.gd`).
  2. Переведены все 20 файлов этапа (341 строка кириллицы в коде → `0`):
     - Дрон и повторы: `drone.gd` (кэш `_ensure_hud_i18n_cache()` для горячих циклов и обновление таймера смерти по целой секунде; внутреннее имя вкладки `DisplayAndGraphics`; флаг `sc_is_self_fallback` вместо сравнения с `"Вы"`), `scripts/drone/drone_hud_debug.gd`, `scripts/drone/drone_freeze_spectator.gd`, `scripts/drone/drone_replay.gd` (кэш `_last_crash_cd_sec`).
     - Заморозка, прокси и маркеры: `scripts/ui/freeze_tag_hud.gd`, `scripts/world/freeze_solo_controller.gd`, `scripts/world/freeze_ice_sphere.gd` (кэш `_last_invuln_tenths`), `scripts/world/freeze_stage3_preview.gd`, `scripts/world/freeze_net_bridge.gd`, `scripts/world/remote_drone_proxy.gd`, `scripts/ui/base_waypoint_markers.gd`.
     - Автолоады, мяч, аватарки, арена: `scripts/autoload/fps_counter.gd`, `scripts/autoload/sfx_service.gd` (`SOUND_TITLES`), `autoload/game_rules.gd` (только `MODE_CONFIGS[...]["name"]` и тексты `get_anti_bus_mode_title`/`desc`; константы и формулы не тронуты), `scripts/autoload/game_log.gd` (заголовки AI-отчёта на EN), `scripts/autoload/team_score_manager.gd`, `game/ball_controller.gd` (4 console `print`), `game/ball/ball_rescue_system.gd`, `scripts/core/avatar_service.gd`, `maps/test_arena/map.gd` (маркеры спавна мяча).
  3. Примечание: `core/GEMINI.md` в репозитории отсутствует (использовался корневой `GEMINI.md`). `tests/` и RPC `NetworkManager` не трогались.
- **Проверка:**
  - `py -3 -X utf8 tools/obi.py check` (21 скрипт) → `OK: 21 scripts compiled cleanly (10.75s)`.
  - Скан кириллицы по 20 файлам этапа → `0` строк.
  - Headless-проверка `verify_stage35.gd` → `VERIFY_STAGE35 po_checked=280 fails=0` (`RC: 0`).
  - Целевые тесты: **9/15 PASS** (`test_p2_stage1_audio_pack`, `test_p4_stage1_balance_config`, `test_tz_v09_features`, `test_stage4_avatars`, `test_p5b_freeze_stage49`, `test_p5b_freeze_stage52`, `test_stage5_simple_flight_hud`, `test_p7_stage1_hud_perf`, `test_p9_stage4_presets_potato`); **6 ожидаемых сбоев** из-за кириллицы в `tests/` (для Этапа 3.9): `test_p3_stage3_anti_bus.gd`, `test_p5b_freeze_visual_hud.gd`, `test_p5b_freeze_stage46.gd`, `test_p5b_freeze_stage47.gd`, `test_p5b_freeze_stage48.gd`, `test_p7_stage2_hud_editor.gd`.
  - Подтверждено человеком («ок»).

### Этап 3.6. Мастерская, повторы и статистика (Статус 4 — 2026-12-19)
- **Модель:** `Helium (High)` | **Спор:** нет
- **Выполнено:**
  1. Создан словарь `translations/ru/ru_workshop.po` (581 новая запись, 40 переиспользованы из существующих `.po`, `0` конфликтов, `0` несовпадений `%`-плейсхолдеров), подключён в `I18n.RU_PO_FILES` (`scripts/core/i18n.gd`).
  2. Переведены на `EN` по умолчанию + `I18nScript.t(...)` для `RU` все 12 файлов этапа (`764 -> 18` строк кириллицы в коде; все 18 оставшихся — намеренные проверки обратной совместимости со старыми записями `"Стандартная арена"`, `"Система"`, `"Свободная"`, `"1-е"`, `"замороз"`, `"дуэл"`):
     - Повторы: `scripts/ui/demos_screen.gd`, `scripts/ui/demo_hud.gd`, `scripts/demo/demo_viewer.gd`, `scripts/demo/demo_format.gd`, `scripts/demo/demo_recorder.gd`.
     - Мастерская и превью: `scripts/ui/workshop_screen.gd`, `scripts/ui/preview_trash_helper.gd`.
     - Карточка игрока и статистика: `scripts/ui/player_card_screen.gd`, `scripts/stats/player_stats_calculator.gd`, `scripts/stats/player_stats_store.gd`, `scripts/autoload/stats_service.gd`, `scripts/ui/stick_heatmap_view.gd`.
  3. Форматы сохранённых записей в `player_stats_store.gd` и `demo_format.gd` не менялись; константы `FOOTBALL_LABELS`/`DUEL_LABELS`/`FREEZE_LABELS` переведены в `EN` и локализуются через `_tr_labels(...)`. `MAIN_TABS`, `MODE_SUBTABS` и `PERIOD_LABELS` локализуются через `I18nScript.t(...)`. `tests/` не трогались.
- **Проверка:**
  - `py -3 -X utf8 tools/obi.py check` (13 скриптов) → `OK: 13 scripts compiled cleanly (9.16s)`.
  - Headless-проверка `verify_stage36.gd` → `PO loaded: messages=581, po_checked=581 fails=0`.
  - Целевые тесты (17 прогонов): **9 PASS** (`verify_stage36`, `test_demo_chat`, `test_demo_system`, `test_main_menu_flow`, `test_p10_stage1_hot_loops`, `test_p4_stage2_lens_and_demos`, `test_player_stats_store`, `test_stats_service`, `test_workshop_preview`); **7 ожидаемых сбоев** из-за кириллицы в `tests/` (для Этапа 3.9): `test_demo_preview_stage1`, `test_p7_stage3_demos_filters`, `test_p7_stage4_demo_hud`, `test_p7_stage5_stats_data`, `test_p7_stage6_stats_ui`, `test_player_stats_calculator`, `test_stage1_serious_mode`; **1 старый сломанный тест** (`test_demos_screen_confirm.gd` — обращается к удалённому `dialog_text` у `AcidConfirmDialog`).
  - Подтверждено человеком («ок»).

### Этап 3.7а. Редактор карт — панели сборки, меню и шаблоны (Статус 4 — 2026-12-19)
- **Модель:** `Helium (High)` | **Спор:** нет
- **Выполнено:**
  1. Создан словарь `translations/ru/ru_editor.po` (**803** новых записи, **20** переиспользованы из существующих `.po`, `0` конфликтов, `0` несовпадений `%`-плейсхолдеров), подключён в `I18n.RU_PO_FILES` (`scripts/core/i18n.gd`). Для омонимов использованы `msgctxt`: `ed_tool`, `ed_redo_btn`, `ed_shape`, `ed_sculpt`, `ed_ruler`, `ed_light`, `ed_tex`, `ed_rot_mode`, `bounds_box`.
  2. Переведены на `EN` по умолчанию + `I18nScript.t(...)` для `RU` все 4 файла этапа (`0` оставшихся не-комментарных строк кириллицы): `scripts/maps/editor/editor_base.gd` (`const I18nScript = preload(...)`, константы `HOLE_SHAPES`, `KEY_NAMES`, `PL_SHAPES`, `PL_METHODS`, `OPEN_ENV_SUN_PRESETS`, границы зоны и пресеты солнца — `_get_open_env_sun_preset_name` возвращает EN-ключ), `scripts/maps/editor/editor_tpl.gd`, `scripts/maps/editor/editor_ui_misc.gd`, `scripts/maps/editor/editor_ui_build.gd` (плюс обёртки `I18nScript.t(...)` для `IO.TYPE_NAMES` и констант `editor_base.gd`). `tests/` не трогались.
- **Проверка:**
  - `py -3 -X utf8 tools/obi.py check` (6 файлов + наследники) → `OK: 10 scripts compiled cleanly (11.19s)`.
  - Headless-проверка `verify_stage37a.gd` → `Loaded res://translations/ru/ru_editor.po locale=ru msgs=803`, `checked=20 fails=0`, `map_editor.gd` инстанцируется.
  - Целевые тесты редактора: **8/10 PASS** (`test_editor_scripts_compile`, `test_p8_stage1_gizmo_planes`, `test_p8_stage2_glass`, `test_p8_stage3_editor_menu_spawn_ui`, `test_p8_stage4_editor_tools_ui`, `test_p8_stage8_sprint`, `test_p9_stage2_editor_vram`, `test_stage4_ruler_and_bounds`); **2 ожидаемых сбоя** из-за кириллицы в `tests/` (для Этапа 3.9): `test_p8_stage4_menu_tabs_hierarchy.gd` (`'поворот'`, `'Шаг 0 из 0'`, `'Шаг 1 из 1'`) и `test_stage3_open_env.gd` (`Preset range 10° != Рассвет`).
  - Подтверждено человеком («ок»).

### Этап 3.7б. Редактор карт — ядро, выделение, трансформы, гизмо и слои (Статус 4 — 2026-12-19)
- **Модель:** `Helium (High)` | **Спор:** нет
- **Выполнено:**
  1. В `translations/ru/ru_editor.po` добавлены **294** новых записи (итого **1097**, **56** переиспользованы из существующих `.po`, `0` конфликтов по всем 7 `.po`, `0` расхождений `%`-плейсхолдеров). Для омонимов добавлены `msgctxt`: `ed_copy_name`, `ed_undo`, `ed_undo_vis`, `ed_undo_group`, `ed_undo_ungroup`, `ed_undo_move`, `ed_undo_rename`, `ed_layer_unbake`, `ed_team_of`, `ed_role_color`, `ed_spawn_of`, `ed_toggle`, `ed_sprint_run`.
  2. Переведены на `EN` по умолчанию + `I18nScript.t(...)` для `RU` все 5 файлов этапа (**395** замен, `0` не-комментарных строк кириллицы; 2 оставшиеся строки в `editor_sel.gd` — комментарии `//` внутри GLSL-шейдера): `scripts/maps/map_editor.gd`, `scripts/maps/editor/editor_sel.gd` (в `_push_undo` пустой аргумент по умолчанию заменяется на `I18nScript.t("Change")`), `scripts/maps/editor/editor_xf.gd`, `scripts/maps/editor/editor_giz.gd`, `scripts/maps/editor/editor_layers.gd`. `tests/` не трогались.
- **Проверка:**
  - `py -3 -X utf8 tools/obi.py check` (5 файлов + цепочка) → `OK: 9 scripts compiled cleanly (11.05s)`.
  - Headless-проверка `verify_stage37b.gd` → `ru_editor.po loaded, message_list=1097`, `checked=42 fails=0`.
  - Целевые тесты редактора (11 прогонов): **8/11 PASS** (`test_editor_scripts_compile`, `test_bounds_zone_math`, `test_overlay_projection`, `test_p8_stage1_gizmo_planes`, `test_p8_stage3_editor_menu_spawn_ui`, `test_p8_stage4_editor_tools_ui`, `test_p8_stage5_decals_stamp`, `test_p9_stage2_editor_vram`); **3 ожидаемых сбоя** из-за кириллицы в `tests/` (для Этапа 3.9): `test_p8_stage2_glass.gd:L298` (`"Цехе покраски"`), `test_stage2_selection_overhaul.gd:L200` (`"Сброс"`, `"выделения"`, `"2+ объектов"`), `test_stage4_ruler_and_bounds.gd:L78` (`"5.00 м"` вместо `"5.00 m"`).
  - Подтверждено человеком («ок»).

### Этап 3.8. Цех покраски, библиотеки деталей/текстур и I/O карт (Статус 4 — 2026-12-19)
- **Модель:** `Helium (High)` | **Спор:** нет
- **Выполнено:**
  1. Создан словарь `translations/ru/ru_painter.po` (**445** новых записей, **29** переиспользованы из существующих `.po`, `0` конфликтов по всем 8 `.po` файлам, итого **3703** уникальных записи, `0` несовпадений `%`-плейсхолдеров), подключён в `I18n.RU_PO_FILES` (`scripts/core/i18n.gd`). Для омонимов добавлены `msgctxt`: `paint_undo`, `paint_tab`, `paint_recent`, `paint_align`, `paint_cancel`, `opt2_name`, `map_type`, `tex_name`.
  2. Переведены на `EN` по умолчанию + `I18nScript.t(...)` для `RU` все 18 файлов этапа (`0` оставшихся строк с кириллицей, кроме 4 строк обратной совместимости в `custom_map_io.gd:L1724-L1849` для `"Стандартная арена"`, `"Стадион Кибер-Арена"`, `"Неизвестен"`): `pixel_painter.gd`, `pixel_painter_ui.gd`, `decal_pack_lib.gd`, `pixel_mesh_unwrap.gd`, `pixel_text_renderer.gd`, `part_lib.gd`, `part_store.gd`, `sculpt_mesh.gd`, `obi_container.gd`, `arena_themes.gd`, `custom_map_io.gd`, `custom_map_player.gd`, `builtin_maps.gd`, `texture_store.gd`, `texture_lib.gd`, `author_crypto.gd`, `trust_store.gd`, `opt2_prof.gd`.
  3. Добавлены точечные обёртки `I18nScript.t(...)` в `scripts/maps/editor/editor_ui_build.gd:L1778-L1824` (темы арены и пол по умолчанию) и `scripts/maps/map_editor.gd:L1519` (`_cur_name.text`). Формат `.obimap`, ключи тем/деталей и `tests/` не трогались.
- **Проверка:**
  - `py -3 -X utf8 tools/obi.py check` — все изменённые скрипты скомпилированы чисто (финал: `OK: 9 scripts compiled cleanly (12.49s)`).
  - Проверка покрытия `.po`: **419** литеральных вызовов `I18nScript.t(...)` — **0** пропущенных ключей.
  - Headless-проверка `verify_stage38.gd` → `VERIFY_STAGE38: checked=49 fails=0`.
  - Целевые тесты (16 шт.): **10/16 PASS** (`test_oneway_door`, `test_paint_shop_stage1..3`, `test_p8_stage5_decals_stamp`, `test_p8_stage6_paint_text`, `test_part_protection`, `test_stage1_floor_overhaul`, `test_stage6_textures`, `test_stage7_pixel_painter_perf`); **3 ожидаемых сбоя из-за кириллицы в `tests/` (для Этапа 3.9):** `test_paint_shop_stage4.gd` (`'Разметка'`), `test_paint_shop_stage5.gd` (`'Случайный порядок'`), `test_template_and_multi_paint.gd:L166` (`ВКЛ`); **3 старых (не i18n) сбоя по толщине дверей** (`Test 1` по `TYPE_NAMES` прошёл во всех 3): `test_airlock_door.gd:L44`, `test_pattern_door.gd:L59`, `test_signal_door.gd:L53`.
  - Подтверждено человеком («ок»).

### Этап 3.9. Аудит перевода и полировка (Статус 4 — 2026-12-19)
- **Модель:** `Helium (Medium)` | **Спор:** нет
- **Выполнено:**
  1. Прогнан скрипт-сканер кириллицы по всем `.gd` и `.tscn` (вне комментариев и словаря RU): `.tscn` — **0** строк; `.gd` — **0** непереведённых UI-строк (все 123 оставшиеся строки в 26 файлах — намеренные: проверки обратной совместимости, двуязычные поисковые теги настроек, выбор языка `"Русский"`, `print`/`push_warning`, GLSL-комментарии в `editor_sel.gd`, `.replace("ё", "е")`).
  2. Провалидированы все 8 `.po` файлов (`translations/ru/*.po`): **3 703** уникальных записи, `dup_in_file=0`, `empty_msgstr=0`, `conflicts=0`, **0** реальных несовпадений `%`-плейсхолдеров (ложные срабатывания — `% of radius`, `15% so` и ключ `DRONE_FACTS_BBCODE`).
  3. Проверены все вызовы локализации в коде (с учётом StringName `ctx`): `I18n.t`/`I18nScript.t` — **3 703** вызова (`0` пропусков), `tr()` — **647** вызовов (`0` пропусков). Все 8 `.po` подключены в `scripts/core/i18n.gd`, `DEFAULT_LOCALE = "en"`.
- **Проверка:**
  - `py -3 -X utf8 tools/obi.py test --match test_i18n_stage1` → `PASS=1 FAIL=0 TOTAL=1 (8.35s)`.
  - `py -3 -X utf8 tools/obi.py check` (ключевые i18n-файлы) → `OK: 15 scripts compiled cleanly (13.16s)`.
  - 37 старых тестов с захардкоженными русскими строками (реестр в `PLAN-P13-i18n-and-release.md`) оставлены без изменений (не трогались без отдельного согласия).
  - Подтверждено человеком («ок»).


### Этап 4.1. Перевод публичных документов и ссылок для GitHub (Статус 4 — 2026-12-19)
- **Модель:** `Helium (Medium)` | **Спор:** нет
- **Выполнено:**
  1. Переведены на естественный английский язык и приведены в актуальное состояние 7 публичных документов: `README.md`, `CONTRIBUTING.md`, `CREDITS.md`, `docs/GITHUB_RELEASE_CHECKLIST.md`, `docs/cloudflare_worker/README_DEPLOY.md`, `docs/MAP_PROTECTION_FORMAT.md`, `docs/NETWORKING_ARCHITECTURE.md`.
  2. Внутренние файлы (`GEMINI.md`, `CLAUDE.md`, `CODEMAP.md`, `codemap/`, `plans/`) оставлены на русском.
  3. Упоминание `file:///` в `docs/GITHUB_RELEASE_CHECKLIST.md` заменено на нейтральную формулировку, пункты чек-листа обновлены с учётом завершённых Фаз 1–3.
- **Проверка:**
  - Автоаудит 7 публичных файлов: `cyr=0`, `bad=0` (нет `file:///`, `C:/Users/...`, `d:/OBI94`, `edman`), `missing_links=0`.
  - Код (`.gd`/`.tscn`) не менялся.
  - Подтверждено человеком («ок»).


### Этап 4.2. Экспорт, скриншоты, чистый клон и финализация релиза (Статус 4 — 2026-12-19)
- **Модель:** `Helium (Medium)` | **Спор:** нет
- **Выполнено:**
  1. Windows-билд `build/obi94.exe` собран (`--export-release`), запускается; в 2 сценах (`map_editor.tscn`, `custom_map_play.tscn`) убран UTF-8 BOM, из-за которого в билде не открывались редактор и игра на своих картах.
  2. Чистая копия проекта импортируется в Godot 4.7.2 без ошибок (со 2-го импорта).
  3. Скриншоты (Football, Duel, Freeze Tag, Map Editor) лежат в `docs/screenshots/`, вставлены в `README.md`.
  4. Внутренние русские заметки из `docs/` перенесены в `scratch/docs_internal/` (в .gitignore); оставлены `BENCHMARK.md`, `STYLE.md` (на него ссылается код), `MAP_PROTECTION_FORMAT.md`, `NETWORKING_ARCHITECTURE.md`.
  5. Доп. правки по запросам пользователя: кнопка DOWNLOAD в Мастерской качает выбранную встроенную карту (а не всегда футбол); новый тип карты `free_flight` (создание, фильтр, редактор без ворот/мяча, запуск как свободный полёт; встроенная Golden Proving Ground теперь этого типа; тест `tests/test_map_type_free_flight.gd`).
- **Проверка:** 167 игровых `.gd` компилируются; тесты i18n, main_menu, workshop, map_type_free_flight — зелёные. Полный `test` сознательно не гонялся (известные старые падения).
- **Не сделано (вне этапа):** публикация на GitHub и Release `v0.1.0` — шаги даны пользователю памяткой; Linux-экспорт (опционально).
- Подтверждено человеком («ок»).

### Этап 5.1. Дискорд-сервер и ссылки комьюнити (Статус 4 — 2026-12-20)
- **Модель:** `Helium (Medium)` | **Спор:** нет
- **Выполнено:**
  1. Структура сервера, роли, тексты (welcome, rules, баг-шаблон, анонс `v0.1.0` EN/RU) и инструкция — `docs/DISCORD_SETUP.md`.
  2. Сервер `obi94` создан через браузерного субагента: 4 категории, 18 каналов, роли `Admin`/`Mod`/`Map Creator`/`Pilot`, запрет писать в INFO, тексты в `#welcome`/`#rules`/`#bug-reports` (шаблон закреплён).
  3. Постоянная ссылка (без срока, без лимита): https://discord.gg/jQpv8Ht8ax — добавлена в `README.md` (раздел «Community»).
- **Не сделано (по желанию):** кнопка Discord в главном меню игры; удалить стандартные каналы «основной»/«Основной»; права ролей проверены только частично.
- Подтверждено человеком («ок»).


### Этап 5.2. Страница itch.io и план публикации карт/модов на mod.io (Статус 4 — 2026-12-20)
- **Модель:** `Orchestrator Neon (Medium)` | **Спор:** да
- **Выполнено:**
  1. Проведён спор 3 ролей (*Релиз-продюсер itch.io*, *Архитектор моддинга mod.io*, *Риск-инженер*); решения зафиксированы в `plans/PLAN-P13-i18n-and-release.md` (`## Решения по публикации`).
  2. Подготовлен гайд и чек-лист `docs/PUBLISHING_GUIDE.md` (EN тексты для itch.io и mod.io, список лицензий для архива, правила безопасности, пошаговая инструкция на русском).
  3. Проверена совместимость системы подписи `OBI2` (`Author ID`, `Map Code`, `obi_container.gd`, `author_crypto.gd`, `trust_store.gd`, `custom_map_io.gd:import_file`) с `mod.io`: подпись и коды хранятся локально внутри `.obimap` и не конфликтуют с `mod.io` — правки кода не потребовались.
  4. Собран чистый релизный архив `build/obi94-v0.1.0-win64.zip` (72.7 MB, 13 файлов: `obi94.exe`, `libwebrtc_native.windows.template_release.x86_64.dll`, `LICENSE`, `CREDITS.md`, `licenses/` с 9 файлами лицензий шрифтов и WebRTC; без `build/maps/` и `.TMP`). SHA-256: `BAD868B799A7893DCDFC55B7928E63E22045C98492AC04648CC3F3E703831D7C`.
  5. Подготовлены обложка `docs/brand/itch_cover_630x500.png` (из баннера пользователя) и 4 обязательных изображения в `docs/brand/modio/` (`logo`, `icon`, `preview`, `box_art`).
  6. Создана и **опубликована** страница на **itch.io**: https://obi94.itch.io/obi94 (`Public`, `Prototype`, `$0 or donate`, AI disclosure заполнен, 4 скриншота + обложка + `obi94-v0.1.0-win64.zip`).
  7. Создана страница игры на **mod.io**: https://mod.io/g/obi944 (все 4 картинки, Summary, ссылки, `Levels`, `Tools and website`, без API-ключей в репо); отправлена на модерацию (`Game Status: Pending`).
  8. Ссылки на **Discord**, **itch.io** и **mod.io** добавлены в `README.md` (раздел `Community`) и запушены на GitHub (коммит `e3f4ed5`).
- **Бэклог (на будущий отдельный план, если понадобится API mod.io):** политика `unsigned`/`invalid` в `import_file`, проверка размера JSON в `read_map()`, проверка возврата `TextureLib.validate()`, фильтр `.obipart`/`.obipack` в `workshop_screen.gd`, текст лицензии `Lumina`, условия Google Flow для `AGPL-3.0`, метаданные иконки/версии в `export_presets.cfg`.
- Подтверждено человеком («ок»).

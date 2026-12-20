# PLAN-P2-audio-vfx-archive.md — Архив завершённых этапов (П2: Звуки и эффекты)

## Завершённые этапы

### [Сделано и подтверждено человеком] Этап 1. Аудиопак через Lumina SFX + CC0-музыка лобби + CREDITS.md
- `[Модель: Orchestrator Neon (Medium)]` `[Спор: нет]`
- [Сделано и подтверждено человеком] Задача 1.1. Локально установить `LuminaBench/lumina-sfx` вне репозитория (`D:\OBI94\tools_external\lumina-sfx`) и сгенерировать в едином студийном электронно-спортивном стиле все недостающие базовые ключи из `CREDITS.md` + вариации + новые звуки П2 (`countdown_tick`, `duel_touch_kill`, `ball_knockout_pop`), доработав ключевые спортивные звуки на базе проверенных CC0-паков OpenGameArt (`Kenney Sci-Fi Sounds`, `Kenney 85 Short Music Jingles`, `Swishes Sound Pack`, `Generic Horn`, `100 CC0 SFX`).
  - Итог: в `audio/` 39 файлов (3 файла Kenney Digital Audio `.ogg`, 8 на базе CC0-паков OpenGameArt `.wav`, 27 файлов Lumina SFX `.wav`, 1 `lobby_music.ogg` CC0). Утверждены: `countdown_tick.wav` (сухой клик-таймер без писка), `goal_scored.wav` (фанфара), `pass_send` (3 воздушные вариации), `door_pass` (2 лёгких свуша), `drone_respawn` (мягкий свуш + аккорд); `ball_warning` полностью удалён по решению пользователя.
- [Сделано и подтверждено человеком] Задача 1.2. Подобрать чистый CC0-трек спокойного электронного эмбиента для `audio/lobby_music.ogg` и подключить путь в `LOBBY_MUSIC_PATH` в `scripts/autoload/sfx_service.gd`.
  - Итог: подключён «Data Packet» (`data_packet_loop.flac`, Tsorthan Grove, OpenGameArt, CC0 1.0, 64s loop) → `audio/lobby_music.ogg`.
- [Сделано и подтверждено человеком] Задача 1.3. Подключить все новые и восстановленные пути в `SOUND_FILES` (31 ключ) и `SOUND_VARIATIONS` (4 набора: `ball_bounce`, `damage_hit`, `door_pass`, `pass_send`) в `scripts/autoload/sfx_service.gd`, откалибровать `SOUND_CALIBRATION_DB` по реальным RMS/пикам, добавить новые ключи в `SOUND_TITLES`/`SOUND_PRIORITIES`/`SOUND_3D_DISTANCES` и `scripts/ui/sound_settings_panel.gd`, обновить `CREDITS.md` (`Lumina Open Game Audio License 1.0` + CC0-источники), добавить автотест `tests/test_p2_stage1_audio_pack.gd`.
  - Итог: все файлы импортированы в Godot, `check --changed` (`37` скриптов) — `OK`, `test_p2_stage1_audio_pack` — `PASS (1/1)`, проверено и подтверждено человеком.
- **Чек-лист проверки (выполнен):**
  1. Настройки → Звук: превью восстановленных и доработанных звуков.
  2. Выбор варианта отсчёта `3–2–1` (оставлен вариант 1) и варианта гола (оставлена фанфара).
  3. Прослушивание фоновой музыки лобби.
  4. Проверка в быстром матче с ботом.

### [Сделано и подтверждено человеком] Этап 2. Беззвучная калибровка (O4) + звуки отсчёта старта и после гола (O11)
- `[Модель: Orchestrator Neon (Low)]` `[Спор: нет]`
- [Сделано и подтверждено человеком] Задача 2.1. Убрать звуки при запуске и прохождении мастера калибровки (`ui/calibration_wizard.gd`: убрать вызовы `play_ui_confirm`, `play_ui_error`, `play_countdown_go` и проверить, что запуск мастера из `ui/controller_panel.gd` не издаёт лишних звуков).
  - Итог: удалены `_play_wizard_step_sfx`, `play_ui_error`, `play_countdown_go` в `ui/calibration_wizard.gd`, проставлен флаг `no_ui_click = true` для `btn_action`, `btn_cancel`, `btn_skip` и для кнопки `btn_calibrate` в `ui/controller_panel.gd`.
- [Сделано и подтверждено человеком] Задача 2.2. Подключить выбранный в Этапе 1 звук `countdown_tick` в `SfxService.play_countdown_tick()` и проверить все точки отсчёта `3–2–1` до старта матча и перед рестартом после гола (`drone.gd`, дуэль/футбол, соло и сеть), гарантируя отсутствие лишнего тика там, где пользователь от него отказывался (проверить `ball_controller.gd` — горячий мяч, чтобы не путать с отсчётом).
  - Итог: в `scripts/autoload/sfx_service.gd` подключён `play_sfx_2d("countdown_tick", 0.0, false, pitch_scale)` внутри `play_countdown_tick()`, проверены вызовы в `drone.gd` и `game/ball_controller.gd`, добавлен автотест `tests/test_p2_stage2_audio_countdown_calibration.gd` (`PASS`). Зафиксирован отзыв пользователя на замену звука гола (`goal_scored.wav`) в Этапе 4.
- **Чек-лист проверки (выполнен):**
  1. Мастер калибровки пульта от открытия до завершения — беззвучно.
  2. Отсчёт `3–2–1` + `GO` перед стартом матча (футбол/дуэль).
  3. Отсчёт `3–2–1` + `GO` после гола в футболе.

### [Сделано и подтверждено человеком] Этап 3. VFX и звуки: касание/килл в дуэли (OO8) + выбивание мяча с дымом (OO9)
- `[Модель: Orchestrator Neon (Medium)]` `[Спор: нет]`
- [Сделано и подтверждено человеком] Задача 3.1. Провести короткое сравнение 2 лёгких вариантов 3D-эффекта дыма/хлопка по производительности и зафиксировать выбор.
  - Итог: выбран `MultiMeshInstance3D` + общие низкополигональные меши (`SphereMesh` 8×4, `TorusMesh` 12×6) + лимит `MAX_ACTIVE_VFX = 8` и авто-`queue_free()` (`scripts/world/combat_vfx.gd`) вместо одноразовых `GPUParticles3D` (2 draw calls, 0 shader stutter, одинаковая работа в Forward Plus и `--headless`).
- [Сделано и подтверждено человеком] Задача 3.2. Реализовать звук (`duel_touch_kill`) и 3D-эффект касания/килла в дуэли (вспышка/импульс/частицы в точке касания бегуна охотником, работающие в соло и по сети для обоих игроков и наблюдателей).
  - Итог: `SfxService.play_duel_touch_kill`, фиксация точки касания в `scripts/autoload/team_score_manager.gd`, спавн `CombatVfx.spawn_duel_touch_kill` в `drone.gd` (`_on_duel_local_roles_swapped` / `_on_duel_net_roles_swapped`).
- [Сделано и подтверждено человеком] Задача 3.3. Реализовать звук воздушного хлопка (`ball_knockout_pop`) и 3D-эффект облачка дыма/волны при выбивании мяча (`knockout` в `game/ball_controller.gd` + синхронизация на клиентах при сетевом выбивании).
  - Итог: `SfxService.play_ball_knockout_pop` + `CombatVfx.spawn_ball_knockout_smoke` в `game/ball_controller.gd` (соло `steal` и сетевой `_on_net_ball_owner_changed`), автотест `tests/test_p2_stage3_duel_knockout_vfx.gd` (`PASS`).
- **Чек-лист проверки (выполнен):**
  1. Дуэль с ботом: звук касания/килла и 3D-эффект в точке контакта.
  2. Футбол с ботами (выбивание мяча): воздушный хлопок и облачко дыма в точке выбивания.
  3. Повторные срабатывания без просадок FPS и без зависших нод.

### [Сделано и подтверждено человеком] Этап 4. Пресет громкостей по умолчанию «как удобно» (O4) и финальная полировка микса
- `[Модель: Orchestrator Neon (Low)]` `[Спор: нет]`
- [Сделано и подтверждено человеком] Задача 4.1. Заменить звук гола (`audio/goal_scored.wav`): подобраны 3 варианта через Lumina SFX, выбран `quest-completed-chime` (`goal-1-quest-chime.wav`), обновлён `CREDITS.md`.
- [Сделано и подтверждено человеком] Задача 4.2. Записаны комфортные настройки ползунков громкости пользователя из `user://settings.cfg` (`music = 0.08`, `motors = 0.08`, `drone_local = 0.03`, `drone_ally = 0.02`, `drone_enemy = 0.06`, `sfx_volumes = 0.3` по всем 32 актуальным ключам, `drone_motor_loop = 0.5` для совместимости тестов) как значения по умолчанию в `scripts/autoload/settings_service.gd` с мягкой миграцией `audio_calibrated_v4`.
- [Сделано и подтверждено человеком] Задача 4.3. Исправлен спам звука пролётов (`drone_flyby`) в `drone.gd` (гистерезис 10 м / 16 м + кулдаун 2.5 с на дрон), убран лишний неиспользуемый ползунок «Звук моторов дрона» (`drone_motor_loop`) из `scripts/ui/sound_settings_panel.gd`, кнопка сброса переведена на «По умолчанию» (`get_default_volume()`). Проверки `check --changed`, `settings_migration`, `flight`, `yaw_inversion`, `p2_stage` — `PASS`.
- [Сделано и подтверждено человеком] Задача 4.4. Заменить звук возрождения (`audio/drone_respawn.wav`): подобраны 3 варианта через Lumina SFX, выбран `scanner-focus-acquired` (`respawn-2-scanner-focus.wav`).
- **Чек-лист проверки (выполнен):**
  1. Новые звуки гола и возрождения в превью и в матче.
  2. Пресет по умолчанию и кнопка «По умолчанию» в Настройки → Звук, отсутствие лишнего ползунка.
  3. Преследование дрона в матче без спама звука пролётов.

---

## Старый журнал
*(пока пуст)*

# ZONE-drone — Карта зоны (дрон, физика, звук, ресурсы, ключевые сцены)

Охвачено файлов: 26.

## Дрон и его модули

- `drone.gd` (6130+ строк, 4 смысловых блока) — главный контроллер локального FPV-дрона, HUD, матча и сети (`CharacterBody3D`, `signal energy_changed`).
  - Блок 1 (1–637): предзагрузки (включая `DroneCollisionHull`, `CustomMapIOScript`), настройки осей/FOV/камеры, `_ready()` (подключение плоской `ConvexPolygonShape3D` на `CollisionShape3D`, `safe_margin = GameRules.DRONE_SAFE_MARGIN`, `max_slides = 4`), подписка на `SettingsService` (в т.ч. `calibration_changed` → `sync_from_settings_service()` с `gyro_filter_tau`, `display_settings_changed` → `_apply_low_latency_mode()` + `_apply_camera_clip_planes()`), `_get_ball()` с пропуском Дуэли, инициализация модулей (`mod_replay`, `mod_chat`, `mod_calib`, `mod_hud`, `DemoRecorder`, `DroneSound`).
  - Блок 2 (638–1860): `_apply_camera_clip_planes()` (`near = 0.012`, адаптивный `far` для арены и открытого мира по пресету), ввод, бросок/пас мяча (`_try_throw_ball`, `_try_toggle_pass`), пауза, выбор команды, упрощённый HUD свободного/тестового полёта (`simple_flight_hud`, `simple_flight_exit_hint`, `_apply_simple_flight_hud()`, `_ensure_simple_flight_exit_hint()`), HUD HP/урона (`update_hp_display()` с dirty-проверкой), `take_damage()`, `die()` (использует `GameRules.get_duel_respawn_delay()` в дуэли), `_ensure_duel_safe_spawn()` (поддержка сужающегося шара и 3 форм стены-зоны), `respawn()`, `reset_drone()`.
  - Блок 3 (1723–3930): система энергии и HUD футбола/дуэли (включая вертикальную шкалу усталости `_duel_slowdown_panel` в `_duel_hud_root` с индикацией отдыха/восстановления `REST_DELAY`/`RECOVERING`, `_draw_duel_slowdown_track()`, `_update_duel_slowdown_hud()` и сброс `_reset_duel_slowdown_hud()` при смене ролей; `_update_duel_zone_visual()` — экранный синий туман и звуковое предупреждение для стены-зоны и сужающегося шара), маркеры/зоны базы (`_get_base_zone()` с кулдауном и пропуском Дуэли), `_get_input_router()` (кэш `InputRouter`), `_process()` (в т.ч. перенесённый `_update_stick_hud`), `_update_phase_hud()`, тосты.
  - Блок 4 (3746–5740): `_apply_safe_rotation()` (безопасное вращение у стен/пола и в узких щелях; сохранение `safe_basis` перед записью `transform.basis`), `_physics_process()` (армирование, раздельный разгон/трение в `is_armed == false`, KBM/пад, `RateMath`, `FlightModel`, комбинированная физика замедления добычи дуэли через `GameRules.calculate_duel_slowdown_physics()` по `duel_slowdown_pct`, `DamageModel`, усреднённый отскок от `plasma_wall` без урона и аналитическая страховка барьера Футбола на открытых картах, blackbox при активной категории `FLIGHT`), 3D-модель (`_setup_drone_visual_model()` с вертикальным выравниванием по центру коллизии), `_connect_network_signals()`, прокси (`RemoteDroneProxy`), боты (`BotFactory`), баннеры голов и табло.
  - Зависит от: `SettingsService`, `InputRouter`, `GameRules`, `TeamScoreManager`, `NetworkManager`, `DroneStateSync`, `SfxService`, `StatsService`, `FlightModel`, `DamageModel`, `RateMath`, `PlayerState`, `scripts/drone/*`. Используется в `scenes/player_drone.tscn`.

- `scripts/drone/drone_calibration.gd` — UI калибровки осей, редактора рейтов и мастера калибровки (`RefCounted`).
  - Функции: `setup_calibration_ui()`, `setup_rates_ui()`, `setup_wizard_ui()`, `_process_wizard()`, `sync_rates_ui()`, `sync_calibration_ui()`.
  - Зависит от: `drone.gd` (`d`), `RateProfile`, `SettingsService` (через `d`); используется в `drone.gd` (`mod_calib`).

- `scripts/drone/drone_chat.gd` — внутриигровой текстовый чат на HUD дрона (`RefCounted`).
  - Функции: `_setup_chat_ui()`, `is_chat_open()`, `_open_chat()`, `_close_chat()`, `_on_chat_received()`, `_on_chat_submitted()`.
  - Зависит от: `drone.gd` (`d`), `ChamferStyleBox`, `UI`, сетевых сигналов чата; используется в `drone.gd` (`mod_chat`).

- `scripts/drone/drone_hud_debug.gd` — HUD стиков со шлейфом (кэшированные ноды `Dot`), спидометр (перерисовка по дельте `0.5` км/ч только в видимом состоянии) и системная панель телеметрии F3/F4 (`RefCounted`, включает статус V-Sync/Low Latency, предупреждение про обычный V-Sync на 60 Гц и `set_simple_flight_mode()` для скрытия подсказки F3 в простом режиме).
  - Функции: `_setup_stick_hud()`, `_update_stick_hud()`, `update_stick_nodes()`, `_build_speedometer_widget()`, `_setup_system_panel()`, `update_telemetry_hud()`, `set_simple_flight_mode()`.
  - Зависит от: `drone.gd` (`d`), `SettingsService`, `ui/components/hud_plate.tscn`, `ui/theme/ui_theme.tres`; используется в `drone.gd` (`mod_hud`) и `drone_replay.gd`.

- `scripts/drone/drone_replay.gd` — кольцевой буфер кадров без `pop_front()` (отключается в Дуэли), выравнивание 3D-модели призраков по центру плоской коллизии (`get_visual_center_offset_y()`), кэширование прозрачности препятствий сцены (`_fade_mat_cache`, `_fade_entries_cache`) и воспроизведение реплеев гола и крушения (`RefCounted`).
  - Функции: `_rec_push()`, `_rec_clear()`, `_replay_update()`, `_on_drone_crashed()`, `_on_goal_scored()`, `_crash_replay_start()`, `_replay_start()`, `_replay_play()`, `_replay_apply()`, `_replay_stop()`, `_replay_set_world_transparent()`.
  - Зависит от: `drone.gd` (`d`), `GameRules`, `DroneTrail`, `DroneModelBuilder`, `DroneHudDebug`, шейдеров `soccer_ball_ghost.gdshader`, `ball_xray.gdshader`; используется в `drone.gd` (`mod_replay`).

- `scripts/drone/drone_sound.gd` (1620+ строк, 3 смысловых блока) — процедурный адаптивный звук моторов и потока «4+2» (`class_name DroneSound`, `Node3D`).
  - Блок 1 (1–360): настройки звука, кэш WAV-сэмплов, `_ready()`, подписка на профиль звука и пресет графики (`_sync_proximity_quality_from_settings()` через `SettingsService.get_graphics_tier()` для учёта «Киберспорт»/«Низкие»), `_setup_players()`.
  - Блок 2 (356–555): API телеметрии (`set_throttle`, `update_full_telemetry`, `set_proximity_distances`, `simulate_remote_observer`, `set_relation`, `start_sound`, `stop_sound`).
  - Блок 3 (556–1620): `_process()` (окклюзия лучами, 5-лучевой радар близости с адаптивной частотой по пресету и предвыделенными массивами), `_apply_local_rig()`, `_apply_remote_rig()`, `apply_sound_config()`, настройка аудиошин (`DroneLocal`, `DroneAlly`, `DroneEnemy`, `DroneOccluded`, `DronePreview`) с EQ6/LowPass/Delay.
  - Зависит от: `AudioServer`, `SettingsService`; используется в `drone.gd` и предпрослушивании звука.

- `scripts/drone/drone_collision_hull.gd` — процедурный генератор и кэш выпуклой плоской коллизии локального дрона (`class_name DroneCollisionHull`, `RefCounted`, `ConvexPolygonShape3D` 16×3=48 вершин) и защита Acro-вращения у препятствий и в узких щелях.
  - Функции: `get_hull_shape()`, `build_hull_points()`, `create_rotation_query()`, `resolve_safe_rotation()`.
  - Зависит от: `GameRules`; используется в `drone.gd`.

- `scripts/drone/drone_model_builder.gd` — процедурный сборщик 3D-моделей классов дрона, обводок и взрыва (`class_name DroneModelBuilder`; `_DroneExplosionFx` с общими статическими мешами/материалами осколков и пропуском `OmniLight3D` на низких пресетах GPU).
  - Функции: `build()`, `build_cinewhoop()`, `build_simple()`, `get_visual_center_offset_y()`, `apply_team_outline()`, `apply_carrier_outline()`, `remove_outline()`, `spawn_explosion()`.
  - Зависит от: `DroneModelRoot`, `DroneCinewhoopMesh`, шейдеров `team_outline.gdshader`, `drone_outline_xray.gdshader`; используется в `drone.gd`, `drone_replay.gd`, прокси/ботах.

- `scripts/drone/drone_cinewhoop_mesh.gd` — генератор кэшируемых `ArrayMesh` корпуса (6 поверхностей) и пропеллеров (4) (`class_name DroneCinewhoopMesh`).
  - Функции: `get_body_mesh()`, `get_prop_mesh()`, `make_team_material()`, `apply_materials()`, `apply_dead_materials()`.
  - Используется в `DroneModelBuilder`.

- `scripts/drone/drone_model_root.gd` — корневой узел 3D-модели, делегирующий анимацию в `PropellerController` (`class_name DroneModelRoot`, `Node3D`).
  - Функции: `spin_propellers()`, `set_team_color()`, `set_dead_visual()`.
  - Используется в `DroneModelBuilder` и `drone.gd`.

- `scripts/drone_trail.gd` — 3D-шлейф за дроном на базе кольцевого буфера и шейдера (`extends GPUParticles3D`).
  - Функции: `_ready()`, `_process()`, `set_team_color()`, `set_team()`, `set_carrier_mode()`, `set_active()`, `clear_trail()`.
  - Используется в `scenes/player_drone.tscn`, `drone.gd`, `drone_replay.gd`.

## Физика полёта, урон и математика рейтов

- `core/flight_model.gd` — физика Acro-полёта: кривая газа (со смягчением низов `0..mid`), лаг моторов, настраиваемый гирофильтр `gyro_filter_tau`, одновременное векторное 3D-вращение в `apply_acro_rotation()`, drag (и `fall_drag_scale` при падении `velocity.y < 0`) (`class_name FlightModel`, `RefCounted`).
  - Функции: `apply_mark5_profile()`, `apply_inertia_class()`, `evaluate_throttle_curve()`, `update_motor_lag()`, `apply_acro_rotation()`, `step_physics()`, `calculate_terminal_velocity()`.
  - Зависит от: `GameRules`; используется в `drone.gd` и тестах.

- `core/damage_model.gd` — расчёт урона от нормальной скорости удара, порог упругого отскока (`BOUNCE_THRESHOLD_SPEED = 1.8 м/с`), плавный переход трения `WALL_FRICTION` в `1.8–4.0 м/с` и плавное скольжение (`class_name DamageModel`, `RefCounted`).
  - Функции: `process_collision(pre_velocity, normals)`.
  - Зависит от: `GameRules.calculate_impact_damage()`; используется в `drone.gd` и тестах.

- `scripts/core/avatar_service.gd` — загрузка, валидация форматов/magic bytes (PNG/JPG/WEBP, ≤ 2 МБ, `32..4096`), квадратная обрезка (по центру по умолчанию или по выбранному `Rect2i` с защитой границ и зумом `1.0x..4.0x`), локальное сохранение `128×128` (`user://player_avatar.webp`), сетевой `WEBP` `64×64` (≤ 16 КБ), кэширование `ImageTexture` по хэшу, заглушки игрока/бота, 3D-рамка команды и UI-виджеты (`class_name AvatarService`); `compute_hash()`, `clamp_crop_center_uv()`, `compute_crop_rect()`, `load_source_image_for_crop()`, `save_cropped_local_image()`, `load_and_save_local_avatar()`, `ensure_local_loaded()`, `clear_local_avatar()`, `validate_and_cache_net_bytes()`, `has_cached_hash()`, `get_texture_for_hash()`, `get_default_texture()`, `get_framed_3d_texture()`, `build_avatar_widget()`, `update_avatar_widget()`; используется в `SettingsService`, `NetworkManager`, `AvatarSettingsPanel`, `AvatarCropDialog`, `LobbyScreen`, `NetScoreboard`, `PlayerCardScreen`, `RemoteDroneProxy`.

- `scripts/core/rate_math.gd` — математика Betaflight-рейтов, deadband и пересчёта `super_rate` (`class_name RateMath`).
  - Функции: `apply_deadband()`, `betaflight_rate()`, `betaflight_max_rate()`, `super_rate_from_max_rate()`, `evaluate_axis()`.
  - Зависит от: `RateAxisConfig`; используется в `drone.gd` и `RateAxisConfig`.

## Ресурсы (Resource)

- `scripts/resources/rate_axis_config.gd` — конфигурация одной оси рейтов (`rc_rate`, `super_rate`, `expo`) (`class_name RateAxisConfig`, `Resource`).
  - Функции: `get_max_rate()`, `set_max_rate()`, `duplicate_config()`, `to_dict()`, `from_dict()`.
  - Зависит от: `RateMath`; используется в `RateProfile`, `drone.gd`, настройках.

- `scripts/resources/rate_profile.gd` — профиль рейтов (roll/pitch/yaw + deadband) и пресеты (`class_name RateProfile`, `Resource`).
  - Функции: `apply_preset()`, `load_default_rates()`, `to_dict()`, `from_dict()`.
  - Зависит от: `RateAxisConfig`; используется в `SettingsService`, `drone.gd`, `drone_calibration.gd`.

- `scripts/resources/drone_flight_stats.gd` — набор параметров тяги, drag и манёвренности по осям (`class_name DroneFlightStats`, `Resource`).
  - Функции: `duplicate_stats()`, `lerp_stats()`.
  - Используется в `DroneControlProfile` и `drone.gd`.

- `scripts/resources/drone_control_profile.gd` — легаси-профиль штрафа характеристик дрона от заряда энергии (`class_name DroneControlProfile`, `Resource`).
  - Функции: `calculate_difficulty_factor()`, `evaluate_stats()`.
  - Зависит от: `DroneFlightStats`; используется в `drone.gd`.

- `scripts/resources/player_info.gd` — данные игрока/бота, команда, класс, `avatar_hash` и статистика матча (`class_name PlayerInfo`, `Resource`).
  - Функции: `get_score()`, `to_dict()`, `from_dict()`.
  - Используется в `NetworkManager`, `drone.gd`, UI статистики.

## Сцены (.tscn)

- `scenes/player_drone.tscn` — сцена локального игрока-дрона (`CharacterBody3D`, скрипт `drone.gd`).
  - Состав: `CollisionShape3D` (в редакторе `CylinderShape3D` r=0.16 м, h=0.064 м; в игре заменяется на `ConvexPolygonShape3D` из `DroneCollisionHull`), `CSGBox3D`, `DroneTrail` (`scripts/drone_trail.gd`), `Camera3D` (в центре сферы `(0, 0, 0)`), `HUD` (`CanvasLayer` с `CalibrationWizard` + `StickVisualizer` `scripts/ui/stick_visualizer.gd`, `DamageFlash`, `HealthBarUI`, `DeathScreen`, `TeamSelectScreen`). Также preload `rate_curve_preview.gd`.

- `scenes/main_menu.tscn` — корневой `Control` главного меню; вешает `scripts/ui/main_menu.gd`.
- `scenes/custom_map_play.tscn` — корневой `Node3D` запуска кастомных карт; вешает `scripts/maps/custom_map_player.gd`.
- `scenes/map_editor.tscn` — корневой `Node3D` редактора карт; вешает `scripts/maps/map_editor.gd`.
- `scenes/ui/player_card_screen.tscn` — корневой `Control` экрана карточки игрока; вешает `scripts/ui/player_card_screen.gd`.
- `scenes/world/football_ball.tscn` — сцена футбольного мяча (`CharacterBody3D`, `CollisionShape3D` сфера, `MeshInstance3D`, `OmniLight3D`); вешает `game/ball_controller.gd`.

## Неясное

- В `drone.gd` (5642 строки) и `scripts/drone/drone_sound.gd` (1584 строки) внутренние детали неосмотренных диапазонов строк (например, точная реализация генерации WAV-сэмплов в конце `drone_sound.gd` или все вспомогательные методы HUD в середине `drone.gd`) описаны по заголовкам/оглавлению `Select-String` без построчного чтения.

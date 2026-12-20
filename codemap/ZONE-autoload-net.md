# ZONE-autoload-net

Карта автолоадов, сетевой подсистемы и статистики игрока (15 файлов).

## Автолоады

- `scripts/autoload/game_log.gd` — централизованная фоновая система логирования (`Thread` + кольцевой `blackbox`), категории `SYS`/`NET`/`MATCH`/`FLIGHT`/`INPUT`/`MAP`/`AUDIO_UI`, перехват `Logger` Godot, ротация в `user://logs/` и экспорт для ИИ; `is_active()`, `debug()`, `info()`, `warn()`, `error()`, `blackbox()`, `dump_blackbox()`, `flush()`, `clear_all_logs()`, `export_for_ai()`, `shutdown()`; без зависимостей / используется всеми системами.

- `autoload/game_rules.gd` — константы баланса (включая `FLIGHT_GRAVITY`, `FLIGHT_FALL_DRAG_SCALE`, габариты плоского корпуса `DRONE_HULL_RADIUS`/`DRONE_HULL_HEIGHT`/`DRONE_HULL_CAP_RADIUS`/`DRONE_SAFE_MARGIN`, настраиваемый `player_touch_radius` `0.40..3.00 м` при фиксированном `PICKUP_RADIUS = 1.50 м`, настраиваемый КД возрождения в дуэли `DUEL_RESPAWN_DELAY_MIN..MAX` `1..10 с` и `clamp_duel_respawn_delay()`/`get_duel_respawn_delay()`, константы усталости/замедления дуэли `DUEL_SLOWDOWN_MAX_PCT_*` `0..60%`, `DUEL_SLOWDOWN_RAMP_SEC_*` `5..120 с` и параметры отдыха `DUEL_FATIGUE_REST_*` / `DUEL_FATIGUE_RECOVERY_PCT_PER_SEC`), режимы игры, фазы матча, расчёт урона и дуэлей; `enum GameMode`, `enum PlayMode`, `enum MatchPhase`, `enum DuelFatigueState`, `MODE_CONFIGS`, `clamp_player_touch_radius()`, `get_player_touch_radius()`, `clamp_duel_respawn_delay()`, `get_duel_respawn_delay()`, `clamp_duel_slowdown_max_pct()`, `clamp_duel_slowdown_ramp_sec()`, `calculate_duel_slowdown_progress()`, `calculate_duel_slowdown_pct()`, `calculate_duel_slowdown_physics()`, `step_duel_fatigue()`, `calculate_impact_damage()`, `is_goal_scored()`, `is_point_in_goal_pocket()`, `calculate_duel_rate()`, `calculate_duel_bounty(..., allow_fast_bonus)`, `calculate_duel_zone_penalty()`; без зависимостей / используется автолоадом `GameRules` и через `preload` в `drone.gd`, `drone_collision_hull.gd`, `flight_model.gd`, `team_score_manager.gd`, `stats_service.gd`, `network_manager.gd`, `online_dispatcher_client.gd`, `hitbox_preview_widget.gd`.

- `scripts/autoload/drone_state_sync.gd` — сетевая синхронизация состояния дронов (30 Гц, в WebRTC 20 Гц) и бинарная упаковка (42 Б/дрон); `signal states_received`, `register_drone()`, `unregister_drone()`, `clear_all_drones()`, `_prune_invalid_drones()`, `_can_send_rpc()`, `set_local_drone()`, `pack_drone_state()`, `unpack_drone_state()`, `pack_states_batch()`, `unpack_states_batch()`, `rpc_client_state()`, `rpc_client_state_bin()`, `rpc_sync_states()`, `rpc_sync_states_bin()` (проверка открытого канала перед RPC, автоочистка невалидных ссылок и сброс счётчиков при очистке); зависит от `NetworkManager` / используется дроном и `RemoteDroneProxy`.

- `scripts/autoload/fps_counter.gd` — сбор FPS, времени кадра, метрик физики/памяти, статуса V-Sync/Low Latency, предупреждения про обычный V-Sync на 60 Гц и детектора отката Mailbox в V-Sync ON на неподдерживаемых GPU, лог спайков, отправка предупреждений (`frame_spike`, `physics_overload`, `high_static_memory`) в `GameLog` (`SYS`) и интерактивный 10-секундный GPU-бенчмарк по клавише `F9` (`user://bench_gpu.log`); `get_fps_text()`, `get_fps_color()`, `get_physics_text()`, `get_vsync_label()`, `get_low_latency_text()`, `get_latency_warning()`, `get_monitor_hz()`, `get_spike_text()`, `toggle_spike_logger()`, `opt_toggle()`, `start_gpu_benchmark()`, `stop_gpu_benchmark()`, `is_gpu_benchmark_active()`, `get_last_bench_summary()`, горячие клавиши F9/Ctrl+F9/F10/F11; зависит от `Opt2Prof`, `SettingsService`, `Performance`, `RenderingServer`, `DisplayServer`, `GameLog` / используется системной HUD-панелью.

- `scripts/autoload/input_router.gd` — выбор активного FPV-пульта/геймпада, отключение буферизации событий (`Input.use_accumulated_input = false`), чтение осей управления и логирование подключения/смены устройства в `GameLog` (`INPUT`); `signal device_changed`, `has_device()`, `get_axis()`, `get_device_name()`, `get_device_guid()`, хук `debug_axis_provider`; зависит от `SettingsService`, `SfxService`, `GameLog` / используется управлением дрона и мастером калибровки.

- `scripts/autoload/network_manager.gd` — мультиплеер ENet/WebRTC/RPC, лобби, матч, мяч, дуэль, миграция хоста, UPnP/UDP Hole Punching и карточки (3200+ строк):
  - Подключения/NAT/миграция: `create_server()`, `create_online_room()`, `join_online_target()`, `join_server()`, `get_join_attempt_timeout_sec()`, `disconnect_from_game()`, `probe_upnp_availability()`, `_start_upnp_port_mapping()`, `_prepare_client_udp_punch()`, `_on_udp_punch_requested()`, `_tick_host_nat_and_punch()`, `_tick_host_migration()`, `rpc_execute_host_migration()`, `_on_webrtc_handshake_failed()`, `has_active_webrtc_connection()`, `get_connected_webrtc_peers()`, `detect_active_vpn_in_interfaces()`, `detect_active_vpn()`, `is_active_vpn_detected()`, `_notify_clients_host_leaving_match()`, `rpc_host_leaving_match()`, `last_disconnect_was_host_leave`, поля `is_webrtc_session`, `dispatcher`, `world_map_presence`.
  - Лобби/режимы/карты: `signal lobby_updated`, `signal map_changed`, `is_serious_match`, `is_serious_mode_key()`, `base_mode_key()`, `make_mode_key()`, `is_room_serious()`, `rpc_register_player()`, `rpc_sync_lobby()`, `set_lobby_full_mode()`, `set_lobby_serious_match()`, `set_lobby_map()`, `set_lobby_player_touch_radius()`, `rpc_sync_player_touch_radius()`, `set_lobby_duel_slowdown()`, `rpc_sync_duel_slowdown_settings()`, `set_lobby_duel_respawn_delay()`, `rpc_sync_duel_respawn_delay()`, `kick_player()`, `request_team()`.
  - Старт/матч/чат/пинг/аватарки: `signal game_started`, `signal game_ended`, `signal match_phase_changed`, `signal kill_event_received`, `signal pings_updated`, `signal avatars_updated`, `peer_pings`, `peer_avatar_hashes`, `get_peer_ping()`, `format_ping_text()`, `get_ping_color()`, `_tick_host_ping_probes()`, `rpc_ping_probe()`, `rpc_ping_reply()`, `rpc_sync_pings()`, `get_peer_avatar_hash()`, `get_peer_avatar_texture()`, `validate_and_store_peer_avatar()`, `notify_local_avatar_changed()`, `rpc_announce_avatar_hash()`, `rpc_request_avatar_upload()`, `rpc_submit_avatar_bytes()`, `rpc_sync_avatar_hash()`, `rpc_request_avatar_download()`, `rpc_receive_avatar_bytes()`, `request_start_game()`, `rpc_start_game()`, `notify_map_ready()`, `notify_flight_confirmed()`, `end_match()`, `evaluate_serious_tech_victory_winner()`, `_trigger_serious_tech_victory()`, `return_to_lobby()`, `send_chat_message()`.
  - Мяч/голы/дуэль/карточки: `signal ball_state_synced`, `signal goal_scored_received`, `signal ball_owner_changed`, `signal duel_roles_swapped`, `signal duel_zone_synced`, `signal duel_slowdown_state_synced`, `signal duel_fatigue_state_synced`, `signal duel_bounty_state_synced`, `signal player_cards_updated`, `broadcast_duel_slowdown_state()`, `rpc_sync_duel_slowdown_state()`, `broadcast_duel_fatigue_state()`, `rpc_sync_duel_fatigue_state()`, `broadcast_duel_bounty_state()`, `rpc_sync_duel_bounty_state()`, сброс `Bounty` при смерти охотника в `_process_player_died()`, `request_throw_ball()`, `request_steal_ball()`, `request_score_goal()`, `build_local_signed_card()`.
  - Зависит от `GameRules`, `SettingsService`, `OnlineDispatcherClient`, `WorldMapPresence`, `PlayerInfo`, `AuthorCrypto`, `AvatarService` / используется `TeamScoreManager`, `DroneStateSync`, `StatsService`, `MatchManager`, UI лобби и `RemoteDroneProxy`.

- `scripts/autoload/settings_service.gd` — хранение, сохранение/загрузка и применение настроек игры и ввода (2170+ строк):
  - Профиль/управление/биндинги: `signal profile_changed`, `signal calibration_changed`, `signal bindings_changed`, `signal kbm_settings_changed`, `gyro_response_mode` (12/3/0 мс), `get_gyro_filter_tau()`, `set_gyro_response_mode()`, `load_presets()`, `apply_calibration()`, `apply_preset()`, `apply_input_map()`, `set_throw_binding()`, `set_ask_pass_binding()`.
  - Дисплей/звук/HUD/карта мира/аватарки: `signal display_settings_changed`, `signal fov_changed`, `signal world_map_privacy_changed`, `signal propeller_sound_changed`, `signal avatar_settings_changed`, `vsync_mode` (Выкл/Mailbox/Вкл), `fps_limit`, `low_latency_mode`, пресеты графики `GFX_PRESET_LOW`/`BALANCED`/`HIGH`/`CUSTOM`/`ESPORTS` (Киберспорт), `glow_enabled`, `fast_sky_enabled`, `avatar_ally_display_mode` (0..3), `avatar_show_enemy`, `avatar_overhead_scale` (`0.6..1.6`), `set_vsync_mode()`, `set_fps_limit()`, `set_low_latency_mode()`, `get_vsync_mode_short_label()`, `get_fps_limit_option_index()`, `apply_display_settings()`, `_apply_viewport_render_settings()`, `set_graphics_preset()`, `set_render_scale()`, `is_esports_preset()`, `is_low_gpu_mode()`, `get_graphics_tier()`, `is_anti_pattern_allowed()`, `get_open_world_camera_far()`, `get_arena_camera_far()`, `apply_audio_settings()`, `set_volume()`, `set_flight_sound_profile()`, `set_custom_marker_from_file()`, `set_avatar_ally_display_mode()`, `set_avatar_show_enemy()`, `set_avatar_overhead_scale()`, `notify_local_avatar_changed()`.
  - Персистентность/миграция/соло: `SETTINGS_SCHEMA_VERSION` (`1`, секция `[meta] schema_version`), `loaded_schema_version`, `_read_schema_version()`, `_migrate_settings_cfg()`, `_migrate_v0_to_v1()` (миграция без потери старых ключей и защита файлов более новых версий от перезаписи), `save_settings()`, `load_settings()` (`user://settings.cfg`, `data/rate_presets.json`, включая `solo_touch_radius`, `duel_touch_radius`, `duel_slowdown_max_pct`, `duel_slowdown_ramp_sec`, `duel_respawn_delay_sec`), `set_pending_solo()`, `consume_pending_solo()`, `begin_limits_probe()`.
  - Зависит от `RateProfile`, `RateAxisConfig`, `NetworkManager` / используется `InputRouter`, `Drone`, `TeamScoreManager`, `StatsService`, `WorldMapPresence`, UI настроек.

- `scripts/autoload/sfx_service.gd` — централизованное 2D/3D-воспроизведение звуков с пулом голосов, приоритетами и ducking (1109 строк):
  - Инициализация/пулы: `enum Priority`, `SOUND_CALIBRATION_DB`, `volume_slider_to_db()`, `_load_all_streams()`, `_init_voice_pools()`, `set_pause_menu_open()`, `_obtain_voice()`.
  - Воспроизведение/UI-крючки: `play_sfx_2d()`, `play_sfx_3d()`, `connect_ui_buttons()`, `_on_node_added()`, `stop_sound_key()`, `stop_all_sfx()`, `update_active_voice_volume()`.
  - Событийные методы: `play_ui_hover()`, `play_ui_click()`, `play_drone_explosion()`, `play_goal_scored()`, `play_damage_hit()`, `play_ball_warning()`, `play_lobby_music()`, `stop_lobby_music()`.
  - Зависит от `res://audio/`, `AudioServer` / используется `InputRouter`, UI, дроном, мячом, менеджером матча.

- `scripts/autoload/stats_service.gd` — 120 Гц телеметрия стиков и сбор статистики матчей игрока (раздельная статистика `mp_serious` / `mp_casual` / `solo`, учёт лива, защита от лива при выходе хоста и техпобеды по `game_ended`); `signal profile_updated`, `begin_match()`, `finalize_match()`, `discard_active_match()`, `handle_local_match_leave()`, `handle_server_disconnected()`, `record_stick_sample()`, `flush_free_sticks()`, `get_profile()`, `get_stick_heatmap()`, `get_compact_card_dict()`; зависит от `PlayerStatsStore`, `PlayerStatsCalculator`, `GameRules`, `AuthorCrypto`, `NetworkManager`, `TeamScoreManager`, `InputRouter`, `SettingsService` / используется экраном карточки игрока и меню паузы.

- `scripts/autoload/team_score_manager.gd` — глобальный счёт команд, таймер матча, смена сторон и дуэль (фиксация касания по `GameRules.get_player_touch_radius()`, усталость и восстановление добычи `duel_fatigue_pct`/`duel_rest_hold_sec`/`duel_fatigue_state` с отдыхом в безопасной зоне, независимостью `Bounty`, обнулением `Bounty` и `duel_bounty_allow_fast_bonus` при смерти охотника, паузой усталости при смерти охотника, сбросом при смерти добычи, поддержкой единой дуэльной зоны из `CustomMapIO` — активная стена-зона `duel_wall_zone_active` для всех 3 форм в обычном и бесконечном времени при `DUEL_ZONE_MODE_WALL`, отключение сужающегося шара при `wall` и чтение `active_bounds_shrink_r0`/`r_min`/`pos` при `DUEL_ZONE_MODE_SHRINK`, хелперы `is_duel_wall_zone_active()`, `is_any_duel_zone_active()`, `get_duel_zone_outside_depth()`, `is_point_in_duel_safe_zone()`, `get_duel_safe_zone_center()`, `clamp_point_in_duel_safe_zone()`, WebRTC-безопасная рассылка `_broadcast_net_score()` хост→клиент); `signal score_changed`, `signal timer_changed`, `signal match_ended`, `signal halftime_swap_triggered`, `start_match()`, `end_match()`, `add_score()`, `add_goal()`, `reset_match()`, `reset_duel_chase_state()`, `reset_duel_bounty_on_hunter_death()`, `get_active_duel_slowdown_max_pct()`, `get_active_duel_slowdown_ramp_sec()`, `is_duel_slowdown_enabled()`, `_step_duel_fatigue_state()`, `_on_duel_slowdown_state_synced()`, `_on_duel_fatigue_state_synced()`, `_on_duel_bounty_state_synced()`, `_step_duel_logic()`, `_init_duel_zone()`; зависит от `GameRules`, `SettingsService`, `NetworkManager`, `DroneStateSync`, `CustomMapIO` / используется `StatsService`, HUD, `MatchManager`, `Drone`, `BotBrain`.

## Сеть (`scripts/net/`)

- `scripts/net/online_dispatcher_client.gd` — клиент поиска/регистрации комнат (Cloudflare WS, LAN UDP, STUN, локальный WS) (1230+ строк):
  - Транспорт/STUN/LAN: `signal dispatcher_status_changed`, `signal stun_resolved`, `connect_dispatcher()`, `disconnect_dispatcher()`, `query_google_stun()`, `query_google_stun_bound()`, `_poll_lan_udp()`, `_poll_ws_pool()`.
  - Комнаты/матчмейкинг/Hole Punching/WebRTC: `signal rooms_updated`, `signal room_browser_checked`, `signal room_created_confirmed`, `signal room_join_target_ready`, `signal quick_match_status`, `signal udp_punch_requested`, `signal webrtc_signal_received`, `set_room_browser_active()`, `is_room_browser_active()`, `get_room_browser_interval_sec()`, `is_room_browser_paused_by_focus()`, `request_room_list()`, `register_hosted_room()`, `request_join_by_code()`, `start_quick_match()`, `notify_quick_match_handover_failed()`, `send_udp_punch_signal()`, `send_webrtc_signal()`; ICE/WebRTC (этап 4): `signal turn_credentials_received`, `turn_ice_servers`, `turn_has_relay`, `request_turn_credentials()`, `has_valid_turn_credentials()`, `is_turn_request_pending()`, `set_webrtc_signal_polling()`, `boost_webrtc_signal_polling()`, `_force_reconnect_zombie_ws()` (умный авто-опрос списка комнат 4–12 с при фокусе окна + `rooms_unchanged`/`_cloud_rooms_hash`; Worker `docs/cloudflare_worker/worker.js`: stateless D1 `rooms_v2` + `signal_queue_v2`, стабильный `client_id`, grace-период 15 с, `ping/pong` в обход D1, `computeRoomsHash`/`rooms_unchanged` и явный `is_serious` в `buildRoomEntry`/`quick_match`, `buildIceConfig()` с STUN и опциональными `COTURN_*` / `CUSTOM_TURN_*`).
  - Обработка и локальный сервер: `_handle_server_message()` (`rooms_list`, `rooms_unchanged`), `_ingest_room_entry()` (нормализация `is_serious` / `:serious` и fingerprint в `_rebuild_cached_rooms()`), `_ensure_local_dispatcher_running()`, `_poll_local_dispatcher_server()`, `_compute_local_rooms_hash()`.
  - Зависит от `GameRules`, `user://settings.cfg` / создаётся и используется в `NetworkManager`.

- `scripts/net/webrtc_transport.gd` — резервный транспорт `WebRTCMultiplayerPeer` (`webrtc-native`, MIT) для хоста/клиента при недоступном прямом ENet (`class_name WebRTCTransport`); `signal handshake_failed`, `is_available()`, `start_host()`, `start_client()`, `set_room_code()`, `has_usable_turn()`, `has_got_remote_answer()`, `has_connected_peer()`, `get_connected_peer_ids()`, `_is_peer_ready()`, `remove_peer()`, `stop()`, `_sanitize_ice_servers()`, `_classify_candidate()`, отложенный `create_offer`, очередь ранних ICE и офферов, батчинг ICE (`rtc_ice_batch`) и диагностика в `GameLog`; зависит от `OnlineDispatcherClient` / создаётся в `NetworkManager`.

- `scripts/net/world_map_presence.gd` — фоновый WebSocket-клиент присутствия игрока на карте мира в меню; `class_name WorldMapPresence`, `signal presence_updated`, `setup()`, `refresh_now()`, `_connect_ws()`, `_handle_server_message()`, `_close_gracefully()`; зависит от `SettingsService`, `OnlineDispatcherClient` / создаётся и используется в `NetworkManager`.

## Статистика (`scripts/stats/`)

- `scripts/stats/player_stats_calculator.gd` — расчёт 6-угольников стиля, трендов, статистики карт и архетипа пилота (с раздельными фильтрами `mp_serious`/`mp_casual`/`solo`/`all` и обратной совместимостью `mp`); `class_name PlayerStatsCalculator`, `_net_matches()`, `compute_radar_values()`, `compute_archetype()`, `compute_profile()`; без зависимостей / используется в `StatsService`.

- `scripts/stats/player_stats_store.gd` — локальное хранилище статистики, тепловых карт стиков и криптоподпись; `class_name PlayerStatsStore`, `record_match()`, `record_free_stick_samples()`, `record_map_stick_samples()`, `get_stick_heatmap()`, `save_signed()`, `load_signed()`; зависит от `AuthorCrypto` / используется в `StatsService`, `stick_heatmap_view.gd`, `player_card_screen.gd`.

## Неясное

Нет (класс `Opt2Prof`, используемый в `fps_counter.gd`, определён в `scripts/maps/opt2_prof.gd` в зоне `ZONE-maps-io`).
# ZONE-drone — Карта зоны (дрон, физика, звук, ресурсы, ключевые сцены)

Охвачено файлов: 26.

## Дрон и его модули

- `drone.gd` (6477 строк, 4 смысловых блока) — главный контроллер локального FPV-дрона, HUD, матча и сети (`CharacterBody3D`, `signal energy_changed`).
  - Блок 1 (1–637): предзагрузки (включая `DroneCollisionHull`, `CustomMapIOScript`), настройки осей/FOV/камеры, `_ready()` (подключение плоской `ConvexPolygonShape3D` на `CollisionShape3D`, `safe_margin = GameRules.DRONE_SAFE_MARGIN`, `max_slides = 4`), подписка на `SettingsService` (в т.ч. `calibration_changed` → `sync_from_settings_service()` с `gyro_filter_tau`, `display_settings_changed` → `_apply_low_latency_mode()` + `_apply_camera_clip_planes()`), `_get_ball()` с пропуском Дуэли, инициализация модулей (`mod_replay`, `mod_chat`, `mod_calib`, `mod_hud`, `DemoRecorder`, `DroneSound`).
  - Блок 2 (638–1860): `_apply_camera_clip_planes()` (`near = 0.012`, адаптивный `far` для арены и открытого мира по пресету), ввод, бросок/пас мяча (`_try_throw_ball`, `_try_toggle_pass`), пауза, выбор команды, упрощённый HUD свободного/тестового полёта (`simple_flight_hud`, `simple_flight_exit_hint`, `_apply_simple_flight_hud()`, `_ensure_simple_flight_exit_hint()`), HUD HP/урона (`update_hp_display()` с dirty-проверкой), `take_damage()`, `die()` (использует `GameRules.get_duel_respawn_delay()` в дуэли), `_ensure_duel_safe_spawn()` (поддержка сужающегося шара и 3 форм стены-зоны), `respawn()`, `reset_drone()`.
  - Блок 3 (1723–3930): система энергии и HUD футбола/дуэли (включая вертикальную шкалу усталости `_duel_slowdown_panel` в `_duel_hud_root` с индикацией отдыха/восстановления `REST_DELAY`/`RECOVERING`, `_draw_duel_slowdown_track()`, `_update_duel_slowdown_hud()` и сброс `_reset_duel_slowdown_hud()` при смене ролей; `_update_duel_zone_visual()` — экранный синий туман и звуковое предупреждение для стены-зоны и сужающегося шара), маркеры/зоны базы (`_get_base_zone()` с кулдауном и пропуском Дуэли), `_get_input_router()` (кэш `InputRouter`), `_process()` (в т.ч. перенесённый `_update_stick_hud`), `_update_phase_hud()`, тосты.
  - Блок 4 (3746–5740): `_apply_safe_rotation()` (безопасное вращение у стен/пола и в узких щелях; сохранение `safe_basis` перед записью `transform.basis`), `_physics_process()` (армирование, раздельный разгон/трение в `is_armed == false`, KBM/пад, `RateMath`, `FlightModel`, комбинированная физика замедления добычи дуэли через `GameRules.calculate_duel_slowdown_physics()` по `duel_slowdown_pct`, `DamageModel`, усреднённый отскок от `plasma_wall` без урона и аналитическая страховка барьера Футбола на открытых картах, blackbox при активной категории `FLIGHT`), 3D-модель (`_setup_drone_visual_model()` с вертикальным выравниванием по центру коллизии), `_connect_network_signals()`, прокси (`RemoteDroneProxy`), боты (`BotFactory`), баннеры голов и табло.
  - Зависит от: `SettingsService`, `InputRouter`, `GameRules`, `TeamScoreManager`, `NetworkManager`, `DroneStateSync`, `SfxService`, `StatsService`, `FlightModel`, `DamageModel`, `RateMath`, `PlayerState`, `scripts/drone/*`. Используется в `scenes/player_drone.tscn`.

- `scripts/drone/drone_calibration.gd` — UI калибровки осей, редактора рейтов и мастера калибровки (`RefCounted`; автоопределение `_wiz_thr_half` разрешено только при `OS.get_name() == "Linux"`).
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

- В `drone.gd` (6477 строк) и `scripts/drone/drone_sound.gd` (1621 строка) внутренние детали неосмотренных диапазонов строк (например, точная реализация генерации WAV-сэмплов в конце `drone_sound.gd` или все вспомогательные методы HUD в середине `drone.gd`) описаны по заголовкам/оглавлению `Select-String` без построчного чтения.

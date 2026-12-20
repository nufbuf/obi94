# ZONE-gameplay

Охват: 14 файлов (`game/`, `scripts/bots/`, `scripts/world/`, `scripts/demo/`).

## Игровая логика (`game/`)

- `game/ball/ball_rescue_system.gd` — защита от застревания мяча на арене и в открытом мире (`BallRescueSystem`, RefCounted); `update_stuck_watch`, `has_free_path`, `find_free_spot` (учитывает `CustomMapIO` 3D-границы и смещённый `arena_center` в открытом мире), `notify_ball_rescued`; зависит от `GameRules`, `CustomMapIO`, используется в `BallController`.
- `game/ball_controller.gd` — контроллер мяча для FPV-футбола (`BallController`, CharacterBody3D, 1483 строки):
  - Блок 1 (состояния и физика): сигналы `ball_picked_up`, `ball_stolen`, `ball_passed`, `ball_dropped`, `ball_reset`, `goal_scored`, `post_goal_teleport_due`, `goal_sequence_changed`; `_physics_process`, `_process_free_state` (многократный отскок от стен/плазмы и `_enforce_open_bounds_containment()` для 3 форм открытых границ), `_process_carried_state`, `_process_passing_v3`.
  - Блок 2 (владение и действия): `pickup`, `steal`, `pass_to`, `throw_ball`, `drop_at`, `spawn_at`, `_pair_try_schedule`, `_can_pickup` (по `PICKUP_RADIUS`), `_can_steal` (отбор/выбивание по `GameRules.get_player_touch_radius()`).
  - Блок 3 (голы и спасение): `_check_goal_condition`, `_trigger_goal`, `_tick_goal_seq` (автомат `GoalSeq`: `BANNER`/`REPLAY`/`SETUP`/`COUNTDOWN`), `_finish_goal_sequence`, делегирование застревания в `BallRescueSystem`.
  - Блок 4 (сеть и RPC-обработчики): `_is_ball_authority`, `_broadcast_ball_net_state`, `_on_ball_state_synced`, `_on_net_ball_owner_changed`, `handle_client_steal_request`, `handle_client_goal_request`, `handle_pass_toggle`, `handle_replay_skip`; зависит от `GameRules`, `BallRescueSystem`, `PlayerState`, `NetworkManager`, `TeamScoreManager`, `MatchManager`.
- `game/match_manager.gd` — хост-авторитарный контроллер фаз матча (`MatchManager`, Node); сигналы `phase_changed`, `timer_changed`, `player_died`, `player_respawn_ready`, `match_ended_signal`; `tick`, `start_ready_check`, `start_pre_match`, `start_match`, `on_goal_scored`, `end_goal_pause`, `on_player_died`; зависит от `GameRules`, `NetworkManager`, `TeamScoreManager`.
- `game/player_state.gd` — автономное состояние игрока/дрона без привязки к 3D/UI (`PlayerState`, RefCounted); `take_damage`, `die`, `respawn`, `pickup_ball`, `lose_ball`, `open_pass_window`, `close_pass_window`, `update`; зависит от `GameRules`, используется дроном, `RemoteDroneProxy`, `BallController`.
- `game/score_keeper.gd` — headless-логика счёта, овертайма и статистики игроков (`ScoreKeeper`, RefCounted); `on_energy_delivered`, `on_energy_raided`, `on_kill`, `on_death`, `enter_overtime`, `get_snapshot`; зависит от `GameRules`.

## Боты (`scripts/bots/`)

- `scripts/bots/bot_brain.gd` — ИИ-контроллер бота на базе прокси-дрона (`Node`, 1218 строк):
  - Блок 1 (инициализация и движение): `setup`, `_ready`, `_physics_process`, `_move`, `_clamp_pos` (учёт `WORLD_MODE_OPEN` и 3 форм границ), `_eval_doors` (учёт шлюзов и границ арены), `teleport_to`.
  - Блок 2 (тактика футбола): `_think`, `_compute_roles` (`CHASER`/`ATTACKER`/`DEFENDER`), `_carry_tactics`, `_support`, `_pass_target`, `_bot_throw`, `register_ask`.
  - Блок 3 (режим Дуэли): хелперы зоны (`_has_duel_zone`, `_get_duel_zone_margin`, `_is_in_duel_safe_zone`, `_get_duel_zone_center`, `_get_duel_zone_outside_depth`, `_clamp_target_to_duel_zone`), `_think_duel`, `_find_duel_clear_dir` (со штрафом направлений за границу), `kill_duel_bot`, задержка возрождения через `GR.get_duel_respawn_delay()`, респаун и удержание внутри 3 форм стены-зоны и сужающегося шара, ограничение преследования охотником при дальнем улёте добычи, остановка на отдых внутри безопасной зоны при накоплении усталости (`_duel_resting`), замедление добычи без старого потолка 30% через `GameRules.calculate_duel_slowdown_physics()` (`base_spd *= k`, `base_accel *= thrust_mult`); зависит от `GameRules`, `CustomMapIO`, `NetworkManager`, `TeamScoreManager`, управляет `RemoteDroneProxy`.
- `scripts/bots/bot_factory.gd` — фабрика ботов (`RefCounted`); `attach(proxy, difficulty, spawn_idx)` и `register_ask`; зависит от `BotBrain`, создаёт ИИ для `RemoteDroneProxy`.

## Мир и сущности (`scripts/world/`)

- `scripts/world/checkerboard_floor.gd` — процедурный шахматный пол с сеткой для ощущения скорости (`Node3D`); `_build_floor`, `_add_grid_lines`; используется на сценах арен.
- `scripts/world/drone_mesh_model.gd` — процедурная 3D-модель 5" FPV-дрона (`Node3D`); `_build_frame`, `_build_motors_and_props`, `set_team_color`; используется для визуализации дронов.
- `scripts/world/remote_drone_proxy.gd` — представление удалённого дрона или бота в сцене (`RemoteDroneProxy`, Node3D); `setup_proxy`/`set_player_info`, `_build_or_update_model` (с вертикальным выравниванием модели по центру плоской коллизии `get_visual_center_offset_y()`), `apply_network_state`, `calculate_avatar_distance_scale()`, `_update_overhead_markers()`, `_refresh_avatar_settings()`, `_refresh_avatar_texture()`, `_process` (экстраполяция, ники, адаптивные 3D-аватарки `avatar_sprite` с рамкой команды и режимами Футбол/Дуэль без аллокаций, иконки, звук, шлейф), `set_has_ball`, `die`, `reset_drone`; зависит от `DroneModelBuilder`, `DroneTrail`, `DroneSound`, `PlayerState`, `GameRules`, `SettingsService`, `NetworkManager`, `AvatarService`, `UIIcons`.
- `scripts/world/room_zone.gd` — триггерная зона базы для сдачи/рейда (`Area3D`); `_on_body_entered`, `_on_area_entered`, `_handle_visitor` (вызывает `on_enter_room` у цели).

## Система повторов (`scripts/demo/`)

- `scripts/demo/demo_format.gd` — бинарный формат `.obidemo` с zstd-чанками и кэшем `META_INDEX_VERSION = 2` (`DemoFormat`, RefCounted); `encode_quat`/`decode_quat`, `encode_sticks`/`decode_sticks`, `enrich_demo_metadata` (подтягивает `map_code` по `custom_map_zstd` без распаковки, `map_author_id` и `roster[*].author_id`), `read_demo_embedded_map`, `read_demo_metadata`, `read_full_demo`, `write_demo_file`, `list_demos_metadata`, `extract_stick_heatmap`; зависит от `CustomMapIO`, `AuthorCrypto`; используется в `DemoRecorder`, `DemoViewer`, `PreviewTrashHelper` и меню повторов.
- `scripts/demo/demo_recorder.gd` — запись матча в 60 Гц с асинхронным сжатием чанков (`DemoRecorder`, RefCounted); `start_recording`, `record_tick`, `add_event`, `add_chat_message`, `_resolve_player_author_id`, `stop_and_save` (сохраняет `map_code`, `map_author_id` и `author_id` игроков в `roster`); зависит от `DemoFormat`, `GameRules`, `CustomMapIO`, `AuthorCrypto`, `NetworkManager`, `TeamScoreManager`, `SettingsService`, вызывается из `drone.gd`.
- `scripts/demo/demo_viewer.gd` — 3D-плеер повторов в стиле CS2 (`DemoViewer`, Node3D, 1687 строк):
  - Блок 1 (сцена и камеры): `_ready`, `_build_scene`, `_process`, `_unhandled_input`, `_update_camera` (`FIRST_PERSON`, `THIRD_PERSON`, `FREE_FLY`).
  - Блок 2 (воспроизведение и HUD): `_apply_tick_interpolated`, `_apply_tick_data`, `_update_drone_trails`, `_update_hud_info`, `_show_scoreboard`, `_on_seek`, `_select_player`.
  - Блок 3 (прозрачность карты и выход): `_set_map_objects_transparent`, `_get_transparent_material_for`, `_disable_map_collisions`, `_open_exit_confirm`, `_exit_to_demos_menu`.
  - Блок 4 (двери, дуэль и траектории): `_init_pattern_evaluator`, `_precompute_pattern_timelines`, `_update_pattern_doors_visuals`, `_ensure_duel_role_swap_events`, `_build_duel_zone_sphere`, `_build_full_trajectories`; зависит от `DemoFormat`, `DemoHud`, `DroneModelBuilder`, `NetScoreboard`, `GameRules`, `CustomMapIO`, `ArenaThemes`.

## Неясное

- `game/score_keeper.gd`: в комментариях и методах (`on_energy_delivered`, `on_energy_raided`, `on_blue_captured`, `on_yellow_picked`) описана механика с энергией/сферами, тогда как `game/player_state.gd` прямо указывает, что энергосфер нет — возможно, `ScoreKeeper` является наследием старого режима или используется частично (?).

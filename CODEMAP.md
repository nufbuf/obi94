# Карта проекта obi94

Godot 4.7 (`Forward Plus`, `Jolt Physics` 120 Гц + интерполяция), 370 `.gd` файлов.
Старт: `scenes/main_menu.tscn` (`scripts/ui/main_menu.gd`) → матч (`scenes/custom_map_play.tscn`, `maps/test_arena/map.tscn`, `scenes/player_drone.tscn`, `scenes/world/football_ball.tscn`) / редактор (`scenes/map_editor.tscn`).

Точные функции, диапазоны строк, ссылки, сигналы и дерево `.tscn` ищи через:
`py -3 -X utf8 tools/obi.py` (`outline <file> [filter]`, `sym <q>`, `refs <q>`, `editor-chain [q]`, `scene <tscn>`).

## Автолоады (порядок из `project.godot`, не менять)
1. `GameLog` (`scripts/autoload/game_log.gd`) — логи, blackbox, ротация в `user://logs/`.
2. `GameRules` (`autoload/game_rules.gd`) — константы баланса, режимы/фазы, урон, дуэли.
3. `SettingsService` (`scripts/autoload/settings_service.gd`) — рейты/калибровка/видео/бинд-действия (`apply_input_map`), `user://settings.cfg` (`schema_version`).
4. `InputRouter` (`scripts/autoload/input_router.gd`) — пульт/оси (`get_axis()`), `debug_axis_provider`, модули `scripts/input/`.
5. `TeamScoreManager` (`scripts/autoload/team_score_manager.gd`) — счёт, таймер матча, зона дуэли.
6. `NetworkManager` (`scripts/autoload/network_manager.gd`) — ENet/RPC, лобби, хост/миграция, синхронизация.
7. `DroneStateSync` (`scripts/autoload/drone_state_sync.gd`) — бинарная синк-рассылка дронов (30 Гц).
8. `FpsCounter` (`scripts/autoload/fps_counter.gd`) — телеметрия FPS, бенчмарк `F9`, спайки.
9. `SfxService` (`scripts/autoload/sfx_service.gd`) — пулы 2D/3D-звуков из `audio/`, музыка лобби.
10. `StatsService` (`scripts/autoload/stats_service.gd`) — 120 Гц телеметрия стиков, статистика, профиль.

## Подсистемы → где искать
| Подсистема | Ключевые пути и файлы |
|---|---|
| Дрон, физика, урон, звук, реплеи | `drone.gd`, `core/flight_model.gd`, `core/damage_model.gd`, `scripts/core/`, `scripts/drone/` (`drone_freeze_spectator.gd` и др.), `scripts/drone_trail.gd`, `scripts/resources/`, `scenes/player_drone.tscn` |
| Ввод и управление | `scripts/autoload/input_router.gd`, `scripts/input/` (`axis_normalizer.gd`, `kbm_virtual_controller.gd`) |
| Матч, мяч, боты, прокси, демки | `game/match_manager.gd`, `game/freeze_tag_manager.gd`, `game/ball_controller.gd`, `game/anti_bus_tracker.gd`, `game/ball/`, `game/player_state.gd`, `game/score_keeper.gd`, `scripts/bots/`, `scripts/world/` (`remote_drone_proxy.gd`, `freeze_ice_sphere.gd`, `freeze_solo_controller.gd`, `freeze_net_bridge.gd`), `scripts/demo/` |
| Сеть и онлайн | `scripts/autoload/network_manager.gd`, `drone_state_sync.gd`, `scripts/net/` (`online_dispatcher_client.gd`, `webrtc_transport.gd`, `world_map_presence.gd`), `docs/cloudflare_worker/worker.js` |
| Карты, I/O, темы | `maps/map_def.gd`, `maps/test_arena/`, `scripts/maps/custom_map_io.gd`, `custom_map_player.gd`, `part_*.gd`, `texture_*.gd`, `arena_themes.gd`, `author_crypto.gd` |
| Редактор карт (цепочка 9 слоёв) | `editor_base.gd → editor_sel.gd → editor_layers.gd → editor_tpl.gd → editor_ui_misc.gd → editor_giz.gd → editor_xf.gd → editor_ui_build.gd → map_editor.gd` (`scripts/maps/editor/` + `scripts/maps/map_editor.gd`) |
| Объекты карт и Цех покраски | `scripts/maps/pixel_painter.gd`, `scripts/maps/painter/`, `sculpt_mesh.gd`, `cage_deform.gd`, `obi_container.gd`, `smart_path_line.gd`, двери/ворота/рамки |
| Меню, HUD, диалоги, UI-кит | `scripts/ui/` (`main_menu.gd`, `lobby_screen.gd`, `net_connect_dialog.gd`, `net_scoreboard.gd`, `freeze_tag_hud.gd`, `minimap_hud.gd`, `demos_screen.gd`, `workshop_screen.gd`, `player_card_screen.gd`, `display_settings_section.gd`, `loading_overlay.gd`, `stick_visualizer.gd`), `ui/` (`controller_panel.gd`, `calibration_wizard.gd`, `pause_menu.gd`, `freeze_setup_screen.gd`, `free_flight_setup_screen.gd`), `ui/settings/` (`settings_screen.gd`, `tabs/`), `ui/controller/` (`button_binding_manager.gd`, `device_visual_widget.gd`, `live_input_strip.gd`, `kbm_tab_builder.gd`, `rate_profiles_helper.gd`, `rates_view.gd`, `throttle_curve_view.gd`), `ui/components/`, `scripts/fx/`, `shaders/` |
| Тесты и бенчмарк | `tests/run_all.gd`, `tests/bench_baseline.gd`, `tests/test_editor_scripts_compile.gd`, `tests/test_*.gd` |

## Ключевые связи и группы
- `NetworkManager` → UI/матч: `lobby_updated`, `player_cards_updated`, `game_started`, `game_ended`, `match_phase_changed`, `goal_scored_received`, `ball_*`, `kill_event_received`, `duel_roles_swapped`, `anti_bus_*`, `free_flight_god_mode_changed`, `freeze_lobby_settings_changed`, `freeze_round_state_synced`, `freeze_player_state_synced`, `freeze_unfreeze_progress_synced`.
- `SettingsService` → всё: `calibration_changed`, `profile_changed`, `fov_changed`, `camera_angle_changed`, `lens_settings_changed`, `display_settings_changed`, `demo_record_settings_changed`, `hud_*`, `bindings_*`.
- `TeamScoreManager` → `score_changed`, `match_ended`, `timer_changed`; `BallController` → `ball_stolen`, `goal_sequence_changed`, `anti_bus_state_changed`.
- Группы: `fpv_bots`, `balls`, `plasma_wall`, `airlock_doors`, `oneway_doors`, `role_doors`, `signal_gates`, `pattern_gates`, `duel_zone_boxes`, `freeze_spawn_blue`, `freeze_spawn_orange`, `light_sphere`, `crosshairs`, `waypoint_markers`.

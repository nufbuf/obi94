# PLAN-P10-optimization-code-net-archive.md — Архив завершённых этапов П10

## Завершённые этапы

### Этап 1. Горячий цикл дрона (`drone.gd`), `MatchManager`, `StatsService` и Freeze-контроллеры
- **Статус:** Сделано и подтверждено человеком (2026-12-18).
- **Модель:** `[Модель: Helium (Medium)]` | `[Спор: нет]`
- **Задачи:**
  - [Сделано и подтверждено человеком] Задача 1.1. В `drone.gd` добавить ленивые хелперы `_get_nm()` и `_get_sfx()` (с `is_instance_valid` и проверкой дерева, НЕ только в `_ready()`), убрать все 5 `WARN` в `_physics_process` (`L4819, 4831, 4900, 5080, 5135`), убрать ежетиковые вызовы `set_pad_axis_mapping` (`L4983-4985`) и `GameRules.get_mode_cfg` (`L5250`), а также снизить `_steal_request_cooldown` (`L5141, 5146`) с `0.5` до `0.15 с`.
    - *Готово, когда:* `py -3 -X utf8 tools/obi.py check drone.gd` проходит без единого `WARN` и `ERROR`, полёт и подбор/отбор мяча работают стабильно.
  - [Сделано и подтверждено человеком] Задача 1.2. В `scripts/world/freeze_net_bridge.gd` (`L123, 127`) и `scripts/world/freeze_solo_controller.gd` (`L328`) убрать 3 `WARN` через ленивый кэш `SfxService` и ссылки на `BotBrain`.
    - *Готово, когда:* `obi.py check` по обоим файлам выдаёт `0 WARN`, режим «Заморозка» (соло и сеть) работает без ошибок.
  - [Сделано и подтверждено человеком] Задача 1.3. В `game/match_manager.gd` (`L157-239`) эмитить `timer_changed` только при изменении отображаемого значения и убрать аллокации пустых `Array[int]` каждый тик; в `scripts/autoload/stats_service.gd` (`L443-475`) троттлить `_detect_input_mode()` до `0.25 с`.
    - *Готово, когда:* таймер матча и сбор статистики работают как раньше, без лишних сигналов и проверок 120 раз/с.
  - [Сделано и подтверждено человеком] Задача 1.4. Добавить автотест `tests/test_p10_stage1_hot_loops.gd` и прогнать `obi.py check --changed` и профильные тесты (`test_flight_model.gd`, `test_drone_features.gd`, `test_p5_stage2_router_and_drone_kbm.gd`, `test_p5b_freeze_tag_net_sync.gd`).
    - *Готово, когда:* чекер чист (`0 WARN`), новый тест и профильные тесты зелёные.
- **Фактические заметки:**
  - В `drone.gd` также вынесены в ленивый кэш `_get_stats_service()` и оставшиеся 3 вызова `/root/SfxService` (`sfx_pw`, `sfx_hit`, `sfx_pw2`) — итог `obi.py check` по 6 файлам: `0 WARN`, `0 ERROR`.
  - В `freeze_net_bridge.gd` привязка `BotBrain` вынесена в `_sync_bot_freeze_mgr()` с кэшем `_bot_brains_by_proxy_id` (сбрасывается в `cleanup()`).
  - В `match_manager.gd` добавлены `_emit_timer_if_changed()`, `_ready_ids_buf`, `_inv_done_buf`.
  - В `tests/test_p5b_freeze_tag_net_sync.gd:L243` зафиксирована старая несвязанная ошибка `dscreen._filter_type` в `DemosScreen` (сама «Заморозка» выше по тесту прошла).
- **Чек-лист проверки (для человека):**
  1. Запусти свободный полёт или одиночную арену — проверь, что управление, армирование и звук работают без изменений.
  2. Поиграй с мячом (подбор/пас/бросок) и проверь, что повторное касание мяча срабатывает быстрее и отзывчивее.
  3. Запусти короткий раунд «Заморозки» с ботами — проверь заморозку/разморозку и звуковые сигналы.

### Этап 2. Боты S3/S5 (`bot_brain.gd`) и Анти-автобус (`ball_controller.gd`, `anti_bus_tracker.gd`)
- **Статус:** Сделано и подтверждено человеком (2026-12-18).
- **Модель:** `[Модель: Helium (High)]` | `[Спор: нет]`
- **Задачи:**
  - [Сделано и подтверждено человеком] Задача 2.1. В `scripts/bots/bot_brain.gd` (`L238-592`) внедрить шахматный делитель 60 Гц для `_move` (`spawn_idx & 1`, `dt * 2`, непрерывный `cast_motion`, 2 итерации скольжения, `dt`-пропорциональный реген HP), обновлять `_doors_cache` раз в `3–5 с` с выделением `_airlock_doors` (убрать `is_in_group` из горячего цикла, сохранить `_doors_cache` для `bot_freeze_brain.gd:L476`) и закэшировать поля `cfg` в типизированные переменные при `setup()`.
    - *Готово, когда:* боты плавно двигаются и не проскакивают стены/двери, пики `Phys` в S3/S5 заметно снизились.
  - [Сделано и подтверждено человеком] Задача 2.2. В `game/ball_controller.gd` (`L211`) добавить аккумулятор `>= 0.05 с` (20 Гц) перед вызовом `_tick_anti_bus(_ab_acc)` (не меняя сигнатуру `_tick_anti_bus(delta)` для `test_p3_stage3_anti_bus.gd`!), сбрасывать `_ab_acc` при рестарте/голе; в `game/anti_bus_tracker.gd` (`L150-306`) переиспользовать рабочие словари/массивы без ежетиковых аллокаций.
    - *Готово, когда:* Анти-автобус работает с той же точностью таймеров, без ежетикового мусора в памяти.
  - [Сделано и подтверждено человеком] Задача 2.3. Добавить автотест `tests/test_p10_stage2_bots_antibus.gd`, прогнать `test_bot_brain_advanced.gd`, `test_bots_simulation_5v5.gd`, `test_p5b_freeze_tag_bots_sim.gd`, `test_p3_stage3_anti_bus.gd` (`--no-batch`) и снять промежуточный замер `bench_baseline.gd --headless --only=3` и `--only=5`.
    - *Готово, когда:* все тесты зелёные, в headless-замере S3/S5 виден прогресс по `Phys`.
- **Фактические заметки:**
  - В `scripts/bots/bot_brain.gd`: шахматный делитель 60 Гц (`_move_tick`, `_move_dt_acc`, `spawn_idx & 1`, обход при `delta >= 0.015`, сброс `_move_dt_acc` при паузе/смерти/заморозке/`teleport_to()`), 2 итерации скольжения в `_move`, `_door_check_t = 4.0` (разброс `3.5–4.7 с`), `_airlock_doors` без `is_in_group`, типизированный кэш `_cfg_*` через сеттер `cfg` (совместим с прямым присваиванием в тестах).
  - В `game/ball_controller.gd`: `ANTI_BUS_TICK_INTERVAL = 0.05`, `_ab_acc` (сброс в `reset_anti_bus_round()`, `spawn_at()`, `_trigger_goal()`), буферы `_ab_drones_info_buf`/`_ab_drone_by_id_buf`/`_ab_entry_pool`, обновление `_anti_bus_last_sent[ab_id]` на месте без `.duplicate()`.
  - В `game/anti_bus_tracker.gd`: переиспользуемые буферы (`_pushes_buf`, `_states_buf`, `_hud_states_buf`, `_seen_ids_buf`, `_info_by_id_buf`, `_eligible_blue_buf`, `_eligible_orange_buf`, `_eligible_pool`, `_rank_by_id_buf`, `_count_by_team_buf`, `_ball_near_by_team_buf`, `_stale_buf`, `_result_buf`), статический компаратор `_cmp_enter_seq`.
  - Проверки: `obi.py check` по 4 файлам — `OK`; `test_p10_stage2_bots_antibus.gd`, `test_bot_brain_advanced.gd`, `test_bots_simulation_5v5.gd`, `test_p5b_freeze_tag_bots_sim.gd`, `test_p3_stage3_anti_bus.gd --no-batch` — PASS.
  - Headless-замер `bench_baseline.gd`: S3 `Proc 1.59→1.49 мс`, `Phys 1.61→1.46 мс` (`макс 1.83→1.72`); S5 `Proc 1.80→1.51 мс`, `Phys 1.61→1.32 мс` (`макс 1.67→1.36`).
- **Чек-лист проверки (для человека):**
  1. Запусти матч с ботами 4v4 или 5v5 на встроенной арене — убедись, что боты нормально облетают стены, проходят в двери и борются за мяч.
  2. Проверь «Анти-автобус» в матче (при скоплении у ворот с мячом срабатывает таймер и толчок как раньше).
  3. Запусти «Заморозку» с ботами и проверь, что боты без ошибок ищут цели и пролетают шлюзы.

### Этап 3. Прокси дронов, HUD Заморозки/миникарта и Редактор S4
- **Статус:** Сделано и подтверждено человеком (2026-12-18).
- **Модель:** `[Модель: Helium (Medium)]` | `[Спор: нет]`
- **Задачи:**
  - [Сделано и подтверждено человеком] Задача 3.1. В `scripts/world/remote_drone_proxy.gd` (`L1001-1165`) внедрить ленивый кэш `_nm`, троттлинг `drone_sound.update_full_telemetry` и расчёта дистанции/масштаба/LOD оверхед-меток до 30–60 Гц (обновление позиции меток оставить каждый кадр!), кэширование `no_depth_test`/`ignore_occlusion_culling` и пропуск `_update_debug_meshes` при выключенном флаге.
    - *Готово, когда:* прокси в 4v4/5v5 тратят меньше CPU в `_process`, оверхед-ники не двоятся при высоком FPS.
  - [Сделано и подтверждено человеком] Задача 3.2. В `scripts/ui/minimap_hud.gd` (`L633-843`) и `scripts/ui/freeze_tag_hud.gd` (`L1366-1586`) ограничить перерисовку миникарты до 30–60 Гц и `_refresh_from_manager` до 10 Гц (+ мгновенный триггер при смене фазы/заморозке) строго аккумулятором внутри `_process` (сохраняя контракт `test_p7_stage1_hud_perf.gd:L43-59`), убрать ежекадровые аллокации `Dictionary`/`PackedVector2Array` в `_on_draw_fg` и `_radar_entries_buf`.
    - *Готово, когда:* миникарта и HUD Заморозки плавно обновляются без просадок на 200+ FPS и без аллокаций каждый кадр.
  - [Сделано и подтверждено человеком] Задача 3.3. В редакторе (`scripts/maps/map_editor.gd:L684-825`, `scripts/maps/editor/editor_giz.gd:L774-793`, `scripts/maps/editor/editor_xf.gd:L939-992`) внедрить dirty-флаги для панелей инструментов/трансформации и ранний выход в `_giz_hover_update` без `_giz_apply_visuals()` при скрытом гизмо (верхнеуровневые `var` в `editor_base.gd` при необходимости).
    - *Готово, когда:* редактор в S4 не перестраивает гизмо и UI-панели впустую каждый кадр.
  - [Сделано и подтверждено человеком] Задача 3.4. Добавить автотест `tests/test_p10_stage3_hud_proxy_editor.gd` и прогнать `test_p7_stage1_hud_perf.gd`, `test_editor_scripts_compile.gd`, `test_timer_and_proxy_sync.gd`, `test_proxy_ball_authority.gd`.
    - *Готово, когда:* все тесты и компиляция цепочки редактора зелёные.
- **Фактические заметки:**
  - В `scripts/world/remote_drone_proxy.gd`: ленивый `_get_nm()` и `_sfx`, троттлинг `update_full_telemetry` (60 Гц) и расчёта дистанции/масштаба/LOD/alpha оверхед-меток (30 Гц, позиции каждый кадр), пропуск неизменных записей `no_depth_test`/`ignore_occlusion_culling`/`visible`/`modulate.a`, пропуск `_update_debug_meshes(false)` при выключенных и скрытых дебаг-сетках.
  - В `scripts/ui/minimap_hud.gd`: аккумулятор перерисовки 60 Гц внутри `_process`, буферы `_fg_diamond_buf`/`_fg_arrow_buf`/`_fg_tri_buf`, inline-проекция в `_on_draw_fg` без аллокаций `Dictionary`.
  - В `scripts/ui/freeze_tag_hud.gd`: аккумулятор `_mgr_refresh_acc` 10 Гц (+ мгновенный триггер при смене фазы/раунда/охотника/заморозки), пул словарей `_radar_entry_pool`.
  - В `scripts/maps/editor/editor_base.gd`, `editor_giz.gd`, `editor_xf.gd`, `map_editor.gd`: сигнатура `_left_panels_sig`, переиспользование `tsg`, ранний выход в `_giz_hover_update`, кэш линий `ImmediateMesh` (`_xf_lines_valid`, `_xf_last_fb`, `_xf_last_mn`, `_xf_last_mx`).
  - Проверки: `obi.py check` — `OK (13 scripts compiled cleanly)`; PASS: `test_p10_stage3_hud_proxy_editor.gd`, `test_p7_stage1_hud_perf.gd`, `test_editor_scripts_compile.gd`, `test_timer_and_proxy_sync.gd`, `test_p8_stage1_gizmo_planes.gd`, `test_p8_stage4_editor_tools_ui.gd`.
  - Старая несвязанная ошибка: `tests/test_proxy_ball_authority.gd:96` падает на ассерте `Ball must be stolen by touching opponent` (из-за включённого по умолчанию `GameRules.knockout_ball_enabled`).
- **Чек-лист проверки (для человека):**
  1. Открой матч «Заморозка» с ботами — проверь, что миникарта, радар и статусы игроков на HUD обновляются чётко и без рывков.
  2. Полетай рядом с ботами в 4v4/5v5 — убедись, что ники/метки над дронами не двоятся и звук их моторов работает корректно.
  3. Открой плотную карту в редакторе — проверь выделение, перемещение/масштабирование гизмо и переключение инструментов.

### Этап 4. Снижение пинга и оптимизация сети
- **Статус:** Сделано и подтверждено человеком (2026-12-18).
- **Модель:** `[Модель: Orchestrator Neon (Medium)]` | `[Спор: нет]`
- **Задачи:**
  - [Сделано и подтверждено человеком] Задача 4.1. Заменить отстающий EMA-lerp на error-decay (`pos_err *= exp(-19.0 * delta)`, clamp `_net_extrap_time <= 0.10 с`) в `scripts/world/remote_drone_proxy.gd` (`L973-1035`) и `game/ball_controller.gd` (`L229-237`, плюс clamp `dt_s >= 0.015`, `|_net_vel| <= 80.0`, keepalive 5 Гц при `STATE_CARRIED`).
    - *Готово, когда:* уходит постоянное отставание ~50 мс у прокси и мяча при сохранении плавности на джиттере.
  - [Сделано и подтверждено человеком] Задача 4.2. В `scripts/autoload/drone_state_sync.gd` кодировать дронов напрямую в переиспользуемый `PackedByteArray` в `pack_states_batch` (без побайтового копирования), добавить ленивый кэш `_nm_ref`, включить бинарный батч `rpc_sync_states_bin`/`rpc_client_state_bin` в ENet (оставив `rpc_client_state`/`rpc_sync_states` рабочими для `test_timer_and_proxy_sync.gd`), настроить дифференцированный тикрейт (`60 Гц ENet / 30 Гц P2P WebRTC / 20 Гц TURN или ping > 120 мс`), перевести бинарные RPC на `unreliable` с отбрасыванием устаревших пакетов по `seq`/`timestamp`.
    - *Готово, когда:* трафик ENet кратно снижен, нет UDP-фрагментации, устаревшие пакеты не откатывают позицию дронов назад.
  - [Сделано и подтверждено человеком] Задача 4.3. В `scripts/autoload/network_manager.gd` закэшировать `FootballBall` вместо `find_child`, убрать лишний локальный вызов в `broadcast_ball_state` при WebRTC, добавить `vel: Vector3 = Vector3.ZERO` в `rpc_sync_ball_state` + `unreliable` с отбрасыванием старых по `seq`, перевести 3 периодических RPC Дуэли (`rpc_sync_duel_slowdown_state`, `rpc_sync_duel_fatigue_state`, `rpc_sync_duel_bounty_state`) с `reliable` на `unreliable_ordered`, вынести `rpc_submit_avatar_bytes`/`rpc_receive_avatar_bytes` на `transfer_channel = 1`.
    - *Готово, когда:* загрузка аватарок не тормозит геймплейные события, отскоки мяча предсказываются с первого пакета.
  - [Сделано и подтверждено человеком] Задача 4.4. В `scripts/net/online_dispatcher_client.gd` (`L610-617, L846-856`) троттлить фоновый опрос LAN/WS/комнат до `0.5–1.0 с` во время активного матча; в `scripts/net/webrtc_transport.gd` (`L273-288`) выключать `set_process(false)` при `_state == "done"` и пустых очередях (не трогая `TURN_WAIT_SEC` и `_sanitize_ice_servers`!).
    - *Готово, когда:* в матче нет лишних сетевых опросов 120+ раз/с, NAT traversal и TURN fallback работают без регрессий.
  - [Сделано и подтверждено человеком] Задача 4.5. Добавить автотест `tests/test_p10_stage4_net_latency.gd` (error-decay без отставания, бинарный батч ENet, отбрасывание устаревших пакетов по `seq`, передача `vel` мяча) и прогнать `test_timer_and_proxy_sync.gd`, `test_proxy_ball_authority.gd`, `test_stage3_ping.gd`, `test_multiplayer_5v5.gd`, `test_match_end_and_reconnect.gd`, `test_stage6_network_ui.gd`, `test_duel_slowdown.gd`, `test_p5b_freeze_tag_net_sync.gd`.
    - *Готово, когда:* новый тест и все сетевые автотесты зелёные.
- **Фактические заметки:**
  - В `scripts/world/remote_drone_proxy.gd` и `game/ball_controller.gd`: error-decay (`exp(-19.0 * delta)`), clamp экстраполяции `<= 0.10 с`, `dt_s >= 0.015`, `|_net_vel| <= 80.0`, keepalive `5 Гц` при `STATE_CARRIED`; также в `ball_controller.gd:L1974` исправлена безопасная проверка `is_bot`/`is_bot_proxy` в `_tick_anti_bus`.
  - В `scripts/autoload/drone_state_sync.gd`: переиспользуемый `PackedByteArray`, ленивый `_nm_ref`, бинарный батч в ENet (`unreliable`), дифференцированный тикрейт (`60/30/20 Гц`), `_is_stale_packet` по `timestamp`/`seq`; сохранены `rpc_client_state(Dictionary)` и `_pending_client_states`.
  - В `scripts/autoload/network_manager.gd` и `drone.gd:L6131`: кэш `_get_football_ball()`, сигнал `ball_state_synced` получил 4-й параметр `ball_vel` (с дефолтом `Vector3.ZERO` в обработчиках), `rpc_sync_ball_state` переведён на `unreliable` + `seq` + без лишнего локального вызова в WebRTC; 3 периодических RPC Дуэли — на `unreliable_ordered`; `rpc_submit_avatar_bytes`/`rpc_receive_avatar_bytes` — на `transfer_channel = 1`.
  - В `scripts/net/online_dispatcher_client.gd` и `scripts/net/webrtc_transport.gd`: троттлинг фонового опроса (`0.5 с`) и очистки комнат (`1.0 с`) в активном матче; `_update_process_state()` + `is_using_turn_relay()`, `TURN_WAIT_SEC` и `_sanitize_ice_servers` не затронуты.
  - Проверки: `obi.py check` — `OK` по всем 8 изменённым скриптам; `PASS`: `test_p10_stage4_net_latency.gd`, `test_p3_stage3_anti_bus.gd`, `test_timer_and_proxy_sync.gd`, `test_stage3_ping.gd`, `test_multiplayer_5v5.gd`, `test_match_end_and_reconnect.gd`, `test_stage6_network_ui.gd`, `test_duel_slowdown.gd`, `test_p4_stage1_balance_config.gd`. Старые несвязанные ошибки без регрессий: `test_proxy_ball_authority.gd:L96` и `test_p5b_freeze_tag_net_sync.gd:L243`.
- **Чек-лист проверки (для человека):**
  1. Проверь сетевую игру на 2 клиентах (ENet и/или WebRTC онлайн-комната): дроны соперников должны реагировать на манёвры заметно резче и без «тянущегося хвоста».
  2. Поиграй в сетевой футбол на клиенте: проверь отскоки мяча, пасы и отбор без ложных пролётов мимо мяча.
  3. Зайди в лобби с аватарками и запусти Дуэль — проверь, что смена карт/аватарок не вызывает фризов в матче.

### Этап 5. Контрольный замер «было / стало» П10 (`docs/BENCHMARK.md` §13) и закрытие плана
- **Статус:** Сделано и подтверждено человеком (2026-12-18).
- **Модель:** `[Модель: Helium (Medium)]` | `[Спор: нет]`
- **Задачи:**
  - [Сделано и подтверждено человеком] Задача 5.1. Прогнать `godot --headless --path . -s res://tests/bench_baseline.gd` на пресетах «Высокие» (`id=2`) и «Картошка» (`id=5`) и записать сравнительную таблицу «после П9 (§12) → после П10 (§13)» в `docs/BENCHMARK.md`, включая данные по CPU `Proc/Phys`, пикам S3/S5 и оценке остаточных горячих точек для шлюза П11 («нужен ли Rust»).
  - [Сделано и подтверждено человеком] Задача 5.2. Прогнать `obi.py check` и профильные автотесты (`--no-batch`) по всем затронутым подсистемам, зафиксировать итоги в `docs/BENCHMARK.md` (§13).
  - [Сделано и подтверждено человеком] Задача 5.3. Выполнен видимый GPU-замер (`godot --path . -s res://tests/bench_baseline.gd` на RTX 2070) и зафиксирован в `docs/BENCHMARK.md` (§13.6).
- **Фактические заметки:**
  - Headless (`high` / `potato`): S5 `Proc` `2.98 → 1.68 мс` (−43.6%), `Phys` `4.11 → 1.46 мс` (−64.5%, макс. `2.01 мс`); S1 `Proc` `1.46 → 0.86 мс` (−41.1%); S4 `Proc` `33.25 → 0.65 мс`.
  - Видимый GPU-замер (`RTX 2070`, `10 с/сценарий`): VRAM редактора S4 **`275.9 МБ`** (было `1170.1 МБ` в П0, −76.4%, цель `< 350 МБ` выполнена); полигоны S3/S5 `14 111 / 15 355` (было `57 209` в П0); `Phys` S3 `1.32 мс` (макс. `1.41`), S5 `1.43 мс` (макс. `1.67`). Во всех 5 сценариях `Avg FPS` упёрся в **`180.0`** из-за активного лимита FPS / V-Sync 180 Гц в `user://settings.cfg`.
  - Проверки: `obi.py check` (2 пачки: `10` + `14` скриптов) — `OK`; `test_p10_stage1..4` — `PASS=4/4`; профильные тесты — `PASS=13/13` + `PASS=1/1` (`--include-diag`); старые несвязанные ошибки без регрессий: `test_p5b_freeze_tag_net_sync.gd:L243` и `test_proxy_ball_authority.gd:L96`.
  - Вывод для шлюза П11: в игровом тике (`Proc + Phys ≈ 3.1–3.6 мс` в 5v5) GDScript укладывается в бюджет 200 FPS (`5.0 мс`); главная оставшаяся точка — загрузка плотных карт (`build.items ≈ 790 мс`, `unpack.hash ≈ 86 мс`).

## Старый журнал
*(пока пусто)*

# PLAN-P10-optimization-code-net.md — П10: Оптимизация II — код GDScript, боты и снижение пинга

## Шапка

1. **Краткое описание:** Целенаправленная оптимизация CPU/GDScript в горячих циклах (дрон `drone.gd`, боты S3/S5, Анти-автобус, прокси дронов, HUD Заморозки/миникарта, редактор S4) и максимальное снижение программного пинга/задержки в сети (ENet и WebRTC) без потери ощущения полёта, физики 120 Гц и стабильности синхронизации. Цели: (а) стабильные **≥ 200 FPS** (в т.ч. **`1% low ≥ 200 FPS`**) на ПК разработчика (`Ryzen 7 2700X + RTX 2070, 1080p`) в матче с ботами (`S3` 4v4 и `S5` 5v5) и в полной сетевой комнате; (б) снижение пиков `Phys` у ботов; (в) снижение программной сетевой задержки на `~50–80 мс` бесплатно и без вреда FPS.
2. **Файлы плана:**
   - План: `plans/PLAN-P10-optimization-code-net.md`
   - Архив: `plans/PLAN-P10-optimization-code-net-archive.md` (создаётся при первом этапе со статусом 4)
   - Мастер-план: `plans/PLAN-master.md`
   - Точка входа: `plans/STATE.md`
   - Замеры и карта кода: `docs/BENCHMARK.md`, `CODEMAP.md`
3. **Промпт-заготовка для нового чата:**
   `Открой plans/STATE.md и продолжай по скиллу vibe-protocol.`
4. **Статус плана:** Выполнен (2026-12-18).
5. **Согласованные решения пользователя (2026-12-18):**
   - **1а (Бинарный пакет и тикрейт):** включение бинарного пакета `rpc_sync_states_bin` / `rpc_client_state_bin` в ENet + дифференцированный тикрейт (`60 Гц ENet / 30 Гц P2P WebRTC / 20 Гц TURN или ping > 120 мс`).
   - **2а (Точечные правки RPC):** разрешены точечные правки RPC в `NetworkManager` и `DroneStateSync`: передача `vel: Vector3 = Vector3.ZERO` в `rpc_sync_ball_state`, перевод 3 периодических RPC Дуэли (`rpc_sync_duel_slowdown_state`, `rpc_sync_duel_fatigue_state`, `rpc_sync_duel_bounty_state`) с `reliable` на `unreliable_ordered`, вынос аватарок `rpc_submit_avatar_bytes` / `rpc_receive_avatar_bytes` на `transfer_channel = 1`, перевод позиций дронов/мяча на `unreliable` с отбрасыванием устаревших пакетов по `seq`/`timestamp`.
   - **3 (Структура и `drone.gd`):** одобрена структура из 5 этапов и отказ от разделения `drone.gd` в рамках П10 (делаем только Вариант A — точечную оптимизацию внутри `drone.gd`).
6. **Жёсткие инварианты и контракты тестов (не ломать!):**
   - Неприкосновенные файлы: `project.godot`, `export_presets.cfg`, порядок автолоадов, `core/flight_model.gd`, `autoload/game_rules.gd`, формат `.obimap`, ключи `user://settings.cfg`, существующие файлы `tests/` (кроме новых автотестов `tests/test_p10_*.gd`).
   - Контракты полёта и дрона: `tests/test_flight_model.gd`, `tests/test_drone_features.gd`, `tests/test_arming.gd`, `tests/test_drone_damage.gd`, `tests/test_p5_stage2_router_and_drone_kbm.gd`, `tests/test_tz_v09_features.gd`, `tests/test_tz_v11_features.gd`.
   - Ленивое кэширование `/root/NetworkManager`, `/root/SfxService` и т.п. делать строго через `is_instance_valid(_ref)` (НЕ только в `_ready()`), чтобы не ломать headless-тесты, где автолоады отсутствуют или создаются в другом порядке.
   - Контракты сети и мяча: `tests/test_timer_and_proxy_sync.gd:L73` (сохранить рабочим `rpc_client_state(Dictionary)` и `_pending_client_states`), `tests/test_proxy_ball_authority.gd`, `tests/test_stage3_ping.gd`, `tests/test_multiplayer_5v5.gd`, `tests/test_p5b_freeze_tag_net_sync.gd`, `tests/test_p3_stage3_anti_bus.gd` (не менять сигнатуру `_tick_anti_bus(delta)`).
   - Контракты HUD и редактора: `tests/test_p7_stage1_hud_perf.gd:L43-59` (троттлинг `MinimapHud`/`FreezeTagHud` строго аккумулятором внутри `_process`, не `set_process(false)` при видимом виджете!), `tests/test_editor_scripts_compile.gd` (цепочка 9 скриптов редактора), `tests/test_bot_brain_advanced.gd`, `tests/test_bots_simulation_5v5.gd`, `tests/test_p5b_freeze_tag_bots_sim.gd`.

> Правила работы: скилл `.agents/skills/vibe-protocol/SKILL.md` (памятка для человека: `plans/PROTOCOL.md`).

---

## Решения (по итогам полного 2-раундового спора 4 субагентов от 2026-12-18)

1. **`drone.gd` (Вариант A vs декомпозиция):**
   - **Выбрано:** Вариант A — убрать все 5 `WARN` в `_physics_process` (`L4819, 4831, 4900, 5080, 5135`) через ленивые хелперы `_get_nm()` / `_get_sfx()` с проверкой `is_instance_valid`, убрать лишние вызовы на 120 Гц (`set_pad_axis_mapping`, `GameRules.get_mode_cfg`), снизить `_steal_request_cooldown` с `0.5` до `0.15 с`.
   - **Отвергнуто:** разделение `drone.gd` (7203 строки) в рамках П10 — даёт 0% FPS и 0 мс пинга, но несёт высокий риск регрессий HUD и тестов приватных полей. Готовый чертёж возможного выноса в будущем (`drone_duel_hud.gd` `L3162-4605`, `drone_football_hud.gd` `L2267-3138`, `drone_match_overlays.gd` `L6232-6577`) сохранён в бэклог техдолга.
2. **Боты S3/S5 (`bot_brain.gd`):**
   - **Выбрано:** шахматный делитель 60 Гц для `_move` (`spawn_idx & 1`, шаг `dt * 2`, непрерывный `cast_motion` без проскока стен, 2 итерации скольжения, реген HP пропорционален `delta`), разделённый `_doors_cache` / `_airlock_doors` с обновлением раз в `3–5 с` (убирает `is_in_group` из горячего цикла, сохраняет `_doors_cache` для `bot_freeze_brain.gd:L476`), кэширование полей `cfg` при `setup()`.
   - **Отвергнуто:** `static`-кэш дверей между сменами карт (риск `Invalid get index on previously freed instance`).
3. **Анти-автобус, прокси дронов, HUD и редактор:**
   - **Выбрано:** аккумулятор `>= 0.05 с` (20 Гц) в `ball_controller.gd:_physics_process` перед вызовом `_tick_anti_bus(_ab_acc)` с обнулением при сбросе/голе (контракт `_tick_anti_bus(delta)` не меняется) и переиспользование буферов в `AntiBusTracker`; в `RemoteDroneProxy._process` — троттлинг звука и расчёта дистанции/LOD до 30–60 Гц при сохранении обновления позиции оверхед-меток каждый кадр (чтобы не двоились на 144–240 Гц); в `MinimapHud`/`FreezeTagHud` — троттлинг аккумулятором внутри `_process` (для `test_p7_stage1_hud_perf.gd`) + немедленный redraw по сигналам; в редакторе — dirty-флаги панелей и ранний выход `_giz_hover_update` при скрытом гизмо.
   - **Отвергнуто:** `set_process(false)` на видимых виджетах HUD (ломает `test_p7_stage1_hud_perf.gd`) и троттлинг экранной позиции оверхед-меток (вызывает двоение на 144–240 Гц).
4. **Снижение пинга (обратно совместимый слой):**
   - **Выбрано:** замена отстающего EMA-lerp на error-decay (`pos_err *= exp(-19.0 * delta)`, clamp `_net_extrap_time <= 0.10 с`) в `RemoteDroneProxy` и `BallController` (плюс clamp `dt_s >= 0.015`, `|_net_vel| <= 80.0`, keepalive 5 Гц при `STATE_CARRIED`), кодирование напрямую в переиспользуемый `PackedByteArray` в `DroneStateSync.pack_states_batch`, кэш `FootballBall` в `NetworkManager`, троттлинг `OnlineDispatcherClient` в матче (`0.5–1.0 с`) и `set_process(false)` у `WebRTCTransport` после подключения.
   - **Отвергнуто:** отключение `TURN_WAIT_SEC` или санитизации ICE в `webrtc_transport.gd` (убивает подключения за симметричным NAT).
5. **Согласованные улучшения сетевого протокола и RPC:**
   - **Выбрано:** включение бинарного батча `rpc_sync_states_bin` / `rpc_client_state_bin` в ENet (`RemoteDroneProxy` не использует `st`, старые `rpc_client_state`/`rpc_sync_states` остаются для тестов), дифференцированный тикрейт (`60 Гц ENet / 30 Гц P2P WebRTC / 20 Гц TURN`), перевод 3 периодических RPC Дуэли с `reliable` на `unreliable_ordered`, перевод `drone_state_sync` и `rpc_sync_ball_state` на `unreliable` с отбрасыванием устаревших пакетов по `seq`/`timestamp`, добавление `vel: Vector3 = Vector3.ZERO` в `rpc_sync_ball_state`, вынос аватарок на `transfer_channel = 1`.
   - **Отвергнуто:** разгон P2P/TURN WebRTC до 60 Гц без дифференциации (высокая нагрузка DTLS/SCTP на каждый пир и риск просадки `1% low FPS`).

---

## Этапы

### Этап 1. Горячий цикл дрона (`drone.gd`), `MatchManager`, `StatsService` и Freeze-контроллеры — Сделано и подтверждено человеком (подробности в архиве: plans/PLAN-P10-optimization-code-net-archive.md)

### Этап 2. Боты S3/S5 (`bot_brain.gd`) и Анти-автобус (`ball_controller.gd`, `anti_bus_tracker.gd`) — Сделано и подтверждено человеком (подробности в архиве: plans/PLAN-P10-optimization-code-net-archive.md)

### Этап 3. Прокси дронов, HUD Заморозки/миникарта и Редактор S4 — Сделано и подтверждено человеком (подробности в архиве: plans/PLAN-P10-optimization-code-net-archive.md)

### Этап 4. Снижение пинга и оптимизация сети — Сделано и подтверждено человеком (подробности в архиве: plans/PLAN-P10-optimization-code-net-archive.md)

### Этап 5. Контрольный замер «было / стало» П10 (`docs/BENCHMARK.md` §13) и закрытие плана — Сделано и подтверждено человеком (подробности в архиве: plans/PLAN-P10-optimization-code-net-archive.md)

## Журнал изменений
- 2026-12-18: Этап 1 завершён и подтверждён человеком (оптимизированы `drone.gd`, `freeze_net_bridge.gd`, `freeze_solo_controller.gd`, `match_manager.gd`, `stats_service.gd`; `0 WARN`, добавлен `test_p10_stage1_hot_loops.gd`).
- 2026-12-18: Этап 3 завершён и подтверждён человеком (оптимизированы `remote_drone_proxy.gd`, `minimap_hud.gd`, `freeze_tag_hud.gd`, `editor_base.gd`, `editor_giz.gd`, `editor_xf.gd`, `map_editor.gd`; добавлен `test_p10_stage3_hud_proxy_editor.gd`).
- 2026-12-18: Этап 4 завершён и подтверждён человеком (error-decay прокси/мяча, бинарный батч ENet и тикрейт 60/30/20 Гц в `drone_state_sync.gd`, оптимизация RPC/кэша мяча в `network_manager.gd`, троттлинг диспетчера и idle WebRTC; добавлен `test_p10_stage4_net_latency.gd`).
- 2026-12-18: Этап 5 завершён и подтверждён человеком — зафиксированы headless (`high`/`potato`) и видимый GPU-замер (`RTX 2070`) в `docs/BENCHMARK.md` (§13–§13.6); план П10 полностью выполнен и закрыт.

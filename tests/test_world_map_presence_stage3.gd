extends SceneTree

# ==============================================================================
# test_world_map_presence_stage3.gd: Автотест клиента WorldMapPresence
# (client_id, парсинг presence_state, приватность без автолоадов, watchdog,
# refresh_now).
# ==============================================================================

const WorldMapPresenceScript := preload("res://scripts/net/world_map_presence.gd")

func _fail(msg: String) -> void:
	printerr("❌ FAIL: " + msg)
	quit(1)

func _check(cond: bool, msg: String) -> bool:
	if not cond:
		_fail(msg)
		return false
	return true

func _init() -> void:
	var wmp := WorldMapPresenceScript.new()
	root.add_child(wmp)
	wmp._ready()

	# 1. client_id не пустой и начинается с wm_
	var cid: String = wmp._load_or_create_client_id()
	if not _check(not cid.is_empty() and cid.begins_with("wm_"), "client_id должен быть непустым и начинаться с wm_"):
		return
	if not _check(not wmp._client_id.is_empty() and wmp._client_id.begins_with("wm_"), "_ready должен инициализировать _client_id"):
		return

	# 2. Парсинг presence_state (массивы [lat, lon] и словари {lat, lon}) и сигнал
	var sig_calls: Array[int] = [0]
	var sig_count: Array[int] = [0]
	var sig_pts_len: Array[int] = [0]
	wmp.presence_updated.connect(func(points: Array, cnt: int) -> void:
		sig_calls[0] += 1
		sig_count[0] = cnt
		sig_pts_len[0] = points.size()
	)

	wmp._handle_server_message('{"type":"presence_state","count":2,"points":[[52.5,13.4],{"lat":50.45,"lon":30.52}]}')
	if not _check(wmp.last_fetch_ok, "last_fetch_ok должен стать true"):
		return
	if not _check(wmp.online_count == 2 and wmp.cached_points.size() == 2, "должны распарситься 2 точки"):
		return
	if not _check(wmp.cached_points[0].is_equal_approx(Vector2(52.5, 13.4)), "первая точка должна совпадать"):
		return
	if not _check(wmp.cached_points[1].is_equal_approx(Vector2(50.45, 30.52)), "вторая точка должна совпадать"):
		return
	if not _check(sig_calls[0] == 1 and sig_count[0] == 2 and sig_pts_len[0] == 2, "сигнал presence_updated должен сработать"):
		return

	# Битый JSON и чужие типы сообщений игнорируются без порчи кэша
	wmp._handle_server_message("")
	wmp._handle_server_message("{broken")
	wmp._handle_server_message('{"type":"pong","ts":123}')
	if not _check(sig_calls[0] == 1 and wmp.cached_points.size() == 2, "чужие/битые сообщения не должны портить кэш"):
		return

	# 3. Приватность без автолоадов не падает
	if not _check(wmp._is_hidden_by_privacy() == false, "без SettingsService скрытие по умолчанию false"):
		return
	wmp._on_privacy_changed(true)
	wmp._on_privacy_changed(false)

	# 4. Watchdog: зависание на CONNECTING (> 10 сек)
	wmp._connecting_elapsed = 0.0
	if not _check(wmp._step_watchdog(WebSocketPeer.STATE_CONNECTING, 9.5) == "", "до 10 сек connect_timeout не срабатывает"):
		return
	if not _check(wmp._step_watchdog(WebSocketPeer.STATE_CONNECTING, 1.0) == "connect_timeout", "после 10 сек должен сработать connect_timeout"):
		return

	# 5. Watchdog: тишина сервера не срабатывает вне главного меню (in_menu == false)
	wmp._last_in_menu = false
	wmp._silence_elapsed = 0.0
	if not _check(wmp._step_watchdog(WebSocketPeer.STATE_OPEN, 120.0) == "", "вне главного меню server_silence не должен срабатывать"):
		return

	# 6. Watchdog: в главном меню (in_menu == true) сбрасывается при presence_state и срабатывает после 65 сек тишины
	wmp._last_in_menu = true
	wmp._silence_elapsed = 0.0
	if not _check(wmp._step_watchdog(WebSocketPeer.STATE_OPEN, 60.0) == "", "до 65 сек тишины реконнект не должен срабатывать"):
		return
	wmp._handle_server_message('{"type":"presence_state","count":1,"points":[[49.0,31.4]]}')
	if not _check(is_zero_approx(wmp._silence_elapsed), "приём presence_state должен сбрасывать _silence_elapsed"):
		return
	if not _check(wmp._step_watchdog(WebSocketPeer.STATE_OPEN, 60.0) == "", "после сброса первые 60 сек без реконнекта"):
		return
	if not _check(wmp._step_watchdog(WebSocketPeer.STATE_OPEN, 6.0) == "server_silence", "после 65 сек тишины должен сработать server_silence"):
		return

	# 7. refresh_now: переотправляет кэш и ускоряет реконнект при _ws == null
	wmp._ws = null
	wmp._reconnect_timer = 3.0
	var calls_before := sig_calls[0]
	wmp.refresh_now()
	if not _check(sig_calls[0] == calls_before + 1, "refresh_now должен эмиттить кэшированные точки"):
		return
	if not _check(wmp._reconnect_timer <= 0.2, "refresh_now должен ускорять реконнект при _ws == null"):
		return

	wmp.queue_free()
	print("✅ PASS: test_world_map_presence_stage3")
	quit(0)

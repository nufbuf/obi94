extends SceneTree

const RemoteDroneProxyScript = preload("res://scripts/world/remote_drone_proxy.gd")
const BallControllerScript = preload("res://game/ball_controller.gd")
const DroneStateSyncScript = preload("res://scripts/autoload/drone_state_sync.gd")
const NetworkManagerScript = preload("res://scripts/autoload/network_manager.gd")
const WebRTCTransportScript = preload("res://scripts/net/webrtc_transport.gd")
const OnlineDispatcherClientScript = preload("res://scripts/net/online_dispatcher_client.gd")


func _check(cond: bool, msg: String) -> void:
	if not cond:
		push_error("ASSERT FAILED: " + msg)
		print("FAIL: " + msg)
		quit(1)


func _init() -> void:
	print("==================================================")
	print("  TEST P10 STAGE 4: NET LATENCY & SYNC")
	print("==================================================")

	var nm: Node = root.get_node_or_null("NetworkManager")
	if nm == null:
		nm = NetworkManagerScript.new()
		nm.name = "NetworkManager"
		root.add_child(nm)

	var dss: Node = root.get_node_or_null("DroneStateSync")
	if dss == null:
		dss = DroneStateSyncScript.new()
		dss.name = "DroneStateSync"
		root.add_child(dss)

	await process_frame

	# 1. Error-decay у RemoteDroneProxy: нет постоянного отставания, затухание джиттера, clamp экстраполяции 0.10 с
	var proxy := RemoteDroneProxyScript.new()
	root.add_child(proxy)
	proxy.setup_proxy(11, "Proxy11", "blue")
	proxy.apply_network_state({
		"pos": Vector3.ZERO,
		"rot": Quaternion.IDENTITY,
		"vel": Vector3(20.0, 0.0, 0.0),
		"timestamp": 1000,
		"seq": 1
	})
	var dt: float = 1.0 / 120.0
	var true_x: float = 0.0
	for tick in range(1, 61):
		true_x += 20.0 * dt
		proxy._process(dt)
		if tick % 2 == 0:
			proxy.apply_network_state({
				"pos": Vector3(true_x, 0.0, 0.0),
				"rot": Quaternion.IDENTITY,
				"vel": Vector3(20.0, 0.0, 0.0),
				"timestamp": 1000 + tick * 8,
				"seq": tick
			})
	var lag_err: float = absf(proxy.global_position.x - true_x)
	_check(lag_err < 0.15, "Proxy must follow uniform motion without EMA lag, got err=%.4f" % lag_err)

	# Джиттер 2 м -> плавный error-decay (~exp(-19*dt)), без мгновенного телепорта
	proxy.apply_network_state({
		"pos": Vector3(true_x + 2.0, 0.0, 0.0),
		"rot": Quaternion.IDENTITY,
		"vel": Vector3.ZERO,
		"timestamp": 2000,
		"seq": 100
	})
	var before_x: float = proxy.global_position.x
	proxy._process(1.0 / 60.0)
	var step_moved: float = proxy.global_position.x - before_x
	_check(step_moved > 0.35 and step_moved < 0.85, "Jitter error must decay smoothly via exp(-19*dt), moved=%.4f" % step_moved)

	# Clamp экстраполяции <= 0.10 с
	proxy.apply_network_state({
		"pos": Vector3(50.0, 0.0, 0.0),
		"rot": Quaternion.IDENTITY,
		"vel": Vector3(30.0, 0.0, 0.0),
		"timestamp": 3000,
		"seq": 101
	})
	for _i in range(24): # 0.20 с без пакетов
		proxy._process(dt)
	_check(absf(proxy.target_pos.x - 53.0) < 0.02, "Extrapolation must clamp at 0.10s (30*0.10=3m), got %.4f" % proxy.target_pos.x)
	proxy.queue_free()

	# 2. BallController: vel в пакете, clamp <= 80, guard dt_s >= 0.015, error-decay и keepalive 5 Гц при CARRIED
	nm.is_host = false
	nm.is_network_active = true
	nm.is_game_started = true
	nm._last_rx_ball_seq = 0

	var ball := BallControllerScript.new()
	ball.name = "FootballBall"
	root.add_child(ball)
	await process_frame

	# Проверка отбрасывания устаревшего пакета мяча по seq и передачи vel
	var stats := {"ball_sig": 0, "last_vel": Vector3.ZERO, "carried_cnt": 0}
	var ball_cb := func(_cpid: int, _bpos: Vector3, _isfree: bool, bvel: Vector3) -> void:
		stats["ball_sig"] = int(stats["ball_sig"]) + 1
		stats["last_vel"] = bvel
	nm.ball_state_synced.connect(ball_cb)

	nm.rpc_sync_ball_state(0, Vector3(0.0, 7.5, 0.0), true, Vector3(120.0, 0.0, 0.0), 10)
	_check(int(stats["ball_sig"]) == 1, "First ball packet with seq=10 must emit")
	_check(is_equal_approx((stats["last_vel"] as Vector3).x, 120.0), "Signal must forward ball_vel")
	_check(ball._net_vel.length() <= 80.01, "Ball _net_vel must be clamped <= 80.0")

	nm.rpc_sync_ball_state(0, Vector3(-5.0, 7.5, 0.0), true, Vector3(10.0, 0.0, 0.0), 9)
	_check(int(stats["ball_sig"]) == 1, "Stale ball packet seq=9 after seq=10 must be dropped")
	_check(ball._net_target_pos.x == 0.0, "Stale ball packet must not revert target pos")

	# Guard dt_s >= 0.015 при отсутствии переданного vel
	ball._net_snap_pos = Vector3(0.0, 7.5, 0.0)
	ball._net_snap_time = Time.get_ticks_msec() / 1000.0
	ball._on_ball_state_synced(0, Vector3(5.0, 7.5, 0.0), true, Vector3.ZERO)
	_check(ball._net_vel == Vector3.ZERO, "Tiny dt_s < 0.015 without explicit vel must not spike _net_vel")

	# Error-decay мяча при равномерном движении с пакетами раз в 1/30 с
	ball.global_position = Vector3(0.0, 7.5, 0.0)
	ball._net_pos_err = Vector3.ZERO
	ball._on_ball_state_synced(0, Vector3(0.0, 7.5, 0.0), true, Vector3(24.0, 0.0, 0.0))
	var bx: float = 0.0
	for tick in range(1, 61):
		bx += 24.0 * dt
		ball._physics_process(dt)
		if tick % 4 == 0:
			ball._on_ball_state_synced(0, Vector3(bx, 7.5, 0.0), true, Vector3(24.0, 0.0, 0.0))
	_check(absf(ball.global_position.x - bx) < 0.25, "Client ball must follow without EMA lag, err=%.4f" % absf(ball.global_position.x - bx))

	# Keepalive ~5 Гц при STATE_CARRIED на хосте
	nm.is_host = true
	nm._last_rx_ball_seq = 0
	nm._ball_sync_seq = 0
	var dummy_carrier := RemoteDroneProxyScript.new()
	dummy_carrier.name = "CarrierProxy"
	root.add_child(dummy_carrier)
	dummy_carrier.setup_proxy(2, "Carrier2", "blue")
	ball.pickup(dummy_carrier)
	ball._net_sync_timer = 0.0
	var count_cb := func(_cpid: int, _bpos: Vector3, _isfree: bool, _bvel: Vector3) -> void:
		stats["carried_cnt"] = int(stats["carried_cnt"]) + 1
	nm.ball_state_synced.connect(count_cb)
	for _i in range(120): # 1.0 с при 120 Гц
		ball._physics_process(dt)
	var carried_broadcasts: int = int(stats["carried_cnt"])
	_check(carried_broadcasts >= 4 and carried_broadcasts <= 6, "CARRIED keepalive must run at ~5 Hz, got %d" % carried_broadcasts)
	nm.ball_state_synced.disconnect(ball_cb)
	nm.ball_state_synced.disconnect(count_cb)
	dummy_carrier.queue_free()
	ball.queue_free()

	# 3. Бинарный батч DroneStateSync, буфер, дифференцированный тикрейт и отбрасывание устаревших пакетов
	dss.clear_all_drones()
	var buf := PackedByteArray()
	var batch_in := {
		2: {"timestamp": 1234, "pos": Vector3(1, 2, 3), "vel": Vector3(4, 5, 6), "rot": Quaternion.IDENTITY, "hp": 85.5, "energy": 42, "thr": 0.5, "is_armed": true, "is_dead": false, "has_ball": true, "is_frozen": false, "seq": 17},
		3: {"timestamp": 1235, "pos": Vector3(-7, 8, 9), "vel": Vector3(0, 1, 0), "rot": Quaternion.IDENTITY, "hp": 100.0, "energy": 99, "thr": 0.8, "is_armed": true, "is_dead": false, "has_ball": false, "is_frozen": true, "seq": 18}
	}
	buf = DroneStateSyncScript.pack_states_batch(batch_in, buf)
	var batch_out := DroneStateSyncScript.unpack_states_batch(buf)
	_check(batch_out.size() == 2, "Batch must unpack 2 drones")
	_check(int(batch_out[2]["seq"]) == 17 and bool(batch_out[2]["has_ball"]) == true, "Drone 2 seq and flags must roundtrip")
	_check(int(batch_out[3]["seq"]) == 18 and bool(batch_out[3]["is_frozen"]) == true, "Drone 3 seq and flags must roundtrip")
	var ptr_size: int = buf.size()
	var buf2 := DroneStateSyncScript.pack_states_batch(batch_in, buf)
	_check(buf2.size() == ptr_size, "Reused pack buffer size must stay constant")

	# Дифференцированный тикрейт
	nm.is_webrtc_session = false
	nm.is_host = true
	nm.peer_pings.clear()
	_check(is_equal_approx(dss.get_effective_sync_interval(nm), 1.0 / 60.0), "ENet must run at 60 Hz")
	nm.is_webrtc_session = true
	_check(is_equal_approx(dss.get_effective_sync_interval(nm), 1.0 / 30.0), "P2P WebRTC must run at 30 Hz")
	nm.peer_pings[2] = 150
	_check(is_equal_approx(dss.get_effective_sync_interval(nm), 1.0 / 20.0), "High ping > 120 ms must drop to 20 Hz")
	nm.peer_pings.clear()
	nm.is_webrtc_session = false

	# Отбрасывание устаревших пакетов по timestamp и seq
	var stale_proxy := RemoteDroneProxyScript.new()
	root.add_child(stale_proxy)
	stale_proxy.setup_proxy(55, "Stale55", "orange")
	dss.register_drone(55, stale_proxy)
	nm.is_host = true
	dss.rpc_client_state({"sender_id": 55, "timestamp": 5000, "seq": 10, "pos": Vector3(10, 0, 0), "rot": Quaternion.IDENTITY, "vel": Vector3.ZERO})
	_check(stale_proxy.target_pos == Vector3(10, 0, 0), "Fresh packet must update proxy")
	dss.rpc_client_state({"sender_id": 55, "timestamp": 4990, "seq": 11, "pos": Vector3(1, 0, 0), "rot": Quaternion.IDENTITY, "vel": Vector3.ZERO})
	_check(stale_proxy.target_pos == Vector3(10, 0, 0), "Older timestamp packet must be dropped")
	dss.rpc_client_state({"sender_id": 55, "timestamp": 5000, "seq": 9, "pos": Vector3(2, 0, 0), "rot": Quaternion.IDENTITY, "vel": Vector3.ZERO})
	_check(stale_proxy.target_pos == Vector3(10, 0, 0), "Older seq in same ms must be dropped")
	dss.rpc_client_state({"sender_id": 55, "pos": Vector3(33, 0, 0)})
	_check(stale_proxy.target_pos == Vector3(33, 0, 0), "Synthetic packet without ts/seq must still apply")
	stale_proxy.queue_free()
	dss.clear_all_drones()

	# 4. WebRTCTransport idle set_process(false) & OnlineDispatcherClient throttling
	var rtc := WebRTCTransportScript.new()
	root.add_child(rtc)
	await process_frame
	_check(not rtc.is_processing(), "Idle WebRTCTransport must have processing disabled")
	rtc._state = "done"
	rtc.set_process(true)
	rtc._process(0.01)
	_check(not rtc.is_processing(), "Done WebRTCTransport with empty queues must disable processing")
	rtc._owner_cid = "owner-1"
	rtc._on_local_ice("0", 0, "candidate:1 1 UDP 1 1.2.3.4 5000 typ srflx", 1)
	_check(rtc.is_processing(), "Pending outgoing ICE must re-enable processing")
	rtc.queue_free()

	var disp := OnlineDispatcherClientScript.new()
	root.add_child(disp)
	await process_frame
	nm.is_game_started = true
	disp._match_poll_acc = 0.0
	disp._process(1.0 / 120.0)
	_check(disp._match_poll_acc > 0.005, "Active match must accumulate throttle timer instead of polling every frame")
	disp.queue_free()

	nm.is_network_active = false
	nm.is_game_started = false

	print("✓ ALL P10 STAGE 4 NET LATENCY TESTS PASSED!")
	quit(0)

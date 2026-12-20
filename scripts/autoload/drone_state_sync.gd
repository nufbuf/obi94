extends Node

# ==============================================================================
# DroneStateSync: синхронизация состояния дронов по сети (ТЗ 4.2, Этап 8)
# - 30 Гц клиент -> хост, 20-30 Гц хост -> все
# - Поддержка как Dictionary, так и бинарного PackedByteArray (~36 байт)
# - Исправлено N3: читает current_hp, energy_current
# ==============================================================================

signal states_received(states: Dictionary)

var _tick_timer: float = 0.0
const SYNC_INTERVAL: float = 1.0 / 30.0 # 30 Гц (ТЗ 4.2)
const SYNC_INTERVAL_WEBRTC: float = 1.0 / 20.0 # 20 Гц в режиме WebRTC/TURN для экономии трафика
const SYNC_INTERVAL_ENET: float = 1.0 / 60.0
const SYNC_INTERVAL_WEBRTC_P2P: float = 1.0 / 30.0
const SYNC_INTERVAL_FALLBACK: float = 1.0 / 20.0
const SYNC_HIGH_PING_MS: int = 120
const PACKED_FRAME_BYTES: int = 42

var _local_drone_ref: Node = null
var _gl_ref: Node = null
var _nm_ref: Node = null
var _batch_pack_buf: PackedByteArray = PackedByteArray()
var _tx_seq: int = 0

func _gl() -> Node:
	if is_instance_valid(_gl_ref):
		return _gl_ref
	if is_inside_tree():
		_gl_ref = get_node_or_null("/root/GameLog")
	return _gl_ref

func _log_net(lvl: int, evt: String, data: Dictionary = {}) -> void:
	var gl: Node = _gl()
	if gl != null:
		gl.log_event(&"NET", lvl, evt, data)

func _log_net_bb(tag: String, msg: String) -> void:
	var gl: Node = _gl()
	if gl != null:
		gl.blackbox(&"NET", tag, msg)

# Registered drones in scene: peer_id -> Node (Drone or RemoteDroneProxy)
var registered_drones: Dictionary = {}

# Pending states cache in case packets arrive before proxy registration
var _pending_client_states: Dictionary = {}

# Периодические агрегаты диагностики 30 Гц (без спама в лог каждый тик)
var _stat_acc_sec: float = 0.0
var _stat_tx_packets: int = 0
var _stat_rx_packets: int = 0
var _stat_pending_hits: int = 0
var _stat_invalid_drones: int = 0
var _stat_gap_warns: int = 0
var _last_rx_ts_by_peer: Dictionary = {}
var _last_applied_ts_by_peer: Dictionary = {}
var _last_applied_seq_by_peer: Dictionary = {}

func _prune_invalid_drones() -> int:
	var stale_pids: Array = []
	for pid in registered_drones:
		if not is_instance_valid(registered_drones[pid]):
			stale_pids.append(pid)
	for pid in stale_pids:
		registered_drones.erase(pid)
		_pending_client_states.erase(pid)
		_last_rx_ts_by_peer.erase(pid)
		_last_applied_ts_by_peer.erase(pid)
		_last_applied_seq_by_peer.erase(pid)
	if _local_drone_ref != null and not is_instance_valid(_local_drone_ref):
		_local_drone_ref = null
	if not stale_pids.is_empty():
		_log_net_bb("sync_prune_invalid", "pruned=%d" % stale_pids.size())
	return stale_pids.size()

func register_drone(peer_id: int, drone_node: Node) -> void:
	_prune_invalid_drones()
	if not is_instance_valid(drone_node):
		return
	registered_drones[peer_id] = drone_node
	var had_pending: bool = _pending_client_states.has(peer_id)
	_log_net(1, "sync_register_drone", {"peer_id": peer_id, "had_pending": had_pending, "total": registered_drones.size()})
	if had_pending:
		var state = _pending_client_states[peer_id]
		_pending_client_states.erase(peer_id)
		if is_instance_valid(drone_node) and drone_node.has_method("apply_network_state"):
			drone_node.apply_network_state(state)

func unregister_drone(peer_id: int) -> void:
	var existed: bool = registered_drones.has(peer_id) or _pending_client_states.has(peer_id)
	registered_drones.erase(peer_id)
	_pending_client_states.erase(peer_id)
	_last_rx_ts_by_peer.erase(peer_id)
	_last_applied_ts_by_peer.erase(peer_id)
	_last_applied_seq_by_peer.erase(peer_id)
	if existed:
		_log_net(1, "sync_unregister_drone", {"peer_id": peer_id, "remaining": registered_drones.size()})

func clear_all_drones() -> void:
	var prev_count: int = registered_drones.size()
	registered_drones.clear()
	_pending_client_states.clear()
	_last_rx_ts_by_peer.clear()
	_last_applied_ts_by_peer.clear()
	_last_applied_seq_by_peer.clear()
	_local_drone_ref = null
	_tick_timer = 0.0
	_tx_seq = 0
	_stat_acc_sec = 0.0
	_stat_tx_packets = 0
	_stat_rx_packets = 0
	_stat_pending_hits = 0
	_stat_invalid_drones = 0
	_stat_gap_warns = 0
	if prev_count > 0:
		_log_net(1, "sync_clear_drones", {"cleared": prev_count})

func set_local_drone(drone: Node) -> void:
	_local_drone_ref = drone

func _get_network_manager() -> Node:
	if is_instance_valid(_nm_ref):
		return _nm_ref
	if is_inside_tree() and get_tree():
		_nm_ref = get_tree().root.get_node_or_null("NetworkManager")
	return _nm_ref

func get_effective_sync_interval(nm: Node) -> float:
	if not is_instance_valid(nm):
		return SYNC_INTERVAL_ENET
	var is_rtc: bool = ("is_webrtc_session" in nm) and bool(nm.is_webrtc_session)
	if is_rtc and nm.has_method("is_using_turn_relay") and nm.is_using_turn_relay():
		return SYNC_INTERVAL_FALLBACK
	if ("is_host" in nm) and nm.is_host:
		if ("peer_pings" in nm) and nm.peer_pings is Dictionary:
			for v in (nm.peer_pings as Dictionary).values():
				if int(v) > SYNC_HIGH_PING_MS:
					return SYNC_INTERVAL_FALLBACK
	else:
		if nm.has_method("get_peer_ping") and ("my_peer_id" in nm):
			if int(nm.get_peer_ping(int(nm.my_peer_id))) > SYNC_HIGH_PING_MS:
				return SYNC_INTERVAL_FALLBACK
	if is_rtc:
		return SYNC_INTERVAL_WEBRTC_P2P
	return SYNC_INTERVAL_ENET

func _get_mp() -> MultiplayerAPI:
	if is_inside_tree() and get_tree():
		return get_tree().get_multiplayer()
	return multiplayer

func _can_send_rpc(nm: Node, target_peer_id: int = -1) -> bool:
	if not is_instance_valid(nm) or not is_inside_tree():
		return false
	var mp: MultiplayerAPI = _get_mp()
	if mp == null or mp.multiplayer_peer == null:
		return false
	if mp.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return false
	var is_rtc: bool = ("is_webrtc_session" in nm) and bool(nm.is_webrtc_session)
	if nm.is_host:
		if mp.get_peers().is_empty():
			return false
		if is_rtc:
			return nm.has_method("has_active_webrtc_connection") and nm.has_active_webrtc_connection(target_peer_id)
	else:
		if is_rtc:
			return nm.has_method("has_active_webrtc_connection") and nm.has_active_webrtc_connection(1)
	return true

func _physics_process(delta: float) -> void:
	var nm = _get_network_manager()
	if not is_instance_valid(nm) or not ("is_network_active" in nm) or not nm.is_network_active or not ("is_game_started" in nm) or not nm.is_game_started:
		return
	if not ("is_host" in nm):
		return

	_stat_acc_sec += delta
	if _stat_acc_sec >= 5.0:
		_flush_sync_stats()

	var interval: float = get_effective_sync_interval(nm)
	_tick_timer += delta
	if _tick_timer < interval:
		return
	_tick_timer = fmod(_tick_timer, interval)

	if not _can_send_rpc(nm):
		return

	if nm.is_host:
		_host_sync_all()
	else:
		_client_send_state()

func _extract_local_state() -> Dictionary:
	if not is_instance_valid(_local_drone_ref):
		return {}

	var hp_val = 100.0
	if "current_hp" in _local_drone_ref:
		hp_val = _local_drone_ref.current_hp
	elif "health" in _local_drone_ref:
		hp_val = _local_drone_ref.health

	var energy_val = 0
	if "energy_current" in _local_drone_ref:
		energy_val = _local_drone_ref.energy_current
	elif "current_energy" in _local_drone_ref:
		energy_val = _local_drone_ref.current_energy

	var thr_val = 0.0
	if "norm_throttle" in _local_drone_ref:
		thr_val = _local_drone_ref.norm_throttle
	elif "current_throttle" in _local_drone_ref:
		thr_val = _local_drone_ref.current_throttle

	var armed = true
	if "is_armed" in _local_drone_ref:
		armed = _local_drone_ref.is_armed

	var dead = false
	if "is_dead" in _local_drone_ref:
		dead = _local_drone_ref.is_dead

	var holding_ball = false
	if "player_state" in _local_drone_ref and _local_drone_ref.player_state:
		holding_ball = _local_drone_ref.player_state.has_ball

	var frozen_val: bool = bool(_local_drone_ref.get("is_frozen")) if ("is_frozen" in _local_drone_ref) else false

	var st_val: Vector4 = Vector4.ZERO
	if "mod_hud" in _local_drone_ref and _local_drone_ref.mod_hud and "last_stick_input" in _local_drone_ref.mod_hud:
		st_val = _local_drone_ref.mod_hud.last_stick_input

	return {
		"timestamp": Time.get_ticks_msec(),
		"pos": _local_drone_ref.global_position,
		"rot": _local_drone_ref.global_transform.basis.get_rotation_quaternion(),
		"vel": _local_drone_ref.velocity if "velocity" in _local_drone_ref else Vector3.ZERO,
		"hp": hp_val,
		"energy": energy_val,
		"is_armed": armed,
		"is_dead": dead,
		"thr": thr_val,
		"has_ball": holding_ball,
		"is_frozen": frozen_val,
		"st": st_val,
		"seq": _tx_seq & 0xFF
	}

# Бинарная упаковка снимка (42 байта) по ТЗ 4.2 + Этап 4.3
static func _encode_drone_state_into(b: PackedByteArray, off: int, st: Dictionary) -> void:
	b.encode_u32(off, int(st.get("timestamp", 0)))
	var pos: Vector3 = st.get("pos", Vector3.ZERO)
	b.encode_float(off + 4, pos.x)
	b.encode_float(off + 8, pos.y)
	b.encode_float(off + 12, pos.z)
	var vel: Vector3 = st.get("vel", Vector3.ZERO)
	b.encode_float(off + 16, vel.x)
	b.encode_float(off + 20, vel.y)
	b.encode_float(off + 24, vel.z)
	var rot: Quaternion = st.get("rot", Quaternion.IDENTITY)
	b.encode_s16(off + 28, clampi(int(round(rot.x * 32767.0)), -32767, 32767))
	b.encode_s16(off + 30, clampi(int(round(rot.y * 32767.0)), -32767, 32767))
	b.encode_s16(off + 32, clampi(int(round(rot.z * 32767.0)), -32767, 32767))
	b.encode_s16(off + 34, clampi(int(round(rot.w * 32767.0)), -32767, 32767))
	b.encode_u16(off + 36, clampi(int(round(float(st.get("hp", 100.0)) * 10.0)), 0, 65535))
	b.encode_u8(off + 38, clampi(int(st.get("energy", 0)), 0, 255))
	b.encode_u8(off + 39, clampi(int(round(float(st.get("thr", 0.0)) * 255.0)), 0, 255))
	var flags: int = 0
	if st.get("is_armed", true): flags |= 1
	if st.get("is_dead", false): flags |= 2
	if st.get("has_ball", false): flags |= 4
	if st.get("is_frozen", false): flags |= 8
	b.encode_u8(off + 40, flags)
	b.encode_u8(off + 41, int(st.get("seq", 0)) & 0xFF)

static func pack_drone_state(st: Dictionary) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(PACKED_FRAME_BYTES)
	_encode_drone_state_into(b, 0, st)
	return b

static func _decode_drone_state_at(b: PackedByteArray, off: int) -> Dictionary:
	var rot := Quaternion(
		float(b.decode_s16(off + 28)) / 32767.0,
		float(b.decode_s16(off + 30)) / 32767.0,
		float(b.decode_s16(off + 32)) / 32767.0,
		float(b.decode_s16(off + 34)) / 32767.0
	).normalized()
	var flags: int = b.decode_u8(off + 40)
	return {
		"timestamp": b.decode_u32(off),
		"pos": Vector3(b.decode_float(off + 4), b.decode_float(off + 8), b.decode_float(off + 12)),
		"rot": rot,
		"vel": Vector3(b.decode_float(off + 16), b.decode_float(off + 20), b.decode_float(off + 24)),
		"hp": float(b.decode_u16(off + 36)) / 10.0,
		"energy": b.decode_u8(off + 38),
		"thr": float(b.decode_u8(off + 39)) / 255.0,
		"is_armed": (flags & 1) != 0,
		"is_dead": (flags & 2) != 0,
		"has_ball": (flags & 4) != 0,
		"is_frozen": (flags & 8) != 0,
		"seq": b.decode_u8(off + 41)
	}

static func unpack_drone_state(b: PackedByteArray) -> Dictionary:
	if b.size() < PACKED_FRAME_BYTES:
		return {}
	return _decode_drone_state_at(b, 0)

static func pack_states_batch(states: Dictionary, reuse_buf: PackedByteArray = PackedByteArray()) -> PackedByteArray:
	var pids := states.keys()
	var count: int = mini(pids.size(), 255)
	var entry_size: int = 4 + PACKED_FRAME_BYTES
	var need: int = 1 + count * entry_size
	if reuse_buf.size() != need:
		reuse_buf.resize(need)
	reuse_buf.encode_u8(0, count)
	for idx in range(count):
		var pid: int = int(pids[idx])
		var off: int = 1 + idx * entry_size
		reuse_buf.encode_s32(off, pid)
		_encode_drone_state_into(reuse_buf, off + 4, states[pids[idx]])
	return reuse_buf

static func unpack_states_batch(buf: PackedByteArray) -> Dictionary:
	var res: Dictionary = {}
	if buf.is_empty():
		return res
	var count: int = buf.decode_u8(0)
	var entry_size: int = 4 + PACKED_FRAME_BYTES
	if buf.size() < 1 + count * entry_size:
		return res
	for idx in range(count):
		var off: int = 1 + idx * entry_size
		var pid: int = buf.decode_s32(off)
		res[pid] = _decode_drone_state_at(buf, off + 4)
	return res

func build_host_states_snapshot() -> Dictionary:
	var nm = _get_network_manager()
	_prune_invalid_drones()
	var my_id: int = nm.my_peer_id if nm else 1
	var states: Dictionary = {}

	# 1. Собственный дрон хоста
	if is_instance_valid(_local_drone_ref):
		var local_st: Dictionary = _extract_local_state()
		if nm != null and nm.has_method("is_freeze_player_frozen") and nm.is_freeze_player_frozen(my_id):
			local_st["is_frozen"] = true
		states[my_id] = local_st

	# 2. Состояния всех остальных удалённых клиентов и хостовых ботов
	for pid in registered_drones:
		if pid == my_id:
			continue
		var d = registered_drones[pid]
		if not is_instance_valid(d):
			continue
		var hp_val = 100.0
		if "current_hp" in d: hp_val = d.current_hp
		elif "health" in d: hp_val = d.health

		var energy_val = 0
		if "energy_current" in d: energy_val = d.energy_current
		elif "current_energy" in d: energy_val = d.current_energy

		var is_d: bool = bool(d.get("is_dead")) if "is_dead" in d else (hp_val <= 0.0)
		var is_fr: bool = bool(d.get("is_frozen")) if ("is_frozen" in d) else false
		if nm != null and nm.has_method("is_freeze_player_frozen") and nm.is_freeze_player_frozen(pid):
			is_fr = true

		var use_net_target: bool = ("is_initialized" in d) and d.is_initialized
		var sync_pos: Vector3 = d.target_pos if (use_net_target and "target_pos" in d) else d.global_position
		var sync_rot: Quaternion = d.target_rot if (use_net_target and "target_rot" in d) else d.global_transform.basis.get_rotation_quaternion()

		states[pid] = {
			"timestamp": Time.get_ticks_msec(),
			"pos": sync_pos,
			"rot": sync_rot,
			"vel": d.target_vel if "target_vel" in d else (d.velocity if "velocity" in d else Vector3.ZERO),
			"hp": hp_val,
			"energy": energy_val,
			"is_armed": true,
			"is_dead": is_d,
			"is_frozen": is_fr,
			"thr": d.target_thr if "target_thr" in d else 0.0,
			"st": d.current_sticks if "current_sticks" in d else Vector4.ZERO,
			"seq": _tx_seq & 0xFF
		}
	return states


func _host_sync_all() -> void:
	var nm = _get_network_manager()
	if not _can_send_rpc(nm):
		return
	_tx_seq = (_tx_seq + 1) & 0xFF
	var my_id: int = nm.my_peer_id if nm else 1
	var states: Dictionary = build_host_states_snapshot()
	_batch_pack_buf = pack_states_batch(states, _batch_pack_buf)

	var is_rtc: bool = nm != null and ("is_webrtc_session" in nm) and bool(nm.is_webrtc_session)
	if is_rtc:
		var target_pids: Array = nm.get_connected_webrtc_peers() if nm.has_method("get_connected_webrtc_peers") else []
		if target_pids.is_empty():
			return
		_stat_tx_packets += 1
		if (_stat_tx_packets % 10) == 0:
			_log_net_bb("sync_tx_host", "drones=%d" % states.size())
		for pid_val in target_pids:
			rpc_id(int(pid_val), "rpc_sync_states_bin", _batch_pack_buf)
	else:
		_stat_tx_packets += 1
		if (_stat_tx_packets % 10) == 0:
			_log_net_bb("sync_tx_host", "drones=%d" % states.size())
		rpc("rpc_sync_states_bin", _batch_pack_buf)

	# Если локальный дрон хоста передаёт мяч — рассылаем прогресс передачи
	if is_instance_valid(_local_drone_ref):
		var p_state = _local_drone_ref.player_state if "player_state" in _local_drone_ref else null
		if p_state and p_state.has_ball and p_state.pass_progress > 0.0:
			var nm2 = _get_network_manager()
			if nm2:
				nm2.broadcast_pass_progress(my_id, 0, p_state.pass_progress)


func _client_send_state() -> void:
	var nm = _get_network_manager()
	if not _can_send_rpc(nm, 1):
		return
	if not is_instance_valid(_local_drone_ref):
		return
	_tx_seq = (_tx_seq + 1) & 0xFF
	var state = _extract_local_state()
	_stat_tx_packets += 1
	if (_stat_tx_packets % 10) == 0:
		_log_net_bb( "sync_tx_cli", "pos=%s" % str(state.get("pos", Vector3.ZERO)))
	rpc_id(1, "rpc_client_state_bin", pack_drone_state(state))

@rpc("any_peer", "unreliable")
func rpc_client_state_bin(raw: PackedByteArray) -> void:
	var state := unpack_drone_state(raw)
	if state.is_empty():
		return
	_apply_client_state(multiplayer.get_remote_sender_id(), state)

@rpc("any_peer", "unreliable_ordered")
func rpc_client_state(state: Dictionary) -> void:
	var sender_id = multiplayer.get_remote_sender_id()
	if sender_id == 0 and state.has("sender_id"):
		sender_id = int(state["sender_id"])
	_apply_client_state(sender_id, state)

func _is_stale_packet(peer_id: int, state: Dictionary) -> bool:
	var ts: int = int(state.get("timestamp", 0))
	var has_seq: bool = state.has("seq")
	var seq: int = int(state.get("seq", 0)) & 0xFF
	if ts <= 0 and not has_seq:
		return false
	if ts > 0:
		var last_ts: int = int(_last_applied_ts_by_peer.get(peer_id, 0))
		if last_ts > 0 and ts < last_ts and (last_ts - ts) < 60000:
			return true
		if last_ts > 0 and ts == last_ts and has_seq and _last_applied_seq_by_peer.has(peer_id):
			var last_seq: int = int(_last_applied_seq_by_peer[peer_id])
			var diff: int = (seq - last_seq) & 0xFF
			if diff == 0 or diff >= 128:
				return true
		_last_applied_ts_by_peer[peer_id] = ts
	if has_seq:
		if ts <= 0 and _last_applied_seq_by_peer.has(peer_id):
			var last_seq2: int = int(_last_applied_seq_by_peer[peer_id])
			var diff2: int = (seq - last_seq2) & 0xFF
			if diff2 == 0 or diff2 >= 128:
				return true
		_last_applied_seq_by_peer[peer_id] = seq
	return false

func _apply_or_cache_drone_state(pid: int, state: Variant) -> void:
	if registered_drones.has(pid):
		var d = registered_drones[pid]
		if not is_instance_valid(d):
			registered_drones.erase(pid)
			_last_rx_ts_by_peer.erase(pid)
			_stat_pending_hits += 1
			_pending_client_states[pid] = state
		elif d.has_method("apply_network_state"):
			d.apply_network_state(state)
		else:
			_stat_invalid_drones += 1
	else:
		_stat_pending_hits += 1
		_pending_client_states[pid] = state

func _apply_client_state(sender_id: int, state: Dictionary) -> void:
	var nm = _get_network_manager()
	if not nm or not nm.is_host:
		return
	if _is_stale_packet(sender_id, state):
		return
	_stat_rx_packets += 1
	_track_rx_gap(sender_id, int(state.get("timestamp", 0)))
	_apply_or_cache_drone_state(sender_id, state)

@rpc("authority", "unreliable")
func rpc_sync_states_bin(buf: PackedByteArray) -> void:
	var states := unpack_states_batch(buf)
	if not states.is_empty():
		_apply_states_dict(states)

@rpc("authority", "unreliable_ordered")
func rpc_sync_states(states: Dictionary) -> void:
	_apply_states_dict(states)

func _apply_states_dict(states: Dictionary) -> void:
	emit_signal("states_received", states)
	var nm = _get_network_manager()
	var my_id = nm.my_peer_id if nm else 1
	_stat_rx_packets += 1
	for pid_val in states:
		var pid = int(pid_val)
		if pid == my_id:
			continue # Local prediction keeps own drone responsive
		var st: Variant = states[pid_val]
		if st is Dictionary:
			var st_dict: Dictionary = st
			if _is_stale_packet(pid, st_dict):
				continue
			_track_rx_gap(pid, int(st_dict.get("timestamp", 0)))
		_apply_or_cache_drone_state(pid, st)


func _track_rx_gap(peer_id: int, ts_msec: int) -> void:
	if ts_msec <= 0:
		return
	var prev_ts: int = int(_last_rx_ts_by_peer.get(peer_id, 0))
	_last_rx_ts_by_peer[peer_id] = ts_msec
	if prev_ts > 0 and (ts_msec - prev_ts) > 250:
		_stat_gap_warns += 1
		_log_net_bb( "sync_gap", "pid=%d gap_ms=%d" % [peer_id, ts_msec - prev_ts])


func _flush_sync_stats() -> void:
	_stat_acc_sec = 0.0
	if _stat_pending_hits > 0 or _stat_invalid_drones > 0 or _stat_gap_warns > 0:
		_log_net(2, "sync_stats_anomaly", {
			"tx": _stat_tx_packets,
			"rx": _stat_rx_packets,
			"pending": _stat_pending_hits,
			"invalid": _stat_invalid_drones,
			"gaps": _stat_gap_warns,
		})
	elif (_gl() != null and _gl().is_active(&"NET", 0)) and (_stat_tx_packets > 0 or _stat_rx_packets > 0):
		_log_net(0, "sync_stats_5s", {
			"tx": _stat_tx_packets,
			"rx": _stat_rx_packets,
			"drones": registered_drones.size(),
		})
	_stat_tx_packets = 0
	_stat_rx_packets = 0
	_stat_pending_hits = 0
	_stat_invalid_drones = 0
	_stat_gap_warns = 0

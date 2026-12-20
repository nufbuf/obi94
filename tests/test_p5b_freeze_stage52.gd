extends SceneTree

# ==============================================================================
# test_p5b_freeze_stage52.gd: Проверка Этапа 5.2 П5б
# 1) Вертикальный порядок карточек «Быстрого поиска» (Дуэль -> Футбол -> Заморозка)
# 2) Непустой список карт в сетевом лобби «Заморозки» и «Свободного полёта»
# 3) Доступность выбора карты в одиночном «Свободном полёте» (FreeFlightSetupScreen + MainMenu)
# 4) Корректное размещение плашки Escape внутри правого края экрана
# ==============================================================================

const GameRulesScript := preload("res://autoload/game_rules.gd")
const CustomMapIOScript := preload("res://scripts/maps/custom_map_io.gd")
const NetConnectDialogScript := preload("res://scripts/ui/net_connect_dialog.gd")
const LobbyScreenScript := preload("res://scripts/ui/lobby_screen.gd")
const FreeFlightSetupScreenScript := preload("res://ui/free_flight_setup_screen.gd")
const MainMenuScript := preload("res://scripts/ui/main_menu.gd")
const DroneScene := preload("res://scenes/player_drone.tscn")
const PlayerInfoScript := preload("res://scripts/resources/player_info.gd")

var _cleanup_nodes: Array[Node] = []
var _prev_play_mode: int = 0
var _prev_game_mode: int = 0
var _prev_is_solo: bool = false


func _save_globals() -> void:
	_prev_play_mode = int(GameRulesScript.play_mode)
	_prev_game_mode = int(GameRulesScript.current_mode)
	var ss: Node = root.get_node_or_null("SettingsService")
	if ss != null and "is_solo_mode" in ss:
		_prev_is_solo = bool(ss.is_solo_mode)


func _restore_globals() -> void:
	GameRulesScript.play_mode = _prev_play_mode as GameRulesScript.PlayMode
	GameRulesScript.current_mode = _prev_game_mode as GameRulesScript.GameMode
	GameRulesScript.current_phase = GameRulesScript.MatchPhase.LOBBY
	CustomMapIOScript.pending_mode = ""
	CustomMapIOScript.pending_path = ""
	CustomMapIOScript.pending_simple_flight = false
	var nm: Node = root.get_node_or_null("NetworkManager")
	if nm != null and nm.has_method("disconnect_from_game"):
		nm.disconnect_from_game()
	var ss: Node = root.get_node_or_null("SettingsService")
	if ss != null and "is_solo_mode" in ss:
		ss.is_solo_mode = _prev_is_solo


func _cleanup() -> void:
	for n in _cleanup_nodes:
		if n != null and is_instance_valid(n):
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()
	_cleanup_nodes.clear()


func _fail(msg: String) -> void:
	printerr("❌ FAIL: " + msg)
	_cleanup()
	_restore_globals()
	quit(1)


func _assert(cond: bool, msg: String) -> bool:
	if not cond:
		_fail(msg)
		return false
	return true


func _make_player(pid: int, p_name: String, team: String, is_bot_p: bool = false) -> Resource:
	var p := PlayerInfoScript.new()
	p.peer_id = pid
	p.player_name = p_name
	p.team = team
	p.is_ready = true
	p.is_bot = is_bot_p
	p.class_id = "hybrid"
	return p


func _initialize() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	_save_globals()
	await process_frame
	print("\n" + "=".repeat(64))
	print("   TESTING P5B STAGE 5.2: QUICK SEARCH, MAPS & ESCAPE HINT")
	print("=".repeat(64))

	var nm: Node = root.get_node_or_null("NetworkManager")
	if not _assert(nm != null, "NetworkManager autoload must exist"):
		return

	# --------------------------------------------------------------------------
	# 1. Вертикальный «Быстрый поиск» в NetConnectDialog
	# --------------------------------------------------------------------------
	var dlg: Control = NetConnectDialogScript.new()
	root.add_child(dlg)
	_cleanup_nodes.append(dlg)
	await process_frame
	await process_frame

	var duel_btn: Control = dlg._btn_duel_mode
	var fb_btn: Control = dlg._btn_football_mode
	var fr_btn: Control = dlg._btn_freeze_mode
	var cta_btn: Control = dlg._btn_quick_match_cta
	if not _assert(duel_btn != null and fb_btn != null and fr_btn != null and cta_btn != null, "Quick search mode cards and CTA must exist"):
		return
	var p_duel := duel_btn.get_parent()
	var p_fb := fb_btn.get_parent()
	var p_fr := fr_btn.get_parent()
	if not _assert(p_duel == p_fb and p_fb == p_fr and (p_duel is VBoxContainer), "All 3 mode cards must share one VBoxContainer"):
		return
	if not _assert(duel_btn.global_position.y < fb_btn.global_position.y and fb_btn.global_position.y < fr_btn.global_position.y, "Mode cards must be stacked vertically: Duel < Football < Freeze"):
		return
	for mb in [duel_btn, fb_btn, fr_btn]:
		if not _assert(mb.size.x >= 240.0 and mb.custom_minimum_size.x >= 240.0 and mb.size.y >= 118.0 and mb.custom_minimum_size.y >= 118.0, "Each mode card must be large (>=240x118): %s size=%s min=%s" % [mb.name, str(mb.size), str(mb.custom_minimum_size)]):
			return
		if not _assert(mb.auto_fit_icon and mb._icon_holder != null and mb._icon_holder.size.y >= mb.size.y * 0.55 and mb._icon_holder.size.x >= 110.0, "Mode card icon holder must auto-fit cell size: %s holder=%s card=%s" % [mb.name, str(mb._icon_holder.size), str(mb.size)]):
			return
	if not _assert(cta_btn.global_position.y > fr_btn.global_position.y + fr_btn.size.y - 1.0, "CTA button must sit strictly below Freeze mode card"):
		return
	print("✓ Test 1 PASS: Quick Search cards stacked vertically with cell-fitted icons & CTA below")

	# --------------------------------------------------------------------------
	# 2. Список карт в сетевом лобби (FreezeTag & FreeFlight)
	# --------------------------------------------------------------------------
	nm.is_host = false
	nm.is_network_active = true
	nm.my_peer_id = 1
	nm.players = {1: _make_player(1, "HostPilot", "blue", false)}
	nm.current_map_path = ""
	nm.current_map_name = "Стандартная арена"

	var lobby: Control = LobbyScreenScript.new()
	root.add_child(lobby)
	_cleanup_nodes.append(lobby)
	await process_frame

	nm.is_host = true
	GameRulesScript.play_mode = GameRulesScript.PlayMode.FREEZE_TAG
	GameRulesScript.current_mode = GameRulesScript.GameMode.MODE_4V4
	lobby.update_lobby_view()
	await process_frame

	var opt_map := lobby.find_child("OptLobbyMap", true, false) as OptionButton
	if not _assert(opt_map != null, "OptLobbyMap must exist in LobbyScreen"):
		return
	if not _assert(opt_map.item_count >= 1, "FreezeTag lobby map list must not be empty"):
		return
	if not _assert(lobby._map_paths.size() == opt_map.item_count, "Lobby _map_paths size must match OptLobbyMap.item_count"):
		return
	if not _assert(not opt_map.disabled, "OptLobbyMap must be enabled for host in FreezeTag"):
		return

	GameRulesScript.play_mode = GameRulesScript.PlayMode.FREE_FLIGHT
	lobby.update_lobby_view()
	await process_frame

	if not _assert(opt_map.item_count >= 1 and not opt_map.disabled, "FreeFlight lobby map list must not be empty and enabled for host"):
		return
	var pick_idx: int = -1
	var selectable_indices: Array[int] = []
	for i in range(lobby._map_paths.size()):
		if str(lobby._map_paths[i]) != "__SEP__":
			selectable_indices.append(i)
	if not _assert(not selectable_indices.is_empty(), "FreeFlight lobby must have at least one selectable map entry"):
		return
	pick_idx = selectable_indices[selectable_indices.size() - 1]
	nm.current_map_path = "__DUMMY_FORCE_CHANGE__"
	opt_map.select(pick_idx)
	lobby._on_lobby_map_selected(pick_idx)
	var expected_path: String = GameRulesScript.MAP_PATH if str(lobby._map_paths[pick_idx]) == "" else str(lobby._map_paths[pick_idx])
	if not _assert(nm.current_map_path == expected_path, "Selecting FreeFlight lobby map must update NetworkManager.current_map_path (got %s expected %s)" % [nm.current_map_path, expected_path]):
		return
	print("✓ Test 2 PASS: Network lobby map list populated for FreezeTag & FreeFlight")

	# --------------------------------------------------------------------------
	# 3. Выбор карты в одиночном «Свободном полёте» (FreeFlightSetupScreen + MainMenu)
	# --------------------------------------------------------------------------
	var ff_screen: Control = FreeFlightSetupScreenScript.new()
	ff_screen.visible = false
	root.add_child(ff_screen)
	_cleanup_nodes.append(ff_screen)
	await process_frame
	ff_screen.visible = true
	await process_frame

	if not _assert(ff_screen._opt_map != null and ff_screen._opt_map.item_count >= 1, "FreeFlightSetupScreen _opt_map must be populated"):
		return
	if not _assert(ff_screen._map_paths.size() == ff_screen._opt_map.item_count, "FreeFlightSetupScreen _map_paths must match _opt_map.item_count"):
		return
	var emitted_state := {"called": false, "path": "__UNSET__"}
	ff_screen.start_requested.connect(func(mp: String) -> void:
		emitted_state["called"] = true
		emitted_state["path"] = mp
	)
	if not _assert(ff_screen._btn_start != null, "FreeFlightSetupScreen start button must exist"):
		return
	ff_screen._btn_start.emit_signal("pressed")
	if not _assert(bool(emitted_state["called"]), "Pressing start in FreeFlightSetupScreen must emit start_requested"):
		return

	var mm: Control = MainMenuScript.new()
	root.add_child(mm)
	_cleanup_nodes.append(mm)
	await process_frame
	mm._pending_flow = "solo"
	mm._on_play_mode_selected(GameRulesScript.PlayMode.FREE_FLIGHT)
	if not _assert(mm._free_flight_setup != null and mm._free_flight_setup.visible, "MainMenu solo FREE_FLIGHT must open FreeFlightSetupScreen instead of instant load"):
		return
	print("✓ Test 3 PASS: Solo FreeFlight map selection screen opens and emits start_requested")

	# --------------------------------------------------------------------------
	# 4. Плашка Escape справа сверху (drone.gd)
	# --------------------------------------------------------------------------
	var host := Node3D.new()
	root.add_child(host)
	_cleanup_nodes.append(host)

	var drone := DroneScene.instantiate()
	drone.set("simple_flight_hud", true)
	drone.set("simple_flight_exit_hint", "[F] / Esc — вернуться в редактор")
	host.add_child(drone)
	await process_frame
	await process_frame

	var hud := drone.get_node_or_null("HUD")
	if not _assert(hud != null, "PlayerDrone HUD must exist"):
		return
	var esc_panel := hud.get_node_or_null("SimpleFlightExitHint") as Control
	if not _assert(esc_panel != null and esc_panel.visible, "SimpleFlightExitHint panel must be visible"):
		return
	if not _assert(esc_panel.offset_right <= -8.0, "SimpleFlightExitHint offset_right must be <= -8.0 (got %.2f)" % esc_panel.offset_right):
		return
	if not _assert(esc_panel.offset_left < esc_panel.offset_right, "SimpleFlightExitHint offset_left must be < offset_right"):
		return
	var view_w: float = root.get_visible_rect().size.x
	if not _assert(esc_panel.position.x + esc_panel.size.x <= view_w + 0.5, "SimpleFlightExitHint must stay inside right viewport edge (right=%.2f > view_w=%.2f)" % [esc_panel.position.x + esc_panel.size.x, view_w]):
		return
	print("✓ Test 4 PASS: SimpleFlightExitHint fits inside top-right screen bounds")

	# --------------------------------------------------------------------------
	# 5. Правило: в сетевой игре «Свободный полёт» не может быть «Серьёзной игрой»
	# --------------------------------------------------------------------------
	if not _assert(not GameRulesScript.is_serious_allowed_for_mode(GameRulesScript.PlayMode.FREE_FLIGHT), "GameRules must forbid serious match for FREE_FLIGHT"):
		return
	for allowed_pm in [GameRulesScript.PlayMode.FOOTBALL, GameRulesScript.PlayMode.DUEL, GameRulesScript.PlayMode.FREEZE_TAG]:
		if not _assert(GameRulesScript.is_serious_allowed_for_mode(allowed_pm), "GameRules must allow serious match for mode %d" % int(allowed_pm)):
			return

	dlg._select_qm_mode(3)
	dlg._set_qm_serious(true)
	if not _assert(dlg._selected_qm_serious, "Football mode must allow selecting Serious match"):
		return
	dlg._opt_create_public_serious.select(1)
	dlg._opt_create_private_serious.select(1)
	dlg._opt_create_lan_serious.select(1)

	dlg._select_qm_mode(4)
	if not _assert(not dlg._selected_qm_serious and dlg._btn_qm_serious.disabled, "Selecting FREE_FLIGHT must reset & disable Serious quick match toggle"):
		return
	dlg._set_qm_serious(true)
	if not _assert(not dlg._selected_qm_serious, "Calling _set_qm_serious(true) in FREE_FLIGHT must keep it false"):
		return
	for opt_s in [dlg._opt_create_public_serious, dlg._opt_create_private_serious, dlg._opt_create_lan_serious]:
		if not _assert(opt_s.disabled and opt_s.selected == 0, "Serious OptionButton must reset to 0 and disable in FREE_FLIGHT"):
			return

	GameRulesScript.play_mode = GameRulesScript.PlayMode.FREE_FLIGHT
	nm.is_host = true
	nm.is_serious_match = true
	nm.set_lobby_serious_match(true)
	if not _assert(not nm.is_serious_match, "set_lobby_serious_match(true) in FREE_FLIGHT must force is_serious_match=false"):
		return
	nm.rpc_sync_lobby({}, "", int(GameRulesScript.GameMode.MODE_4V4), int(GameRulesScript.PlayMode.FREE_FLIGHT), "", 1)
	if not _assert(not nm.is_serious_match, "rpc_sync_lobby with FREE_FLIGHT must never set is_serious_match=true"):
		return
	nm.rpc_start_game({1: 0}, "", int(GameRulesScript.GameMode.MODE_4V4), "", int(GameRulesScript.PlayMode.FREE_FLIGHT), 0.0, 1)
	if not _assert(not nm.is_serious_match, "rpc_start_game with FREE_FLIGHT must never set is_serious_match=true"):
		return
	if not _assert(not nm.is_room_serious({"play_mode": int(GameRulesScript.PlayMode.FREE_FLIGHT), "mode_key": "free_flight:serious", "is_serious": true}), "is_room_serious must return false for FREE_FLIGHT"):
		return

	lobby.update_lobby_view()
	if not _assert(lobby._opt_match_type.disabled and lobby._opt_match_type.selected == 0, "Lobby match type OptionButton must be locked to Casual (0) in FREE_FLIGHT"):
		return
	lobby._on_match_type_selected(1)
	if not _assert(not nm.is_serious_match and lobby._opt_match_type.selected == 0, "Trying to pick Serious in FREE_FLIGHT lobby must stay blocked"):
		return
	print("✓ Test 5 PASS: Network FREE_FLIGHT serious match prohibition enforced across rules, network and UI")

	_cleanup()
	_restore_globals()
	print("OK: test_p5b_freeze_stage52 passed")
	quit(0)

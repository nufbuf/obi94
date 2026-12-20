extends SceneTree

# ==============================================================================
# test_stage6_network_ui_redesign.gd: Проверка Этапа 6 — Редизайн интерфейса
# сетевой игры (NetConnectDialog и LobbyScreen в стиле Acid Volt).
# ==============================================================================

const ConnectDialogScript := preload("res://scripts/ui/net_connect_dialog.gd")
const LobbyScreenScript := preload("res://scripts/ui/lobby_screen.gd")
const NetworkManagerScript := preload("res://scripts/autoload/network_manager.gd")
const PlayerInfoScript := preload("res://scripts/resources/player_info.gd")
const GameRulesScript := preload("res://autoload/game_rules.gd")
const AvatarServiceScript := preload("res://scripts/core/avatar_service.gd")

class TestNetworkManager extends NetworkManagerScript:
	func _ready() -> void:
		pass

var _cleanup_nodes: Array[Node] = []


func _fail(msg: String) -> void:
	printerr("❌ FAIL: " + msg)
	for n in _cleanup_nodes:
		if n != null and is_instance_valid(n):
			n.free()
	_cleanup_nodes.clear()
	quit(1)


func _make_player(pid: int, p_name: String, team: String, ready: bool, is_bot: bool, is_host_p: bool = false) -> Resource:
	var p: Resource = PlayerInfoScript.new()
	p.peer_id = pid
	p.player_name = p_name
	p.team = team
	p.is_ready = ready
	p.is_bot = is_bot
	p.is_host = is_host_p
	return p


func _find_rounded_stylebox_node(node: Node) -> String:
	if node is Control:
		var ctrl := node as Control
		# Виджет аватарки из AvatarService (Этап 4) использует свой StyleBoxFlat — его не трогаем
		if ctrl.get_node_or_null("AvatarTex") == null:
			for sb_name in ["panel", "normal", "hover", "pressed"]:
				if ctrl.has_theme_stylebox_override(sb_name):
					var sb: StyleBox = ctrl.get_theme_stylebox(sb_name)
					if sb is StyleBoxFlat:
						var sf := sb as StyleBoxFlat
						if sf.corner_radius_top_left > 0 or sf.corner_radius_top_right > 0 or sf.corner_radius_bottom_left > 0 or sf.corner_radius_bottom_right > 0:
							return "%s (%s)" % [ctrl.name, sb_name]
	for ch in node.get_children():
		var hit: String = _find_rounded_stylebox_node(ch)
		if not hit.is_empty():
			return hit
	return ""


func _find_button_with_text(node: Node, target_text: String) -> Button:
	if node is Button and (node as Button).text == target_text:
		return node as Button
	for ch in node.get_children():
		var found := _find_button_with_text(ch, target_text)
		if found != null:
			return found
	return null


func _initialize() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	await process_frame
	print("\n" + "=".repeat(56))
	print("   TESTING STAGE 6: NETWORK UI REDESIGN (ACID VOLT)")
	print("=".repeat(56))

	var nm: Node = root.get_node_or_null("NetworkManager")
	if nm == null:
		nm = TestNetworkManager.new()
		nm.name = "NetworkManager"
		root.add_child(nm)
		_cleanup_nodes.append(nm)

	# --------------------------------------------------------------------------
	# 1. Тест NetConnectDialog: композиция, вкладки, быстрый поиск, карточки, LAN
	# --------------------------------------------------------------------------
	var dlg: Control = ConnectDialogScript.new()
	root.add_child(dlg)
	_cleanup_nodes.append(dlg)
	await process_frame

	if dlg.name_input == null or dlg.ip_input == null or dlg.lbl_detected_ips == null:
		_fail("NetConnectDialog missing core input/status fields")
		return
	if dlg._code_input == null or dlg._opt_create_public_mode == null or dlg._opt_create_public_serious == null:
		_fail("NetConnectDialog missing public/private room creation controls")
		return
	if dlg._opt_create_private_mode == null or dlg._opt_create_private_serious == null or dlg._opt_create_lan_serious == null:
		_fail("NetConnectDialog missing mode/serious OptionButtons")
		return
	if dlg.btn_host == null or dlg.btn_join == null or dlg._btn_create_private == null or dlg._btn_join_code == null:
		_fail("NetConnectDialog missing action buttons")
		return
	if dlg._header_avatar_widget == null:
		_fail("NetConnectDialog missing header avatar widget")
		return

	# Переключение вкладок 0, 1, 2
	for tab_i in [0, 1, 2, 0]:
		dlg._switch_tab(tab_i)
		if dlg._current_tab != tab_i or not dlg._tab_containers[tab_i].visible:
			_fail("NetConnectDialog failed to switch to tab %d" % tab_i)
			return

	# Быстрый поиск: выбор режима и синхронизация с выпадающими списками
	dlg._select_qm_mode(2)
	if dlg._opt_create_public_mode.selected != 2 or dlg._opt_create_private_mode.selected != 2:
		_fail("Selecting quick-match mode must sync public/private mode selectors")
		return
	dlg._set_qm_serious(true)
	if not dlg._selected_qm_serious or not ("Лив" in dlg._lbl_qm_type_hint.text):
		_fail("Quick-match serious toggle did not update state/hint")
		return

	# Отрисовка комнат: обычная, серьёзная и полная комната
	var room_casual := {
		"code": "OBI-101",
		"room_name": "Тренировка 4х4",
		"host_name": "PilotA",
		"mode_key": "football_4v4",
		"mode_title": "4 на 4 (Футбол)",
		"is_serious": false,
		"play_mode": 0,
		"game_mode": 2,
		"map_name": "Стандартная арена",
		"players": 4,
		"max_players": 8,
		"is_lan": false,
		"transport": "webrtc",
		"ping_ms": 38,
	}
	var room_full_serious := {
		"code": "OBI-202",
		"room_name": "Дуэль Про",
		"host_name": "AceHost",
		"mode_key": "duel_1v1:serious",
		"mode_title": "1 на 1 (Дуэль)",
		"is_serious": true,
		"play_mode": 1,
		"game_mode": 0,
		"map_name": "Арена Дуэль",
		"players": 2,
		"max_players": 2,
		"is_lan": false,
		"transport": "enet",
		"ping_ms": 55,
	}
	dlg._on_rooms_updated([room_casual, room_full_serious])
	if dlg._rooms_vbox.get_child_count() != 2:
		_fail("Expected 2 room cards, got %d" % dlg._rooms_vbox.get_child_count())
		return
	if not ("(2)" in dlg._tab_buttons[0].text):
		_fail("Rooms tab title must show room count (got %s)" % dlg._tab_buttons[0].text)
		return
	var first_card_id: int = dlg._rooms_vbox.get_child(0).get_instance_id()
	dlg._on_rooms_updated([room_casual.duplicate(), room_full_serious.duplicate()])
	if dlg._rooms_vbox.get_child(0).get_instance_id() != first_card_id:
		_fail("Room browser rebuilt cards when fingerprint did not change")
		return
	var full_btn := _find_button_with_text(dlg._rooms_vbox.get_child(1), "ПОЛНАЯ")
	if full_btn == null or not full_btn.disabled:
		_fail("Full room card must show disabled button 'ПОЛНАЯ'")
		return

	# Проверка cooldown обновления, копирования IP и гайда Radmin VPN
	dlg._on_manual_refresh_rooms_pressed()
	if not dlg._btn_refresh_rooms.disabled or dlg._refresh_cooldown_timer <= 1.0:
		_fail("Manual refresh must trigger cooldown")
		return
	dlg._process(1.6)
	if dlg._btn_refresh_rooms.disabled:
		_fail("Manual refresh must re-enable after cooldown")
		return

	dlg._on_copy_my_ip_pressed()
	if not ("Скопировано" in dlg.btn_copy_my_ip.text):
		_fail("Copy IP button must show copy feedback")
		return
	dlg._process(1.7)
	if dlg.btn_copy_my_ip.text != "Скопировать мой IP":
		_fail("Copy IP button must restore label after feedback timer")
		return

	# Проверка переключения инструкции Radmin VPN
	var guide_btn := _find_button_with_text(dlg, "Инструкция по игре через Radmin VPN  ▼")
	if guide_btn == null or dlg._radmin_guide_panel.visible:
		_fail("Radmin VPN guide button missing or panel should start collapsed")
		return
	guide_btn.pressed.emit()
	if not dlg._radmin_guide_panel.visible:
		_fail("Radmin VPN guide panel must expand on click")
		return

	var rounded_dlg := _find_rounded_stylebox_node(dlg)
	if not rounded_dlg.is_empty():
		_fail("Found rounded StyleBoxFlat in NetConnectDialog: %s" % rounded_dlg)
		return

	print("✅ Test 1 PASS: NetConnectDialog Acid Volt layout, tabs, room cards & interactions")

	# --------------------------------------------------------------------------
	# 2. Тест LobbyScreen: Футбол, Дуэль, Хост/Клиент, Код/IP, Пинг, Аватарки, Чат
	# --------------------------------------------------------------------------
	nm.is_host = true
	nm.is_network_active = true
	nm.is_game_started = false
	nm.my_peer_id = 1
	nm.my_player_name = "HostPilot"
	nm.current_room_code = "OBI-777"
	nm.current_room_is_public = true
	nm.current_room_title = "Арена Лига"
	nm.is_serious_match = false
	nm.peer_pings = {1: 0, 2: 44}
	nm.players = {
		1: _make_player(1, "HostPilot", "blue", true, false, true),
		2: _make_player(2, "GuestPilot", "orange", true, false, false),
		9001: _make_player(9001, "Бот 1", "blue", true, true, false),
	}
	GameRulesScript.play_mode = GameRulesScript.PlayMode.FOOTBALL
	GameRulesScript.current_mode = GameRulesScript.GameMode.MODE_2V2

	var lobby: Control = LobbyScreenScript.new()
	root.add_child(lobby)
	_cleanup_nodes.append(lobby)
	lobby.visible = true
	await process_frame
	lobby.update_lobby_view()

	var required_nodes: Array[String] = [
		"OptLobbyMode", "OptLobbyMatchType", "OptLobbyMap",
		"SpinDuelDuration", "ChkDuelInfinite", "ChkDuelExplodeOnTouch",
		"SpinDuelRespawnDelay", "DuelFatigueRow", "SpinDuelFatigueMaxPct",
		"SpinDuelFatigueRampSec", "HitboxPreviewWidget", "LblLobbyMapSecurity",
		"BtnLobbyStartGame"
	]
	for node_name in required_nodes:
		if lobby.find_child(node_name, true, false) == null:
			_fail("LobbyScreen missing required named node: %s" % node_name)
			return

	if not lobby._code_pill_panel.visible or not ("OBI-777" in lobby.lbl_room_code.text):
		_fail("LobbyScreen must display room code pill for online room")
		return
	if not lobby.btn_start_game.visible or lobby.btn_start_game.disabled:
		_fail("Host start button must be visible and enabled when all players are ready")
		return
	if not lobby.chk_bots.visible or lobby.chk_bots.disabled:
		_fail("Casual Football host must have enabled Bots checkbox")
		return

	# Отклик копирования кода комнаты
	lobby._on_copy_room_code_pressed()
	if not ("СКОПИРОВАНО" in lobby.btn_copy_code.text):
		_fail("Lobby copy room code must show feedback text")
		return
	lobby._process(1.7)
	if lobby.btn_copy_code.text != "КОПИРОВАТЬ":
		_fail("Lobby copy room code must restore text after feedback timeout")
		return

	# Проверка LAN режима (без кода комнаты -> IP пилл видим)
	nm.current_room_code = ""
	lobby.update_lobby_view()
	if lobby._code_pill_panel.visible or not lobby._ip_pill_panel.visible:
		_fail("LAN host lobby must hide code pill and show IP pill")
		return
	lobby._on_copy_ip_pressed()
	if not ("СКОПИРОВАНО" in lobby._btn_copy_ip.text):
		_fail("Lobby copy IP must show feedback text")
		return
	lobby._process(1.7)
	if lobby._btn_copy_ip.text != "КОПИРОВАТЬ IP":
		_fail("Lobby copy IP must restore text after feedback timeout")
		return

	# Серьёзный режим отключает ботов
	nm.current_room_code = "OBI-777"
	nm.is_serious_match = true
	lobby.update_lobby_view()
	if not lobby.chk_bots.disabled or lobby._lbl_serious_badge.text != "СЕРЬЁЗНАЯ ИГРА":
		_fail("Serious lobby must disable bots checkbox and show serious badge")
		return

	# In-place обновление пинга и аватарок без перестройки слотов
	var guest_ping_lbl: Label = lobby._ping_labels.get(2, null) as Label
	if guest_ping_lbl == null or guest_ping_lbl.text != "44 мс":
		_fail("Guest ping label mismatch")
		return
	var ping_id_before: int = guest_ping_lbl.get_instance_id()
	nm.peer_pings[2] = 135
	nm.pings_updated.emit(nm.peer_pings)
	if lobby._ping_labels.get(2, null).get_instance_id() != ping_id_before or guest_ping_lbl.text != "135 мс":
		_fail("Ping update must modify label in place without rebuilding slots")
		return

	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.2, 0.9, 0.3))
	var av_bytes: PackedByteArray = img.save_webp_to_buffer(false, 0.85)
	var av_hash: String = AvatarServiceScript.compute_hash(av_bytes)
	nm.validate_and_store_peer_avatar(2, av_hash, av_bytes)
	nm.players[2].avatar_hash = av_hash
	var av_widget: PanelContainer = lobby._avatar_widgets.get(2, null) as PanelContainer
	if av_widget == null:
		_fail("Missing guest avatar widget in lobby")
		return
	var av_id_before: int = av_widget.get_instance_id()
	nm.avatars_updated.emit({2: av_hash})
	if lobby._avatar_widgets.get(2, null).get_instance_id() != av_id_before:
		_fail("Avatar update must refresh widget in place without rebuilding slots")
		return

	# Переключение на Дуэль и проверка клиента
	GameRulesScript.play_mode = GameRulesScript.PlayMode.DUEL
	GameRulesScript.current_mode = GameRulesScript.GameMode.MODE_1V1
	nm.is_host = false
	nm.my_peer_id = 2
	nm.players = {
		1: _make_player(1, "HostPilot", "blue", true, false, true),
		2: _make_player(2, "GuestPilot", "orange", false, false, false),
	}
	lobby.update_lobby_view()
	if not lobby.duel_players_card.visible or lobby.teams_split_hbox.visible:
		_fail("Duel lobby must show duel_players_card and hide teams_split_hbox")
		return
	if not lobby.duel_fatigue_row.visible or not lobby.spin_duel_respawn_delay.visible:
		_fail("Duel lobby must show duel fatigue and respawn delay controls")
		return
	if lobby.btn_start_game.visible:
		_fail("Client must not see Start Game button")
		return
	if (lobby.btn_ready_toggle as AcidMenuButton).variant != AcidMenuButton.VariantKind.PRIMARY:
		_fail("Unready client's Ready button should use PRIMARY variant")
		return

	# Проверка чата
	lobby._on_chat_received("HostPilot", "Привет!")
	if not ("Привет!" in lobby.chat_box.get_parsed_text()):
		_fail("Chat message must appear in chat_box (got '%s')" % lobby.chat_box.get_parsed_text())
		return

	var rounded_lobby := _find_rounded_stylebox_node(lobby)
	if not rounded_lobby.is_empty():
		_fail("Found rounded StyleBoxFlat in LobbyScreen: %s" % rounded_lobby)
		return

	print("✅ Test 2 PASS: LobbyScreen Football/Duel, Host/Client, In-place Ping/Avatars & Acid Volt")

	for n in _cleanup_nodes:
		if n != null and is_instance_valid(n):
			n.free()
	_cleanup_nodes.clear()

	print("🎉 ALL STAGE 6 NETWORK UI REDESIGN TESTS PASSED!")
	quit(0)

extends SceneTree

# ==============================================================================
# test_stage4_avatars.gd: Проверка Этапа 4 — AvatarService (валидация, обрезка,
# сетевые лимиты, кэш), SettingsService, NetworkManager, UI (LobbyScreen,
# NetScoreboard, PlayerCardScreen, AvatarSettingsPanel) и RemoteDroneProxy.
# ==============================================================================

const AvatarServiceScript := preload("res://scripts/core/avatar_service.gd")
const SettingsServiceScript := preload("res://scripts/autoload/settings_service.gd")
const NetworkManagerScript := preload("res://scripts/autoload/network_manager.gd")
const PlayerInfoScript := preload("res://scripts/resources/player_info.gd")
const GameRulesScript := preload("res://autoload/game_rules.gd")
const AvatarSettingsPanelScript := preload("res://scripts/ui/avatar_settings_panel.gd")
const LobbyScreenScript := preload("res://scripts/ui/lobby_screen.gd")
const NetScoreboardScript := preload("res://scripts/ui/net_scoreboard.gd")
const PlayerCardScreenScene := preload("res://scenes/ui/player_card_screen.tscn")
const RemoteDroneProxyScript := preload("res://scripts/world/remote_drone_proxy.gd")

class TestNetworkManager extends NetworkManagerScript:
	func _ready() -> void:
		pass

const TMP_FILES: Array[String] = [
	"user://tmp_test_avatar_missing.png",
	"user://tmp_test_avatar_empty.png",
	"user://tmp_test_avatar_bad.txt",
	"user://tmp_test_avatar_corrupt.png",
	"user://tmp_test_avatar_huge.png",
	"user://tmp_test_avatar_small.png",
	"user://tmp_test_avatar_wide.png",
	"user://tmp_test_avatar_local.webp",
	"user://tmp_test_avatar_settings.cfg",
]

var _cleanup_nodes: Array[Node] = []


func _cleanup_all() -> void:
	for n in _cleanup_nodes:
		if n != null and is_instance_valid(n):
			n.queue_free()
	_cleanup_nodes.clear()
	for p in TMP_FILES:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _fail(msg: String) -> void:
	printerr("❌ FAIL: " + msg)
	_cleanup_all()
	quit(1)


func _make_test_image(w: int, h: int, center_col: Color, side_col: Color) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(side_col)
	var min_side: int = mini(w, h)
	var cx0: int = (w - min_side) / 2
	var cy0: int = (h - min_side) / 2
	for y in range(cy0, cy0 + min_side):
		for x in range(cx0, cx0 + min_side):
			img.set_pixel(x, y, center_col)
	return img


func _initialize() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	await process_frame
	print("\n" + "=".repeat(58))
	print("   TESTING STAGE 4: AVATARS, NETWORK SYNC & DRONE SPRITES")
	print("=".repeat(58))

	# --------------------------------------------------------------------------
	# 1. AvatarService: валидация, обрезка в квадрат, лимиты 2 МБ / 16 КБ и кэш
	# --------------------------------------------------------------------------
	var res_missing: Dictionary = AvatarServiceScript.load_and_save_local_avatar("user://tmp_test_avatar_missing.png", "user://tmp_test_avatar_local.webp")
	if bool(res_missing.get("ok", false)):
		_fail("Missing file must fail")
		return

	var f_empty := FileAccess.open("user://tmp_test_avatar_empty.png", FileAccess.WRITE)
	f_empty.close()
	if bool(AvatarServiceScript.load_and_save_local_avatar("user://tmp_test_avatar_empty.png", "user://tmp_test_avatar_local.webp").get("ok", false)):
		_fail("Empty file must fail")
		return

	var f_bad_ext := FileAccess.open("user://tmp_test_avatar_bad.txt", FileAccess.WRITE)
	f_bad_ext.store_string("not an image")
	f_bad_ext.close()
	if bool(AvatarServiceScript.load_and_save_local_avatar("user://tmp_test_avatar_bad.txt", "user://tmp_test_avatar_local.webp").get("ok", false)):
		_fail("Disallowed extension must fail")
		return

	var f_corrupt := FileAccess.open("user://tmp_test_avatar_corrupt.png", FileAccess.WRITE)
	f_corrupt.store_string("fake png payload 1234567890")
	f_corrupt.close()
	if bool(AvatarServiceScript.load_and_save_local_avatar("user://tmp_test_avatar_corrupt.png", "user://tmp_test_avatar_local.webp").get("ok", false)):
		_fail("Corrupt file disguised as .png must fail")
		return

	var f_huge := FileAccess.open("user://tmp_test_avatar_huge.png", FileAccess.WRITE)
	var huge_buf := PackedByteArray()
	huge_buf.resize(AvatarServiceScript.MAX_SOURCE_BYTES + 128)
	huge_buf.fill(0x41)
	f_huge.store_buffer(huge_buf)
	f_huge.close()
	if bool(AvatarServiceScript.load_and_save_local_avatar("user://tmp_test_avatar_huge.png", "user://tmp_test_avatar_local.webp").get("ok", false)):
		_fail("File > 2 MB must fail")
		return

	var small_img := _make_test_image(16, 16, Color.RED, Color.RED)
	small_img.save_png("user://tmp_test_avatar_small.png")
	if bool(AvatarServiceScript.load_and_save_local_avatar("user://tmp_test_avatar_small.png", "user://tmp_test_avatar_local.webp").get("ok", false)):
		_fail("Image smaller than 32x32 must fail")
		return

	# Прямоугольное изображение 320x160 (синий по краям, красный квадрат в центре) -> должно обрезать центр
	var wide_img := _make_test_image(320, 160, Color(0.95, 0.15, 0.15, 1.0), Color(0.10, 0.25, 0.95, 1.0))
	wide_img.save_png("user://tmp_test_avatar_wide.png")
	var ok_res: Dictionary = AvatarServiceScript.load_and_save_local_avatar("user://tmp_test_avatar_wide.png", "user://tmp_test_avatar_local.webp")
	if not bool(ok_res.get("ok", false)):
		_fail("Valid 320x160 PNG failed: " + str(ok_res.get("error", "")))
		return
	var saved_tex: ImageTexture = ok_res.get("texture") as ImageTexture
	if saved_tex == null or saved_tex.get_width() != 128 or saved_tex.get_height() != 128:
		_fail("Saved local avatar must be 128x128")
		return
	var saved_img: Image = saved_tex.get_image()
	var center_px: Color = saved_img.get_pixel(64, 64)
	var edge_px: Color = saved_img.get_pixel(4, 64)
	if center_px.r < 0.7 or edge_px.r < 0.7 or edge_px.b > 0.4:
		_fail("Center square crop failed: center=%s edge=%s" % [str(center_px), str(edge_px)])
		return
	var net_bytes: PackedByteArray = ok_res.get("net_bytes", PackedByteArray())
	var net_hash: String = str(ok_res.get("hash", ""))
	if net_bytes.is_empty() or net_bytes.size() > AvatarServiceScript.NET_MAX_BYTES:
		_fail("Net avatar bytes out of bounds: %d" % net_bytes.size())
		return
	if net_hash.length() != 16:
		_fail("Expected 16-char hash, got: " + net_hash)
		return
	if not FileAccess.file_exists("user://tmp_test_avatar_local.webp"):
		_fail("Local .webp file was not written")
		return

	# Проверка validate_and_cache_net_bytes и get_framed_3d_texture до/после прихода байт
	var oversize := PackedByteArray()
	oversize.resize(AvatarServiceScript.NET_MAX_BYTES + 1)
	oversize.fill(0x55)
	if bool(AvatarServiceScript.validate_and_cache_net_bytes(oversize).get("ok", false)):
		_fail("Oversized net bytes (>16KB) must be rejected")
		return
	if bool(AvatarServiceScript.validate_and_cache_net_bytes("bad bytes".to_utf8_buffer()).get("ok", false)):
		_fail("Corrupt net bytes must be rejected")
		return

	# Загружаем уникальную зелёную сетевую аватарку (не совпадающую с кэшем красной)
	var green_img := _make_test_image(64, 64, Color(0.15, 0.92, 0.25, 1.0), Color(0.15, 0.92, 0.25, 1.0))
	var green_bytes: PackedByteArray = AvatarServiceScript._encode_net_webp(green_img)
	var green_hash: String = AvatarServiceScript.compute_hash(green_bytes)
	if AvatarServiceScript.has_cached_hash(green_hash):
		_fail("Green hash must not be cached before receive")
		return

	var pre_framed: ImageTexture = AvatarServiceScript.get_framed_3d_texture(green_hash, Color(0.15, 0.75, 1.0), false)
	var def_framed: ImageTexture = AvatarServiceScript.get_framed_3d_texture("", Color(0.15, 0.75, 1.0), false)
	if pre_framed != def_framed:
		_fail("Framed texture before bytes arrive must match default framed texture and not poison cache")
		return

	if bool(AvatarServiceScript.validate_and_cache_net_bytes(green_bytes, "0000000000000000").get("ok", false)):
		_fail("Mismatched expected hash must be rejected")
		return
	var val_ok: Dictionary = AvatarServiceScript.validate_and_cache_net_bytes(green_bytes, green_hash)
	if not bool(val_ok.get("ok", false)) or not AvatarServiceScript.has_cached_hash(green_hash):
		_fail("Valid net bytes failed to cache")
		return
	var post_framed: ImageTexture = AvatarServiceScript.get_framed_3d_texture(green_hash, Color(0.15, 0.75, 1.0), false)
	if post_framed == def_framed or post_framed.get_width() != 72 or post_framed.get_height() != 72:
		_fail("Framed 3D texture did not update to 72x72 cached avatar after receiving bytes")
		return
	var def_player: ImageTexture = AvatarServiceScript.get_default_texture(false)
	var def_bot: ImageTexture = AvatarServiceScript.get_default_texture(true)
	if def_player == null or def_bot == null or def_player == def_bot:
		_fail("Player and bot default textures must both exist and differ")
		return

	print("✅ Test 1 PASS: AvatarService validation, square crop, 16KB limit, hash cache & 3D framing")

	# --------------------------------------------------------------------------
	# 2. SettingsService: сохранение, загрузка, клампинг и сигнал
	# --------------------------------------------------------------------------
	var ss: Node = root.get_node_or_null("SettingsService")
	if ss == null:
		ss = SettingsServiceScript.new()
		ss.name = "SettingsService"
		root.add_child(ss)
		_cleanup_nodes.append(ss)

	var test_ss: Node = SettingsServiceScript.new()
	test_ss.save_path = "user://tmp_test_avatar_settings.cfg"
	root.add_child(test_ss)
	_cleanup_nodes.append(test_ss)

	var ss_sig_count: Array[int] = [0]
	test_ss.avatar_settings_changed.connect(func() -> void: ss_sig_count[0] += 1)
	test_ss.set_avatar_ally_display_mode(99) # должен зажать до 3
	test_ss.set_avatar_show_enemy(false)
	test_ss.set_avatar_overhead_scale(2.5) # должен зажать до 1.6
	if test_ss.avatar_ally_display_mode != 3 or test_ss.avatar_show_enemy != false or not is_equal_approx(test_ss.avatar_overhead_scale, 1.6):
		_fail("SettingsService clamping failed")
		return
	if ss_sig_count[0] != 3:
		_fail("Expected 3 avatar_settings_changed signals, got %d" % ss_sig_count[0])
		return

	var reload_ss: Node = SettingsServiceScript.new()
	reload_ss.save_path = "user://tmp_test_avatar_settings.cfg"
	root.add_child(reload_ss)
	_cleanup_nodes.append(reload_ss)
	reload_ss.load_settings("user://tmp_test_avatar_settings.cfg")
	if reload_ss.avatar_ally_display_mode != 3 or reload_ss.avatar_show_enemy != false or not is_equal_approx(reload_ss.avatar_overhead_scale, 1.6):
		_fail("SettingsService reload failed to persist avatar settings")
		return

	print("✅ Test 2 PASS: SettingsService persistence, clamping & avatar_settings_changed signal")

	# --------------------------------------------------------------------------
	# 3. PlayerInfo & NetworkManager: сериализация, валидация <= 16 КБ, очистка
	# --------------------------------------------------------------------------
	var p_info: Resource = PlayerInfoScript.new()
	p_info.peer_id = 7
	p_info.player_name = "AvPilot"
	p_info.team = "orange"
	p_info.avatar_hash = green_hash
	var p_dict: Dictionary = p_info.to_dict()
	var p_restored: Resource = PlayerInfoScript.from_dict(p_dict)
	if str(p_restored.avatar_hash) != green_hash:
		_fail("PlayerInfo to_dict/from_dict lost avatar_hash")
		return

	var nm: Node = root.get_node_or_null("NetworkManager")
	if nm == null:
		nm = TestNetworkManager.new()
		nm.name = "NetworkManager"
		root.add_child(nm)
		_cleanup_nodes.append(nm)
	nm.is_host = true
	nm.is_network_active = true
	nm.my_peer_id = 1
	nm.players = {1: p_info, 2: p_restored}

	if nm.validate_and_store_peer_avatar(2, green_hash, oversize):
		_fail("NetworkManager must reject avatar bytes > 16 KB")
		return
	if nm.validate_and_store_peer_avatar(2, green_hash, "bad".to_utf8_buffer()):
		_fail("NetworkManager must reject invalid image bytes")
		return
	if not nm.validate_and_store_peer_avatar(2, green_hash, green_bytes):
		_fail("NetworkManager failed to accept valid avatar bytes")
		return
	if nm.get_peer_avatar_hash(2) != green_hash:
		_fail("NetworkManager did not record peer avatar hash")
		return
	if nm.get_peer_avatar_texture(2, false) == def_player:
		_fail("NetworkManager did not return cached texture for peer 2")
		return
	if nm.get_peer_avatar_texture(9001, true) != def_bot:
		_fail("Bot must return bot default texture")
		return

	nm.disconnect_from_game()
	if not nm.peer_avatar_hashes.is_empty() or not nm._peer_avatar_bytes.is_empty():
		_fail("disconnect_from_game must clear avatar caches")
		return

	print("✅ Test 3 PASS: PlayerInfo avatar_hash & NetworkManager validation/cleanup")

	# --------------------------------------------------------------------------
	# 4. UI Smoke & Display: AvatarSettingsPanel, LobbyScreen, NetScoreboard, PlayerCardScreen
	# --------------------------------------------------------------------------
	var av_panel := AvatarSettingsPanelScript.new()
	root.add_child(av_panel)
	_cleanup_nodes.append(av_panel)
	if av_panel._preview_widget == null or av_panel._opt_ally == null or av_panel._chk_enemy == null or av_panel._sl_scale == null:
		_fail("AvatarSettingsPanel missing required UI controls")
		return

	nm.is_host = true
	nm.is_network_active = true
	nm.my_peer_id = 1
	nm.peer_pings = {1: 0, 2: 42}
	nm.validate_and_store_peer_avatar(2, green_hash, green_bytes)
	var p1: Resource = PlayerInfoScript.new(); p1.peer_id = 1; p1.player_name = "Host"; p1.team = "blue"; p1.is_host = true
	var p2: Resource = PlayerInfoScript.new(); p2.peer_id = 2; p2.player_name = "Guest"; p2.team = "orange"; p2.avatar_hash = green_hash
	var p_bot: Resource = PlayerInfoScript.new(); p_bot.peer_id = 9001; p_bot.player_name = "Бот 1"; p_bot.team = "blue"; p_bot.is_bot = true
	nm.players = {1: p1, 2: p2, 9001: p_bot}

	GameRulesScript.play_mode = GameRulesScript.PlayMode.FOOTBALL
	GameRulesScript.current_mode = GameRulesScript.GameMode.MODE_2V2

	var lobby := LobbyScreenScript.new()
	root.add_child(lobby)
	_cleanup_nodes.append(lobby)
	lobby.visible = true
	lobby.update_lobby_view()
	if lobby._avatar_widgets.size() != 3:
		_fail("LobbyScreen expected 3 avatar widgets, got %d" % lobby._avatar_widgets.size())
		return
	var guest_av_tr: TextureRect = (lobby._avatar_widgets[2] as PanelContainer).get_node_or_null("AvatarTex") as TextureRect
	if guest_av_tr == null or guest_av_tr.texture == def_player:
		_fail("LobbyScreen Guest must display cached green avatar, not default")
		return

	var sb := NetScoreboardScript.new(false)
	root.add_child(sb)
	_cleanup_nodes.append(sb)
	sb.visible = true
	sb.update_data(nm.players, 1, 0)
	if sb._avatar_widgets_by_pid.size() != 3:
		_fail("NetScoreboard expected 3 avatar widgets, got %d" % sb._avatar_widgets_by_pid.size())
		return

	var card_screen := PlayerCardScreenScene.instantiate()
	root.add_child(card_screen)
	_cleanup_nodes.append(card_screen)
	card_screen.open_compare_card("Guest", {"play_mode": "football", "payload": {"avatar_hash": green_hash, "trust": "VERIFIED", "football": {"radar": [0.5, 0.5, 0.5, 0.5, 0.5, 0.5]}}}, "football", 2, green_hash)
	var card_tr: TextureRect = card_screen._avatar_widget.get_node_or_null("AvatarTex") as TextureRect
	if card_tr == null or card_tr.texture == def_player:
		_fail("PlayerCardScreen compare header must show guest avatar")
		return

	print("✅ Test 4 PASS: UI avatar rendering in Settings, LobbyScreen, NetScoreboard & PlayerCardScreen")

	# --------------------------------------------------------------------------
	# 5. RemoteDroneProxy: режимы союзников/врагов, Футбол vs Дуэль, масштаб и альфа
	# --------------------------------------------------------------------------
	var s10: float = RemoteDroneProxyScript.calculate_avatar_distance_scale(10.0)
	var s50: float = RemoteDroneProxyScript.calculate_avatar_distance_scale(50.0)
	var s110: float = RemoteDroneProxyScript.calculate_avatar_distance_scale(110.0)
	if not (s10 > s50 and s50 > s110 and is_equal_approx(s10, RemoteDroneProxyScript.AVATAR_NEAR_SCALE) and is_equal_approx(s110, RemoteDroneProxyScript.AVATAR_FAR_SCALE)):
		_fail("Avatar distance scaling must decrease monotonically and clamp")
		return

	var gr_node: Node = root.get_node_or_null("GameRules")
	if gr_node == null:
		gr_node = GameRulesScript.new()
		gr_node.name = "GameRules"
		root.add_child(gr_node)
		_cleanup_nodes.append(gr_node)

	var cam := Camera3D.new()
	cam.fov = 90.0
	cam.position = Vector3(0.0, 2.0, 20.0)
	root.add_child(cam)
	_cleanup_nodes.append(cam)
	cam.make_current()

	var proxy := RemoteDroneProxyScript.new()
	root.add_child(proxy)
	_cleanup_nodes.append(proxy)
	proxy.global_position = Vector3(0.0, 2.0, 0.0)
	proxy.set_player_info(2, "Guest", "orange", "hybrid", false, green_hash)
	proxy.set_is_teammate(true)
	proxy._ss = ss

	# Футбол — союзник (режимы 0..3)
	gr_node.play_mode = GameRulesScript.PlayMode.FOOTBALL
	ss.avatar_overhead_scale = 1.4
	proxy._refresh_avatar_settings()

	ss.avatar_ally_display_mode = 0 # Ник и аватарка
	proxy._refresh_avatar_settings()
	proxy._update_overhead_markers(cam, false, false)
	if not proxy.name_label.visible or not proxy.avatar_sprite.visible or not proxy.avatar_sprite.no_depth_test:
		_fail("Football ally mode 0 must show both name and no_depth_test avatar")
		return
	if proxy.avatar_sprite.global_position.y <= proxy.name_label.global_position.y:
		_fail("Football ally mode 0 avatar must sit above nick")
		return

	ss.avatar_ally_display_mode = 1 # Только аватарка
	proxy._refresh_avatar_settings()
	proxy._update_overhead_markers(cam, false, false)
	if proxy.name_label.visible or not proxy.avatar_sprite.visible:
		_fail("Football ally mode 1 must hide name and show avatar")
		return

	ss.avatar_ally_display_mode = 2 # Только ник
	proxy._refresh_avatar_settings()
	proxy._update_overhead_markers(cam, false, false)
	if not proxy.name_label.visible or proxy.avatar_sprite.visible:
		_fail("Football ally mode 2 must show name and hide avatar")
		return

	ss.avatar_ally_display_mode = 3 # Скрыть
	proxy._refresh_avatar_settings()
	proxy._update_overhead_markers(cam, false, false)
	if proxy.name_label.visible or proxy.avatar_sprite.visible:
		_fail("Football ally mode 3 must hide both name and avatar")
		return

	# Футбол — враг (скрывается за стенами -> no_depth_test == false, ник всегда скрыт)
	proxy.set_is_teammate(false)
	ss.avatar_show_enemy = true
	proxy._refresh_avatar_settings()
	proxy._update_overhead_markers(cam, false, false)
	if proxy.name_label.visible or not proxy.avatar_sprite.visible or proxy.avatar_sprite.no_depth_test:
		_fail("Football enemy with show_enemy=true must show avatar with no_depth_test=false and no nick")
		return

	ss.avatar_show_enemy = false
	proxy._refresh_avatar_settings()
	proxy._update_overhead_markers(cam, false, false)
	if proxy.avatar_sprite.visible:
		_fail("Football enemy with show_enemy=false must hide avatar")
		return

	# Дуэль (как метка роли -> no_depth_test == true)
	gr_node.play_mode = GameRulesScript.PlayMode.DUEL
	ss.avatar_show_enemy = true
	proxy._refresh_avatar_settings()
	proxy._update_overhead_markers(cam, false, true)
	if proxy.name_label.visible or not proxy.duel_role_label.visible or not proxy.avatar_sprite.visible or not proxy.avatar_sprite.no_depth_test:
		_fail("Duel mode must show role dot and no_depth_test=true avatar above it")
		return
	if proxy.avatar_sprite.global_position.y <= proxy.duel_role_label.global_position.y:
		_fail("Duel avatar must sit above role label")
		return

	# Значок мяча над аватаркой и смерть скрывает всё
	gr_node.play_mode = GameRulesScript.PlayMode.FOOTBALL
	proxy.set_has_ball(true)
	proxy._update_overhead_markers(cam, false, false)
	if not proxy.ball_icon_label.visible or proxy.ball_icon_label.global_position.y <= proxy.avatar_sprite.global_position.y:
		_fail("Ball icon must sit above visible avatar")
		return
	proxy._update_overhead_markers(cam, true, false)
	if proxy.avatar_sprite.visible or proxy.ball_icon_label.visible or not proxy.skull_label.visible:
		_fail("Dead drone must hide avatar/ball icon and show skull")
		return

	# Проверка синхронизации прозрачности маркеров и пользовательского масштаба
	var expected_ma: float = ss.get_marker_alpha(20.0, 10.0, 90.0, 0.28)
	proxy._update_overhead_markers(cam, false, false)
	if not is_equal_approx(proxy.avatar_sprite.modulate.a, expected_ma):
		_fail("Avatar alpha mismatch with SettingsService.get_marker_alpha")
		return
	var expected_sc: float = RemoteDroneProxyScript.calculate_avatar_distance_scale(20.0) * 1.4
	if not is_equal_approx(proxy.avatar_sprite.scale.x, expected_sc):
		_fail("Avatar scale mismatch: got %.3f expected %.3f" % [proxy.avatar_sprite.scale.x, expected_sc])
		return

	# Регрессионный тест: большой 31-битный peer_id клиента (ENet/WebRTC) НЕ должен считаться ботом
	var big_pid: int = 1315872476
	var p_big: Resource = PlayerInfoScript.new()
	p_big.peer_id = big_pid
	p_big.player_name = "RealClient"
	p_big.team = "orange"
	p_big.is_bot = false
	p_big.avatar_hash = green_hash
	nm.players[big_pid] = p_big
	nm.validate_and_store_peer_avatar(big_pid, green_hash, green_bytes)
	var big_proxy := RemoteDroneProxyScript.new()
	root.add_child(big_proxy)
	_cleanup_nodes.append(big_proxy)
	big_proxy.set_player_info(big_pid, "RealClient", "orange", "hybrid", false, green_hash)
	if big_proxy.is_bot_proxy:
		_fail("Real client with 31-bit peer_id must NOT be treated as bot")
		return
	var expected_big_tex: ImageTexture = AvatarServiceScript.get_framed_3d_texture(green_hash, RemoteDroneProxyScript.TEAM_COLORS["orange"], false)
	if big_proxy.avatar_sprite.texture != expected_big_tex:
		_fail("Real client with 31-bit peer_id must render cached avatar instead of bot placeholder")
		return

	var bot_proxy := RemoteDroneProxyScript.new()
	root.add_child(bot_proxy)
	_cleanup_nodes.append(bot_proxy)
	bot_proxy.set_player_info(9001, "Бот 1", "blue", "hybrid", true, "")
	if not bot_proxy.is_bot_proxy:
		_fail("Bot proxy with peer_id 9001 / is_bot=true must have is_bot_proxy=true")
		return

	# Восстановим дефолты на глобальном SettingsService (без сохранения на диск)
	ss.avatar_ally_display_mode = 0
	ss.avatar_show_enemy = true
	ss.avatar_overhead_scale = 1.0
	nm.disconnect_from_game()

	print("✅ Test 5 PASS: RemoteDroneProxy overhead avatars (Football/Duel, modes, depth, scale & alpha)")

	_cleanup_all()
	print("🎉 ALL STAGE 4 AVATAR TESTS PASSED!")
	quit(0)

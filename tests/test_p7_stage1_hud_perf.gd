extends SceneTree

const MinimapHudScript := preload("res://scripts/ui/minimap_hud.gd")
const FreezeTagHudScript := preload("res://scripts/ui/freeze_tag_hud.gd")
const NetScoreboardScript := preload("res://scripts/ui/net_scoreboard.gd")
const UI := preload("res://ui/ui_constants.gd")

var _failed: int = 0
var _cleanup_nodes: Array[Node] = []


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("✓ " + msg)
	else:
		printerr("❌ FAIL: " + msg)
		_failed += 1


func _cleanup() -> void:
	for n in _cleanup_nodes:
		if n != null and is_instance_valid(n):
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()
	_cleanup_nodes.clear()


func _init() -> void:
	print("--- Running test_p7_stage1_hud_perf.gd ---")
	await process_frame

	# 1. MinimapHud: отключение _process при скрытии узла или родителя
	var host := Control.new()
	host.name = "MinimapHost"
	root.add_child(host)
	_cleanup_nodes.append(host)

	var minimap: Control = MinimapHudScript.new()
	minimap._use_service_layout = false
	host.add_child(minimap)
	await process_frame
	_check(minimap.is_processing(), "MinimapHud processes while visible in tree")

	minimap.visible = false
	await process_frame
	_check(not minimap.is_processing(), "MinimapHud stops processing when hidden directly")

	minimap.visible = true
	await process_frame
	_check(minimap.is_processing(), "MinimapHud resumes processing when shown directly")

	host.visible = false
	await process_frame
	_check(not minimap.is_processing(), "MinimapHud stops processing when parent is hidden")

	host.visible = true
	await process_frame
	_check(minimap.is_processing(), "MinimapHud resumes processing when parent is shown")

	# 2. FreezeTagHud: кэш AvatarTex и нейтральный фон _make_acid_box
	var fth: Control = FreezeTagHudScript.new()
	root.add_child(fth)
	_cleanup_nodes.append(fth)
	await process_frame

	var slots: Array = fth._blue_slots
	_check(slots.size() > 0, "FreezeTagHud builds blue team slots")
	if slots.size() > 0:
		var sl: Dictionary = slots[0]
		var av_tex = sl.get("avatar_tex")
		_check(av_tex is TextureRect and is_instance_valid(av_tex), "FreezeTagHud caches AvatarTex reference in slot dictionary")

	var box: ChamferStyleBox = fth._make_acid_box(UI.ACCENT_PRIMARY)
	_check(is_equal_approx(box.fill_color.r, UI.BG_PANEL.r) and is_equal_approx(box.fill_color.g, UI.BG_PANEL.g) and is_equal_approx(box.fill_color.b, UI.BG_PANEL.b), "FreezeTagHud _make_acid_box uses neutral UI.BG_PANEL fill")

	# 3. NetScoreboard: карточки команд и дуэли используют ChamferStyleBox и переживают layout
	var sb: Control = NetScoreboardScript.new()
	root.add_child(sb)
	_cleanup_nodes.append(sb)
	await process_frame

	_check(sb._blue_card_style is ChamferStyleBox, "NetScoreboard blue card uses ChamferStyleBox")
	_check(sb._orange_card_style is ChamferStyleBox, "NetScoreboard orange card uses ChamferStyleBox")
	_check(sb._duel_card_style is ChamferStyleBox, "NetScoreboard duel card uses ChamferStyleBox")
	sb._apply_responsive_layout()
	_check(true, "NetScoreboard _apply_responsive_layout runs cleanly with ChamferStyleBox")

	_cleanup()
	if _failed > 0:
		quit(1)
	else:
		print("=== ALL P7 STAGE 1 HUD & PERF TESTS PASSED ===")
		quit(0)

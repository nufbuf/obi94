extends SceneTree

# ==============================================================================
# test_p9_stage2_editor_vram.gd:
# Тест Этапа 2 П9 — оптимизация видеопамяти редактора:
# - компиляция всей цепочки 9 скриптов редактора
# - при открытии редактора и вкладок Инвентаря / Слоёв в дереве <= 3 узлов 3D SubViewport
# - все иконки фигур, стекла, шаблонов и слоёв — непустые ImageTexture (не SubViewport)
# - пул иконок использует MSAA_2X / MSAA_DISABLED (не MSAA_4X) и не плодит вьюпорты
# ==============================================================================

const CustomMapIO := preload("res://scripts/maps/custom_map_io.gd")
const PreviewTrashHelper := preload("res://scripts/ui/preview_trash_helper.gd")

const TMP_MAP_PATH := "user://test_p9_stage2_tmp.obimap"
const EDITOR_SCRIPTS := [
	"res://scripts/maps/editor/editor_base.gd",
	"res://scripts/maps/editor/editor_sel.gd",
	"res://scripts/maps/editor/editor_layers.gd",
	"res://scripts/maps/editor/editor_tpl.gd",
	"res://scripts/maps/editor/editor_ui_misc.gd",
	"res://scripts/maps/editor/editor_giz.gd",
	"res://scripts/maps/editor/editor_xf.gd",
	"res://scripts/maps/editor/editor_ui_build.gd",
	"res://scripts/maps/map_editor.gd",
]

var _failed: int = 0
var _ed: Node = null


func _fail(msg: String) -> void:
	printerr("❌ FAIL: " + msg)
	_failed += 1


func _check(cond: bool, msg: String) -> bool:
	if cond:
		return true
	_fail(msg)
	return false


func _collect_subviewports(node: Node, out: Array[SubViewport]) -> void:
	if node is SubViewport:
		out.append(node as SubViewport)
	for ch in node.get_children():
		_collect_subviewports(ch, out)


func _collect_buttons(node: Node, out: Array[Button]) -> void:
	if node is Button:
		out.append(node as Button)
	for ch in node.get_children():
		_collect_buttons(ch, out)


func _cleanup() -> void:
	if _ed != null and is_instance_valid(_ed):
		if _ed.get_parent() != null:
			_ed.get_parent().remove_child(_ed)
		_ed.free()
	_ed = null
	var abs_tmp := ProjectSettings.globalize_path(TMP_MAP_PATH)
	if FileAccess.file_exists(abs_tmp):
		DirAccess.remove_absolute(abs_tmp)
	PreviewTrashHelper._ensure_ui_prefs()
	var rm = PreviewTrashHelper._ui_prefs.get("recent_maps", {})
	if rm is Dictionary and (rm as Dictionary).has(TMP_MAP_PATH.get_file()):
		(rm as Dictionary).erase(TMP_MAP_PATH.get_file())
		PreviewTrashHelper._save_ui_prefs()
	CustomMapIO.pending_mode = ""
	CustomMapIO.pending_path = ""


func _init() -> void:
	print("\n" + "=".repeat(58))
	print("   P9 STAGE 2: EDITOR VRAM & SHARED ICON POOL TEST")
	print("=".repeat(58))
	call_deferred("_run")


func _run() -> void:
	# 1. Проверка компиляции всех 9 скриптов цепочки редактора
	for path in EDITOR_SCRIPTS:
		var res := ResourceLoader.load(path, "GDScript", ResourceLoader.CACHE_MODE_IGNORE)
		if not _check(res != null and res is GDScript and (res as GDScript).can_instantiate(), "Editor script compiles: " + path):
			quit(1)
			return
	print("  ✅ 9 editor scripts compiled cleanly")

	# 2. Создаём карту с объектами и группой для проверки Инвентаря и Слоёв
	var tmp_d := CustomMapIO.new_map("TestP9S2", "Tester", CustomMapIO.MAP_TYPE_DUEL, CustomMapIO.WORLD_MODE_OPEN)
	tmp_d["protected"] = false
	tmp_d["groups"] = {"g1": "Тест-группа"}
	tmp_d["objects"] = [
		{"type": "block", "pos": [0.0, 1.0, 0.0], "rot": [0.0, 0.0, 0.0], "scale": [2.0, 1.0, 2.0], "color": [0.8, 0.2, 0.2, 1.0], "group": ["g1"]},
		{"type": "sphere", "pos": [4.0, 1.0, 0.0], "rot": [0.0, 0.0, 0.0], "scale": [1.0, 1.0, 1.0], "color": [0.2, 0.7, 0.9, 1.0]},
		{"type": "ramp", "pos": [-4.0, 1.0, 0.0], "rot": [0.0, 0.0, 0.0], "scale": [2.0, 1.0, 2.0], "color": [0.9, 0.8, 0.2, 1.0]},
	]
	CustomMapIO.write_map(TMP_MAP_PATH, tmp_d, true, true)
	CustomMapIO.pending_mode = "edit"
	CustomMapIO.pending_path = TMP_MAP_PATH

	var ed_scn := load("res://scenes/map_editor.tscn") as PackedScene
	if not _check(ed_scn != null, "map_editor.tscn failed to load"):
		_cleanup()
		quit(1)
		return
	_ed = ed_scn.instantiate()
	root.add_child(_ed)

	var wait_frames := 0
	while not _ed.is_processing() and wait_frames < 120:
		await process_frame
		wait_frames += 1
	if not _check(_ed.is_processing(), "MapEditor finished async _ready()"):
		_cleanup()
		quit(1)
		return

	# 3. Проверяем число SubViewport в дереве редактора после запуска
	var vps_init: Array[SubViewport] = []
	_collect_subviewports(_ed, vps_init)
	_check(vps_init.size() <= 3, "Initial SubViewport count in editor <= 3 (got %d)" % vps_init.size())
	print("  ✅ Initial SubViewport count: %d (<= 3)" % vps_init.size())

	# 4. Проверяем словарь _icons: все фигуры + "text" являются непустыми ImageTexture
	var icons_dict: Dictionary = _ed._icons
	_check(icons_dict.has("text"), "_icons has 'text'")
	var checked_icons := 0
	for t in _ed.SHAPES:
		if not _check(icons_dict.has(t), "_icons has shape '%s'" % t):
			continue
		var tex = icons_dict[t]
		_check(tex is ImageTexture, "_icons['%s'] is ImageTexture (not SubViewport)" % t)
		if tex is ImageTexture:
			var itex := tex as ImageTexture
			_check(itex.get_width() > 0 and itex.get_height() > 0, "_icons['%s'] has non-zero size" % t)
			var img := itex.get_image()
			_check(img != null and not img.is_empty(), "_icons['%s'] image is not empty" % t)
			checked_icons += 1
	print("  ✅ Verified %d shape ImageTexture icons" % checked_icons)

	# 5. Открываем Инвентарь и проверяем кнопки фигур/стекла и вызовы пула шаблонов
	_ed._set_ui(_ed.UI.INV)
	await process_frame
	var inv_btns: Array[Button] = []
	_collect_buttons(_ed._inv, inv_btns)
	var icon_btn_cnt := 0
	for b in inv_btns:
		if b.icon != null:
			_check(not (b.icon is ViewportTexture), "Inventory button '%s' does not hold ViewportTexture" % b.text)
			if b.icon is ImageTexture:
				icon_btn_cnt += 1
	_check(icon_btn_cnt >= _ed.SHAPES.size(), "Inventory has >= %d ImageTexture shape buttons (got %d)" % [_ed.SHAPES.size(), icon_btn_cnt])

	# Множественные запросы шаблонных иконок не плодят SubViewport
	for k in range(12):
		var tpl_tex: ImageTexture = _ed._request_tpl_icon(tmp_d["objects"], 256, null, "test_tpl_%d" % k)
		_check(tpl_tex != null and tpl_tex.get_width() > 0, "Template icon %d is valid ImageTexture" % k)

	# Проверяем сам _ensure_icon_pool_vp (1 общий пул без MSAA_4X)
	_check(_ed._ensure_icon_pool_vp(), "_ensure_icon_pool_vp succeeds")
	_check(_ed._ensure_icon_pool_vp(), "Repeated _ensure_icon_pool_vp reuses same VP")
	_check(_ed._icon_pool_vp != null and _ed._icon_pool_vp.msaa_3d != Viewport.MSAA_4X, "Pool SubViewport does not use MSAA_4X")
	var vps_inv: Array[SubViewport] = []
	_collect_subviewports(_ed, vps_inv)
	_check(vps_inv.size() <= 3, "SubViewport count with Inventory + pool <= 3 (got %d)" % vps_inv.size())
	print("  ✅ Inventory & shared pool SubViewport count: %d (<= 3)" % vps_inv.size())

	# 6. Открываем Слои (объекты + группа) и проверяем иконки слоёв и число SubViewport
	_ed._set_ui(_ed.UI.LAYERS)
	await process_frame
	var lyr_btns: Array[Button] = []
	_collect_buttons(_ed._layers_box, lyr_btns)
	var lyr_icon_cnt := 0
	for lb in lyr_btns:
		if lb.icon is ImageTexture and (lb.icon as ImageTexture).get_width() > 0:
			lyr_icon_cnt += 1
		_check(not (lb.icon is ViewportTexture), "Layer button does not use ViewportTexture")
	_check(lyr_icon_cnt >= 3, "Layers panel rendered >= 3 ImageTexture icons (got %d)" % lyr_icon_cnt)
	var vps_lyr: Array[SubViewport] = []
	_collect_subviewports(_ed, vps_lyr)
	_check(vps_lyr.size() <= 3, "SubViewport count in Layers <= 3 (got %d)" % vps_lyr.size())
	print("  ✅ Layers panel icons (%d) & SubViewport count: %d (<= 3)" % [lyr_icon_cnt, vps_lyr.size()])

	# 7. Проверяем жизненный цикл hover и отключение при закрытии UI.INV
	_ed._hover_begin(null, {})
	_ed._hover_end()
	_ed._set_ui(_ed.UI.NONE)
	await process_frame
	_check(_ed._hover_vp == null, "_hover_vp is released when Inventory is closed")

	_cleanup()
	if _failed == 0:
		print("\n🎉 ALL P9 STAGE 2 EDITOR VRAM TESTS PASSED!")
		quit(0)
	else:
		printerr("\n❌ P9 STAGE 2 TEST FAILED WITH %d ERRORS" % _failed)
		quit(1)

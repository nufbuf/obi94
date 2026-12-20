extends SceneTree

# ==============================================================================
# test_stage2_selection_overhaul.gd: Тест Этапа 2 (шейдер выделения,
# наложение/снятие material_overlay, настройки цвета/масштаба, 3D-коробка)
# ==============================================================================

const MapEditorScript := preload("res://scripts/maps/map_editor.gd")
const CustomMapIO := preload("res://scripts/maps/custom_map_io.gd")

func _fail(msg: String) -> void:
	printerr("❌ FAIL: " + msg)
	quit(1)

func _check(cond: bool, msg: String) -> bool:
	if not cond:
		_fail(msg)
		return false
	return true

func _has_uniform(sh: Shader, u_name: String) -> bool:
	for u in sh.get_shader_uniform_list():
		if str(u.get("name", "")) == u_name:
			return true
	return false

func _init() -> void:
	print("\n" + "=".repeat(54))
	print("   STAGE 2 SELECTION & 3D BOX OVERHAUL VERIFICATION")
	print("=".repeat(54))

	# 1. Проверка шейдера выделения и его параметров
	var ed = MapEditorScript.new()
	ed._data = {"objects": [], "groups": {}}
	var mat := ed._get_sel_overlay_mat() as ShaderMaterial
	if not _check(mat != null and mat.shader != null, "Selection overlay ShaderMaterial failed"): return
	var code := mat.shader.code
	if not _check(code.find("MODEL_NORMAL_MATRIX") >= 0, "Shader must use MODEL_NORMAL_MATRIX for non-uniform scale normals"): return
	if not _check(code.find("fluid_current3") >= 0 and code.find("sample_plasma") >= 0 and code.find("caustics") >= 0, "Selection shader must use zone-style plasma effect"): return
	if not _check(code.find("v_world_pos.yz * w.x") < 0, "Old broken UV averaging must be removed"): return
	if not _check(_has_uniform(mat.shader, "sel_color") and _has_uniform(mat.shader, "pattern_scale") and _has_uniform(mat.shader, "brightness") and _has_uniform(mat.shader, "target_luminance"), "Selection shader uniforms missing"): return

	ed._sel_glow = 1.25
	ed._sel_glow_col = Color(0.2, 0.9, 0.4, 1.0)
	ed._sel_glow_scale = 2.5
	var layer_btn := Button.new()
	var layer_sb := StyleBoxFlat.new()
	layer_btn.set_meta("sb", layer_sb)
	ed._layer_sel_btns.append(layer_btn)
	ed._update_sel_overlay_params()

	var u_col: Color = mat.get_shader_parameter("sel_color")
	var u_scale: float = float(mat.get_shader_parameter("pattern_scale"))
	var u_br: float = float(mat.get_shader_parameter("brightness"))
	if not _check(u_col.is_equal_approx(Color(0.2, 0.9, 0.4, 1.0)), "sel_color uniform not synced"): return
	if not _check(is_equal_approx(u_scale, 2.5), "pattern_scale uniform not synced"): return
	if not _check(is_equal_approx(u_br, clampf(0.35 + 1.25 * 1.6, 0.1, 3.0)), "brightness uniform not synced"): return
	if not _check(layer_sb.border_color.is_equal_approx(Color(0.2, 0.9, 0.4, 1.0)), "Layer selection border_color not synced"): return
	layer_btn.free()
	print("  ✅ Selection shader, uniforms & layer border sync OK")

	# 2. Проверка _mark_sel на всех типах узлов и глубине вложенности
	var single_mi := MeshInstance3D.new()
	single_mi.mesh = BoxMesh.new()
	ed._mark_sel(single_mi, true)
	if not _check(single_mi.material_overlay == mat, "_mark_sel(true) failed on single MeshInstance3D"): return
	ed._mark_sel(single_mi, false)
	if not _check(single_mi.material_overlay == null, "_mark_sel(false) failed on single MeshInstance3D"): return
	single_mi.free()

	var root_obj := StaticBody3D.new()
	var sub_grp := Node3D.new()
	var sub_deep := Node3D.new()
	var deep_mi := MeshInstance3D.new()
	var mmi := MultiMeshInstance3D.new()
	var lbl := Label3D.new()
	var cutter_wf := MeshInstance3D.new()
	cutter_wf.name = "cutter_wireframe"
	sub_deep.add_child(deep_mi)
	sub_grp.add_child(sub_deep)
	sub_grp.add_child(mmi)
	root_obj.add_child(sub_grp)
	root_obj.add_child(lbl)
	root_obj.add_child(cutter_wf)

	ed._mark_sel(root_obj, true)
	if not _check(deep_mi.material_overlay == mat, "_mark_sel(true) missed deeply nested MeshInstance3D"): return
	if not _check(mmi.material_overlay == mat, "_mark_sel(true) missed MultiMeshInstance3D"): return
	if not _check(lbl.material_overlay == null, "_mark_sel(true) must NOT apply overlay to Label3D"): return
	if not _check(cutter_wf.material_overlay == null, "_mark_sel(true) must NOT apply overlay to cutter_wireframe"): return

	ed._mark_sel(root_obj, false)
	if not _check(deep_mi.material_overlay == null and mmi.material_overlay == null, "_mark_sel(false) failed to clear nested overlays"): return
	root_obj.free()

	var dz := Node3D.new()
	dz.name = "DuelMarker_duel_zone_box"
	var dz_mi := MeshInstance3D.new()
	var dz_mat := StandardMaterial3D.new()
	dz_mi.material_override = dz_mat
	dz.add_child(dz_mi)
	ed._mark_sel(dz, true)
	if not _check(dz_mi.material_overlay == mat and is_equal_approx(dz_mat.albedo_color.a, 0.45), "DuelMarker highlight on failed"): return
	ed._mark_sel(dz, false)
	if not _check(dz_mi.material_overlay == null and is_equal_approx(dz_mat.albedo_color.a, 0.24), "DuelMarker highlight off failed"): return
	dz.free()
	print("  ✅ _mark_sel on all node types & depths OK")

	# 3. Проверка 3D-коробки выделения (H) и куба 2+ объектов (_sel_zone)
	ed._bs_mesh = MeshInstance3D.new()
	var bm := StandardMaterial3D.new()
	ed._bs_mesh.material_override = bm
	ed._bs_lines = MeshInstance3D.new()
	var lm := StandardMaterial3D.new()
	ed._bs_lines.material_override = lm
	ed._bs_color = Color(0.95, 0.25, 0.65, 1.0)
	ed._bs_alpha = 0.42
	ed._update_bs_appearance()
	if not _check(bm.albedo_color.is_equal_approx(Color(0.95, 0.25, 0.65, 0.42)), "3D box fill color/alpha not updated"): return
	if not _check(lm.albedo_color.is_equal_approx(Color(0.95, 0.25, 0.65, 0.74)), "3D box lines color/alpha not updated"): return
	ed._bs_mesh.free()
	ed._bs_lines.free()
	ed._bs_end()
	if not _check(ed._bs_mesh == null and ed._bs_lines == null, "_bs_end must clear mesh/lines references"): return

	ed._sel_zone = MeshInstance3D.new()
	var szm := StandardMaterial3D.new()
	ed._sel_zone.material_override = szm
	ed._sel_zone_color = Color(0.2, 0.9, 0.6, 1.0)
	ed._sel_zone_alpha = 0.26
	ed._update_sel_zone_appearance()
	if not _check(szm.albedo_color.is_equal_approx(Color(0.2, 0.9, 0.6, 0.26)), "Multi-select 2+ objects cube color/alpha not updated"): return
	ed._sel_zone.free()
	ed._sel_zone = null
	print("  ✅ 3D selection box (H) & 2+ objects cube appearance & cleanup OK")

	# 4. Проверка сохранения и загрузки настроек (с восстановлением исходных prefs)
	var orig_glow = CustomMapIO.pref_get("editor", "sel_glow", ed.SEL_GLOW_DEFAULT)
	var orig_col = CustomMapIO.pref_get("editor", "sel_color", ed.SEL_COLOR_DEFAULT)
	var orig_scale = CustomMapIO.pref_get("editor", "sel_scale", ed.SEL_SCALE_DEFAULT)
	var orig_sz_col = CustomMapIO.pref_get("editor", "sel_zone_color", ed.SEL_ZONE_COLOR_DEFAULT)
	var orig_sz_a = CustomMapIO.pref_get("editor", "sel_zone_alpha", ed.SEL_ZONE_ALPHA_DEFAULT)
	var orig_bs_col = CustomMapIO.pref_get("editor", "bs_color", ed.BS_COLOR_DEFAULT)
	var orig_bs_a = CustomMapIO.pref_get("editor", "bs_alpha", ed.BS_ALPHA_DEFAULT)

	ed._sel_glow = 0.75
	ed._sel_glow_col = Color(0.1, 0.95, 0.8)
	ed._sel_glow_scale = 1.85
	ed._sel_zone_color = Color(0.95, 0.4, 0.2)
	ed._sel_zone_alpha = 0.22
	ed._bs_color = Color(0.8, 0.3, 0.9)
	ed._bs_alpha = 0.34
	ed._save_prefs()

	var ed2 = MapEditorScript.new()
	ed2._load_prefs()
	var prefs_ok: bool = (
		is_equal_approx(ed2._sel_glow, 0.75)
		and ed2._sel_glow_col.is_equal_approx(Color(0.1, 0.95, 0.8))
		and is_equal_approx(ed2._sel_glow_scale, 1.85)
		and ed2._sel_zone_color.is_equal_approx(Color(0.95, 0.4, 0.2))
		and is_equal_approx(ed2._sel_zone_alpha, 0.22)
		and ed2._bs_color.is_equal_approx(Color(0.8, 0.3, 0.9))
		and is_equal_approx(ed2._bs_alpha, 0.34)
	)
	# Восстанавливаем исходные настройки пользователя
	CustomMapIO.pref_set("editor", "sel_glow", orig_glow, false)
	CustomMapIO.pref_set("editor", "sel_color", orig_col, false)
	CustomMapIO.pref_set("editor", "sel_scale", orig_scale, false)
	CustomMapIO.pref_set("editor", "sel_zone_color", orig_sz_col, false)
	CustomMapIO.pref_set("editor", "sel_zone_alpha", orig_sz_a, false)
	CustomMapIO.pref_set("editor", "bs_color", orig_bs_col, false)
	CustomMapIO.pref_set("editor", "bs_alpha", orig_bs_a, true)

	if not _check(prefs_ok, "Preferences save/load round-trip failed"): return
	ed.free()
	ed2.free()
	print("  ✅ Preferences round-trip OK (user prefs restored)")

	# 5. Проверка UI вкладки Настройки в map_editor.tscn (упрощённые ColorPicker + сбросы)
	var ed_scn := load("res://scenes/map_editor.tscn") as PackedScene
	if not _check(ed_scn != null, "map_editor.tscn failed to load"): return
	var ed_inst := ed_scn.instantiate()
	ed_inst._data = CustomMapIO.new_map("Test", "Tester")
	ed_inst._keys = ed_inst.KEY_DEFAULT.duplicate()
	ed_inst._build_ui()
	var cpbs := ed_inst.find_children("*", "ColorPickerButton", true, false)
	if not _check(cpbs.size() >= 3, "Expected at least 3 ColorPickerButtons in editor Settings UI, got %d" % cpbs.size()):
		ed_inst.free()
		return
	for cpb_n in cpbs:
		var pk := (cpb_n as ColorPickerButton).get_picker()
		if not _check(not pk.sliders_visible and not pk.color_modes_visible and not pk.presets_visible and not pk.hex_visible and pk.sampler_visible, "ColorPicker must hide sliders/modes/presets/hex and keep sampler"):
			ed_inst.free()
			return
	var reset_btns: Array[Button] = []
	for b in ed_inst.find_children("*", "Button", true, false):
		if b is Button:
			var btn := b as Button
			if btn.text == "Сброс" and (btn.tooltip_text.find("выделения") >= 0 or btn.tooltip_text.find("2+ объектов") >= 0):
				reset_btns.append(btn)
	if not _check(reset_btns.size() == 3, "Expected 3 Reset buttons for selection, 2+ cube, and H-box settings, got %d" % reset_btns.size()):
		ed_inst.free()
		return
	ed_inst._sel_glow = 2.0
	ed_inst._sel_glow_col = Color.RED
	ed_inst._sel_glow_scale = 3.0
	ed_inst._sel_zone_color = Color.BLUE
	ed_inst._sel_zone_alpha = 0.55
	ed_inst._bs_color = Color.GREEN
	ed_inst._bs_alpha = 0.65
	for rb in reset_btns:
		rb.pressed.emit()
	var reset_ok: bool = (
		is_equal_approx(ed_inst._sel_glow, ed_inst.SEL_GLOW_DEFAULT)
		and ed_inst._sel_glow_col.is_equal_approx(ed_inst.SEL_COLOR_DEFAULT)
		and is_equal_approx(ed_inst._sel_glow_scale, ed_inst.SEL_SCALE_DEFAULT)
		and ed_inst._sel_zone_color.is_equal_approx(ed_inst.SEL_ZONE_COLOR_DEFAULT)
		and is_equal_approx(ed_inst._sel_zone_alpha, ed_inst.SEL_ZONE_ALPHA_DEFAULT)
		and ed_inst._bs_color.is_equal_approx(ed_inst.BS_COLOR_DEFAULT)
		and is_equal_approx(ed_inst._bs_alpha, ed_inst.BS_ALPHA_DEFAULT)
	)
	# Восстанавливаем исходные настройки пользователя после нажатия Сброс
	CustomMapIO.pref_set("editor", "sel_glow", orig_glow, false)
	CustomMapIO.pref_set("editor", "sel_color", orig_col, false)
	CustomMapIO.pref_set("editor", "sel_scale", orig_scale, false)
	CustomMapIO.pref_set("editor", "sel_zone_color", orig_sz_col, false)
	CustomMapIO.pref_set("editor", "sel_zone_alpha", orig_sz_a, false)
	CustomMapIO.pref_set("editor", "bs_color", orig_bs_col, false)
	CustomMapIO.pref_set("editor", "bs_alpha", orig_bs_a, true)
	ed_inst.free()
	if not _check(reset_ok, "Reset buttons did not restore default selection/2+ cube/H-box settings"): return
	print("  ✅ Editor Settings UI controls (compact ColorPicker + sliders + 3 Resets) OK")

	print("\n🎉 ALL STAGE 2 VERIFICATION CHECKS PASSED!")
	quit(0)

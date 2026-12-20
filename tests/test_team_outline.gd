extends SceneTree

# ==============================================================================
# test_team_outline.gd — Этап 7
# Проверяет параметры командной обводки (Inverted Hull shader):
#   1. Наличие шейдера res://shaders/team_outline.gdshader
#   2. Толщина outline_width == 0.015 (1.5 см)
#   3. Цвета команд: Blue (#2F6BFF, alpha 0.70), Orange (#FF8A1F, alpha 0.70)
#   4. Применение обводки к мешам модели через next_pass
# Запуск: godot --headless --path . -s res://tests/test_team_outline.gd
# ==============================================================================

const DroneModelBuilderScript = preload("res://scripts/drone/drone_model_builder.gd")

var _pass := 0
var _fail := 0

func _initialize() -> void:
	print("=== test_team_outline START ===")
	_test_shader_file_exists()
	_test_outline_constants()
	_test_apply_outline()
	_report()

func _test_shader_file_exists() -> void:
	var file = FileAccess.open("res://shaders/team_outline.gdshader", FileAccess.READ)
	_assert(file != null, "team_outline.gdshader exists and is readable")
	if file:
		var content = file.get_as_text()
		_assert(content.contains("cull_front"), "Shader contains render_mode cull_front")
		_assert(content.contains("outline_width"), "Shader contains uniform outline_width")
		_assert(content.contains("VERTEX += NORMAL * outline_width"), "Shader contains vertex displacement")
		file.close()

func _test_outline_constants() -> void:
	_assert(is_equal_approx(DroneModelBuilderScript.OUTLINE_WIDTH, 0.015),
		"OUTLINE_WIDTH == 0.015 (got %f)" % DroneModelBuilderScript.OUTLINE_WIDTH)

	var col_blue = DroneModelBuilderScript.OUTLINE_COLORS.get("blue", Color.BLACK)
	var col_orange = DroneModelBuilderScript.OUTLINE_COLORS.get("orange", Color.BLACK)

	_assert(is_equal_approx(col_blue.a, 0.70), "Blue outline alpha ≈ 0.70 (got %f)" % col_blue.a)
	_assert(is_equal_approx(col_orange.a, 0.70), "Orange outline alpha ≈ 0.70 (got %f)" % col_orange.a)

	# Blue is predominantly blue (#2F6BFF)
	_assert(col_blue.b > col_blue.r and col_blue.b > 0.9,
		"Blue outline color is predominantly blue")
	# Orange is predominantly red/green (#FF8A1F)
	_assert(col_orange.r > 0.9 and col_orange.g > 0.4 and col_orange.b < 0.2,
		"Orange outline color matches #FF8A1F")

func _test_apply_outline() -> void:
	var model = DroneModelBuilderScript.build("hybrid")
	_assert(model != null, "Hybrid model built")

	DroneModelBuilderScript.apply_team_outline(model, "blue")

	var found_next_pass := false
	for child in model.get_children():
		if child is MeshInstance3D:
			var mi: MeshInstance3D = child
			if mi.material_override and mi.material_override.next_pass != null:
				found_next_pass = true
				var sm: ShaderMaterial = mi.material_override.next_pass as ShaderMaterial
				_assert(sm != null, "next_pass is ShaderMaterial")
				if sm:
					var col = sm.get_shader_parameter("outline_color")
					_assert(col is Color and is_equal_approx(col.a, 0.70),
						"Shader parameter outline_color alpha == 0.70")
				break

	_assert(found_next_pass, "At least one mesh in model has next_pass outline shader assigned")
	model.queue_free()

func _assert(condition: bool, msg: String) -> void:
	if condition:
		_pass += 1
		print("  PASS: %s" % msg)
	else:
		_fail += 1
		printerr("  FAIL: %s" % msg)

func _report() -> void:
	print("=== RESULT: %d passed, %d failed ===" % [_pass, _fail])
	if _fail == 0:
		print("ALL TESTS PASSED ✓")
		quit(0)
	else:
		quit(1)

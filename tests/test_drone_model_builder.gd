extends SceneTree

# ==============================================================================
# test_drone_model_builder.gd — Этап 6
# Проверяет сборщик моделей дронов:
#   1. Пропорции масштаба: Молния 0.85, Гибрид 1.00, Танк 1.20
#   2. Базовые цвета корпусов: #EDBB2B, #1E1E22, #2A5A1A
#   3. Эмблемы: ⚡, ☯, 🪖
#   4. Корректность сборки X-рамы и 4 пропеллеров
# Запуск: godot --headless --path . -s res://tests/test_drone_model_builder.gd
# ==============================================================================

const DroneModelBuilderScript = preload("res://scripts/drone/drone_model_builder.gd")

var _pass := 0
var _fail := 0

func _initialize() -> void:
	print("=== test_drone_model_builder START ===")
	_test_class_scales()
	_test_class_colors()
	_test_class_emblems()
	_test_model_build_nodes()
	_report()

func _test_class_scales() -> void:
	_assert(is_equal_approx(DroneModelBuilderScript.get_class_scale("lightning"), 0.85),
		"Lightning scale == 0.85 (got %f)" % DroneModelBuilderScript.get_class_scale("lightning"))
	_assert(is_equal_approx(DroneModelBuilderScript.get_class_scale("hybrid"), 1.00),
		"Hybrid scale == 1.00 (got %f)" % DroneModelBuilderScript.get_class_scale("hybrid"))
	_assert(is_equal_approx(DroneModelBuilderScript.get_class_scale("tank"), 1.20),
		"Tank scale == 1.20 (got %f)" % DroneModelBuilderScript.get_class_scale("tank"))

func _test_class_colors() -> void:
	var col_l = DroneModelBuilderScript.get_class_color("lightning")
	var col_h = DroneModelBuilderScript.get_class_color("hybrid")
	var col_t = DroneModelBuilderScript.get_class_color("tank")

	_assert(col_l.to_html(false).to_upper() == "EDBB2B",
		"Lightning color == #EDBB2B (got %s)" % col_l.to_html(false))
	_assert(col_h.to_html(false).to_upper() == "1E1E22",
		"Hybrid color == #1E1E22 (got %s)" % col_h.to_html(false))
	_assert(col_t.to_html(false).to_upper() == "2A5A1A",
		"Tank color == #2A5A1A (got %s)" % col_t.to_html(false))

func _test_class_emblems() -> void:
	_assert(DroneModelBuilderScript.get_class_emblem("lightning") == "⚡",
		"Lightning emblem == ⚡")
	_assert(DroneModelBuilderScript.get_class_emblem("hybrid") == "☯",
		"Hybrid emblem == ☯")
	_assert(DroneModelBuilderScript.get_class_emblem("tank") == "🪖",
		"Tank emblem == 🪖")

func _test_model_build_nodes() -> void:
	for cid in ["lightning", "hybrid", "tank"]:
		var model = DroneModelBuilderScript.build(cid)
		_assert(model != null, "Model for %s built successfully" % cid)
		_assert(model.get_meta("class_id") == cid, "Model meta class_id == %s" % cid)

		var expected_scale = DroneModelBuilderScript.get_class_scale(cid)
		_assert(is_equal_approx(model.scale.x, expected_scale),
			"Model %s root scale.x == %f" % [cid, expected_scale])

		# Проверяем наличие эмблемы
		var emblem = model.get_node_or_null("EmblemDecal")
		_assert(emblem != null, "Model %s has EmblemDecal" % cid)
		if emblem:
			_assert(emblem.text == DroneModelBuilderScript.get_class_emblem(cid),
				"Emblem text matches for %s" % cid)

		# Проверяем наличие 4 пропеллеров
		var props = model.get_meta("props")
		_assert(props is Array and props.size() == 4,
			"Model %s has 4 propellers" % cid)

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

extends SceneTree

# ==============================================================================
# test_teammate_nametags.gd — Этап 8
# Проверяет логику масштабирования шрифта никнеймов и X-Ray союзников:
#   1. Константы: NICK_NEAR_DIST (15), NICK_FAR_DIST (120), NICK_HIDE_DIST (120)
#   2. Размеры: NICK_MAX_SIZE (18), NICK_MIN_VISIBLE_SIZE (8)
#   3. Функция calculate_nick_font_size(dist):
#      - dist <= 15.0  -> 18.0
#      - 15.0 < dist < 120.0 -> плавный спад от 18.0 до 8.0
#      - dist > 120.0 -> 0 (скрывается)
#   4. X-Ray силуэт:
#      - Для союзника: xray_mesh.visible == true, no_depth_test == true
#      - Для противника: xray_mesh.visible == false, no_depth_test == false
# Запуск: godot --headless --path . -s res://tests/test_teammate_nametags.gd
# ==============================================================================

const RemoteDroneProxyScript = preload("res://scripts/world/remote_drone_proxy.gd")

var _pass := 0
var _fail := 0

func _initialize() -> void:
	print("=== test_teammate_nametags START ===")
	_test_constants()
	_test_font_size_scaling()
	_test_teammate_xray_behavior()
	_report()

func _test_constants() -> void:
	_assert(is_equal_approx(RemoteDroneProxyScript.NICK_NEAR_DIST, 15.0),
		"NICK_NEAR_DIST == 15.0 (got %f)" % RemoteDroneProxyScript.NICK_NEAR_DIST)
	_assert(is_equal_approx(RemoteDroneProxyScript.NICK_FAR_DIST, 120.0),
		"NICK_FAR_DIST == 120.0 (got %f)" % RemoteDroneProxyScript.NICK_FAR_DIST)
	_assert(is_equal_approx(RemoteDroneProxyScript.NICK_HIDE_DIST, 120.0),
		"NICK_HIDE_DIST == 120.0 (got %f)" % RemoteDroneProxyScript.NICK_HIDE_DIST)
	_assert(is_equal_approx(RemoteDroneProxyScript.NICK_MAX_SIZE, 18.0),
		"NICK_MAX_SIZE == 18.0 (got %f)" % RemoteDroneProxyScript.NICK_MAX_SIZE)
	_assert(is_equal_approx(RemoteDroneProxyScript.NICK_MIN_VISIBLE_SIZE, 8.0),
		"NICK_MIN_VISIBLE_SIZE == 8.0 (got %f)" % RemoteDroneProxyScript.NICK_MIN_VISIBLE_SIZE)
	_assert(RemoteDroneProxyScript.TEAMMATE_XRAY_ENABLED == true,
		"TEAMMATE_XRAY_ENABLED == true")

func _test_font_size_scaling() -> void:
	# 1. Близкая дистанция (0..15 м) -> 18 px
	var sz_near = RemoteDroneProxyScript.calculate_nick_font_size(5.0)
	_assert(is_equal_approx(sz_near, 18.0),
		"dist 5m: size == 18.0 (got %f)" % sz_near)

	var sz_boundary_near = RemoteDroneProxyScript.calculate_nick_font_size(15.0)
	_assert(is_equal_approx(sz_boundary_near, 18.0),
		"dist 15m: size == 18.0 (got %f)" % sz_boundary_near)

	# 2. Средняя дистанция (15..120 м) -> монотонный спад
	var sz_mid = RemoteDroneProxyScript.calculate_nick_font_size(67.5) # ровно середина (15 + 105/2)
	_assert(is_equal_approx(sz_mid, 13.0),
		"dist 67.5m (midpoint): size == 13.0 (got %f)" % sz_mid)
	_assert(sz_mid < 18.0 and sz_mid > 8.0,
		"midpoint size is strictly between MAX and MIN")

	# 3. Дальняя граница (120 м) -> 8 px
	var sz_far = RemoteDroneProxyScript.calculate_nick_font_size(120.0)
	_assert(is_equal_approx(sz_far, 8.0),
		"dist 120m: size == 8.0 (got %f)" % sz_far)

	# 4. За пределами видимости (>120 м) -> 0 (скрыт)
	var sz_hidden = RemoteDroneProxyScript.calculate_nick_font_size(121.0)
	_assert(is_equal_approx(sz_hidden, 0.0),
		"dist 121m: size == 0.0 (got %f)" % sz_hidden)

	var sz_far_away = RemoteDroneProxyScript.calculate_nick_font_size(300.0)
	_assert(is_equal_approx(sz_far_away, 0.0),
		"dist 300m: size == 0.0 (got %f)" % sz_far_away)

func _test_teammate_xray_behavior() -> void:
	var proxy = RemoteDroneProxyScript.new()
	root.add_child(proxy)
	proxy.set_player_info(10, "TeammateAce", "blue", "hybrid")

	# Союзник: X-Ray активен, name_label no_depth_test == true
	proxy.set_is_teammate(true)
	_assert(proxy.xray_mesh != null, "Proxy has xray_mesh")
	_assert(proxy.xray_mesh.visible == true, "Teammate xray_mesh is visible")
	_assert(proxy.name_label.no_depth_test == true, "Teammate name tag has no_depth_test == true")

	# Противник: X-Ray скрыт, сквозь стены НЕ видно
	proxy.set_is_teammate(false)
	_assert(proxy.xray_mesh.visible == false, "Enemy xray_mesh is HIDDEN")
	_assert(proxy.name_label.no_depth_test == false, "Enemy name tag has no_depth_test == false")

	proxy.queue_free()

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

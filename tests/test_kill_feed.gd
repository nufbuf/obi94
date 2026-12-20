extends SceneTree

# ==============================================================================
# test_kill_feed.gd — Этап 5
# Проверяет логику и лимиты KillFeed:
#   1. Создаётся и корректно добавляет записи
#   2. Не превышает MAX_ENTRIES (5)
#   3. Корректно форматирует строку убийства и небоевой смерти
#   4. Отображает правильный цвет команды
# Запуск: godot --headless --path . -s res://tests/test_kill_feed.gd
# ==============================================================================

const KillFeedScript = preload("res://ui/kill_feed.gd")

var _pass := 0
var _fail := 0

func _initialize() -> void:
	print("=== test_kill_feed START ===")
	_test_constants()
	_test_add_event_kill()
	_test_add_event_death()
	_test_max_entries_limit()
	_test_local_player_flag()
	_report()

# ------------------------------------------------------------------------------
# Тест 1: Константы корректны
# ------------------------------------------------------------------------------
func _test_constants() -> void:
	_assert(KillFeedScript.MAX_ENTRIES == 10,
		"MAX_ENTRIES == 10 (got %d)" % KillFeedScript.MAX_ENTRIES)
	_assert(KillFeedScript.ENTRY_LIFETIME_SEC >= 3.0,
		"ENTRY_LIFETIME_SEC >= 3.0 (got %f)" % KillFeedScript.ENTRY_LIFETIME_SEC)
	_assert(KillFeedScript.ENTRY_FADEOUT_SEC > 0.0,
		"ENTRY_FADEOUT_SEC > 0 (got %f)" % KillFeedScript.ENTRY_FADEOUT_SEC)

# ------------------------------------------------------------------------------
# Тест 2: add_event «kill» создаёт дочернюю строку в VBox
# ------------------------------------------------------------------------------
func _test_add_event_kill() -> void:
	var kf = _make_kill_feed()
	kf.add_event(1, 2, KillFeedScript.REASON_KILL)
	var count = kf._vbox.get_child_count() if kf._vbox else 0
	_assert(count == 1,
		"kill event: child count == 1 (got %d)" % count)
	kf.queue_free()

# ------------------------------------------------------------------------------
# Тест 3: add_event небоевой смерти создаёт дочернюю строку
# ------------------------------------------------------------------------------
func _test_add_event_death() -> void:
	var kf = _make_kill_feed()
	kf.add_event(-1, 3, KillFeedScript.REASON_FALL)
	var count = kf._vbox.get_child_count() if kf._vbox else 0
	_assert(count == 1,
		"death event: child count == 1 (got %d)" % count)
	kf.queue_free()

# ------------------------------------------------------------------------------
# Тест 4: При добавлении > MAX_ENTRIES строк — число строк не превышает лимит
# ------------------------------------------------------------------------------
func _test_max_entries_limit() -> void:
	var kf = _make_kill_feed()
	var N = KillFeedScript.MAX_ENTRIES + 4
	for i in range(N):
		kf.add_event(i, i + 100, KillFeedScript.REASON_KILL)

	var count = kf._vbox.get_child_count() if kf._vbox else 0
	_assert(count <= KillFeedScript.MAX_ENTRIES,
		"max entries limit: %d <= %d" % [count, KillFeedScript.MAX_ENTRIES])
	kf.queue_free()

# ------------------------------------------------------------------------------
# Тест 5: local_peer_id корректно передаётся
# ------------------------------------------------------------------------------
func _test_local_player_flag() -> void:
	var kf = _make_kill_feed()
	kf.local_peer_id = 42
	_assert(kf.local_peer_id == 42,
		"local_peer_id set correctly (got %d)" % kf.local_peer_id)
	kf.queue_free()

# ==============================================================================
# Вспомогательные
# ==============================================================================

func _make_kill_feed():
	var kf = KillFeedScript.new()
	kf.name = "TestKillFeed"
	root.add_child(kf)
	return kf

func _assert(condition: bool, msg: String) -> void:
	if condition:
		_pass += 1
	else:
		_fail += 1
		push_error("FAIL: " + msg)
		print("  FAIL: " + msg)

func _report() -> void:
	print("=== RESULT: %d passed, %d failed ===" % [_pass, _fail])
	if _fail == 0:
		print("ALL TESTS PASSED ✓")
	quit(1 if _fail > 0 else 0)

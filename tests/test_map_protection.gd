extends SceneTree

# ==============================================================================
# test_map_protection.gd: Проверка опциональной защиты карт (Этап 2)
# ==============================================================================

const IO = preload("res://scripts/maps/custom_map_io.gd")
const AuthorCrypto = preload("res://scripts/maps/author_crypto.gd")

func _fail(msg: String) -> void:
	printerr("❌ FAIL: " + msg)
	quit(1)

func _init() -> void:
	print("\n" + "=".repeat(50))
	print("   TESTING MAP PROTECTION (STAGE 2)")
	print("=".repeat(50))

	var test_path := "user://test_protected_map.obimap"
	_cleanup(test_path)

	var my_id: String = AuthorCrypto.get_my_author_id()
	if my_id.is_empty():
		_fail("my_id is empty")
		return

	# 1. Новая карта по умолчанию создаётся с защитой (protected == true)
	var m_def: Dictionary = IO.new_map("TestDefault", "Tester")
	if not bool(m_def.get("protected", false)):
		_fail("Expected new_map to have protected == true by default")
		return

	# 2. Незащищённая карта (когда автор явно выключил галочку)
	var m_unprot: Dictionary = IO.new_map("TestUnprot", "Tester")
	m_unprot["protected"] = false
	m_unprot["objects"] = [{"type": "block", "pos": [0.0, 1.0, 0.0], "rot": [0.0, 0.0, 0.0], "scale": [1.0, 1.0, 1.0], "color": [0.5, 0.5, 0.5]}]
	if not IO.write_map(test_path, m_unprot, true, false):
		_fail("write_map unprotected failed")
		return
	var r_unprot: Dictionary = IO.read_map(test_path)
	if str(r_unprot.get("_sig_status", "")) != AuthorCrypto.SIG_UNSIGNED:
		_fail("Expected unsigned, got: " + str(r_unprot.get("_sig_status", "")))
		return
	if IO.is_foreign_protected(r_unprot, "OTHER_ID_123"):
		_fail("Unprotected map must not be foreign locked")
		return
	print("✅ Test 1 PASS: Unprotected map saves/loads as unsigned")

	# 2. Защищённая карта
	var m_prot: Dictionary = r_unprot.duplicate(true)
	m_prot["protected"] = true
	if not IO.write_map(test_path, m_prot, true, false):
		_fail("write_map protected failed")
		return
	var r_prot: Dictionary = IO.read_map(test_path)
	if str(r_prot.get("_sig_status", "")) != AuthorCrypto.SIG_VALID:
		_fail("Expected valid signature, got: " + str(r_prot.get("_sig_status", "")))
		return
	if str(r_prot.get("_author_id", "")) != my_id:
		_fail("Expected author_id " + my_id + ", got: " + str(r_prot.get("_author_id", "")))
		return
	if not bool(r_prot.get("protected", false)):
		_fail("Expected protected == true")
		return
	if IO.get_map_code(r_prot).is_empty():
		_fail("Expected non-empty map code")
		return
	if IO.is_foreign_protected(r_prot, my_id):
		_fail("Own protected map must not be foreign locked")
		return
	if not IO.is_foreign_protected(r_prot, "OTHER_AUTHOR"):
		_fail("Foreign protected map must be locked for another author")
		return
	print("✅ Test 2 PASS: Protected map signed, verified, and foreign-locked for others (code=" + IO.get_map_code(r_prot) + ")")

	_cleanup(test_path)
	print("\n🎉 ALL MAP PROTECTION TESTS PASSED")
	quit(0)

func _cleanup(user_path: String) -> void:
	if FileAccess.file_exists(user_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(user_path))

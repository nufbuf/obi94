extends SceneTree

# ==============================================================================
# test_author_crypto.gd: Проверка AuthorCrypto и подписи в ObiContainer
# ==============================================================================

const AuthorCryptoScript = preload("res://scripts/maps/author_crypto.gd")
const ObiContainerScript = preload("res://scripts/maps/obi_container.gd")

func _fail(msg: String) -> void:
	printerr("❌ FAIL: " + msg)
	quit(1)

func _init() -> void:
	print("\n" + "=".repeat(50))
	print("   TESTING AUTHOR CRYPTO & OBICONTAINER SIGNATURES")
	print("=".repeat(50))

	var key1_path := "user://test_author_key_1.key"
	var key2_path := "user://test_author_key_2.key"
	_cleanup(key1_path)
	_cleanup(key2_path)
	AuthorCryptoScript.clear_cache()

	# 1. Базовый selftest ObiContainer не сломан
	var st: String = ObiContainerScript.selftest()
	if st != "OK":
		_fail("ObiContainer.selftest() failed: " + st)
		return
	print("✅ Test 1 PASS: ObiContainer.selftest() == OK")

	# 2. Генерация и повторная загрузка ключа дают тот же author_id
	var k1: CryptoKey = AuthorCryptoScript.get_or_create_key(key1_path)
	if k1 == null:
		_fail("get_or_create_key returned null")
		return
	var id1: String = AuthorCryptoScript.author_id_from_pub(AuthorCryptoScript.export_public_pem(k1))
	if id1.length() != AuthorCryptoScript.AUTHOR_ID_LEN:
		_fail("Unexpected author_id length: " + str(id1.length()))
		return
	AuthorCryptoScript.clear_cache()
	var k1_reloaded: CryptoKey = AuthorCryptoScript.get_or_create_key(key1_path)
	var id1_reloaded: String = AuthorCryptoScript.author_id_from_pub(AuthorCryptoScript.export_public_pem(k1_reloaded))
	if id1 != id1_reloaded:
		_fail("author_id changed after reload")
		return
	print("✅ Test 2 PASS: Key generation & reload stable, author_id=" + AuthorCryptoScript.format_code(id1))

	# 3. Неподписанный контейнер
	var payload := {"name": "Arena", "creator": "TestPilot", "objects": [{"type": "block", "pos": [0, 0, 0]}]}
	var unsigned_bytes: PackedByteArray = ObiContainerScript.pack("map", payload, {"name": "Arena"})
	var u_unsigned: Dictionary = ObiContainerScript.unpack(unsigned_bytes)
	if not bool(u_unsigned["ok"]):
		_fail("Failed to unpack unsigned container: " + str(u_unsigned["err"]))
		return
	if str(u_unsigned["sig_status"]) != AuthorCryptoScript.SIG_UNSIGNED:
		_fail("Expected unsigned, got: " + str(u_unsigned["sig_status"]))
		return
	if str(u_unsigned["content_sha"]).length() != 64:
		_fail("Expected 64-char SHA-256 content_sha")
		return
	print("✅ Test 3 PASS: Unsigned container unpacks as 'unsigned'")

	# 4. Подписанный контейнер
	var signed_bytes: PackedByteArray = ObiContainerScript.pack("map", payload, {"name": "Arena"}, k1)
	var u_signed: Dictionary = ObiContainerScript.unpack(signed_bytes)
	if not bool(u_signed["ok"]):
		_fail("Failed to unpack signed container: " + str(u_signed["err"]))
		return
	if str(u_signed["sig_status"]) != AuthorCryptoScript.SIG_VALID:
		_fail("Expected valid signature, got: " + str(u_signed["sig_status"]))
		return
	if str(u_signed["author_id"]) != id1:
		_fail("Expected author_id " + id1 + ", got: " + str(u_signed["author_id"]))
		return
	print("✅ Test 4 PASS: Signed container unpacks as 'valid' with matching author_id")

	# 5. Обнаружение подмены author_id в meta
	var bad_meta_aid: Dictionary = (u_signed["meta"] as Dictionary).duplicate()
	bad_meta_aid["author_id"] = "000000000000"
	var res_bad_aid: Dictionary = ObiContainerScript.verify_meta("map", str(u_signed["content_sha"]), bad_meta_aid)
	if str(res_bad_aid["sig_status"]) != AuthorCryptoScript.SIG_INVALID:
		_fail("Tampered author_id was not rejected")
		return
	print("✅ Test 5 PASS: Tampered author_id rejected as 'invalid'")

	# 6. Обнаружение подмены содержимого (секретный проход / лишний объект) при сохранении чужой подписи
	var tampered_payload := {"name": "Arena", "creator": "TestPilot", "objects": [{"type": "block", "pos": [0, 0, 0]}, {"type": "block", "pos": [1, 0, 0]}]}
	var tampered_sha: String = ObiContainerScript.hash_bytes(var_to_bytes(tampered_payload))
	var res_tampered_body: Dictionary = ObiContainerScript.verify_meta("map", tampered_sha, u_signed["meta"])
	if str(res_tampered_body["sig_status"]) != AuthorCryptoScript.SIG_INVALID:
		_fail("Tampered payload was not rejected")
		return
	print("✅ Test 6 PASS: Tampered payload rejected as 'invalid'")

	# 7. Обнаружение подмены типа контейнера (part вместо map) и подмены подписи чужим ключом
	var res_bad_kind: Dictionary = ObiContainerScript.verify_meta("part", str(u_signed["content_sha"]), u_signed["meta"])
	if str(res_bad_kind["sig_status"]) != AuthorCryptoScript.SIG_INVALID:
		_fail("Wrong container kind was not rejected")
		return
	AuthorCryptoScript.clear_cache()
	var k2: CryptoKey = AuthorCryptoScript.get_or_create_key(key2_path)
	var bad_meta_sig: Dictionary = (u_signed["meta"] as Dictionary).duplicate()
	bad_meta_sig["sig"] = AuthorCryptoScript.sign_content("map", str(u_signed["content_sha"]), k2)
	var res_bad_sig: Dictionary = ObiContainerScript.verify_meta("map", str(u_signed["content_sha"]), bad_meta_sig)
	if str(res_bad_sig["sig_status"]) != AuthorCryptoScript.SIG_INVALID:
		_fail("Signature from another key was not rejected")
		return
	print("✅ Test 7 PASS: Wrong kind & foreign signature rejected as 'invalid'")

	_cleanup(key1_path)
	_cleanup(key2_path)
	AuthorCryptoScript.clear_cache()
	print("\n🎉 ALL AUTHOR CRYPTO TESTS PASSED")
	quit(0)

func _cleanup(user_path: String) -> void:
	if FileAccess.file_exists(user_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(user_path))

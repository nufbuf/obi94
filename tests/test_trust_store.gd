extends SceneTree

# ==============================================================================
# test_trust_store.gd: Проверка базы доверия при первом контакте (Этап 4)
# ==============================================================================

const TrustStoreScript = preload("res://scripts/maps/trust_store.gd")
const AuthorCryptoScript = preload("res://scripts/maps/author_crypto.gd")

func _fail(msg: String) -> void:
	printerr("❌ FAIL: " + msg)
	quit(1)

func _init() -> void:
	print("\n" + "=".repeat(50))
	print("   TESTING TRUST STORE (STAGE 4)")
	print("=".repeat(50))

	var db_path := "user://test_trusted_authors.json"
	TrustStoreScript.clear_all(db_path)

	# 1. Первый контакт запоминает карту
	var r1: Dictionary = TrustStoreScript.check_and_remember("map", "ProArena", "Vasya", AuthorCryptoScript.SIG_VALID, "AAAA1111BBBB", "sha_v1", true, db_path)
	if bool(r1["conflict"]) or not bool(r1["first_seen"]):
		_fail("First contact should succeed with first_seen=true")
		return
	print("✅ Test 1 PASS: First contact remembered")

	# 2. Тот же автор обновил карту (тот же author_id, новый sha) -> не конфликт, updated=true
	var r2: Dictionary = TrustStoreScript.check_and_remember("map", "ProArena", "Vasya", AuthorCryptoScript.SIG_VALID, "AAAA1111BBBB", "sha_v2", true, db_path)
	if bool(r2["conflict"]) or not bool(r2["updated"]):
		_fail("Same author update should set updated=true without conflict")
		return
	print("✅ Test 2 PASS: Same author update allowed")

	# 3. Самозванец с тем же названием и именем автора, но другим ID -> конфликт!
	var r3: Dictionary = TrustStoreScript.check_and_remember("map", "ProArena", "Vasya", AuthorCryptoScript.SIG_VALID, "CCCC2222DDDD", "sha_fake", true, db_path)
	if not bool(r3["conflict"]):
		_fail("Different author_id with same map name must trigger conflict")
		return
	print("✅ Test 3 PASS: Imposter author_id detected as conflict")

	# 4. Хост снял подпись с известной подписанной карты -> конфликт!
	var r4: Dictionary = TrustStoreScript.check_and_remember("map", "ProArena", "Vasya", AuthorCryptoScript.SIG_UNSIGNED, "", "sha_unsigned", false, db_path)
	if not bool(r4["conflict"]):
		_fail("Stripped signature must trigger conflict")
		return
	print("✅ Test 4 PASS: Stripped signature detected as conflict")

	# 5. Нарушенная подпись -> конфликт!
	var r5: Dictionary = TrustStoreScript.check_and_remember("part", "SomePack", "Petya", AuthorCryptoScript.SIG_INVALID, "", "sha_bad", true, db_path)
	if not bool(r5["conflict"]):
		_fail("Invalid signature must trigger conflict")
		return
	print("✅ Test 5 PASS: Invalid signature detected as conflict")

	TrustStoreScript.clear_all(db_path)
	print("\n🎉 ALL TRUST STORE TESTS PASSED")
	quit(0)

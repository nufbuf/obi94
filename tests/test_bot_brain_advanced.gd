extends SceneTree

const BotBrain = preload("res://scripts/bots/bot_brain.gd")

func _init() -> void:
	print("--- Running Test Bot Brain Advanced v3 (Strict Speeds & Dynamic Bounds) ---")

	# Test 1: DIFF configs have 3 tiers
	assert(BotBrain.DIFF.size() == 3, "Must have exactly 3 difficulty tiers")
	for i in range(3):
		var cfg = BotBrain.DIFF[i]
		assert("door_sense" in cfg, "Tier %d missing door_sense" % i)
		assert("panic_time" in cfg, "Tier %d missing panic_time" % i)
		assert("speed" in cfg, "Tier %d missing speed" % i)
		assert("accel" in cfg, "Tier %d missing accel" % i)
		assert("lead" in cfg, "Tier %d missing lead" % i)
		print("✓ Tier %d cfg verified: speed=%.1f m/s, accel=%.1f m/s², think=%.2fs, door_sense=%s, lead=%.2f" % [
			i, cfg["speed"], cfg["accel"], cfg["think"], cfg["door_sense"], cfg["lead"]
		])

	# Test 2: Speed hierarchy and human ceiling limit (max speed <= 33.0 m/s)
	var easy = BotBrain.DIFF[0]
	var med = BotBrain.DIFF[1]
	var pro = BotBrain.DIFF[2]
	assert(easy["speed"] <= 18.0, "Easy speed should be <= 18 m/s")
	assert(med["speed"] <= 26.0, "Medium speed should be <= 26 m/s")
	assert(pro["speed"] <= 33.0, "Pro speed MUST NOT exceed human flight ceiling 33 m/s")
	assert(easy["speed"] < med["speed"], "Easy speed < Med speed")
	assert(med["speed"] < pro["speed"], "Med speed < Pro speed")
	print("✓ Speed hierarchy and ceiling verified: Easy (%.1f) < Med (%.1f) < Pro (%.1f <= 33.0)" % [easy["speed"], med["speed"], pro["speed"]])

	# Test 3: Brain instantiation and methods
	var brain = BotBrain.new()
	assert(brain.has_method("setup"), "Missing setup method")
	assert(brain.has_method("_get_bmin"), "Missing _get_bmin method")
	assert(brain.has_method("_get_bmax"), "Missing _get_bmax method")
	assert(brain.has_method("_attack_target"), "Missing _attack_target method")
	
	var bmin: Vector3 = brain._get_bmin()
	var bmax: Vector3 = brain._get_bmax()
	assert(bmin.x < -27.0, "BMIN.x should expand beyond -27.0 to actual arena wall (got %.1f)" % bmin.x)
	assert(bmax.x > 27.0, "BMAX.x should expand beyond +27.0 to actual arena wall (got %.1f)" % bmax.x)
	assert(bmin.y <= 0.35, "BMIN.y should allow reaching down to floor ball (got %.2f)" % bmin.y)
	print("✓ Dynamic arena bounds verified (X: [%.1f, %.1f], Y_min: %.2f)" % [bmin.x, bmax.x, bmin.y])

	brain.free()
	print("========================================")
	print("   ALL BOT BRAIN TESTS PASSED (v3)      ")
	print("========================================")
	quit(0)

extends SceneTree

const GameRules = preload("res://autoload/game_rules.gd")

func _init() -> void:
	print("--- Running test_impact_damage.gd ---")
	var expected_table = [
		{"v": 3.5, "hp": 0.0},
		{"v": 4.0, "hp": 0.0},
		{"v": 4.5, "hp": 1.00},
		{"v": 5.0, "hp": 2.33},
		{"v": 6.0, "hp": 5.75},
		{"v": 8.0, "hp": 14.15},
		{"v": 10.0, "hp": 23.97},
		{"v": 14.0, "hp": 46.57},
		{"v": 18.0, "hp": 72.13},
		{"v": 22.0, "hp": 100.00}
	]

	for entry in expected_table:
		var dmg = GameRules.calculate_impact_damage(entry["v"])
		var expected = entry["hp"]
		var diff = abs(dmg - expected)
		print("  v = %.1f m/s -> dmg = %.2f (expected %.2f, diff = %.4f)" % [entry["v"], dmg, expected, diff])
		assert(diff <= 0.05, "Impact damage mismatch at v=%.1f: got %.2f, expected %.2f" % [entry["v"], dmg, expected])

	print("✓ test_impact_damage.gd PASSED")
	quit(0)

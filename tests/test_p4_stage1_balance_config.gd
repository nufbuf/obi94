extends SceneTree

# ==============================================================================
# Unit Test: P4 Stage 1 — Единый конфиг баланса (GameRules) и аудит таймингов
# ==============================================================================

const GameRules = preload("res://autoload/game_rules.gd")
const DamageModel = preload("res://core/damage_model.gd")
const BallController = preload("res://game/ball_controller.gd")
const BallRescueSystem = preload("res://game/ball/ball_rescue_system.gd")
const BotBrain = preload("res://scripts/bots/bot_brain.gd")
const TeamScoreManager = preload("res://scripts/autoload/team_score_manager.gd")
const RoomZone = preload("res://scripts/world/room_zone.gd")
const DroneReplay = preload("res://scripts/drone/drone_replay.gd")
const PlayerState = preload("res://game/player_state.gd")

var _failed: int = 0


func _check(cond: bool, ok_msg: String, fail_msg: String) -> void:
	if cond:
		print("✓ %s" % ok_msg)
	else:
		printerr("❌ %s" % fail_msg)
		_failed += 1


func _init() -> void:
	print("==================================================")
	print("   TESTING P4 STAGE 1: UNIFIED BALANCE CONFIG     ")
	print("==================================================")
	await process_frame

	# --------------------------------------------------------------------------
	# 1. Ключевые константы всех 9 секций GameRules
	# --------------------------------------------------------------------------
	print("\n--- 1. GameRules 9 Sections & Canonical Constants ---")
	_check(
		GameRules.GAME_NAME == "FPV Football" and is_equal_approx(GameRules.RAID_MULTIPLIER, 1.75),
		"Section 1 (Metadata/Modes): GAME_NAME and RAID_MULTIPLIER preserved",
		"Section 1 mismatch"
	)
	_check(
		is_equal_approx(GameRules.FLIGHT_MAX_THRUST, 102.6)
		and is_equal_approx(GameRules.DRONE_PAUSE_DAMPING_RATE, 2.424)
		and is_equal_approx(GameRules.DRONE_DISARMED_FLOOR_DECEL, 20.0)
		and is_equal_approx(GameRules.DRONE_FLYBY_MIN_REL_SPEED, 16.0),
		"Section 2 (Drone Physics/Flyby/Floor): constants present and exact",
		"Section 2 mismatch"
	)
	_check(
		is_equal_approx(GameRules.DRONE_BOUNCE, 0.30)
		and is_equal_approx(GameRules.DRONE_BOUNCE_THRESHOLD_SPEED, 1.8)
		and is_equal_approx(GameRules.DRONE_WALL_FRICTION, 0.55)
		and is_equal_approx(GameRules.DRONE_SAFE_TOUCH_SPEED, 4.0)
		and is_equal_approx(GameRules.PLASMA_BARRIER_COOLDOWN_SEC, 0.25),
		"Section 3 (Collisions/Damage/Plasma): constants present and exact",
		"Section 3 mismatch"
	)
	_check(
		is_equal_approx(GameRules.MATCH_DEFAULT_DURATION_SEC, 600.0)
		and is_equal_approx(GameRules.INFINITE_SWAP_INTERVAL_SEC, 300.0)
		and is_equal_approx(GameRules.RESPAWN_DELAY_SEC, 10.0)
		and is_equal_approx(GameRules.RESPAWN_INVULNERABILITY_SEC, 1.5)
		and is_equal_approx(GameRules.REPLAY_TOTAL_SEC, 8.0)
		and is_equal_approx(GameRules.REPLAY_SLOWMO_END_SEC, 6.5),
		"Section 4 (Match/Respawn/Replay): constants present and exact",
		"Section 4 mismatch"
	)
	_check(
		is_equal_approx(GameRules.BALL_WARNING_TIME, 7.0)
		and is_equal_approx(GameRules.BALL_HOLD_TIME, 10.0)
		and is_equal_approx(GameRules.BALL_PAIR_RADIUS, 3.0)
		and is_equal_approx(GameRules.BALL_STUCK_RESCUE_SEC, 5.0),
		"Section 5 (Ball/Football): canonical constants present and exact",
		"Section 5 mismatch"
	)
	_check(
		is_equal_approx(GameRules.RING_DIAMETER, 2.80)
		and is_equal_approx(GameRules.ANTI_BUS_TACKLE_SHRINK_RADIUS, 0.55)
		and is_equal_approx(GameRules.ROOM_MAX_STAY_SEC, 2.0),
		"Section 6 (Goal/Pocket/Anti-Bus): constants present and exact",
		"Section 6 mismatch"
	)
	_check(
		GameRules.DUEL_START_SCORE == 10000
		and GameRules.DUEL_RESPAWN_DELAY_DEFAULT == 5
		and is_equal_approx(GameRules.DUEL_TAG_COOLDOWN, 3.0),
		"Section 7 (Duel): constants present and exact",
		"Section 7 mismatch"
	)
	_check(
		GameRules.BOT_DIFF.size() == 3
		and is_equal_approx(GameRules.BOT_MAX_SPEED_CEILING, 33.0)
		and is_equal_approx(GameRules.BOT_DUEL_PRO_MAX_SPEED, 28.5)
		and is_equal_approx(GameRules.BOT_INTERCEPT_CD_SEC, 9.0),
		"Section 8 (Bots AI): constants present and exact",
		"Section 8 mismatch"
	)
	_check(
		GameRules.DEFAULT_NETWORK_PORT == 7777
		and is_equal_approx(GameRules.NET_BALL_SYNC_INTERVAL, 0.033)
		and is_equal_approx(GameRules.NET_MATCH_SYNC_INTERVAL, 0.5)
		and is_equal_approx(GameRules.NET_DUEL_SLOWDOWN_SYNC_INTERVAL, 0.25)
		and is_equal_approx(GameRules.NET_DUEL_SCORE_SYNC_INTERVAL, 0.15),
		"Section 9 (Network/Sync): constants present and exact",
		"Section 9 mismatch"
	)

	# --------------------------------------------------------------------------
	# 2. Сохранность MODE_CONFIGS для обратной совместимости
	# --------------------------------------------------------------------------
	print("\n--- 2. MODE_CONFIGS Compatibility ---")
	var cfg_1v1: Dictionary = GameRules.get_mode_cfg(GameRules.GameMode.MODE_1V1)
	var cfg_2v2: Dictionary = GameRules.get_mode_cfg(GameRules.GameMode.MODE_2V2)
	var cfg_4v4: Dictionary = GameRules.get_mode_cfg(GameRules.GameMode.MODE_4V4)
	_check(
		is_equal_approx(float(cfg_1v1.get("hot_ball_warn", 0.0)), 14.0)
		and is_equal_approx(float(cfg_1v1.get("hot_ball_drop", 0.0)), 20.0)
		and is_equal_approx(float(cfg_2v2.get("hot_ball_warn", 0.0)), 25.0)
		and is_equal_approx(float(cfg_2v2.get("hot_ball_drop", 0.0)), 35.0)
		and is_equal_approx(float(cfg_4v4.get("hot_ball_warn", 0.0)), 7.0)
		and is_equal_approx(float(cfg_4v4.get("hot_ball_drop", 0.0)), 10.0)
		and is_equal_approx(float(cfg_4v4.get("respawn_delay", 0.0)), 3.0),
		"MODE_CONFIGS hot_ball_warn/drop and respawn_delay preserved",
		"MODE_CONFIGS values changed unexpectedly"
	)

	# --------------------------------------------------------------------------
	# 3. Соответствие констант в зависимых модулях
	# --------------------------------------------------------------------------
	print("\n--- 3. Dependent Modules Reference GameRules ---")
	_check(
		is_equal_approx(DamageModel.BOUNCE, GameRules.DRONE_BOUNCE)
		and is_equal_approx(DamageModel.BOUNCE_THRESHOLD_SPEED, GameRules.DRONE_BOUNCE_THRESHOLD_SPEED)
		and is_equal_approx(DamageModel.WALL_FRICTION, GameRules.DRONE_WALL_FRICTION)
		and is_equal_approx(DamageModel.SAFE_TOUCH_SPEED, GameRules.DRONE_SAFE_TOUCH_SPEED),
		"DamageModel constants match GameRules",
		"DamageModel constants mismatch"
	)
	_check(
		is_equal_approx(BallController.PAIR_RADIUS, GameRules.BALL_PAIR_RADIUS)
		and is_equal_approx(BallController.PAIR_RETAKE_RADIUS, GameRules.BALL_PAIR_RETAKE_RADIUS)
		and is_equal_approx(BallController.PAIR_RETAKE_DELAY, GameRules.BALL_PAIR_RETAKE_DELAY)
		and is_equal_approx(BallController.PAIR_LOCK_SEC, GameRules.BALL_PAIR_LOCK_SEC)
		and is_equal_approx(BallController.NET_BALL_SYNC_INTERVAL, GameRules.NET_BALL_SYNC_INTERVAL),
		"BallController constants match GameRules",
		"BallController constants mismatch"
	)
	_check(
		is_equal_approx(BallRescueSystem.STUCK_SPEED, GameRules.BALL_STUCK_SPEED)
		and is_equal_approx(BallRescueSystem.STUCK_RESCUE_SEC, GameRules.BALL_STUCK_RESCUE_SEC)
		and is_equal_approx(BallRescueSystem.STUCK_FREE_PATH, GameRules.BALL_STUCK_FREE_PATH),
		"BallRescueSystem constants match GameRules",
		"BallRescueSystem constants mismatch"
	)
	_check(
		BotBrain.DIFF == GameRules.BOT_DIFF
		and is_equal_approx(BotBrain.INTERCEPT_CD_SEC, GameRules.BOT_INTERCEPT_CD_SEC)
		and is_equal_approx(BotBrain.PERSONAL_SPACE, GameRules.BOT_PERSONAL_SPACE)
		and BotBrain.PRESS_MAX_BOTS == GameRules.BOT_PRESS_MAX_BOTS,
		"BotBrain constants match GameRules",
		"BotBrain constants mismatch"
	)
	_check(
		is_equal_approx(TeamScoreManager.NET_SYNC_INTERVAL, GameRules.NET_MATCH_SYNC_INTERVAL)
		and is_equal_approx(TeamScoreManager.DUEL_SLOWDOWN_NET_SYNC_INTERVAL, GameRules.NET_DUEL_SLOWDOWN_SYNC_INTERVAL),
		"TeamScoreManager constants match GameRules",
		"TeamScoreManager constants mismatch"
	)
	var rz: Area3D = RoomZone.new()
	_check(
		is_equal_approx(rz.raid_multiplier, GameRules.RAID_MULTIPLIER),
		"RoomZone default raid_multiplier matches GameRules.RAID_MULTIPLIER",
		"RoomZone raid_multiplier mismatch: %s" % str(rz.raid_multiplier)
	)
	rz.free()
	_check(
		is_equal_approx(DroneReplay.REPLAY_POST_SEC, GameRules.REPLAY_POST_RECORD_SEC)
		and is_equal_approx(DroneReplay.REPLAY_CAM_DIST, GameRules.REPLAY_CAM_DIST)
		and is_equal_approx(DroneReplay.REPLAY_CAM_HEIGHT, GameRules.REPLAY_CAM_HEIGHT)
		and is_equal_approx(DroneReplay.SLOWMO_SPEED, GameRules.REPLAY_SLOW_FACTOR),
		"DroneReplay constants match GameRules",
		"DroneReplay constants mismatch"
	)

	# --------------------------------------------------------------------------
	# 4. Проверка PlayerState (invulnerability и carrier_slowdown)
	# --------------------------------------------------------------------------
	print("\n--- 4. PlayerState Integration ---")
	var ps: PlayerState = PlayerState.new()
	_check(
		is_equal_approx(ps.invulnerability_timer, GameRules.RESPAWN_INVULNERABILITY_SEC),
		"PlayerState.reset() sets invulnerability_timer to RESPAWN_INVULNERABILITY_SEC",
		"PlayerState.reset() invulnerability mismatch: %s" % str(ps.invulnerability_timer)
	)
	ps.die()
	ps.respawn()
	_check(
		is_equal_approx(ps.invulnerability_timer, GameRules.RESPAWN_INVULNERABILITY_SEC),
		"PlayerState.respawn() sets invulnerability_timer to RESPAWN_INVULNERABILITY_SEC",
		"PlayerState.respawn() invulnerability mismatch: %s" % str(ps.invulnerability_timer)
	)
	ps.pickup_ball()
	var prev_mode: int = GameRules.current_mode
	GameRules.current_mode = GameRules.GameMode.MODE_4V4
	var expected_mult: float = 1.0 - float(GameRules.get_mode_cfg(GameRules.GameMode.MODE_4V4).get("carrier_slowdown", 0.15))
	var actual_default_mult: float = ps.get_speed_multiplier()
	var actual_explicit_mult: float = ps.get_speed_multiplier(0.08)
	GameRules.current_mode = prev_mode
	_check(
		is_equal_approx(actual_default_mult, expected_mult) and is_equal_approx(actual_explicit_mult, 0.92),
		"PlayerState.get_speed_multiplier() uses MODE_CONFIGS by default and respects explicit ratio",
		"PlayerState.get_speed_multiplier() mismatch: default=%.4f explicit=%.4f" % [actual_default_mult, actual_explicit_mult]
	)

	print("\n==================================================")
	if _failed == 0:
		print("   ALL P4 STAGE 1 TESTS PASSED!")
		print("==================================================")
		quit(0)
	else:
		printerr("   %d TEST(S) FAILED!" % _failed)
		print("==================================================")
		quit(1)

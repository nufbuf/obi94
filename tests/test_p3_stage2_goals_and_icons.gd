# tests/test_p3_stage2_goals_and_icons.gd
extends SceneTree

const GameRules = preload("res://autoload/game_rules.gd")
const BallController = preload("res://game/ball_controller.gd")
const PlayerState = preload("res://game/player_state.gd")
const RemoteDroneProxyScript = preload("res://scripts/world/remote_drone_proxy.gd")


class FakeDrone extends Node3D:
	var current_team: String = "blue"
	var net_peer_id: int = 10
	var player_name: String = "Thrower"
	var is_dead: bool = false
	var player_state: PlayerState = null
	var has_ball: bool = false

	func set_has_ball(val: bool) -> void:
		has_ball = val


func _init() -> void:
	print("=== Test P3 Stage 2: Goal wall fix, throw goal, O2 & O10 ===")
	var saved_mode: int = GameRules.goal_scoring_mode

	# 1. Регистрация ворот: orange на +Z (локальный +Z = мировой +Z), blue на -Z (повёрнут на PI, локальный +Z = мировой -Z)
	var xf_orange := Transform3D(Basis.IDENTITY, Vector3(0.0, 12.5, 50.4))
	var xf_blue := Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 12.5, -50.4))
	GameRules.register_goal_pocket("orange", xf_orange, Vector3(3.2, 3.2, 1.8))
	GameRules.register_goal_pocket("blue", xf_blue, Vector3(3.2, 3.2, 1.8))

	# Проверка границ is_goal_scored (суженный цилиндр, без выступа за BackWall и сбоку)
	assert(GameRules.is_goal_scored(Vector3(0.0, 12.5, 51.0), "orange"), "Inside pocket must score")
	assert(not GameRules.is_goal_scored(Vector3(0.0, 12.5, 52.35), "orange"), "Behind BackWall must NOT score")
	assert(not GameRules.is_goal_scored(Vector3(1.55, 12.5, 51.0), "orange"), "Outside side wall must NOT score")
	assert(not GameRules.is_goal_scored(Vector3(0.0, 12.5, 50.25), "orange"), "In front of ring must NOT score")
	print("✓ Test 1: is_goal_scored boundaries verified")

	# 2. Гол броском в чужие ворота -> follow_ball == true
	var ball := BallController.new()
	root.add_child(ball)

	var drone_blue := FakeDrone.new()
	drone_blue.current_team = "blue"
	drone_blue.net_peer_id = 10
	drone_blue.player_name = "BluePilot"
	drone_blue.player_state = PlayerState.new()
	drone_blue.global_position = Vector3(0.0, 12.5, 48.0)
	root.add_child(drone_blue)

	GameRules.goal_scoring_mode = GameRules.GoalScoringMode.BOTH
	ball.spawn_at(Vector3(0.0, 12.5, 48.0))
	ball.pickup(drone_blue)
	ball.throw_ball(Vector3(0.0, 0.0, 1.0), Vector3.ZERO)
	assert(ball.last_thrower_peer_id == 10 and ball.last_thrower_team == "blue", "Thrower metadata saved")

	ball._check_free_ball_goal(Vector3(0.0, 12.5, 50.0), Vector3(0.0, 12.5, 50.8))
	assert(ball._goal_seq_payload.get("scoring_team", "") == "blue", "Throw into orange goal scores for blue")
	assert(bool(ball._goal_seq_payload.get("follow_ball", false)) == true, "Throw goal sets follow_ball=true")
	assert(drone_blue.player_state.stat_goals == 1, "Thrower gets +1 goal stat")
	print("✓ Test 2: Throw goal + follow_ball payload verified")

	# 3. Автогол броском в свои ворота -> очко сопернику, без stat_goals автору
	ball.is_post_goal_pause = false
	ball.spawn_at(Vector3(0.0, 12.5, -48.0))
	ball.pickup(drone_blue)
	ball.throw_ball(Vector3(0.0, 0.0, -1.0), Vector3.ZERO)
	ball._check_free_ball_goal(Vector3(0.0, 12.5, -50.0), Vector3(0.0, 12.5, -50.8))
	assert(ball._goal_seq_payload.get("scoring_team", "") == "orange", "Own throw goal awards opponent")
	assert(drone_blue.player_state.stat_goals == 1, "Own goal must NOT increment thrower stat_goals")
	print("✓ Test 3: Own throw goal awards opponent verified")

	# 4. Фильтрация режимов способа гола (ONLY_DRONE / ONLY_THROW)
	GameRules.goal_scoring_mode = GameRules.GoalScoringMode.ONLY_DRONE
	ball.is_post_goal_pause = false
	ball.spawn_at(Vector3(0.0, 12.5, 48.0))
	ball.pickup(drone_blue)
	ball.throw_ball(Vector3(0.0, 0.0, 1.0), Vector3.ZERO)
	ball._check_free_ball_goal(Vector3(0.0, 12.5, 50.0), Vector3(0.0, 12.5, 50.8))
	assert(not ball._goal_scored_this_round, "ONLY_DRONE must block throw goals")

	GameRules.goal_scoring_mode = GameRules.GoalScoringMode.ONLY_THROW
	ball.is_post_goal_pause = false
	ball.spawn_at(Vector3(0.0, 12.5, 51.0))
	ball.pickup(drone_blue)
	drone_blue.global_position = Vector3(0.0, 12.5, 51.0)
	ball._check_goal_condition()
	assert(not ball._goal_scored_this_round, "ONLY_THROW must block carried drone goals")
	print("✓ Test 4: GoalScoringMode filtering verified")

	# 5. O2 (нет BeaconMesh) и O10 (иконка ball_carrier)
	var proxy := RemoteDroneProxyScript.new()
	root.add_child(proxy)
	proxy.set_player_info(7, "BotAlpha", "orange")
	assert(proxy.get_node_or_null("BeaconMesh") == null, "BeaconMesh must be removed from RemoteDroneProxy")
	assert(proxy.beacon_light != null, "BeaconLight must remain on RemoteDroneProxy")
	assert(proxy.ball_icon_label != null, "ball_icon_label must remain on RemoteDroneProxy")
	var tex: Texture2D = UIIcons.get_icon("ball_carrier")
	assert(tex != null, "ball_carrier.svg icon must load cleanly")
	print("✓ Test 5: O2 (no BeaconMesh) and O10 (ball_carrier icon) verified")

	GameRules.goal_scoring_mode = saved_mode
	GameRules.unregister_goal_pockets()
	proxy.queue_free()
	drone_blue.queue_free()
	ball.queue_free()
	print("=== ALL STAGE 2 TESTS PASSED ===")
	quit(0)

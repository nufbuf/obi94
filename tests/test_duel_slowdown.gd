extends SceneTree

# ==============================================================================
# Unit & Lifecycle Test: Duel Slowdown (PLAN-duel-slowdown Stage 2)
# Tests GameRules clamping/formulas, FlightModel combined slowdown physics,
# TeamScoreManager progression/pause/reset/net-sync, and bot multipliers.
# ==============================================================================

const GameRules = preload("res://autoload/game_rules.gd")
const FlightModel = preload("res://core/flight_model.gd")
const NetworkManagerScript = preload("res://scripts/autoload/network_manager.gd")
const DroneStateSyncScript = preload("res://scripts/autoload/drone_state_sync.gd")
const TeamScoreManagerScript = preload("res://scripts/autoload/team_score_manager.gd")

class FakeSettingsService:
	extends Node
	var player_name: String = "TestPilot"
	var duel_slowdown_max_pct: int = 50
	var duel_slowdown_ramp_sec: int = 30
	var duel_infinite_time: bool = false
	var duel_duration_min: int = 5
	var duel_explode_on_touch: bool = false

class FakeLocalDrone:
	extends Node3D
	var current_team: String = "orange"
	var is_dead: bool = false
	var velocity: Vector3 = Vector3(15.0, 0.0, 0.0)
	var remote_drones: Dictionary = {}

class FakeOpponentProxy:
	extends Node3D
	var team: String = "blue"
	var is_dead: bool = false
	var target_vel: Vector3 = Vector3(15.0, 0.0, 0.0)

var _failed_checks: int = 0

func _check(cond: bool, ok_msg: String, fail_msg: String) -> void:
	if cond:
		print("✓ %s" % ok_msg)
	else:
		printerr("❌ %s" % fail_msg)
		_failed_checks += 1

func _init() -> void:
	print("==================================================")
	print("        TESTING DUEL SLOWDOWN MECHANICS           ")
	print("==================================================")

	# --------------------------------------------------------------------------
	# 1. GameRules Clamping & Linear Progression
	# --------------------------------------------------------------------------
	print("\n--- 1. GameRules Clamping & Linear Progression ---")
	_check(
		GameRules.clamp_duel_slowdown_max_pct(-10) == 0 and
		GameRules.clamp_duel_slowdown_max_pct(48) == 50 and
		GameRules.clamp_duel_slowdown_max_pct(95) == 60,
		"clamp_duel_slowdown_max_pct clamps to 0..60 with step 5",
		"clamp_duel_slowdown_max_pct invalid result"
	)
	_check(
		GameRules.clamp_duel_slowdown_ramp_sec(1) == 5 and
		GameRules.clamp_duel_slowdown_ramp_sec(27) == 25 and
		GameRules.clamp_duel_slowdown_ramp_sec(200) == 120,
		"clamp_duel_slowdown_ramp_sec clamps to 5..120 with step 5",
		"clamp_duel_slowdown_ramp_sec invalid result"
	)
	_check(
		is_equal_approx(GameRules.calculate_duel_slowdown_pct(0.0, 50, 30), 0.0) and
		is_equal_approx(GameRules.calculate_duel_slowdown_pct(15.0, 50, 30), 25.0) and
		is_equal_approx(GameRules.calculate_duel_slowdown_pct(30.0, 50, 30), 50.0) and
		is_equal_approx(GameRules.calculate_duel_slowdown_pct(30.0, 60, 30), 60.0) and
		is_equal_approx(GameRules.calculate_duel_slowdown_pct(20.0, 0, 30), 0.0),
		"calculate_duel_slowdown_pct linear across 0/25/50/60%% and 0%% when disabled",
		"calculate_duel_slowdown_pct returned unexpected values"
	)
	_check(
		GameRules.calculate_duel_bounty(0.0, 0.0) == 300 and
		GameRules.calculate_duel_bounty(7.5, 500.0) == 350 and
		GameRules.calculate_duel_bounty(20.0, 500.0) == 200 and
		GameRules.calculate_duel_bounty(0.0, 0.0, false) == 0 and
		GameRules.calculate_duel_bounty(5.0, 0.0, false) == 0 and
		GameRules.calculate_duel_bounty(20.0, 0.0, false) == 0 and
		GameRules.calculate_duel_bounty(5.0, 500.0, false) == 200,
		"calculate_duel_bounty supports allow_fast_bonus=true/false cleanly",
		"calculate_duel_bounty returned unexpected values for allow_fast_bonus"
	)

	# --------------------------------------------------------------------------
	# 1B. GameRules.step_duel_fatigue (Rest, Delay, Hysteresis, Recovery)
	# --------------------------------------------------------------------------
	print("\n--- 1B. GameRules.step_duel_fatigue ---")
	var st_dis: Dictionary = GameRules.step_duel_fatigue(20.0, 1.0, false, 10.0, true, true, 1.0, 0, 30)
	_check(
		is_equal_approx(float(st_dis["pct"]), 0.0) and int(st_dis["state"]) == GameRules.DuelFatigueState.PAUSED,
		"step_duel_fatigue returns 0%% PAUSED when max_pct=0",
		"step_duel_fatigue disabled check failed: %s" % str(st_dis)
	)

	var st_fly: Dictionary = GameRules.step_duel_fatigue(0.0, 0.0, false, 10.0, true, true, 6.0, 50, 30)
	_check(
		absf(float(st_fly["pct"]) - 10.0) < 0.01 and int(st_fly["state"]) == GameRules.DuelFatigueState.BUILDING and not bool(st_fly["is_resting"]),
		"Flying at 10 m/s builds fatigue linearly (10%% in 6s @ 50%%/30s)",
		"Flying build check failed: %s" % str(st_fly)
	)

	# 3.5 m/s while NOT previously resting must NOT enter rest (hysteresis enter <= 3.0)
	var st_no_enter: Dictionary = GameRules.step_duel_fatigue(20.0, 0.0, false, 3.5, true, true, 1.0, 50, 30)
	_check(
		not bool(st_no_enter["is_resting"]) and int(st_no_enter["state"]) == GameRules.DuelFatigueState.BUILDING and float(st_no_enter["pct"]) > 20.0,
		"Speed 3.5 m/s while flying stays BUILDING (enter threshold <= 3.0 m/s)",
		"Hysteresis enter check failed: %s" % str(st_no_enter)
	)

	# Enter rest at 2.5 m/s -> 2.0s gives REST_DELAY without recovery yet
	var st_wait1: Dictionary = GameRules.step_duel_fatigue(20.0, 0.0, false, 2.5, true, true, 2.0, 50, 30)
	_check(
		bool(st_wait1["is_resting"]) and int(st_wait1["state"]) == GameRules.DuelFatigueState.REST_DELAY and is_equal_approx(float(st_wait1["pct"]), 20.0) and is_equal_approx(float(st_wait1["rest_hold_sec"]), 2.0),
		"Hover <= 3.0 m/s enters REST_DELAY and pauses fatigue at 20%%",
		"REST_DELAY check failed: %s" % str(st_wait1)
	)

	# Speed 3.5 m/s while ALREADY resting keeps resting (exit threshold > 4.0)
	var st_hyst_keep: Dictionary = GameRules.step_duel_fatigue(20.0, 2.0, true, 3.5, true, true, 2.0, 50, 30)
	_check(
		bool(st_hyst_keep["is_resting"]) and int(st_hyst_keep["state"]) == GameRules.DuelFatigueState.RECOVERING and absf(float(st_hyst_keep["pct"]) - 15.0) < 0.01,
		"Speed 3.5 m/s while resting keeps rest and recovers 5%%/s after 3s delay (20%% -> 15%%)",
		"Hysteresis keep + recovery check failed: %s" % str(st_hyst_keep)
	)

	# Recover down to 0% -> PAUSED
	var st_full_rec: Dictionary = GameRules.step_duel_fatigue(15.0, 3.0, true, 0.5, true, true, 4.0, 50, 30)
	_check(
		is_equal_approx(float(st_full_rec["pct"]), 0.0) and int(st_full_rec["state"]) == GameRules.DuelFatigueState.PAUSED,
		"Recovery stops cleanly at 0.0%% (PAUSED)",
		"Full recovery check failed: %s" % str(st_full_rec)
	)

	# Speed 4.2 m/s (> 4.0) breaks rest and resets hold timer
	var st_break: Dictionary = GameRules.step_duel_fatigue(15.0, 3.0, true, 4.2, true, true, 0.6, 50, 30)
	_check(
		not bool(st_break["is_resting"]) and int(st_break["state"]) == GameRules.DuelFatigueState.BUILDING and is_equal_approx(float(st_break["rest_hold_sec"]), 0.0) and absf(float(st_break["pct"]) - 16.0) < 0.01,
		"Speed 4.2 m/s breaks rest, resets hold timer, and resumes BUILDING",
		"Break rest check failed: %s" % str(st_break)
	)

	# Outside safe zone forbids rest even at 0.0 m/s
	var st_out: Dictionary = GameRules.step_duel_fatigue(20.0, 2.5, true, 0.0, false, true, 1.2, 50, 30)
	_check(
		not bool(st_out["is_resting"]) and int(st_out["state"]) == GameRules.DuelFatigueState.BUILDING and is_equal_approx(float(st_out["rest_hold_sec"]), 0.0) and absf(float(st_out["pct"]) - 22.0) < 0.01,
		"Hover outside safe zone forbids rest and keeps BUILDING fatigue",
		"Outside safe zone check failed: %s" % str(st_out)
	)

	# --------------------------------------------------------------------------
	# 2. FlightModel Combined Slowdown Physics (0%, 25%, 50%, 60%)
	# --------------------------------------------------------------------------
	print("\n--- 2. FlightModel Combined Slowdown Physics ---")
	var fm_base := FlightModel.new(GameRules.FLIGHT_MAX_THRUST, 1.0)
	fm_base.apply_mark5_profile()
	var v0: float = fm_base.calculate_terminal_velocity()
	var sim_v0: float = 0.0

	for pct_val in [0.0, 25.0, 50.0, 60.0]:
		var phys: Dictionary = GameRules.calculate_duel_slowdown_physics(pct_val)
		var k: float = float(phys["k"])
		var thrust_mult: float = float(phys["thrust_mult"])
		var speed_limit_mult: float = float(phys["speed_limit_mult"])

		var fm := FlightModel.new(GameRules.FLIGHT_MAX_THRUST, 1.0)
		fm.apply_mark5_profile()
		fm.speed_mult = thrust_mult
		fm.drag_linear = GameRules.FLIGHT_DRAG_LINEAR * float(phys["drag_linear_mult"])
		fm.drag_quadratic = GameRules.FLIGHT_DRAG_QUAD * float(phys["drag_quad_mult"])
		fm.axial_thrust_loss = GameRules.FLIGHT_AXIAL_THRUST_LOSS * float(phys["axial_loss_mult"])
		fm.speed_limit_ceiling = GameRules.FLIGHT_SPEED_LIMIT * speed_limit_mult

		var expected_v: float = v0 * k
		var analytical_v: float = fm.calculate_terminal_velocity()
		_check(
			absf(analytical_v - expected_v) <= 0.02,
			"At %.0f%% analytical terminal speed %.2f m/s == %.2f m/s" % [pct_val, analytical_v, expected_v],
			"At %.0f%% analytical terminal speed mismatch: %.3f vs %.3f" % [pct_val, analytical_v, expected_v]
		)

		fm.gravity = 0.0
		fm.basis = Basis.from_euler(Vector3(0.0, 0.0, deg_to_rad(-90.0)))
		var sim_dt: float = 1.0 / 120.0
		for _i in range(120 * 6):
			fm.step_physics(sim_dt, 1.0, 1.0)
		var sim_v: float = fm.velocity.length()
		if is_zero_approx(pct_val):
			sim_v0 = sim_v
		_check(
			absf(sim_v - expected_v) <= 1.0 and absf(sim_v - sim_v0 * k) <= 0.35,
			"At %.0f%% simulated 120Hz top speed %.2f m/s (expected %.2f, scaled %.2f)" % [pct_val, sim_v, expected_v, sim_v0 * k],
			"At %.0f%% simulated top speed mismatch: %.3f vs %.3f (scaled %.3f)" % [pct_val, sim_v, expected_v, sim_v0 * k]
		)

		# Dive ceiling enforcement
		fm.velocity = Vector3(0.0, -80.0, 0.0)
		var capped_vel: Vector3 = fm.step_physics(sim_dt, 0.0, 1.0)
		var expected_ceiling: float = GameRules.FLIGHT_SPEED_LIMIT * maxf(k, 0.35)
		_check(
			capped_vel.length() <= expected_ceiling + 0.01,
			"At %.0f%% dive speed capped at %.2f m/s (limit %.2f)" % [pct_val, capped_vel.length(), expected_ceiling],
			"At %.0f%% dive ceiling exceeded: %.2f > %.2f" % [pct_val, capped_vel.length(), expected_ceiling]
		)

		var twr_981: float = (GameRules.FLIGHT_MAX_THRUST * thrust_mult) / 9.81
		var twr_game: float = (GameRules.FLIGHT_MAX_THRUST * thrust_mult) / GameRules.FLIGHT_GRAVITY
		_check(
			twr_981 > 6.6 and twr_game > 6.0,
			"At %.0f%% thrust remains well above gravity (%.2fg / %.2fx game gravity)" % [pct_val, twr_981, twr_game],
			"At %.0f%% thrust too low: %.2fg / %.2fx" % [pct_val, twr_981, twr_game]
		)

	# --------------------------------------------------------------------------
	# 3. Bot Slowdown Multipliers (beyond old 30% cap)
	# --------------------------------------------------------------------------
	print("\n--- 3. Bot Slowdown Multipliers ---")
	var bot_50: Dictionary = GameRules.calculate_duel_slowdown_physics(50.0)
	var bot_60: Dictionary = GameRules.calculate_duel_slowdown_physics(60.0)
	_check(
		is_equal_approx(float(bot_50["k"]), 0.5) and is_equal_approx(float(bot_50["thrust_mult"]), 0.775) and
		is_equal_approx(float(bot_50["axial_loss_mult"]), 2.0) and
		is_equal_approx(float(bot_60["k"]), 0.4) and
		is_equal_approx(float(bot_60["axial_loss_mult"]), 2.5),
		"Bot physics multipliers scale cleanly to 50%% (k=0.5, thrust=0.775, axial=2.0) and 60%% (k=0.4, axial=2.5)",
		"Bot physics multipliers incorrect at 50%% or 60%%"
	)

	# --------------------------------------------------------------------------
	# 4. TeamScoreManager Duel Slowdown Lifecycle & Network Client Sync
	# --------------------------------------------------------------------------
	print("\n--- 4. TeamScoreManager Duel Lifecycle & Net Sync ---")
	var created_nodes: Array[Node] = []
	var prev_play_mode := GameRules.play_mode
	var prev_phase := GameRules.current_phase

	var nm: Node = root.get_node_or_null("NetworkManager")
	if nm == null:
		nm = NetworkManagerScript.new()
		nm.name = "NetworkManager"
		root.add_child(nm)
		created_nodes.append(nm)
	nm.is_network_active = false
	nm.is_host = false
	nm.is_game_started = false

	var dss: Node = root.get_node_or_null("DroneStateSync")
	if dss == null:
		dss = DroneStateSyncScript.new()
		dss.name = "DroneStateSync"
		root.add_child(dss)
		created_nodes.append(dss)

	var ss: Node = root.get_node_or_null("SettingsService")
	var using_real_ss: bool = ss != null
	var prev_ss_max_pct: int = 50
	var prev_ss_ramp_sec: int = 30
	var prev_ss_inf: bool = false
	if ss == null:
		ss = FakeSettingsService.new()
		ss.name = "SettingsService"
		root.add_child(ss)
		created_nodes.append(ss)
	else:
		prev_ss_max_pct = int(ss.duel_slowdown_max_pct)
		prev_ss_ramp_sec = int(ss.duel_slowdown_ramp_sec)
		prev_ss_inf = bool(ss.duel_infinite_time)
	ss.duel_slowdown_max_pct = 50
	ss.duel_slowdown_ramp_sec = 30
	ss.duel_infinite_time = false

	var ts: Node = root.get_node_or_null("TeamScoreManager")
	if ts == null:
		ts = TeamScoreManagerScript.new()
		ts.name = "TeamScoreManager"
		root.add_child(ts)
		created_nodes.append(ts)

	var fake_drone := FakeLocalDrone.new()
	fake_drone.position = Vector3(0.0, 5.0, 0.0)
	var fake_proxy := FakeOpponentProxy.new()
	fake_proxy.position = Vector3(12.0, 5.0, 0.0)
	fake_drone.remote_drones[2] = fake_proxy
	root.add_child(fake_drone)
	root.add_child(fake_proxy)
	created_nodes.append(fake_drone)
	created_nodes.append(fake_proxy)
	dss.set_local_drone(fake_drone)

	await process_frame

	GameRules.play_mode = GameRules.PlayMode.DUEL
	ts.start_match()
	_check(
		is_equal_approx(ts.duel_tag_cooldown, GameRules.DUEL_TAG_COOLDOWN) and
		is_equal_approx(ts.duel_slowdown_pct, 0.0),
		"Duel starts with 3.0s tag cooldown and 0.0%% slowdown",
		"Initial duel cooldown/slowdown incorrect: cd=%.2f pct=%.2f" % [ts.duel_tag_cooldown, ts.duel_slowdown_pct]
	)

	var dt_step: float = 1.0 / 120.0
	# Step 2.9s inside 3s tag cooldown -> slowdown must remain 0.0%
	for _i in range(int(round(2.9 / dt_step))):
		ts._process(dt_step)
	_check(
		is_equal_approx(ts.duel_slowdown_pct, 0.0) and is_equal_approx(ts.duel_chase_elapsed, 0.0),
		"Slowdown stays at 0.0%% during 3s tag cooldown",
		"Slowdown started during cooldown: pct=%.2f elapsed=%.2f" % [ts.duel_slowdown_pct, ts.duel_chase_elapsed]
	)

	# Finish remaining 0.1s cooldown + 15.0s chase -> immediately grows linearly (no 10s delay)
	for _i in range(int(round(15.1 / dt_step))):
		ts._process(dt_step)
	_check(
		absf(ts.duel_slowdown_progress - 0.5) < 0.01 and absf(ts.duel_slowdown_pct - 25.0) < 0.2,
		"After 15s post-cooldown chase: progress=%.3f, slowdown=%.2f%% (no 10s delay)" % [ts.duel_slowdown_progress, ts.duel_slowdown_pct],
		"15s post-cooldown growth off: progress=%.3f pct=%.2f%%" % [ts.duel_slowdown_progress, ts.duel_slowdown_pct]
	)

	# Chaser dies -> slowdown pauses for 5s (neither increases nor resets) and Bounty resets to 0
	var paused_elapsed: float = ts.duel_chase_elapsed
	var paused_pct: float = ts.duel_slowdown_pct
	fake_proxy.is_dead = true
	for _i in range(int(round(5.0 / dt_step))):
		ts._process(dt_step)
	_check(
		is_equal_approx(ts.duel_chase_elapsed, paused_elapsed) and
		is_equal_approx(ts.duel_slowdown_pct, paused_pct) and
		ts.duel_bounty_pool == 0 and
		is_equal_approx(ts.duel_chase_runner_earned, 0.0) and
		not ts.duel_bounty_allow_fast_bonus,
		"After 15s chase, chaser death pauses slowdown (%.2f%%) and resets Bounty to 0" % ts.duel_slowdown_pct,
		"Slowdown/Bounty mismatch during chaser death: pct=%.2f vs %.2f bounty=%d earned=%.2f fast=%s" % [ts.duel_slowdown_pct, paused_pct, ts.duel_bounty_pool, ts.duel_chase_runner_earned, str(ts.duel_bounty_allow_fast_bonus)]
	)

	# Chaser respawns -> slowdown resumes to 50% at 30s and Bounty grows again from 0
	fake_proxy.is_dead = false
	for _i in range(int(round(20.0 / dt_step))):
		ts._process(dt_step)
	_check(
		is_equal_approx(ts.duel_slowdown_progress, 1.0) and
		is_equal_approx(ts.duel_slowdown_pct, 50.0) and
		ts.duel_bounty_pool > 0 and
		ts.duel_bounty_pool == int(round(ts.duel_chase_runner_earned * GameRules.DUEL_BOUNTY_STEAL_RATIO)),
		"Slowdown resumes to 50.0%% and Bounty regrows cleanly from 0 (%d)" % ts.duel_bounty_pool,
		"Slowdown/Bounty after respawn mismatch: progress=%.3f pct=%.2f%% bounty=%d" % [ts.duel_slowdown_progress, ts.duel_slowdown_pct, ts.duel_bounty_pool]
	)

	# Role swap -> instant reset to 0%, 3s tag cooldown, and fast_bonus restored (+300)
	ts.swap_duel_scores_on_role_change()
	_check(
		is_equal_approx(ts.duel_slowdown_pct, 0.0) and
		is_equal_approx(ts.duel_slowdown_progress, 0.0) and
		is_equal_approx(ts.duel_chase_elapsed, 0.0) and
		is_equal_approx(ts.duel_tag_cooldown, GameRules.DUEL_TAG_COOLDOWN) and
		ts.duel_bounty_allow_fast_bonus and
		ts.duel_bounty_pool == int(GameRules.DUEL_BOUNTY_FAST_MAX),
		"Role swap resets slowdown to 0.0%%, cooldown to 3.0s, and restores +300 Bounty",
		"Role swap failed to reset slowdown/bounty: pct=%.2f cd=%.2f bounty=%d fast=%s" % [ts.duel_slowdown_pct, ts.duel_tag_cooldown, ts.duel_bounty_pool, str(ts.duel_bounty_allow_fast_bonus)]
	)

	# Rest, recovery, Bounty independence, zone restriction & prey death reset
	var prev_zone_r0: float = ts.duel_zone_r0
	var prev_zone_r_min: float = ts.duel_zone_r_min
	var prev_zone_center: Vector3 = ts.duel_zone_center
	ts.duel_zone_active = true
	ts.duel_zone_center = Vector3.ZERO
	ts.duel_zone_r0 = 100.0
	ts.duel_zone_r_min = 100.0
	ts.duel_zone_radius = 100.0
	fake_drone.position = Vector3(0.0, 5.0, 0.0)
	fake_drone.velocity = Vector3(15.0, 0.0, 0.0)
	for _i in range(int(round(18.0 / dt_step))):
		ts._process(dt_step)
	var pct_before_rest: float = ts.duel_slowdown_pct
	var elapsed_before_rest: float = ts.duel_chase_elapsed
	var bounty_before_rest: int = ts.duel_bounty_pool
	_check(
		absf(pct_before_rest - 25.0) < 0.25 and ts.duel_fatigue_state == GameRules.DuelFatigueState.BUILDING,
		"Flying inside safe zone reaches ~25%% fatigue (actual %.2f%%)" % pct_before_rest,
		"Pre-rest buildup off: %.2f%% state=%d" % [pct_before_rest, ts.duel_fatigue_state]
	)

	# Hover inside zone for 2.0s -> REST_DELAY, fatigue pauses, Bounty/chase keep growing
	fake_drone.velocity = Vector3(1.0, 0.0, 0.0)
	for _i in range(int(round(2.0 / dt_step))):
		ts._process(dt_step)
	_check(
		ts.duel_fatigue_state == GameRules.DuelFatigueState.REST_DELAY and
		absf(ts.duel_slowdown_pct - pct_before_rest) < 0.05 and
		ts.duel_chase_elapsed > elapsed_before_rest + 1.5,
		"Hover in safe zone pauses fatigue in REST_DELAY while chase time continues",
		"REST_DELAY lifecycle mismatch: state=%d pct=%.2f vs %.2f" % [ts.duel_fatigue_state, ts.duel_slowdown_pct, pct_before_rest]
	)

	# Hover 2.0s more -> 1s rest delay remaining + 1s recovery => -5% fatigue, Bounty NOT rolled back
	for _i in range(int(round(2.0 / dt_step))):
		ts._process(dt_step)
	_check(
		ts.duel_fatigue_state == GameRules.DuelFatigueState.RECOVERING and
		absf(ts.duel_slowdown_pct - (pct_before_rest - 5.0)) < 0.25 and
		ts.duel_chase_elapsed > elapsed_before_rest + 3.5 and
		ts.duel_bounty_pool >= bounty_before_rest,
		"After 3s delay fatigue recovers at 5%%/s (%.2f%% -> %.2f%%) without rolling back Bounty" % [pct_before_rest, ts.duel_slowdown_pct],
		"Recovery/Bounty check failed: state=%d pct=%.2f bounty=%d vs %d" % [ts.duel_fatigue_state, ts.duel_slowdown_pct, ts.duel_bounty_pool, bounty_before_rest]
	)

	# Resume flight -> rebuilds from current percentage & clears hold timer
	var pct_mid_rec: float = ts.duel_slowdown_pct
	fake_drone.velocity = Vector3(12.0, 0.0, 0.0)
	for _i in range(int(round(3.0 / dt_step))):
		ts._process(dt_step)
	_check(
		ts.duel_fatigue_state == GameRules.DuelFatigueState.BUILDING and
		is_equal_approx(ts.duel_rest_hold_sec, 0.0) and
		absf(ts.duel_slowdown_pct - (pct_mid_rec + 5.0)) < 0.25,
		"Resuming flight cancels rest and builds fatigue from %.2f%% to %.2f%%" % [pct_mid_rec, ts.duel_slowdown_pct],
		"Resume flight check failed: state=%d hold=%.2f pct=%.2f" % [ts.duel_fatigue_state, ts.duel_rest_hold_sec, ts.duel_slowdown_pct]
	)

	# Hover outside safe zone -> forbidden to rest, builds fatigue instead
	ts.duel_zone_r0 = 10.0
	ts.duel_zone_r_min = 10.0
	ts.duel_zone_radius = 10.0
	fake_drone.position = Vector3(25.0, 5.0, 0.0)
	fake_drone.velocity = Vector3.ZERO
	var pct_out_start: float = ts.duel_slowdown_pct
	for _i in range(int(round(3.6 / dt_step))):
		ts._process(dt_step)
	_check(
		ts.duel_fatigue_state == GameRules.DuelFatigueState.BUILDING and
		ts.duel_slowdown_pct > pct_out_start + 5.0,
		"Hovering outside duel safe zone forbids rest and keeps building fatigue",
		"Outside-zone rest restriction failed: state=%d pct=%.2f vs %.2f" % [ts.duel_fatigue_state, ts.duel_slowdown_pct, pct_out_start]
	)

	# Restore inside zone and test prey death instant reset
	fake_drone.position = Vector3(0.0, 5.0, 0.0)
	ts.duel_zone_r0 = 100.0
	ts.duel_zone_r_min = 100.0
	ts.duel_zone_radius = 100.0
	fake_drone.is_dead = true
	ts._process(dt_step)
	_check(
		is_equal_approx(ts.duel_slowdown_pct, 0.0) and
		is_equal_approx(ts.duel_fatigue_pct, 0.0) and
		ts.duel_fatigue_state == GameRules.DuelFatigueState.PAUSED,
		"Prey death instantaneously resets fatigue to 0.0%% PAUSED",
		"Prey death failed to reset fatigue: pct=%.2f state=%d" % [ts.duel_slowdown_pct, ts.duel_fatigue_state]
	)
	fake_drone.is_dead = false
	fake_drone.velocity = Vector3(15.0, 0.0, 0.0)
	ts.duel_zone_active = false
	ts.duel_zone_r0 = prev_zone_r0
	ts.duel_zone_r_min = prev_zone_r_min
	ts.duel_zone_center = prev_zone_center
	ts.swap_duel_scores_on_role_change()

	# Hunter death inside first 15s of chase: Bounty must drop to 0 (no fast_bonus) while fatigue pauses
	for _i in range(int(round(8.0 / dt_step))):
		ts._process(dt_step)
	var pre_early_death_pct: float = ts.duel_slowdown_pct
	var pre_early_death_bounty: int = ts.duel_bounty_pool
	_check(
		ts.duel_chase_elapsed < GameRules.DUEL_BOUNTY_FAST_WINDOW_SEC and
		pre_early_death_bounty > 0 and
		ts.duel_bounty_allow_fast_bonus and
		pre_early_death_pct > 0.0,
		"Early chase (<15s) builds fatigue (%.2f%%) and active Bounty (%d)" % [pre_early_death_pct, pre_early_death_bounty],
		"Early chase pre-check failed: elapsed=%.2f bounty=%d pct=%.2f" % [ts.duel_chase_elapsed, pre_early_death_bounty, pre_early_death_pct]
	)
	fake_proxy.is_dead = true
	for _i in range(int(round(5.0 / dt_step))):
		ts._process(dt_step)
	_check(
		ts.duel_bounty_pool == 0 and
		is_equal_approx(ts.duel_chase_runner_earned, 0.0) and
		not ts.duel_bounty_allow_fast_bonus and
		is_equal_approx(ts.duel_slowdown_pct, pre_early_death_pct),
		"Hunter death inside 15s resets Bounty to 0 and keeps fatigue paused (%.2f%%)" % ts.duel_slowdown_pct,
		"Early hunter death failed: bounty=%d earned=%.2f fast=%s pct=%.2f vs %.2f" % [ts.duel_bounty_pool, ts.duel_chase_runner_earned, str(ts.duel_bounty_allow_fast_bonus), ts.duel_slowdown_pct, pre_early_death_pct]
	)
	fake_proxy.is_dead = false
	for _i in range(int(round(3.0 / dt_step))):
		ts._process(dt_step)
	var expected_regrow_bounty: int = GameRules.calculate_duel_bounty(ts.duel_chase_elapsed, ts.duel_chase_runner_earned, false)
	_check(
		ts.duel_chase_elapsed < GameRules.DUEL_BOUNTY_FAST_WINDOW_SEC and
		not ts.duel_bounty_allow_fast_bonus and
		ts.duel_bounty_pool > 0 and
		ts.duel_bounty_pool == expected_regrow_bounty,
		"After respawn (<15s), Bounty regrows from 0 without fast_bonus (%d == %d)" % [ts.duel_bounty_pool, expected_regrow_bounty],
		"Early respawn Bounty regrow mismatch: bounty=%d expected=%d fast=%s" % [ts.duel_bounty_pool, expected_regrow_bounty, str(ts.duel_bounty_allow_fast_bonus)]
	)

	# Regression: prey death swaps roles while new hunter is still dead -> +300 must NOT be wiped
	ts.swap_duel_scores_on_role_change()
	fake_drone.current_team = "blue"
	fake_proxy.team = "orange"
	fake_drone.is_dead = true
	for _i in range(int(round(2.0 / dt_step))):
		ts._process(dt_step)
	_check(
		ts.duel_bounty_allow_fast_bonus and ts.duel_bounty_pool == int(GameRules.DUEL_BOUNTY_FAST_MAX),
		"Dead prey becoming new hunter keeps starting +300 Bounty during respawn",
		"Starting +300 Bounty wiped when dead prey became hunter: bounty=%d fast=%s" % [ts.duel_bounty_pool, str(ts.duel_bounty_allow_fast_bonus)]
	)
	fake_drone.is_dead = false
	for _i in range(int(round(2.0 / dt_step))):
		ts._process(dt_step)
	fake_drone.is_dead = true
	for _i in range(int(round(0.2 / dt_step))):
		ts._process(dt_step)
	_check(
		ts.duel_bounty_pool == 0 and not ts.duel_bounty_allow_fast_bonus,
		"Once respawned and killed again as hunter, Bounty resets cleanly to 0",
		"New hunter subsequent death failed to reset Bounty: bounty=%d fast=%s" % [ts.duel_bounty_pool, str(ts.duel_bounty_allow_fast_bonus)]
	)
	fake_drone.is_dead = false
	fake_drone.current_team = "orange"
	fake_proxy.team = "blue"
	ts.swap_duel_scores_on_role_change()

	# Disabled setting (0%) -> remains 0% after 20s
	ss.duel_slowdown_max_pct = 0
	for _i in range(int(round(23.0 / dt_step))):
		ts._process(dt_step)
	_check(
		is_equal_approx(ts.duel_slowdown_pct, 0.0) and is_equal_approx(ts.duel_slowdown_progress, 0.0),
		"When max_pct=0%% slowdown remains disabled (0.0%%) after 20s chase",
		"Disabled slowdown (0%%) produced non-zero value: pct=%.2f" % ts.duel_slowdown_pct
	)

	# Network client sync verification
	nm.is_network_active = true
	nm.is_host = false
	nm.is_game_started = true
	nm.duel_slowdown_max_pct = 60
	nm.duel_slowdown_ramp_sec = 20

	nm.rpc_sync_duel_slowdown_state(10.0, 0.0, false)
	_check(
		absf(ts.duel_slowdown_progress - 0.5) < 0.001 and absf(ts.duel_slowdown_pct - 30.0) < 0.05,
		"Client applies host slowdown sync (10s/20s @ 60%% -> 30.0%%)",
		"Client sync mismatch: progress=%.3f pct=%.2f%%" % [ts.duel_slowdown_progress, ts.duel_slowdown_pct]
	)

	nm.rpc_sync_duel_slowdown_state(10.0, 0.0, true)
	for _i in range(int(round(3.0 / dt_step))):
		ts._process(dt_step)
	_check(
		absf(ts.duel_chase_elapsed - 10.0) < 0.01 and absf(ts.duel_slowdown_pct - 30.0) < 0.05,
		"Client stays paused when host broadcasts is_paused=true",
		"Client advanced while paused: elapsed=%.2f pct=%.2f%%" % [ts.duel_chase_elapsed, ts.duel_slowdown_pct]
	)

	nm.rpc_sync_duel_slowdown_state(0.0, 3.0, false)
	_check(
		is_equal_approx(ts.duel_slowdown_pct, 0.0) and
		is_equal_approx(ts.duel_slowdown_progress, 0.0) and
		is_equal_approx(ts.duel_tag_cooldown, 3.0),
		"Client resets immediately when host broadcasts role-swap reset",
		"Client failed to reset on sync: pct=%.2f cd=%.2f" % [ts.duel_slowdown_pct, ts.duel_tag_cooldown]
	)

	# New fatigue RPC sync checks (REST_DELAY & RECOVERING)
	nm.rpc_sync_duel_fatigue_state(36.0, 2.2, GameRules.DuelFatigueState.REST_DELAY, 24.0, 0.0, false)
	_check(
		absf(ts.duel_slowdown_pct - 36.0) < 0.05 and
		absf(ts.duel_slowdown_progress - 0.6) < 0.005 and
		absf(ts.duel_rest_hold_sec - 2.2) < 0.01 and
		ts.duel_fatigue_state == GameRules.DuelFatigueState.REST_DELAY and
		absf(ts.duel_chase_elapsed - 24.0) < 0.01,
		"Client applies rpc_sync_duel_fatigue_state for REST_DELAY accurately",
		"Client REST_DELAY sync mismatch: pct=%.2f state=%d hold=%.2f" % [ts.duel_slowdown_pct, ts.duel_fatigue_state, ts.duel_rest_hold_sec]
	)

	nm.rpc_sync_duel_fatigue_state(18.0, 3.0, GameRules.DuelFatigueState.RECOVERING, 30.0, 0.0, false)
	_check(
		absf(ts.duel_slowdown_pct - 18.0) < 0.05 and
		absf(ts.duel_slowdown_progress - 0.3) < 0.005 and
		ts.duel_fatigue_state == GameRules.DuelFatigueState.RECOVERING and
		absf(ts.duel_chase_elapsed - 30.0) < 0.01,
		"Client applies rpc_sync_duel_fatigue_state for RECOVERING accurately",
		"Client RECOVERING sync mismatch: pct=%.2f state=%d" % [ts.duel_slowdown_pct, ts.duel_fatigue_state]
	)

	# Client Bounty RPC sync checks
	nm.rpc_sync_duel_bounty_state(0, 0.0, false)
	_check(
		ts.duel_bounty_pool == 0 and
		is_equal_approx(ts.duel_chase_runner_earned, 0.0) and
		not ts.duel_bounty_allow_fast_bonus,
		"Client applies rpc_sync_duel_bounty_state(0, 0.0, false) on hunter death",
		"Client Bounty reset sync mismatch: pool=%d earned=%.2f fast=%s" % [ts.duel_bounty_pool, ts.duel_chase_runner_earned, str(ts.duel_bounty_allow_fast_bonus)]
	)
	nm.rpc_sync_duel_fatigue_state(10.0, 0.0, GameRules.DuelFatigueState.PAUSED, 6.0, 0.0, true)
	_check(
		ts.duel_bounty_pool == 0 and not ts.duel_bounty_allow_fast_bonus,
		"Client fatigue sync during <15s pause does not resurrect fast_bonus",
		"Client fatigue sync resurrected fast_bonus: pool=%d fast=%s" % [ts.duel_bounty_pool, str(ts.duel_bounty_allow_fast_bonus)]
	)
	ts._on_network_score_synced(ts.blue_score, ts.orange_score + 100, ts.match_time + 1.0)
	_check(
		ts.duel_bounty_pool == 0 and is_equal_approx(ts.duel_chase_runner_earned, 0.0),
		"Client score sync while paused (hunter dead) does not inflate Bounty",
		"Client score sync inflated Bounty during pause: pool=%d earned=%.2f" % [ts.duel_bounty_pool, ts.duel_chase_runner_earned]
	)
	nm.rpc_sync_duel_bounty_state(120, 300.0, false)
	_check(
		ts.duel_bounty_pool == 120 and
		is_equal_approx(ts.duel_chase_runner_earned, 300.0) and
		not ts.duel_bounty_allow_fast_bonus,
		"Client applies rpc_sync_duel_bounty_state regrowth (120) accurately",
		"Client Bounty regrowth sync mismatch: pool=%d earned=%.2f" % [ts.duel_bounty_pool, ts.duel_chase_runner_earned]
	)
	nm.rpc_sync_duel_bounty_state(300, 0.0, true)
	_check(
		ts.duel_bounty_pool == 300 and ts.duel_bounty_allow_fast_bonus,
		"Client restores +300 and fast_bonus=true via rpc_sync_duel_bounty_state",
		"Client Bounty role-swap sync mismatch: pool=%d fast=%s" % [ts.duel_bounty_pool, str(ts.duel_bounty_allow_fast_bonus)]
	)

	# Restore state & cleanup
	nm.is_network_active = false
	nm.is_host = false
	nm.is_game_started = false
	if using_real_ss and is_instance_valid(ss):
		ss.duel_slowdown_max_pct = prev_ss_max_pct
		ss.duel_slowdown_ramp_sec = prev_ss_ramp_sec
		ss.duel_infinite_time = prev_ss_inf
	ts.reset_match()
	GameRules.play_mode = prev_play_mode
	GameRules.current_phase = prev_phase
	for n in created_nodes:
		if is_instance_valid(n):
			n.queue_free()

	print("\n==================================================")
	if _failed_checks == 0:
		print("✅ ALL DUEL SLOWDOWN TESTS PASSED!")
		quit(0)
	else:
		printerr("❌ %d CHECKS FAILED!" % _failed_checks)
		quit(1)

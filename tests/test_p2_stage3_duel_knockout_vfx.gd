extends SceneTree

## test_p2_stage3_duel_knockout_vfx.gd: Проверка Этапа 3 (П2)
## 1) SfxService.play_duel_touch_kill и play_ball_knockout_pop работают в 2D и 3D.
## 2) CombatVfx спавнит MultiMeshInstance3D, держит лимит MAX_ACTIVE_VFX и чисто удаляется без утечек.
## 3) BallController при выбивании мяча (соло и _on_net_ball_owner_changed) спавнит дым и играет ball_knockout_pop.

const CombatVfx = preload("res://scripts/world/combat_vfx.gd")
const GameRulesScript = preload("res://autoload/game_rules.gd")
const BallControllerScript = preload("res://game/ball_controller.gd")

func _init() -> void:
	call_deferred("_run")

func _fail(msg: String) -> void:
	push_error("FAIL: " + msg)
	printerr("FAIL: " + msg)
	quit(1)

func _has_active_voice(pool: Array, key: String) -> bool:
	for v in pool:
		if v.is_active and v.key == key:
			return true
	return false

func _find_multimesh_child(node: Node) -> MultiMeshInstance3D:
	for c in node.get_children():
		if c is MultiMeshInstance3D:
			return c as MultiMeshInstance3D
	return null

func _run() -> void:
	print("\n==================================================")
	print("  TESTING P2 STAGE 3: DUEL TOUCH & KNOCKOUT VFX/SFX")
	print("==================================================")

	var sfx: Node = root.get_node_or_null("SfxService")
	if sfx == null:
		var sfx_script := load("res://scripts/autoload/sfx_service.gd") as GDScript
		if sfx_script == null:
			_fail("sfx_service.gd must load")
			return
		sfx = sfx_script.new()
		sfx.name = "SfxService"
		root.add_child(sfx)
		await process_frame

	# 1. Проверка SFX-хелперов в 2D и 3D
	sfx.play_duel_touch_kill(Vector3(5.0, 2.0, 0.0), true)
	if not _has_active_voice(sfx._voices_2d, "duel_touch_kill"):
		_fail("play_duel_touch_kill(..., true) must activate 2D voice")
		return
	sfx.play_duel_touch_kill(Vector3(5.0, 2.0, 0.0), false)
	if not _has_active_voice(sfx._voices_3d, "duel_touch_kill"):
		_fail("play_duel_touch_kill(..., false) must activate 3D voice")
		return

	sfx.play_ball_knockout_pop(Vector3(3.0, 1.0, 0.0), true)
	if not _has_active_voice(sfx._voices_2d, "ball_knockout_pop"):
		_fail("play_ball_knockout_pop(..., true) must activate 2D voice")
		return
	sfx.play_ball_knockout_pop(Vector3(3.0, 1.0, 0.0), false)
	if not _has_active_voice(sfx._voices_3d, "ball_knockout_pop"):
		_fail("play_ball_knockout_pop(..., false) must activate 3D voice")
		return
	sfx.stop_all_sfx()

	# 2. Проверка CombatVfx: MultiMeshInstance3D, лимит MAX_ACTIVE_VFX и автоудаление
	var vfx_parent := Node3D.new()
	vfx_parent.name = "VfxTestArena"
	root.add_child(vfx_parent)
	await process_frame

	var duel_fx: Node3D = CombatVfx.spawn_duel_touch_kill(vfx_parent, Vector3(1.0, 2.0, 3.0))
	if duel_fx == null or _find_multimesh_child(duel_fx) == null:
		_fail("spawn_duel_touch_kill must spawn Node3D with MultiMeshInstance3D")
		return
	var smoke_fx: Node3D = CombatVfx.spawn_ball_knockout_smoke(vfx_parent, Vector3(-2.0, 1.0, 4.0), Vector3.FORWARD)
	if smoke_fx == null or _find_multimesh_child(smoke_fx) == null:
		_fail("spawn_ball_knockout_smoke must spawn Node3D with MultiMeshInstance3D")
		return

	for i in range(12):
		if i % 2 == 0:
			CombatVfx.spawn_duel_touch_kill(vfx_parent, Vector3(float(i), 1.0, 0.0))
		else:
			CombatVfx.spawn_ball_knockout_smoke(vfx_parent, Vector3(float(i), 2.0, 0.0), Vector3.RIGHT)
	await process_frame

	var live_count: int = 0
	for c in vfx_parent.get_children():
		if is_instance_valid(c) and not c.is_queued_for_deletion():
			live_count += 1
	if live_count > CombatVfx.MAX_ACTIVE_VFX:
		_fail("Active VFX count (%d) exceeded MAX_ACTIVE_VFX (%d)" % [live_count, CombatVfx.MAX_ACTIVE_VFX])
		return

	for c in vfx_parent.get_children():
		if is_instance_valid(c) and c.has_method("_process"):
			c._process(1.0)
			if not c.is_queued_for_deletion():
				_fail("CombatVfx node must call queue_free() after duration")
				return
	await process_frame

	if vfx_parent.get_child_count() != 0:
		_fail("CombatVfx nodes leaked after expiration: %d remaining" % vfx_parent.get_child_count())
		return

	# 3. Проверка интеграции с BallController (соло steal + сетевой _on_net_ball_owner_changed)
	var prev_knockout: bool = GameRulesScript.knockout_ball_enabled
	GameRulesScript.knockout_ball_enabled = true

	var ball: Node3D = BallControllerScript.new() as Node3D
	ball.name = "FootballBall"
	vfx_parent.add_child(ball)

	var carrier_old := Node3D.new()
	carrier_old.name = "CarrierOld"
	vfx_parent.add_child(carrier_old)
	carrier_old.global_position = Vector3(0.0, 2.0, 0.0)

	var carrier_new := Node3D.new()
	carrier_new.name = "CarrierNew"
	vfx_parent.add_child(carrier_new)
	carrier_new.global_position = Vector3(1.5, 2.0, 0.0)

	await process_frame
	ball.carrier = carrier_old
	ball.current_state = BallControllerScript.BallState.STATE_CARRIED
	ball.steal(carrier_new)

	var found_solo_smoke := false
	for c in vfx_parent.get_children():
		if c.name.begins_with("BallKnockoutSmokeFx"):
			found_solo_smoke = true
			c.queue_free()
	if not found_solo_smoke:
		GameRulesScript.knockout_ball_enabled = prev_knockout
		_fail("BallController.steal() with knockout enabled must spawn BallKnockoutSmokeFx")
		return
	if not _has_active_voice(sfx._voices_3d, "ball_knockout_pop") and not _has_active_voice(sfx._voices_2d, "ball_knockout_pop"):
		GameRulesScript.knockout_ball_enabled = prev_knockout
		_fail("BallController.steal() with knockout enabled must play ball_knockout_pop")
		return

	await process_frame
	sfx.stop_all_sfx()

	var net_pos := Vector3(2.0, 3.0, 4.0)
	ball._on_net_ball_owner_changed(0, "steal", net_pos)
	var net_smoke: Node3D = null
	for c in vfx_parent.get_children():
		if c.name.begins_with("BallKnockoutSmokeFx") and not c.is_queued_for_deletion():
			net_smoke = c as Node3D
	if net_smoke == null:
		GameRulesScript.knockout_ball_enabled = prev_knockout
		_fail("_on_net_ball_owner_changed(0, 'steal', ...) must spawn BallKnockoutSmokeFx")
		return
	if net_smoke.global_position.distance_to(net_pos) > 0.01:
		GameRulesScript.knockout_ball_enabled = prev_knockout
		_fail("Net BallKnockoutSmokeFx position mismatch: %s vs %s" % [str(net_smoke.global_position), str(net_pos)])
		return

	GameRulesScript.knockout_ball_enabled = prev_knockout
	vfx_parent.queue_free()
	await process_frame

	print("PASS: Stage 3 duel touch/kill & ball knockout VFX/SFX verified")
	quit(0)

extends Node3D

# ==============================================================================
# FreezeStage3Preview — Интерактивная тестовая сцена для проверки Этапа 3 в Godot
# Горячие клавиши:
#   F6 — заморозить / разморозить локальный дрон (сфера + сосульки + камера зрителя)
#   F7 — заморозить союзника #1 и проиграть рост прогресса разморозки
#   F8 — проверить смерть локального дрона (через 1.5 с автопереход к союзнику)
# ==============================================================================

const GameRulesScript := preload("res://autoload/game_rules.gd")
const ArenaScene := preload("res://maps/test_arena/map.tscn")
const FreezeTagManagerScript := preload("res://game/freeze_tag_manager.gd")
const RemoteDroneProxyScript := preload("res://scripts/world/remote_drone_proxy.gd")
const I18nScript = preload("res://scripts/core/i18n.gd")

var _arena: Node3D = null
var _mgr: Node = null
var _drone: Node3D = null
var _ally_1: Node3D = null
var _ally_2: Node3D = null
var _enemy_1: Node3D = null
var _ally_1_frozen: bool = false
var _ally_1_progress: float = 0.0
var _sim_t: float = 0.0
var _hint_lbl: Label = null


func _ready() -> void:
	GameRulesScript.play_mode = GameRulesScript.PlayMode.FREEZE_TAG
	GameRulesScript.current_phase = GameRulesScript.MatchPhase.PLAYING

	_arena = ArenaScene.instantiate()
	_arena.spawn_ball = false
	_arena.preview_only = false
	add_child(_arena)

	_mgr = FreezeTagManagerScript.new()
	_mgr.name = "FreezeTagManager"
	add_child(_mgr)
	_mgr.configure(6, 120.0, 5.0)
	_mgr.countdown_sec = 2.0

	_drone = _arena.get_node_or_null("PlayerDrone")
	if _drone == null:
		_drone = find_child("PlayerDrone", true, false) as Node3D

	if _drone != null:
		_drone.set("current_team", "blue")
		if _drone.has_method("set_freeze_tag_manager"):
			_drone.set_freeze_tag_manager(_mgr)

	_mgr.register_player(1, "blue")
	_mgr.register_player(2, "blue")
	_mgr.register_player(3, "blue")
	_mgr.register_player(4, "orange")
	_mgr.start_match("orange")

	_ally_1 = _spawn_proxy(2, I18nScript.t("Ally-1"), "blue", true, Vector3(-6.0, 6.0, -14.0))
	_ally_2 = _spawn_proxy(3, I18nScript.t("Ally-2 (high)"), "blue", true, Vector3(8.0, 14.0, -10.0))
	_enemy_1 = _spawn_proxy(4, I18nScript.t("Hunter-1"), "orange", false, Vector3(0.0, 5.0, 16.0))

	if _drone != null and _drone.get("remote_drones") is Dictionary:
		_drone.remote_drones[2] = _ally_1
		_drone.remote_drones[3] = _ally_2
		_drone.remote_drones[4] = _enemy_1

	if _drone != null and _drone.get("freeze_hud") != null:
		var fhud: Node = _drone.get("freeze_hud")
		if fhud.get("minimap") != null and fhud.minimap.has_method("rebuild_map_cache"):
			fhud.minimap.rebuild_map_cache(_arena)

	_create_debug_hint()


func _spawn_proxy(pid: int, p_name: String, team: String, is_tm: bool, pos: Vector3) -> Node3D:
	var p := RemoteDroneProxyScript.new()
	p.name = "PreviewProxy_%d" % pid
	add_child(p)
	p.set_player_info(pid, p_name, team, "hybrid", true, "")
	p.set_is_teammate(is_tm)
	p.set_initial_transform(Transform3D(Basis.IDENTITY, pos))
	p.is_initialized = true
	return p


func _create_debug_hint() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 50
	add_child(layer)
	_hint_lbl = Label.new()
	_hint_lbl.position = Vector2(14.0, 14.0)
	_hint_lbl.add_theme_font_size_override("font_size", 14)
	_hint_lbl.add_theme_color_override("font_color", Color(0.82, 0.96, 1.0))
	_hint_lbl.text = I18nScript.t("Stage 3 Preview | F6: Freeze self | F7: Freeze Ally-1 | F8: Die (spectator)")
	layer.add_child(_hint_lbl)


func _process(delta: float) -> void:
	_sim_t += delta
	if _mgr != null and _mgr.has_method("tick"):
		_mgr.tick(delta)

	if _ally_2 != null and is_instance_valid(_ally_2):
		var a2_pos := Vector3(cos(_sim_t * 0.6) * 14.0, 12.0 + sin(_sim_t * 1.1) * 3.0, -8.0 + sin(_sim_t * 0.6) * 10.0)
		_ally_2.target_pos = a2_pos
		_ally_2.global_position = a2_pos
		_ally_2.look_at(a2_pos + Vector3(-sin(_sim_t * 0.6), 0.0, cos(_sim_t * 0.6)), Vector3.UP)
		_ally_2.target_rot = _ally_2.global_transform.basis.get_rotation_quaternion()

	if _enemy_1 != null and is_instance_valid(_enemy_1):
		var e_pos := Vector3(sin(_sim_t * 0.45) * 18.0, 5.0, 14.0)
		_enemy_1.target_pos = e_pos
		_enemy_1.global_position = e_pos

	if _ally_1_frozen and _ally_1 != null and is_instance_valid(_ally_1):
		_ally_1_progress = fmod(_ally_1_progress + delta * 0.25, 1.0)
		_ally_1.set_unfreeze_progress(_ally_1_progress)
		if _mgr != null and _mgr.players.has(2):
			_mgr.players[2]["unfreeze_progress"] = _ally_1_progress


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if event.keycode == KEY_F6 and _drone != null:
		var now_f: bool = not bool(_drone.get("is_frozen"))
		_drone.apply_local_freeze_state(now_f, _drone.global_position, 0.35 if now_f else 0.0, 0.0 if now_f else 1.0)
	elif event.keycode == KEY_F7 and _ally_1 != null:
		_ally_1_frozen = not _ally_1_frozen
		_ally_1_progress = 0.0
		_ally_1.set_frozen_state(_ally_1_frozen, 0.0, 0.0 if _ally_1_frozen else 1.0)
		if _mgr != null and _mgr.players.has(2):
			_mgr.players[2]["status"] = 1 if _ally_1_frozen else 0
	elif event.keycode == KEY_F8 and _drone != null:
		if not bool(_drone.get("is_dead")):
			_drone.die()
		else:
			_drone.reset_drone(true)


func _exit_tree() -> void:
	GameRulesScript.play_mode = GameRulesScript.PlayMode.FOOTBALL
	GameRulesScript.current_phase = GameRulesScript.MatchPhase.LOBBY

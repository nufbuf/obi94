extends RefCounted

const BotBrain = preload("res://scripts/bots/bot_brain.gd")

static func attach(proxy: Node, difficulty: int, spawn_idx: int) -> Node:
	if proxy == null or not is_instance_valid(proxy):
		var ml_err: MainLoop = Engine.get_main_loop()
		if ml_err is SceneTree:
			var gl_err: Node = (ml_err as SceneTree).root.get_node_or_null("GameLog")
			if gl_err != null:
				gl_err.log_event(&"MATCH", 2, "bot_attach_invalid_proxy", {"diff": difficulty, "spawn_idx": spawn_idx})
		return null
	var brain: Node = BotBrain.new()
	brain.name = "BotBrain"
	brain.setup(proxy, difficulty, spawn_idx)
	proxy.add_child(brain)
	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree:
		var gl: Node = (ml as SceneTree).root.get_node_or_null("GameLog")
		if gl != null:
			gl.log_event(&"MATCH", 1, "bot_spawned", {
				"peer_id": int(proxy.peer_id),
				"team": str(proxy.team),
				"diff": difficulty,
				"spawn_idx": spawn_idx,
			})
	return brain

static func register_ask(p_pid: int, p_team: String) -> void:
	BotBrain.register_ask(p_pid, p_team)

extends Node

signal process_frame
signal physics_frame
signal test_completed(exit_code: int)

var _tree_ref: SceneTree = null
var _obi_finished: bool = false
var _obi_exit_code: int = -1

var root: Window:
	get:
		var t: SceneTree = get_tree() if get_tree() != null else _tree_ref
		return t.root if t != null else null


func get_root() -> Window:
	return root

var paused: bool:
	get:
		var t: SceneTree = get_tree() if get_tree() != null else _tree_ref
		return t.paused if t != null else false
	set(value):
		var t: SceneTree = get_tree() if get_tree() != null else _tree_ref
		if t != null:
			t.paused = value

var current_scene: Node:
	get:
		var t: SceneTree = get_tree() if get_tree() != null else _tree_ref
		return t.current_scene if t != null else null
	set(value):
		var t: SceneTree = get_tree() if get_tree() != null else _tree_ref
		if t != null:
			t.current_scene = value


func _enter_tree() -> void:
	var t: SceneTree = get_tree()
	if t != null:
		_tree_ref = t
		if not t.process_frame.is_connected(_on_tree_process_frame):
			t.process_frame.connect(_on_tree_process_frame)
		if not t.physics_frame.is_connected(_on_tree_physics_frame):
			t.physics_frame.connect(_on_tree_physics_frame)


func _exit_tree() -> void:
	if _tree_ref != null:
		if _tree_ref.process_frame.is_connected(_on_tree_process_frame):
			_tree_ref.process_frame.disconnect(_on_tree_process_frame)
		if _tree_ref.physics_frame.is_connected(_on_tree_physics_frame):
			_tree_ref.physics_frame.disconnect(_on_tree_physics_frame)


func _on_tree_process_frame() -> void:
	process_frame.emit()


func _on_tree_physics_frame() -> void:
	physics_frame.emit()


func create_timer(time_sec: float, process_always: bool = true, process_in_physics: bool = false, ignore_time_scale: bool = false) -> SceneTreeTimer:
	var t: SceneTree = get_tree() if get_tree() != null else _tree_ref
	return t.create_timer(time_sec, process_always, process_in_physics, ignore_time_scale)


func get_nodes_in_group(group: StringName) -> Array[Node]:
	var t: SceneTree = get_tree() if get_tree() != null else _tree_ref
	return t.get_nodes_in_group(group)


func get_first_node_in_group(group: StringName) -> Node:
	var t: SceneTree = get_tree() if get_tree() != null else _tree_ref
	return t.get_first_node_in_group(group)


func call_group(group: StringName, method: StringName) -> void:
	var t: SceneTree = get_tree() if get_tree() != null else _tree_ref
	if t != null:
		t.call_group(group, method)


func change_scene_to_file(path: String) -> Error:
	var t: SceneTree = get_tree() if get_tree() != null else _tree_ref
	return t.change_scene_to_file(path)


func unload_current_scene() -> void:
	var t: SceneTree = get_tree() if get_tree() != null else _tree_ref
	if t != null:
		t.unload_current_scene()


func quit(exit_code: int = 0) -> void:
	if _obi_finished:
		return
	_obi_finished = true
	_obi_exit_code = exit_code
	test_completed.emit(exit_code)

class_name AcidConfirmDialog
extends Control
## Модальное окно подтверждения опасного действия (разделы 6.2, 8 и 9 STYLE.md).

signal confirmed
signal cancelled

@export var title_text: String = "CONFIRMATION":
	set(v):
		title_text = v
		if _title_label != null:
			_title_label.text = tr(v).to_upper()

@export var message_text: String = "Are you sure?":
	set(v):
		message_text = v
		if _body_label != null:
			_body_label.text = tr(v)

@export var confirm_text: String = "CONFIRM":
	set(v):
		confirm_text = v
		if _confirm_btn != null:
			_confirm_btn.text = tr(v).to_upper()

@export var cancel_text: String = "CANCEL":
	set(v):
		cancel_text = v
		if _cancel_btn != null:
			_cancel_btn.text = tr(v).to_upper()

var _tween: Tween = null
var _anim_seq: int = 0
var _is_closing: bool = false

@onready var _dim: ColorRect = $Dim
@onready var _panel: PanelContainer = $Center/WindowPanel
@onready var _title_label: Label = $Center/WindowPanel/VBox/Header/TitleLabel
@onready var _close_btn: Button = $Center/WindowPanel/VBox/Header/CloseButton
@onready var _body_label: Label = $Center/WindowPanel/VBox/BodyLabel
@onready var _cancel_btn: Button = $Center/WindowPanel/VBox/Buttons/CancelButton
@onready var _confirm_btn: Button = $Center/WindowPanel/VBox/Buttons/ConfirmButton


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_dim.color = UI.OVERLAY_DIM
	_panel.custom_minimum_size.x = UI.MODAL_SMALL_W
	_panel.resized.connect(_update_panel_pivot)
	_refresh_texts()

	_close_btn.pressed.connect(_on_cancel)
	_cancel_btn.pressed.connect(_on_cancel)
	_confirm_btn.pressed.connect(_on_confirm)
	visible = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		_refresh_texts()


func _refresh_texts() -> void:
	if _title_label != null:
		_title_label.text = tr(title_text).to_upper()
	if _body_label != null:
		_body_label.text = tr(message_text)
	if _cancel_btn != null:
		_cancel_btn.text = tr(cancel_text).to_upper()
	if _confirm_btn != null:
		_confirm_btn.text = tr(confirm_text).to_upper()


func _update_panel_pivot() -> void:
	if _panel != null:
		_panel.pivot_offset = _panel.size * 0.5


func open(p_title: String = "", p_message: String = "", p_confirm: String = "") -> void:
	if not p_title.is_empty():
		title_text = p_title
	if not p_message.is_empty():
		message_text = p_message
	if not p_confirm.is_empty():
		confirm_text = p_confirm

	_anim_seq += 1
	_is_closing = false
	visible = true
	modulate.a = 0.0
	_update_panel_pivot()
	call_deferred("_update_panel_pivot")
	_panel.scale = Vector2(0.96, 0.96)
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_tween.set_parallel(true)
	_tween.set_ease(Tween.EASE_OUT)
	_tween.set_trans(Tween.TRANS_QUAD)
	_tween.tween_property(self, "modulate:a", 1.0, UI.ANIM_OPEN)
	_tween.tween_property(_panel, "scale", Vector2.ONE, UI.ANIM_OPEN)
	_cancel_btn.grab_focus()


func is_dialog_open() -> bool:
	return visible and not _is_closing


func close_animated() -> void:
	_anim_seq += 1
	_is_closing = true
	var seq: int = _anim_seq
	if _tween != null and _tween.is_valid():
		_tween.kill()
	if not is_inside_tree():
		visible = false
		_is_closing = false
		return
	_update_panel_pivot()
	_tween = create_tween()
	_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_tween.set_parallel(true)
	_tween.set_ease(Tween.EASE_IN)
	_tween.set_trans(Tween.TRANS_QUAD)
	_tween.tween_property(self, "modulate:a", 0.0, UI.ANIM_CLOSE)
	_tween.tween_property(_panel, "scale", Vector2(0.96, 0.96), UI.ANIM_CLOSE)
	await _tween.finished
	if seq == _anim_seq:
		visible = false
		_is_closing = false


func _unhandled_input(event: InputEvent) -> void:
	if not is_dialog_open():
		return
	var is_esc: bool = event.is_action_pressed("ui_cancel") or (event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_ESCAPE)
	if is_esc:
		get_viewport().set_input_as_handled()
		_on_cancel()


func _on_cancel() -> void:
	if not is_dialog_open():
		return
	cancelled.emit()
	close_animated()


func _on_confirm() -> void:
	confirmed.emit()
	close_animated()

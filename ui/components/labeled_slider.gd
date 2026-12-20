@tool
class_name LabeledSlider
extends VBoxContainer
## Ползунок с подписью слева и значением справа (раздел 6.3 STYLE.md).

signal value_changed(new_value: float)

@export var label_text: String = "PARAMETER":
	set(v):
		label_text = v
		if _title_label != null:
			_title_label.text = tr(v).to_upper()

@export var value_suffix: String = "%":
	set(v):
		value_suffix = v
		_update_value_label()

@export var value_decimals: int = 0:
	set(v):
		value_decimals = maxi(0, v)
		_update_value_label()

@export var min_value: float = 0.0:
	set(v):
		min_value = v
		if _slider != null:
			_slider.min_value = v

@export var max_value: float = 100.0:
	set(v):
		max_value = v
		if _slider != null:
			_slider.max_value = v

@export var step: float = 1.0:
	set(v):
		step = v
		if _slider != null:
			_slider.step = v

@export var value: float = 50.0:
	set(v):
		value = v
		if _slider != null and not is_equal_approx(_slider.value, v):
			_slider.value = v
		_update_value_label()

@export var editable: bool = true:
	set(v):
		editable = v
		if _slider != null:
			_slider.editable = v

@onready var _title_label: Label = $HeaderRow/TitleLabel
@onready var _value_label: Label = $HeaderRow/ValueLabel
@onready var _slider: HSlider = $Slider


func _ready() -> void:
	add_theme_constant_override("separation", UI.SPACE_4)
	_title_label.text = tr(label_text).to_upper()
	_slider.min_value = min_value
	_slider.max_value = max_value
	_slider.step = step
	_slider.value = value
	_slider.editable = editable
	_slider.value_changed.connect(_on_slider_value_changed)
	_update_value_label()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _title_label != null:
		_title_label.text = tr(label_text).to_upper()


func _on_slider_value_changed(v: float) -> void:
	value = v
	_update_value_label()
	value_changed.emit(v)


func _update_value_label() -> void:
	if _value_label == null:
		return
	var fmt := "%." + str(value_decimals) + "f"
	_value_label.text = (fmt % value) + value_suffix

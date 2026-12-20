@tool
class_name HudPlate
extends PanelContainer
## Плашка игрового HUD в стиле Acid Volt (раздел 6.11 STYLE.md).

@export var caption_text: String = "SPEED":
	set(v):
		caption_text = v
		if _caption_label != null:
			_caption_label.text = v.to_upper()

@export var value_text: String = "0":
	set(v):
		value_text = v
		if _number_label != null:
			_number_label.text = v

@export var unit_text: String = "KM/H":
	set(v):
		unit_text = v
		if _unit_label != null:
			_unit_label.text = v.to_upper()
			_unit_label.visible = not v.is_empty()

@onready var _caption_label: Label = $VBox/CaptionLabel
@onready var _number_label: Label = $VBox/ValueRow/NumberLabel
@onready var _unit_label: Label = $VBox/ValueRow/UnitLabel


func _ready() -> void:
	modulate.a = 0.92
	_caption_label.text = caption_text.to_upper()
	_number_label.text = value_text
	_unit_label.text = unit_text.to_upper()
	_unit_label.visible = not unit_text.is_empty()

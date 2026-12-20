@tool
class_name AcidMenuButton
extends Button
## Кнопка стиля Acid Volt с анимацией масштаба при hover/pressed (раздел 8 STYLE.md).

enum VariantKind {
	PRIMARY,
	SECONDARY,
	DANGER,
	GHOST,
	MENU_PRIMARY,
	MENU_SECONDARY,
	ICON,
	ICON_PRIMARY,
}

@export var variant: VariantKind = VariantKind.SECONDARY:
	set(v):
		variant = v
		_apply_variant()

var _tween: Tween = null


func _ready() -> void:
	_apply_variant()
	resized.connect(_update_pivot)
	mouse_entered.connect(_on_hover_changed.bind(true))
	mouse_exited.connect(_on_hover_changed.bind(false))
	focus_entered.connect(_on_hover_changed.bind(true))
	focus_exited.connect(_on_hover_changed.bind(false))
	button_down.connect(_on_pressed_changed.bind(true))
	button_up.connect(_on_pressed_changed.bind(false))
	_update_pivot()


func _apply_variant() -> void:
	var min_sz := Vector2(UI.BTN_MIN_W, UI.BTN_H)
	match variant:
		VariantKind.PRIMARY:
			theme_type_variation = &"ButtonPrimary"
		VariantKind.SECONDARY:
			theme_type_variation = &"ButtonSecondary"
		VariantKind.DANGER:
			theme_type_variation = &"ButtonDanger"
		VariantKind.GHOST:
			theme_type_variation = &"ButtonGhost"
			min_sz = Vector2(0.0, UI.MIN_CLICK_H)
		VariantKind.MENU_PRIMARY:
			theme_type_variation = &"ButtonMenuPrimary"
			min_sz = Vector2(UI.MENU_BTN_W, UI.MENU_BTN_H)
		VariantKind.MENU_SECONDARY:
			theme_type_variation = &"ButtonMenu"
			min_sz = Vector2(UI.MENU_BTN_W, UI.MENU_BTN_H)
		VariantKind.ICON:
			theme_type_variation = &"ButtonIcon"
			min_sz = Vector2(UI.ICON_BTN_SIZE, UI.ICON_BTN_SIZE)
		VariantKind.ICON_PRIMARY:
			theme_type_variation = &"ButtonIconPrimary"
			min_sz = Vector2(UI.ICON_BTN_SIZE, UI.ICON_BTN_SIZE)
	custom_minimum_size = Vector2(maxf(custom_minimum_size.x, min_sz.x), maxf(custom_minimum_size.y, min_sz.y))


func _update_pivot() -> void:
	pivot_offset = size * 0.5


func _animate_scale(target: float, duration: float) -> void:
	if Engine.is_editor_hint() or not is_inside_tree():
		return
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_update_pivot()
	_tween = create_tween()
	_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_tween.set_ease(Tween.EASE_OUT)
	_tween.set_trans(Tween.TRANS_QUAD)
	_tween.tween_property(self, "scale", Vector2(target, target), duration)


func _on_hover_changed(hovered: bool) -> void:
	if disabled:
		_animate_scale(1.0, UI.ANIM_FAST)
		return
	if button_pressed:
		return
	var target := UI.HOVER_SCALE if (hovered or has_focus()) else 1.0
	_animate_scale(target, UI.ANIM_FAST)


func _on_pressed_changed(down: bool) -> void:
	if disabled:
		return
	if down:
		_animate_scale(UI.PRESS_SCALE, UI.ANIM_PRESS)
	else:
		var target := UI.HOVER_SCALE if (is_hovered() or has_focus()) else 1.0
		_animate_scale(target, UI.ANIM_FAST)

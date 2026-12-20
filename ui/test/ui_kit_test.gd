extends Control
## Тестовая сцена всех компонентов стиля Acid Volt (раздел 11 STYLE.md).

const InfoTipButtonScript := preload("res://ui/components/info_tip_button.gd")
const NumericStepperScript := preload("res://ui/components/numeric_stepper.gd")
const CollapsibleSectionScript := preload("res://ui/components/collapsible_section.gd")

@onready var _bg: ColorRect = $Bg
@onready var _confirm_btn: AcidMenuButton = $Margin/Scroll/MainVBox/Columns/LeftPanel/VBox/ConfirmBtn
@onready var _confirm_dialog: AcidConfirmDialog = $ConfirmDialog
@onready var _option_btn: OptionButton = $Margin/Scroll/MainVBox/Columns/RightPanel/VBox/OptionButton
@onready var _low_battery_bar: ProgressBar = $Margin/Scroll/MainVBox/Columns/RightPanel/VBox/LowBatteryBar


func _ready() -> void:
	_bg.color = UI.BG_MAIN
	UIIcons.set_button_icon($Margin/Scroll/MainVBox/Columns/LeftPanel/VBox/RowExtra/IconBtn, "settings", 18)
	UIIcons.set_button_icon($Margin/Scroll/MainVBox/Columns/LeftPanel/VBox/RowExtra/IconPrimaryBtn, "play", 18)
	_option_btn.add_item("ACRO 120 HZ")
	_option_btn.add_item("RACE PRO")
	_option_btn.add_item("FREESTYLE")
	_confirm_btn.pressed.connect(func() -> void:
		_confirm_dialog.open(tr("RESET SETTINGS"), tr("Reset all control parameters to default values?"), tr("RESET"))
	)
	# Пример предупреждения <30% для батареи (раздел 6.8 STYLE.md)
	var danger_fill := ChamferStyleBox.new()
	danger_fill.fill_color = UI.STATE_DANGER
	danger_fill.border_width = 0.0
	danger_fill.cut_size = UI.CUT_TRACK
	_low_battery_bar.add_theme_stylebox_override("fill", danger_fill)

	# Демонстрация новых компонентов П6 (InfoTipButton, NumericStepper, CollapsibleSection)
	var right_vbox: VBoxContainer = $Margin/Scroll/MainVBox/Columns/RightPanel/VBox
	var row_p6 := HBoxContainer.new()
	row_p6.add_theme_constant_override("separation", UI.SPACE_16)
	var tip_btn := InfoTipButtonScript.new()
	tip_btn.setup(tr("Fine camera angle step and advanced options."), tr("HINT"))
	row_p6.add_child(tip_btn)
	var stepper := NumericStepperScript.new()
	stepper.min_value = 0.0
	stepper.max_value = 80.0
	stepper.step = 1.0
	stepper.suffix = "°"
	stepper.set_value_no_signal(25.0)
	row_p6.add_child(stepper)
	right_vbox.add_child(row_p6)

	var adv_sec := CollapsibleSectionScript.new()
	adv_sec.title_text = tr("ADVANCED SETTINGS")
	var adv_lbl := Label.new()
	adv_lbl.text = tr("Additional options (demo section).")
	adv_sec.add_content(adv_lbl)
	right_vbox.add_child(adv_sec)

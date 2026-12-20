class_name RateProfile
extends Resource

const RateAxisConfig = preload("res://scripts/resources/rate_axis_config.gd")
enum RateType { BETAFLIGHT = 0, ACTUAL = 1 }

@export var profile_name: String = "Betaflight (Default)"
@export var rate_type: int = RateType.BETAFLIGHT:
	set(value):
		rate_type = clampi(value, RateType.BETAFLIGHT, RateType.ACTUAL)
@export var roll: RateAxisConfig
@export var pitch: RateAxisConfig
@export var yaw: RateAxisConfig
@export var stick_deadband: float = 0.08

func _init() -> void:
	if roll == null:
		roll = RateAxisConfig.new()
		roll.rc_rate = 1.00
		roll.super_rate = 0.70
		roll.expo = 0.00
	if pitch == null:
		pitch = RateAxisConfig.new()
		pitch.rc_rate = 1.00
		pitch.super_rate = 0.70
		pitch.expo = 0.00
	if yaw == null:
		yaw = RateAxisConfig.new()
		yaw.rc_rate = 1.00
		yaw.super_rate = 0.70
		yaw.expo = 0.00

func to_dict() -> Dictionary:
	return {
		"profile_name": profile_name,
		"rate_type": rate_type,
		"roll": roll.to_dict() if roll else {},
		"pitch": pitch.to_dict() if pitch else {},
		"yaw": yaw.to_dict() if yaw else {},
		"stick_deadband": stick_deadband
	}

static func from_dict(d: Dictionary) -> RateProfile:
	var p = RateProfile.new()
	p.profile_name = str(d.get("profile_name", "Betaflight (Default)"))
	p.rate_type = clampi(int(d.get("rate_type", RateType.BETAFLIGHT)), RateType.BETAFLIGHT, RateType.ACTUAL)
	p.roll = RateAxisConfig.from_dict(d.get("roll", {}))
	p.pitch = RateAxisConfig.from_dict(d.get("pitch", {}))
	p.yaw = RateAxisConfig.from_dict(d.get("yaw", {}))
	p.stick_deadband = float(d.get("stick_deadband", 0.08))
	return p

func apply_preset(p_name: String) -> void:
	if roll == null: roll = RateAxisConfig.new()
	if pitch == null: pitch = RateAxisConfig.new()
	if yaw == null: yaw = RateAxisConfig.new()

	match p_name:
		"Freestyle", "Фристайл (Freestyle)":
			profile_name = "Freestyle"
			roll.rc_rate = 1.05; roll.super_rate = 0.72; roll.expo = 0.20
			roll.actual_center_rate = 180.0; roll.actual_max_rate = 750.0; roll.actual_expo = 0.30
			pitch.rc_rate = 1.05; pitch.super_rate = 0.72; pitch.expo = 0.20
			pitch.actual_center_rate = 180.0; pitch.actual_max_rate = 750.0; pitch.actual_expo = 0.30
			yaw.rc_rate = 1.00; yaw.super_rate = 0.68; yaw.expo = 0.15
			yaw.actual_center_rate = 160.0; yaw.actual_max_rate = 650.0; yaw.actual_expo = 0.25
		"Racing", "Гонки (Racing)":
			profile_name = "Racing"
			roll.rc_rate = 0.85; roll.super_rate = 0.55; roll.expo = 0.35
			roll.actual_center_rate = 150.0; roll.actual_max_rate = 550.0; roll.actual_expo = 0.40
			pitch.rc_rate = 0.85; pitch.super_rate = 0.55; pitch.expo = 0.35
			pitch.actual_center_rate = 150.0; pitch.actual_max_rate = 550.0; pitch.actual_expo = 0.40
			yaw.rc_rate = 0.85; yaw.super_rate = 0.50; yaw.expo = 0.30
			yaw.actual_center_rate = 140.0; yaw.actual_max_rate = 500.0; yaw.actual_expo = 0.35
		"Cinematic", "Плавный (Cinematic)":
			profile_name = "Cinematic"
			roll.rc_rate = 0.65; roll.super_rate = 0.40; roll.expo = 0.45
			roll.actual_center_rate = 100.0; roll.actual_max_rate = 380.0; roll.actual_expo = 0.45
			pitch.rc_rate = 0.65; pitch.super_rate = 0.40; pitch.expo = 0.45
			pitch.actual_center_rate = 100.0; pitch.actual_max_rate = 380.0; pitch.actual_expo = 0.45
			yaw.rc_rate = 0.60; yaw.super_rate = 0.35; yaw.expo = 0.40
			yaw.actual_center_rate = 90.0; yaw.actual_max_rate = 340.0; yaw.actual_expo = 0.40
		_: # "Betaflight Default", "Default", "Сбалансированный (Default)"
			profile_name = "Betaflight (Default)"
			roll.rc_rate = 1.00; roll.super_rate = 0.70; roll.expo = 0.00
			roll.actual_center_rate = 70.0; roll.actual_max_rate = 670.0; roll.actual_expo = 0.00
			pitch.rc_rate = 1.00; pitch.super_rate = 0.70; pitch.expo = 0.00
			pitch.actual_center_rate = 70.0; pitch.actual_max_rate = 670.0; pitch.actual_expo = 0.00
			yaw.rc_rate = 1.00; yaw.super_rate = 0.70; yaw.expo = 0.00
			yaw.actual_center_rate = 70.0; yaw.actual_max_rate = 670.0; yaw.actual_expo = 0.00

func load_default_rates() -> void:
	apply_preset("Default")

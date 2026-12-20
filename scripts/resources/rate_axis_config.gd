class_name RateAxisConfig
extends Resource

enum RateType { BETAFLIGHT = 0, ACTUAL = 1 }

@export var rc_rate: float = 1.00:
	set(value):
		rc_rate = clampf(value, 0.01, 2.55)

@export var super_rate: float = 0.70:
	set(value):
		super_rate = clampf(value, 0.00, 0.99)

@export var expo: float = 0.00:
	set(value):
		expo = clampf(value, 0.00, 1.00)

@export var actual_center_rate: float = 70.0:
	set(value):
		actual_center_rate = clampf(value, 10.0, 1000.0)

@export var actual_max_rate: float = 670.0:
	set(value):
		actual_max_rate = clampf(value, 10.0, 1998.0)

@export var actual_expo: float = 0.00:
	set(value):
		actual_expo = clampf(value, 0.00, 1.00)

var max_rate: float:
	get:
		return get_max_rate()
	set(value):
		set_max_rate(value)

var center_rate: float:
	get:
		return 200.0 * rc_rate
	set(value):
		rc_rate = clampf(value / 200.0, 0.01, 2.55)

func get_max_rate() -> float:
	return RateMath.betaflight_max_rate(rc_rate, super_rate)

func get_max_rate_for_type(rate_type: int) -> float:
	if rate_type == RateType.ACTUAL:
		return RateMath.actual_max_rate(actual_center_rate, actual_max_rate)
	return get_max_rate()

func set_max_rate(target_max: float) -> void:
	super_rate = RateMath.super_rate_from_max_rate(rc_rate, target_max)

func duplicate_config() -> RateAxisConfig:
	var copy = RateAxisConfig.new()
	copy.rc_rate = rc_rate
	copy.super_rate = super_rate
	copy.expo = expo
	copy.actual_center_rate = actual_center_rate
	copy.actual_max_rate = actual_max_rate
	copy.actual_expo = actual_expo
	return copy

func to_dict() -> Dictionary:
	return {
		"rc_rate": rc_rate,
		"super_rate": super_rate,
		"expo": expo,
		"actual_center_rate": actual_center_rate,
		"actual_max_rate": actual_max_rate,
		"actual_expo": actual_expo
	}

static func from_dict(d: Dictionary) -> RateAxisConfig:
	var cfg = RateAxisConfig.new()
	if d.has("rc_rate"):
		cfg.rc_rate = float(d.get("rc_rate", 1.00))
		cfg.super_rate = float(d.get("super_rate", 0.70))
		cfg.expo = float(d.get("expo", 0.00))
	else:
		# Legacy format migration
		var cr = float(d.get("center_rate", 150.0))
		var mr = float(d.get("max_rate", 400.0))
		cfg.rc_rate = clampf(cr / 200.0, 0.01, 2.55)
		cfg.set_max_rate(mr)
		cfg.expo = float(d.get("expo", 0.00))
	if d.has("actual_center_rate"):
		cfg.actual_center_rate = float(d.get("actual_center_rate", 70.0))
	if d.has("actual_max_rate"):
		cfg.actual_max_rate = float(d.get("actual_max_rate", 670.0))
	if d.has("actual_expo"):
		cfg.actual_expo = float(d.get("actual_expo", 0.00))
	return cfg

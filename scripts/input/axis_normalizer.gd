class_name AxisNormalizer
extends RefCounted

## Чистый нормализатор осей стиков (Range min/center/max), раскладок Mode 1–4 и статуса калибровки.

const I18nScript = preload("res://scripts/core/i18n.gd")

const MODE_1: int = 1
const MODE_2: int = 2
const MODE_3: int = 3
const MODE_4: int = 4

const MIN_HALF_SPAN: float = 0.001
const VALID_SPAN_THRESHOLD: float = 0.2

const STATUS_CALIBRATED: int = 0
const STATUS_NOT_CALIBRATED: int = 1
const STATUS_DEVICE_MISMATCH: int = 2

const _MODE_MAPPINGS: Dictionary = {
	MODE_1: {"left_x": "yaw", "left_y": "pitch", "right_x": "roll", "right_y": "throttle"},
	MODE_2: {"left_x": "yaw", "left_y": "throttle", "right_x": "roll", "right_y": "pitch"},
	MODE_3: {"left_x": "roll", "left_y": "pitch", "right_x": "yaw", "right_y": "throttle"},
	MODE_4: {"left_x": "roll", "left_y": "throttle", "right_x": "yaw", "right_y": "pitch"},
}

const _MODE_INFOS: Dictionary = {
	MODE_1: {
		"mode": MODE_1,
		"name": "Mode 1 (Throttle right)",
		"left_stick": "Yaw / Pitch",
		"right_stick": "Roll / Throttle",
	},
	MODE_2: {
		"mode": MODE_2,
		"name": "Mode 2 (FPV standard, throttle left)",
		"left_stick": "Yaw / Throttle",
		"right_stick": "Roll / Pitch",
	},
	MODE_3: {
		"mode": MODE_3,
		"name": "Mode 3 (Throttle right, mirrored)",
		"left_stick": "Roll / Pitch",
		"right_stick": "Yaw / Throttle",
	},
	MODE_4: {
		"mode": MODE_4,
		"name": "Mode 4 (Throttle left, Pitch/Roll split)",
		"left_stick": "Roll / Throttle",
		"right_stick": "Yaw / Pitch",
	},
}


static func clamp_mode(mode: int) -> int:
	return clampi(mode, MODE_1, MODE_4)


static func get_mode_mapping(mode: int) -> Dictionary:
	return _MODE_MAPPINGS[clamp_mode(mode)].duplicate()


static func sticks_to_channels(mode: int, left_x: float, left_y: float, right_x: float, right_y: float) -> Dictionary:
	var m: Dictionary = _MODE_MAPPINGS[clamp_mode(mode)]
	var out: Dictionary = {"throttle": -1.0, "yaw": 0.0, "pitch": 0.0, "roll": 0.0}
	out[str(m["left_x"])] = left_x
	out[str(m["left_y"])] = left_y
	out[str(m["right_x"])] = right_x
	out[str(m["right_y"])] = right_y
	return out


static func channels_to_sticks(mode: int, throttle: float, yaw: float, pitch: float, roll: float) -> Dictionary:
	var m: Dictionary = _MODE_MAPPINGS[clamp_mode(mode)]
	var ch: Dictionary = {
		"throttle": throttle,
		"yaw": yaw,
		"pitch": pitch,
		"roll": roll,
	}
	return {
		"left": Vector2(float(ch[str(m["left_x"])]), float(ch[str(m["left_y"])])),
		"right": Vector2(float(ch[str(m["right_x"])]), float(ch[str(m["right_y"])])),
	}


static func get_mode_info(mode: int) -> Dictionary:
	var info: Dictionary = _MODE_INFOS[clamp_mode(mode)].duplicate()
	info["name"] = I18nScript.t(str(info.get("name", "")))
	info["left_stick"] = I18nScript.t(str(info.get("left_stick", "")))
	info["right_stick"] = I18nScript.t(str(info.get("right_stick", "")))
	return info


static func normalize_centered_axis(raw: float, r_min: float, r_center: float, r_max: float, inverted: bool = false, deadzone: float = 0.0) -> float:
	var lo: float = minf(r_min, r_max)
	var hi: float = maxf(r_min, r_max)
	if (hi - lo) < MIN_HALF_SPAN:
		return 0.0
	var c: float = clampf(r_center, lo, hi)
	var norm: float = 0.0
	if raw >= c:
		var pos_span: float = hi - c
		norm = ((raw - c) / pos_span) if pos_span >= MIN_HALF_SPAN else 0.0
	else:
		var neg_span: float = c - lo
		norm = ((raw - c) / neg_span) if neg_span >= MIN_HALF_SPAN else 0.0
	norm = clampf(norm, -1.0, 1.0)
	if inverted:
		norm = -norm
	var dz: float = clampf(deadzone, 0.0, 0.95)
	if dz > 0.0:
		var mag: float = absf(norm)
		if mag <= dz:
			return 0.0
		norm = signf(norm) * clampf((mag - dz) / (1.0 - dz), 0.0, 1.0)
	return norm


static func normalize_throttle_axis(raw: float, r_min: float, _r_center: float, r_max: float, inverted: bool = false, half_range: bool = false) -> float:
	var lo: float = minf(r_min, r_max)
	var hi: float = maxf(r_min, r_max)
	if (hi - lo) < MIN_HALF_SPAN:
		return -1.0
	if half_range and is_equal_approx(lo, -1.0) and is_equal_approx(hi, 1.0):
		var val: float = -raw if inverted else raw
		return clampf(val, 0.0, 1.0) * 2.0 - 1.0
	var t: float = clampf((raw - lo) / (hi - lo), 0.0, 1.0)
	var norm: float = t * 2.0 - 1.0
	if inverted:
		norm = -norm
	return clampf(norm, -1.0, 1.0)


static func throttle_to_unit(norm_thr: float) -> float:
	return clampf((norm_thr + 1.0) * 0.5, 0.0, 1.0)


static func is_axis_range_valid(r_min: float, r_center: float, r_max: float) -> bool:
	var lo: float = minf(r_min, r_max)
	var hi: float = maxf(r_min, r_max)
	if (hi - lo) < VALID_SPAN_THRESHOLD:
		return false
	return r_center >= (lo - 0.05) and r_center <= (hi + 0.05)


static func is_range_dict_valid(range_dict: Dictionary) -> bool:
	for ch: String in ["thr", "yaw", "pit", "rol"]:
		var r_min: float = float(range_dict.get("%s_min" % ch, -1.0))
		var r_center: float = float(range_dict.get("%s_center" % ch, 0.0))
		var r_max: float = float(range_dict.get("%s_max" % ch, 1.0))
		if not is_axis_range_valid(r_min, r_center, r_max):
			return false
	return true


static func compute_calibration_status(calibrated_flag: bool, calibrated_guid: String, current_guid: String, range_dict: Dictionary) -> Dictionary:
	if not calibrated_flag:
		return {
			"calibrated": false,
			"code": STATUS_NOT_CALIBRATED,
			"label": I18nScript.t("Not calibrated"),
		}
	var cal_g: String = calibrated_guid.strip_edges()
	var cur_g: String = current_guid.strip_edges()
	if not cal_g.is_empty() and not cur_g.is_empty() and cal_g != cur_g:
		return {
			"calibrated": false,
			"code": STATUS_DEVICE_MISMATCH,
			"label": I18nScript.t("Different device (calibration required)"),
		}
	if not is_range_dict_valid(range_dict):
		return {
			"calibrated": false,
			"code": STATUS_NOT_CALIBRATED,
			"label": I18nScript.t("Not calibrated"),
		}
	return {
		"calibrated": true,
		"code": STATUS_CALIBRATED,
		"label": I18nScript.t("Calibrated"),
	}

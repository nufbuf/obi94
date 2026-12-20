class_name RateMath


const RC_RATE_INCREMENTAL: float = 14.54
const SETPOINT_RATE_LIMIT_MIN: float = -1998.0
const SETPOINT_RATE_LIMIT_MAX: float = 1998.0
const RATE_TYPE_BETAFLIGHT: int = 0
const RATE_TYPE_ACTUAL: int = 1

static func apply_deadband(x: float, deadband: float) -> float:
	if abs(x) < deadband:
		return 0.0
	return sign(x) * (abs(x) - deadband) / (1.0 - deadband)

## Authentic Betaflight rate function matching applyBetaflightRates from Betaflight firmware:
## x: stick input normalized in [-1.0 .. 1.0]
## rc_rate: RC Rate (e.g. 1.00, range 0.01..2.55)
## super_rate: Super Rate / Rate in BF configurator (e.g. 0.70, range 0.00..0.99)
## expo: RC Expo in BF configurator (e.g. 0.00..1.00)
static func betaflight_rate(x: float, rc_rate: float, super_rate: float, expo: float) -> float:
	var abs_x = abs(x)
	var rc_cmd = x

	# 1. Expo
	if expo > 0.0:
		var expof = clampf(expo, 0.0, 1.0)
		rc_cmd = rc_cmd * (abs_x * abs_x * abs_x) * expof + rc_cmd * (1.0 - expof)

	# 2. RC Rate with incremental speedup above 2.0 (standard in BF firmware)
	var effective_rc_rate = rc_rate
	if effective_rc_rate > 2.0:
		effective_rc_rate += RC_RATE_INCREMENTAL * (effective_rc_rate - 2.0)

	# 3. Base Angle Rate: 200.0 * effective_rc_rate * rc_cmd
	var angle_rate = 200.0 * effective_rc_rate * rc_cmd

	# 4. Super Rate factor: 1.0 / (1.0 - abs_x * super_rate)
	if super_rate > 0.0:
		var super_factor = 1.0 / clampf(1.0 - (abs_x * super_rate), 0.01, 1.0)
		angle_rate *= super_factor

	return clampf(angle_rate, SETPOINT_RATE_LIMIT_MIN, SETPOINT_RATE_LIMIT_MAX)

## Calculates maximum deg/s at full stick deflection (x = 1.0)
static func betaflight_max_rate(rc_rate: float, super_rate: float) -> float:
	return abs(betaflight_rate(1.0, rc_rate, super_rate, 0.0))

## Calculates super_rate required to reach target_max deg/s for given rc_rate
static func super_rate_from_max_rate(rc_rate: float, target_max: float) -> float:
	var effective_rc_rate = rc_rate
	if effective_rc_rate > 2.0:
		effective_rc_rate += RC_RATE_INCREMENTAL * (effective_rc_rate - 2.0)
	var base_rate = 200.0 * effective_rc_rate
	if target_max <= base_rate or target_max <= 0.0:
		return 0.0
	return clampf(1.0 - (base_rate / target_max), 0.0, 0.99)

## Exact Betaflight 4.3+ Actual Rates formula (applyActualRates):
## x: stick input normalized in [-1.0 .. 1.0]
## center_sensitivity: deg/s around center stick
## max_rate: deg/s at full stick deflection
## expo: 0.00..1.00 curve exponent shaping
static func actual_rate(x: float, center_sensitivity: float, max_rate: float, expo: float) -> float:
	var abs_x: float = absf(x)
	var expof: float = clampf(expo, 0.0, 1.0)
	var x2: float = x * x
	var x5: float = x2 * x2 * x
	var shaped: float = abs_x * (x5 * expof + x * (1.0 - expof))
	var center_sens: float = maxf(0.0, center_sensitivity)
	var stick_movement: float = maxf(0.0, max_rate - center_sens)
	var angle_rate: float = x * center_sens + stick_movement * shaped
	return clampf(angle_rate, SETPOINT_RATE_LIMIT_MIN, SETPOINT_RATE_LIMIT_MAX)

## Calculates maximum deg/s at full stick deflection (x = 1.0) for Actual Rates
static func actual_max_rate(center_sensitivity: float, max_rate: float) -> float:
	return absf(actual_rate(1.0, center_sensitivity, max_rate, 0.0))

static func evaluate_axis_typed(raw_input: float, axis_config: RateAxisConfig, deadband: float, rate_type: int = RATE_TYPE_BETAFLIGHT) -> float:
	if axis_config == null:
		return 0.0
	var x: float = apply_deadband(raw_input, deadband)
	if rate_type == RATE_TYPE_ACTUAL:
		return actual_rate(x, axis_config.actual_center_rate, axis_config.actual_max_rate, axis_config.actual_expo)
	return betaflight_rate(x, axis_config.rc_rate, axis_config.super_rate, axis_config.expo)

static func evaluate_axis(raw_input: float, axis_config: RateAxisConfig, deadband: float) -> float:
	return evaluate_axis_typed(raw_input, axis_config, deadband, RATE_TYPE_BETAFLIGHT)

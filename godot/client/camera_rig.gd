extends RefCounted
class_name CameraRig
## Top-down follow for the rescue van. The JS client used
## position = lerp(position, target, 0.22) once per frame at about 60 FPS.
## That alpha is frame-rate dependent, so the same motion is floatier at 30
## and snappier at 144. The matching per-second rate solves
## 1 - exp(-rate / 60) = 0.22, which is rate = -60 * ln(0.78).
## Each step uses 1 - exp(-rate * dt).
##
## Shake is only a visual add. game_feel writes shake_offset; this rig does
## not compute trauma, noise, or magnitude.

const TELEPORT_DISTANCE := 300.0
## Look-ahead eases over this many seconds so a mobile turn does not whip.
const LOOK_AHEAD_TIME := 0.3

var shake_offset := Vector2.ZERO
## Box the target may wander before the focus moves. Zero keeps the van
## readable in the center of an io field.
var deadzone := Vector2.ZERO
## Pixels of lead along velocity. Leave at 0. A few pixels is the most this
## view should lead; large values swing the field on every turn.
var look_ahead := 0.0
## Used only when look_ahead > 0. World code may set this each frame.
var velocity := Vector2.ZERO
var position := Vector2.ZERO

var _focus := Vector2.ZERO
var _smooth := Vector2.ZERO
var _lead := Vector2.ZERO
var _last_target := Vector2.ZERO
var _basis := Vector2.ZERO
var _tracking := false


func follow_rate() -> float:
	return -60.0 * log(1.0 - 0.22)


func set_shake_offset(offset: Vector2) -> void:
	shake_offset = offset
	position = _basis + shake_offset


func snap(target: Vector2, limits: Rect2) -> Vector2:
	_focus = target
	_smooth = target
	_lead = Vector2.ZERO
	_last_target = target
	_tracking = true
	_basis = clamp_limits(target, limits)
	position = _basis + shake_offset
	return position


func follow(target: Vector2, dt: float, limits: Rect2) -> Vector2:
	if not _tracking or target.distance_to(_last_target) > TELEPORT_DISTANCE:
		return snap(target, limits)
	_last_target = target
	var step := maxf(dt, 0.0)
	var to := target - _focus
	_focus.x += maxf(absf(to.x) - deadzone.x, 0.0) * signf(to.x)
	_focus.y += maxf(absf(to.y) - deadzone.y, 0.0) * signf(to.y)
	if look_ahead > 0.0:
		var goal := Vector2.ZERO
		if velocity.length_squared() > 0.0001:
			goal = velocity.normalized() * look_ahead
		var lead_t := 1.0 - exp(-step / LOOK_AHEAD_TIME)
		_lead = _lead.lerp(goal, lead_t)
	else:
		_lead = Vector2.ZERO
	# Clamp the aim before smoothing so a point past the map does not wind
	# the spring up outside the view. Clamp the result again afterwards.
	var aim := clamp_limits(_focus + _lead, limits)
	var t := 1.0 - exp(-follow_rate() * step)
	_smooth = _smooth.lerp(aim, t)
	_basis = clamp_limits(_smooth, limits)
	position = _basis + shake_offset
	return position


static func clamp_limits(center: Vector2, limits: Rect2) -> Vector2:
	var lo := limits.position
	var hi := limits.position + limits.size
	return Vector2(
		clampf(center.x, minf(lo.x, hi.x), maxf(lo.x, hi.x)),
		clampf(center.y, minf(lo.y, hi.y), maxf(lo.y, hi.y))
	)


## Center range that keeps the view rectangle inside the map. An axis where
## the map is smaller than the view is a single centered value.
static func limits_for_view(map_rect: Rect2, view_half: Vector2) -> Rect2:
	var lo := map_rect.position + view_half
	var hi := map_rect.position + map_rect.size - view_half
	if lo.x > hi.x:
		var mid_x := map_rect.position.x + map_rect.size.x * 0.5
		lo.x = mid_x
		hi.x = mid_x
	if lo.y > hi.y:
		var mid_y := map_rect.position.y + map_rect.size.y * 0.5
		lo.y = mid_y
		hi.y = mid_y
	return Rect2(lo, hi - lo)


static func clamp_view(center: Vector2, map_rect: Rect2, view_half: Vector2) -> Vector2:
	return clamp_limits(center, limits_for_view(map_rect, view_half))

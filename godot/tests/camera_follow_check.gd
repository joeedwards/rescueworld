extends SceneTree
## Headless proof that van follow matches lerp 0.22 at 60 FPS and stays
## close at 30 and 144. A fixed per-frame lerp is printed beside it.
## A jump larger than 300px snaps on the next step.
## Run: godot --headless --path godot --script res://tests/camera_follow_check.gd

func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var failed := false
	var rig: RefCounted = load("res://client/camera_rig.gd").new()
	var rate: float = rig.follow_rate()
	var at_60 := 1.0 - exp(-rate / 60.0)
	print("RATE %.10f" % rate)
	print("AT60 %.12f" % at_60)
	if absf(at_60 - 0.22) > 1.0e-9:
		push_error("rate does not reproduce 0.22 at 60 FPS (got %.12f)" % at_60)
		failed = true
	if rig.deadzone != Vector2.ZERO or rig.look_ahead != 0.0:
		push_error("deadzone or look-ahead is not centered")
		failed = true
	var open := Rect2(-1.0e6, -1.0e6, 2.0e6, 2.0e6)
	var exp30 := _exp_trail(1.0 / 30.0, open)
	var exp144 := _exp_trail(1.0 / 144.0, open)
	var lerp30 := _lerp_trail(1.0 / 30.0, 0.22)
	var lerp144 := _lerp_trail(1.0 / 144.0, 0.22)
	print("EXP_TRAIL dt=1/30 %.4f dt=1/144 %.4f" % [exp30, exp144])
	print("LERP_TRAIL dt=1/30 %.4f dt=1/144 %.4f" % [lerp30, lerp144])
	if absf(exp30 - 15.5363) > 0.05 or absf(exp144 - 19.1002) > 0.05:
		push_error("exponential trail drifted (30=%.4f 144=%.4f)" % [exp30, exp144])
		failed = true
	if absf(exp30 - exp144) > 8.0:
		push_error("exponential follow still depends on frame rate")
		failed = true
	if absf(lerp30 - lerp144) < 20.0:
		push_error("fixed lerp comparison did not show frame-rate dependence")
		failed = true
	var jumped: Vector2 = _teleport(open)
	print("TELEPORT %s" % jumped)
	if jumped.distance_to(Vector2(391.0, 0.0)) > 0.01:
		push_error("teleport over 300px did not snap (%s)" % jumped)
		failed = true
	if _exact_300_snapped(open):
		push_error("a 300px step was treated as a teleport")
		failed = true
	var map := Rect2(0, 0, 4800, 4800)
	var half := Vector2(640, 360)
	var edge: Vector2 = rig.clamp_view(Vector2(-50, 9000), map, half)
	print("CLAMP_EDGE %s" % edge)
	if edge.distance_to(Vector2(640, 4440)) > 0.01:
		push_error("view clamp left the map (%s)" % edge)
		failed = true
	var small := Rect2(0, 0, 100, 400)
	var centered: Vector2 = rig.clamp_view(Vector2(0, 10), small, Vector2(80, 50))
	print("CLAMP_SMALL %s" % centered)
	if centered.distance_to(Vector2(50, 50)) > 0.01:
		push_error("small map axis was not centered (%s)" % centered)
		failed = true
	if not _shake_is_visual(open):
		push_error("shake offset was baked into the follow")
		failed = true
	if failed:
		quit(1)
		return
	print("CAMERA_FOLLOW_CHECK ok")
	quit(0)


func _exp_trail(dt: float, limits: Rect2) -> float:
	var rig: RefCounted = load("res://client/camera_rig.gd").new()
	var steps := int(round(2.0 / dt))
	var pos := 0.0
	rig.snap(Vector2.ZERO, limits)
	for i in steps:
		pos = 300.0 * float(i + 1) * dt
		rig.follow(Vector2(pos, 0.0), dt, limits)
	return pos - rig.position.x


func _lerp_trail(dt: float, alpha: float) -> float:
	var cam := 0.0
	var pos := 0.0
	var steps := int(round(2.0 / dt))
	for i in steps:
		pos = 300.0 * float(i + 1) * dt
		cam = lerpf(cam, pos, alpha)
	return pos - cam


func _teleport(limits: Rect2) -> Vector2:
	var rig: RefCounted = load("res://client/camera_rig.gd").new()
	rig.snap(Vector2.ZERO, limits)
	rig.follow(Vector2(90.0, 0.0), 1.0 / 60.0, limits)
	return rig.follow(Vector2(391.0, 0.0), 1.0 / 60.0, limits)


func _exact_300_snapped(limits: Rect2) -> bool:
	var rig: RefCounted = load("res://client/camera_rig.gd").new()
	rig.snap(Vector2.ZERO, limits)
	var landed: Vector2 = rig.follow(Vector2(300.0, 0.0), 1.0 / 60.0, limits)
	return landed.distance_to(Vector2(300.0, 0.0)) < 1.0


func _shake_is_visual(limits: Rect2) -> bool:
	var rig: RefCounted = load("res://client/camera_rig.gd").new()
	rig.snap(Vector2.ZERO, limits)
	rig.set_shake_offset(Vector2(12.0, -4.0))
	if rig.position.distance_to(Vector2(12.0, -4.0)) > 0.001:
		return false
	var moved: Vector2 = rig.follow(Vector2(100.0, 0.0), 1.0 / 60.0, limits)
	if moved.distance_to(Vector2(34.0, -4.0)) > 0.05:
		return false
	rig.set_shake_offset(Vector2.ZERO)
	if rig.position.distance_to(Vector2(22.0, 0.0)) > 0.05:
		return false
	var next: Vector2 = rig.follow(Vector2(100.0, 0.0), 1.0 / 60.0, limits)
	var expect := 22.0 + 0.22 * (100.0 - 22.0)
	return next.distance_to(Vector2(expect, 0.0)) <= 0.05

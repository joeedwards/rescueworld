extends SceneTree
## Wheel angle follows distance, not frame count. Gait phase follows time.
## After one second at van speed 280, a pickup hop and a driver lean are at rest.
## Run: godot --headless --path godot --script res://tests/motion_rate_check.gd

func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var failed := false
	var radius := minf(10.0, GameConstants.VAN_BASE_SIZE * 0.25)
	var per_tick := GameConstants.SHELTER_SPEED / float(GameConstants.TICK_RATE)
	var expect := GameConstants.SHELTER_SPEED / radius

	var wheel_30 := _wheel(1.0 / 30.0, per_tick)
	var wheel_60 := _wheel(1.0 / 60.0, per_tick)
	var wheel_diff := absf(wheel_30 - wheel_60)
	print("WHEEL_30 %.8f WHEEL_60 %.8f DIFF %.10f DIST_30 %.6f DIST_60 %.6f EXPECT %.6f RADIUS %.3f" % [wheel_30, wheel_60, wheel_diff, wheel_30 * radius, wheel_60 * radius, expect, radius])
	if wheel_diff > 0.0001:
		push_error("wheel angles diverge at 30 and 60 FPS (%.8f vs %.8f)" % [wheel_30, wheel_60])
		failed = true
	if absf(wheel_30 - expect) > 0.001 or absf(wheel_60 - expect) > 0.001:
		push_error("wheel angle is not distance/radius (30 %.6f 60 %.6f expect %.6f)" % [wheel_30, wheel_60, expect])
		failed = true
	var frames_30 := 30.0 * (per_tick * float(GameConstants.TICK_RATE)) / radius
	if absf(wheel_30 - frames_30) < 1.0:
		push_error("wheel angle matches a per-frame advance (%.6f)" % wheel_30)
		failed = true

	var gait_30 := _gait(1.0 / 30.0)
	var gait_60 := _gait(1.0 / 60.0)
	print("GAIT_30 t=%.6f phase=%.6f leg=%.6f wing=%.6f hop=%.6f" % [gait_30.t, gait_30.phase, gait_30.leg, gait_30.wing, gait_30.hop])
	print("GAIT_60 t=%.6f phase=%.6f leg=%.6f wing=%.6f hop=%.6f" % [gait_60.t, gait_60.phase, gait_60.leg, gait_60.wing, gait_60.hop])
	if absf(float(gait_30.phase) - float(gait_60.phase)) > 0.0001:
		push_error("gait phase diverges (%.6f vs %.6f)" % [gait_30.phase, gait_60.phase])
		failed = true
	if absf(float(gait_30.leg) - float(gait_60.leg)) > 0.0001 or absf(float(gait_30.wing) - float(gait_60.wing)) > 0.0001:
		push_error("gait pose diverges at t=1")
		failed = true
	if absf(float(gait_30.phase) - 9.0) > 0.0001:
		push_error("dog phase after 1s is %.6f, expected 9" % gait_30.phase)
		failed = true

	var hop_30 := _hop(1.0 / 30.0)
	var hop_60 := _hop(1.0 / 60.0)
	var hop_mid: float = hop_30.view.pickup_hop(0.5)
	print("HOP_30 end=%.8f HOP_60 end=%.8f MID=%.6f" % [hop_30.end, hop_60.end, hop_mid])
	if absf(float(hop_30.end)) > 0.0001 or absf(float(hop_60.end)) > 0.0001:
		push_error("pickup hop did not return to rest (30 %.6f 60 %.6f)" % [hop_30.end, hop_60.end])
		failed = true
	if hop_mid < 20.0:
		push_error("pickup hop has no arch (mid %.3f)" % hop_mid)
		failed = true

	var lean_30 := _lean(1.0 / 30.0, per_tick)
	var lean_60 := _lean(1.0 / 60.0, per_tick)
	var first_30: Vector2 = lean_30.first
	var first_60: Vector2 = lean_60.first
	var end_30: Vector2 = lean_30.end
	var end_60: Vector2 = lean_60.end
	print("LEAN_30 first=%s end=%s ang=%.6f LEAN_60 first=%s end=%s ang=%.6f" % [first_30, end_30, lean_30.ang, first_60, end_60, lean_60.ang])
	if first_30.length() < 0.5 or first_60.length() < 0.5:
		push_error("acceleration did not lean the driver (30 %s 60 %s)" % [first_30, first_60])
		failed = true
	if end_30.length() > 0.0001 or end_60.length() > 0.0001 or absf(float(lean_30.ang)) > 0.0001 or absf(float(lean_60.ang)) > 0.0001:
		push_error("lean was not at rest after 1s (30 %s ang %.5f 60 %s ang %.5f)" % [end_30, lean_30.ang, end_60, lean_60.ang])
		failed = true

	if failed:
		quit(1)
		return
	print("MOTION_RATE_CHECK ok")
	quit(0)


func _wheel(dt: float, per_tick: float) -> float:
	var view: Node2D = load("res://client/world_view.gd").new()
	root.add_child(view)
	var moving := _player("p1", Vector2(per_tick, 0.0))
	view.present_snapshot(_world([moving]), "p1")
	var n := int(round(1.0 / dt))
	for _i in n:
		view.step_wheels(dt)
	var angle: float = view.wheel_angle("p1")
	view.free()
	return angle


func _gait(dt: float) -> Dictionary:
	var view: Node2D = load("res://client/world_view.gd").new()
	root.add_child(view)
	var t := 0.0
	var phase := 0.0
	var n := int(round(1.0 / dt))
	var pose := {}
	for _i in n:
		t += dt
		phase += 9.0 * dt
		pose = view.stray_motion("dog", true, t)
	var bird: Dictionary = view.stray_motion("bird", true, t)
	var rabbit: Dictionary = view.stray_motion("rabbit", true, t)
	view.free()
	return {
		"t": t,
		"phase": phase,
		"leg": float(pose.leg),
		"wing": float(bird.wing),
		"hop": float(rabbit.hop),
	}


func _hop(dt: float) -> Dictionary:
	var view: Node2D = load("res://client/world_view.gd").new()
	root.add_child(view)
	var t := 0.0
	var hop := 0.0
	var n := int(round(1.0 / dt))
	for _i in n:
		t += dt
		hop = view.pickup_hop(t / 0.8)
	return {"end": hop, "view": view}


func _lean(dt: float, per_tick: float) -> Dictionary:
	var view: Node2D = load("res://client/world_view.gd").new()
	root.add_child(view)
	var still := _player("p1", Vector2.ZERO)
	view.present_snapshot(_world([still]), "p1")
	view.step_driver(dt)
	var moving := _player("p1", Vector2(per_tick, 0.0))
	view.present_snapshot(_world([moving]), "p1")
	var n := int(round(1.0 / dt))
	var first := Vector2.ZERO
	for i in n:
		view.step_driver(dt)
		if i == 0:
			first = view.driver_pose("p1").offset
	var pose: Dictionary = view.driver_pose("p1")
	var end: Vector2 = pose.offset
	var ang := float(pose.angle)
	view.free()
	return {"first": first, "end": end, "ang": ang}


func _player(id: String, vel: Vector2) -> Dictionary:
	return {
		"id": id,
		"display_name": id,
		"x": 400.0,
		"y": 400.0,
		"vx": vel.x,
		"vy": vel.y,
		"size": 50,
		"color": "#7bed9f",
		"pets_inside_count": 0,
		"pets_carried_ids": [],
		"pets_carried_types": [],
	}


func _world(players: Array) -> Dictionary:
	return {
		"tick": 80,
		"season": "summer",
		"players": players,
		"pets": [],
		"pickups": [],
		"shelters": [],
		"adoption_zones": [],
	}

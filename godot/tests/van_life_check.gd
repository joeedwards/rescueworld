extends SceneTree
## Headless proof for the van presentation pass.
## A moving van's wheel angle is nonzero and a still van's is 0.
## Picking up a stray starts an enter-van animation for that pet type.
## Growth and port pickups expose a label and an icon name, not only a fill.
## Run: godot --headless --path godot --script res://tests/van_life_check.gd

func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var failed := false
	var view: Node2D = load("res://client/world_view.gd").new()
	root.add_child(view)
	await process_frame

	var parked := _player("p1", "Pickle", Vector2(400, 400), Vector2.ZERO, "#c0392b")
	view.present_snapshot(_world([parked], [], []), "p1")
	view.step_wheels(0.05)
	var still_angle: float = view.wheel_angle("p1")
	print("WHEEL_STILL %.5f" % still_angle)
	if not is_zero_approx(still_angle):
		push_error("still van wheel angle is %.5f" % still_angle)
		failed = true

	var moving := _player("p1", "Pickle", Vector2(400, 400), Vector2(12.0, 0.0), "#c0392b")
	var other := _player("cpu-1", "Other", Vector2(900, 900), Vector2.ZERO, "#2980b9")
	view.present_snapshot(_world([moving, other], [], []), "p1")
	view.step_wheels(0.05)
	var moved_angle: float = view.wheel_angle("p1")
	var other_angle: float = view.wheel_angle("cpu-1")
	print("WHEEL_MOVING %.5f other_still=%.5f" % [moved_angle, other_angle])
	if is_zero_approx(moved_angle):
		push_error("moving van wheel angle is 0")
		failed = true
	if not is_zero_approx(other_angle):
		push_error("a van with no velocity spun (%.5f)" % other_angle)
		failed = true
	view.step_wheels(0.05)
	var moved_more: float = view.wheel_angle("p1")
	print("WHEEL_STILL_ROLLING %.5f" % moved_more)
	if moved_more <= moved_angle:
		push_error("moving van wheel did not advance (%.5f -> %.5f)" % [moved_angle, moved_more])
		failed = true

	parked = _player("p1", "Pickle", Vector2(430, 400), Vector2.ZERO, "#c0392b")
	view.present_snapshot(_world([parked, other], [], []), "p1")
	view.step_wheels(0.05)
	var stopped: float = view.wheel_angle("p1")
	print("WHEEL_STOPPED %.5f" % stopped)
	if not is_zero_approx(stopped):
		push_error("van that stopped still has wheel angle %.5f" % stopped)
		failed = true

	var driver: Dictionary = view.cab_driver(parked)
	var window: Rect2 = driver.window
	var head: Vector2 = driver.head
	print("DRIVER drawn=%s place=%s shirt=%s head=%s window=%s" % [driver.drawn, driver.place, driver.shirt, head, window])
	if not bool(driver.drawn) or str(driver.place) != "cab":
		push_error("driver is not drawn in the cab")
		failed = true
	if not window.has_point(head):
		push_error("driver head %s is outside the cab window %s" % [head, window])
		failed = true
	var shirt: Color = driver.shirt
	if not shirt.is_equal_approx(Color("#c0392b")):
		push_error("driver shirt %s is not the van color" % shirt)
		failed = true

	var rabbit := {"id": "hop", "x": 470.0, "y": 410.0, "vx": 0.0, "vy": 0.0, "pet_type": GameConstants.PET_RABBIT}
	var before := _player("p1", "Pickle", Vector2(430, 400), Vector2.ZERO, "#c0392b")
	before["pets_inside_count"] = 1
	before["pets_carried_ids"] = ["already"]
	before["pets_carried_types"] = [GameConstants.PET_CAT]
	view.present_snapshot(_world([before], [rabbit], []), "p1")
	if not view.board_anims().is_empty():
		push_error("baseline snapshot started a boarding animation")
		failed = true
	var after := _player("p1", "Pickle", Vector2(430, 400), Vector2.ZERO, "#c0392b")
	after["pets_inside_count"] = 2
	after["pets_carried_ids"] = ["already", "hop"]
	after["pets_carried_types"] = [GameConstants.PET_CAT, GameConstants.PET_RABBIT]
	view.present_snapshot(_world([after], [], []), "p1")
	var boards: Array = view.board_anims()
	print("BOARD %s" % boards)
	if boards.size() != 1:
		push_error("pickup started %d boarding animations, expected 1" % boards.size())
		failed = true
	elif str(boards[0].animal) != "rabbit" or int(boards[0].pet_type) != GameConstants.PET_RABBIT:
		push_error("boarding animation was %s type %s, expected rabbit" % [boards[0].animal, boards[0].pet_type])
		failed = true
	elif str(boards[0].id) != "hop" or str(boards[0].van_id) != "p1":
		push_error("boarding animation was not the picked-up pet entering p1")
		failed = true

	for kind in [GameConstants.PICKUP_GROWTH, GameConstants.PICKUP_SPEED, GameConstants.PICKUP_PORT, GameConstants.PICKUP_SHELTER_PORT]:
		var marker: Dictionary = view.pickup_marker(kind)
		print("PICKUP type=%d label=%s icon=%s fill=%s" % [kind, marker.label, marker.icon, marker.fill])
		if str(marker.label) == "" or str(marker.icon) == "" or bool(marker.camp):
			push_error("pickup %d has no label or icon" % kind)
			failed = true
	var growth: Dictionary = view.pickup_marker(GameConstants.PICKUP_GROWTH)
	var port: Dictionary = view.pickup_marker(GameConstants.PICKUP_PORT)
	var speed: Dictionary = view.pickup_marker(GameConstants.PICKUP_SPEED)
	var home: Dictionary = view.pickup_marker(GameConstants.PICKUP_SHELTER_PORT)
	if str(growth.label) != "+Size" or str(growth.icon) != "growth":
		push_error("growth pickup is %s / %s" % [growth.label, growth.icon])
		failed = true
	if str(port.label) != "Random" or str(port.icon) != "port":
		push_error("port pickup is %s / %s" % [port.label, port.icon])
		failed = true
	if str(speed.label) != "Speed" or str(speed.icon) != "speed":
		push_error("speed pickup is %s / %s" % [speed.label, speed.icon])
		failed = true
	if str(home.label) != "Home" or str(home.icon) != "home":
		push_error("home port pickup is %s / %s" % [home.label, home.icon])
		failed = true
	var camp: Dictionary = view.breeder_camp_summary(4)
	var camp_marker: Dictionary = view.pickup_marker(GameConstants.PICKUP_BREEDER)
	print("CAMP tent=%s pink_circle=%s mill=%s marker=%s" % [camp.tent, camp.pink_circle, camp.mill_png, camp_marker.icon])
	if not bool(camp.tent) or bool(camp.pink_circle) or bool(camp.mill_png) or str(camp_marker.icon) != "tent":
		push_error("breeder camp is no longer the tent")
		failed = true

	var opening: Dictionary = view.rear_opening(1.0)
	var parts: Array = opening.parts
	var gaps: Array = opening.rim_gap
	var left: Array = opening.left_x
	var right: Array = opening.right_x
	var colors: Dictionary = opening.colors
	print("OPENING kind=%s single_rect=%s parts=%s gaps=%s left=%s right=%s back_shift=%.2f swing=%.2f tip=(%.2f,%.2f) hinge=(%.2f,%.2f)" % [opening.kind, opening.single_rect, parts, gaps, left, right, opening.back_shift, opening.door_swing, opening.door_tip_x, opening.door_tip_y, opening.hinge_x, opening.hinge_y])
	if str(opening.kind) != "interior" or bool(opening.single_rect):
		push_error("rear opening is still a single rect")
		failed = true
	if parts.find("jamb") < 0 or parts.find("back_wall") < 0 or parts.find("floor") < 0 or parts.find("rim") < 0 or parts.find("door") < 0:
		push_error("rear opening is missing an interior part: %s" % parts)
		failed = true
	for key in ["jamb", "back", "floor"]:
		var paint: Color = colors[key]
		if paint.a < 0.99:
			push_error("opening %s is a tint (alpha %.2f)" % [key, paint.a])
			failed = true
	if gaps.size() < 4:
		push_error("rim gap was not sampled along the body")
		failed = true
	else:
		var gap0 := float(gaps[0])
		for g in gaps:
			if absf(float(g) - gap0) > 0.15:
				push_error("rim does not follow the body (gaps %s)" % gaps)
				failed = true
				break
	if left.size() < 5 or float(left[2]) > float(left[0]) - 1.5 or float(left[2]) > float(left[4]) - 1.5:
		push_error("opening left edge is a straight or skewed side %s" % left)
		failed = true
	if absf(float(left[0]) - float(left[4])) > 0.2 or absf(float(left[1]) - float(left[3])) > 0.2:
		push_error("opening is skewed (left edge %s)" % left)
		failed = true
	if absf(float(right[0]) - float(right[1])) > 0.05 or absf(float(right[1]) - float(right[2])) > 0.05:
		push_error("opening right edge is sheared %s" % right)
		failed = true
	if float(opening.back_shift) < 3.0:
		push_error("opening has no interior depth (shift %.2f)" % opening.back_shift)
		failed = true
	if float(opening.door_swing) < 1.5 or float(opening.door_tip_x) >= float(opening.hinge_x) - 4.0 or float(opening.door_tip_y) >= float(opening.hinge_y):
		push_error("door does not read as open (swing %.2f tip %.2f,%.2f hinge %.2f,%.2f)" % [opening.door_swing, opening.door_tip_x, opening.door_tip_y, opening.hinge_x, opening.hinge_y])
		failed = true

	var coast := _player("p1", "Pickle", Vector2(430, 400), Vector2.ZERO, "#7bed9f")
	view.present_snapshot(_world([coast], [], []), "p1")
	view.step_driver(0.05)
	var rest_head: Vector2 = view.cab_driver(coast).head
	var pulling := _player("p1", "Pickle", Vector2(430, 400), Vector2(12.0, 0.0), "#7bed9f")
	view.present_snapshot(_world([pulling], [], []), "p1")
	view.step_driver(0.05)
	var leaned: Vector2 = view.cab_driver(pulling).head
	var pose: Dictionary = view.driver_pose("p1")
	var pose_offset: Vector2 = pose.offset
	print("DRIVER_ACCEL rest=%s head=%s offset=%s angle=%.3f" % [rest_head, leaned, pose_offset, pose.angle])
	if leaned.x >= rest_head.x - 0.7 or pose_offset.x >= -0.7:
		push_error("positive acceleration did not offset the driver (head %s rest %s offset %s)" % [leaned, rest_head, pose_offset])
		failed = true

	for _coast in 12:
		view.step_driver(0.05)
	var coast_offset: Vector2 = view.driver_pose("p1").offset
	print("DRIVER_COAST offset=%s" % coast_offset)
	if coast_offset.length() > 0.45:
		push_error("constant speed kept the driver leaning (%s)" % coast_offset)
		failed = true

	var stopped_p := _player("p1", "Pickle", Vector2(460, 400), Vector2.ZERO, "#7bed9f")
	view.present_snapshot(_world([stopped_p], [], []), "p1")
	var xs: Array = []
	for _i in 40:
		view.step_driver(0.05)
		xs.append(view.cab_driver(stopped_p).head.x)
	var peak := float(xs[0])
	var trough := float(xs[0])
	var peak_i := 0
	var trough_i := 0
	for i in xs.size():
		var x := float(xs[i])
		if x > peak:
			peak = x
			peak_i = i
		if x < trough:
			trough = x
			trough_i = i
	var settled := float(xs[xs.size() - 1])
	print("DRIVER_STOP peak=%.3f@%d trough=%.3f@%d settled=%.3f rest=%.3f" % [peak, peak_i, trough, trough_i, settled, rest_head.x])
	if peak < rest_head.x + 0.8:
		push_error("a stop did not rock the driver (peak %.3f rest %.3f)" % [peak, rest_head.x])
		failed = true
	if trough_i <= peak_i or trough > rest_head.x - 0.25:
		push_error("a stop did not rock the driver back after the lurch (trough %.3f@%d peak %.3f@%d)" % [trough, trough_i, peak, peak_i])
		failed = true
	if absf(settled - rest_head.x) > 0.08 or view.driver_pose("p1").offset.length() > 0.08:
		push_error("zero speed left the driver offset (head %.3f rest %.3f pose %s)" % [settled, rest_head.x, view.driver_pose("p1").offset])
		failed = true

	var straight := _player("p1", "Pickle", Vector2(460, 400), Vector2(12.0, 0.0), "#7bed9f")
	view.present_snapshot(_world([straight], [], []), "p1")
	view.step_driver(0.05)
	view.step_driver(0.05)
	var turning := _player("p1", "Pickle", Vector2(460, 400), Vector2(0.0, 12.0), "#7bed9f")
	view.present_snapshot(_world([turning], [], []), "p1")
	view.step_driver(0.05)
	var turned: Dictionary = view.driver_pose("p1")
	var turned_offset: Vector2 = turned.offset
	print("DRIVER_TORQUE offset=%s angle=%.3f" % [turned_offset, turned.angle])
	if absf(float(turned.angle)) < 0.05 and absf(turned_offset.y) < 0.15:
		push_error("a turn did not lean the driver (offset %s angle %.3f)" % [turned_offset, turned.angle])
		failed = true

	await process_frame
	if failed:
		quit(1)
		return
	print("VAN_LIFE_CHECK ok")
	quit(0)


func _player(id: String, name: String, pos: Vector2, vel: Vector2, color: String) -> Dictionary:
	return {
		"id": id,
		"display_name": name,
		"x": pos.x,
		"y": pos.y,
		"vx": vel.x,
		"vy": vel.y,
		"size": 50,
		"color": color,
		"pets_inside_count": 0,
		"pets_carried_ids": [],
		"pets_carried_types": [],
	}


func _world(players: Array, pets: Array, pickups: Array) -> Dictionary:
	return {
		"tick": 80,
		"season": "summer",
		"players": players,
		"pets": pets,
		"pickups": pickups,
		"shelters": [],
		"adoption_zones": [],
	}

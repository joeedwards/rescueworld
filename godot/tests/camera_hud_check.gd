extends SceneTree
## Headless proof for the bottom-bar van pin and the port counters.
## A van on the bottom edge of the map keeps a world-space camera that is not
## parented to the HUD, driving up leaves the bar, and a home port snaps the
## camera onto the shelter. The HUD labels read port_charges and
## shelter_port_charges off the player.
## Run: godot --headless --path godot --script res://tests/camera_hud_check.gd

func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var failed := false
	root.size = Vector2i(1280, 720)
	var view: Node2D = load("res://client/world_view.gd").new()
	root.add_child(view)
	await process_frame
	var hud := view.get_node_or_null("GameplayHud")
	var cam: Camera2D = view.camera
	if cam == null or cam.get_parent() != view:
		push_error("camera is not a child of the world view")
		failed = true
	elif _under(cam, hud):
		push_error("camera is parented to the HUD")
		failed = true
	else:
		print("CAMERA_PARENT %s" % cam.get_parent().name)
	var bottom_y := GameConstants.MAP_HEIGHT - GameConstants.VAN_FIXED_RADIUS
	var bottom_x := GameConstants.MAP_WIDTH - GameConstants.VAN_FIXED_RADIUS
	var snap := _snap(bottom_x, bottom_y, 4, 2, "shelter-1")
	view.apply_snapshot(snap, "p1")
	for _i in 5:
		await process_frame
	var follow: Vector2 = view._follow_point()
	var screen_y := _screen_y(view, follow)
	var extent: Vector2 = view._van_visual_extent()
	var vp_h := view.get_viewport().get_visible_rect().size.y
	var visual_bottom := screen_y + extent.y
	var bar_top := vp_h - GameplayHud.HUD_BOTTOM_PX
	print("BOTTOM follow=%s cam=%s screen_y=%.2f visual_bottom=%.2f bar_top=%.2f drag=%s" % [
		follow, view.cam_pos, screen_y, visual_bottom, bar_top, view.drag_offset
	])
	if follow.y < GameConstants.MAP_HEIGHT * 0.9:
		push_error("van follow point left the bottom of the map")
		failed = true
	if absf(view.drag_offset.y) > 0.01:
		push_error("edge clamp was written into the pan offset (%.2f)" % view.drag_offset.y)
		failed = true
	if visual_bottom > bar_top + 0.51:
		push_error("van sprite sits inside the bottom bar (%.2f > %.2f)" % [visual_bottom, bar_top])
		failed = true
	if _under(cam, hud):
		push_error("camera moved onto the HUD")
		failed = true
	# Small step up. Not a teleport, so a sticky pan offset would keep the sprite in the bar.
	var raised := bottom_y - 80.0
	view.apply_snapshot(_snap(bottom_x, raised, 4, 2, "shelter-1"), "p1")
	for _i in 40:
		await process_frame
	var follow_up: Vector2 = view._follow_point()
	var screen_up := _screen_y(view, follow_up)
	print("RAISED follow=%s cam=%s screen_y=%.2f drag=%s" % [follow_up, view.cam_pos, screen_up, view.drag_offset])
	if absf(view.drag_offset.y) > 0.01:
		push_error("pan offset stuck after driving up (%.2f)" % view.drag_offset.y)
		failed = true
	if screen_up > screen_y - 40.0:
		push_error("van stayed pinned in the bar while moving up (%.2f -> %.2f)" % [screen_y, screen_up])
		failed = true
	# Home port. The camera target must be the shelter on the next frame.
	var shelter := Vector2(900.0, 700.0)
	view.apply_snapshot(_snap(shelter.x, shelter.y, 3, 1, "shelter-1"), "p1")
	await process_frame
	var follow_home: Vector2 = view._follow_point()
	var want: Vector2 = view._clamp_cam(shelter)
	print("HOME follow=%s cam=%s want=%s" % [follow_home, view.cam_pos, want])
	if follow_home.distance_to(shelter) > 1.0:
		push_error("home port did not move the van to the shelter")
		failed = true
	if view.cam_pos.distance_to(want) > 1.0:
		push_error("home port did not snap the camera (cam %s want %s)" % [view.cam_pos, want])
		failed = true
	if cam.get_parent() != view:
		push_error("camera left the world after the home port")
		failed = true
	var random_btn := view.get_node_or_null("GameplayHud/HudRoot/PortRow/RandomPort") as Button
	var home_btn := view.get_node_or_null("GameplayHud/HudRoot/PortRow/HomePort") as Button
	if random_btn == null or home_btn == null:
		push_error("port buttons missing")
		failed = true
	else:
		print("PORTS random='%s' home='%s'" % [random_btn.text, home_btn.text])
		if random_btn.text != "Random [P] (3)" or not random_btn.visible:
			push_error("random port label is not the live charge")
			failed = true
		if home_btn.text != "Home [H] (1)" or not home_btn.visible:
			push_error("home port label is not the live charge")
			failed = true
		view.apply_snapshot(_snap(shelter.x, shelter.y, 0, 5, ""), "p1")
		print("PORTS_NEXT random='%s' vis=%s home='%s' vis=%s" % [
			random_btn.text, random_btn.visible, home_btn.text, home_btn.visible
		])
		if random_btn.visible:
			push_error("random port stayed visible at 0 charges")
			failed = true
		if home_btn.text != "Home [H] (5) 🔒" or not home_btn.visible:
			push_error("home port did not follow shelter_port_charges")
			failed = true
	if failed:
		quit(1)
		return
	print("CAMERA_HUD_CHECK ok")
	quit(0)


func _snap(x: float, y: float, ports: int, homes: int, shelter_id: String) -> Dictionary:
	var player := {
		"id": "p1",
		"x": x,
		"y": y,
		"vx": 0.0,
		"vy": 0.0,
		"size": 50,
		"pets_inside_count": 1,
		"money": 10,
		"total_adoptions": 1,
		"port_charges": ports,
		"shelter_port_charges": homes,
		"shelter_id": shelter_id,
	}
	return {
		"tick": 20,
		"season": "fall",
		"players": [player],
		"shelters": [],
		"pets": [],
	}


func _screen_y(view: Node2D, world: Vector2) -> float:
	var half: Vector2 = view._view_half()
	return half.y + (world.y - view.cam_pos.y)


func _under(node: Node, ancestor: Node) -> bool:
	if ancestor == null or node == null:
		return false
	var cursor := node
	while cursor != null:
		if cursor == ancestor:
			return true
		cursor = cursor.get_parent()
	return false

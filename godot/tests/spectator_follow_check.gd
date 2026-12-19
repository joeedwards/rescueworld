extends SceneTree
## Headless proof that a spectator cycles vans with the original keys and
## selects one by click or tap. Driving input does not cycle.
## Run: godot --headless --path godot --script res://tests/spectator_follow_check.gd
##
## client/src/main.ts onKeyDown: ArrowRight/KeyD next, ArrowLeft/KeyA previous.
## Space is not bound. handleObserverTapOnVan uses a 70px radius.
## panCameraToMinimapPos sets free look. Eliminated drag is isPlayerObserver.

var failed := false


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var view: Node2D = load("res://client/world_view.gd").new()
	root.add_child(view)
	await process_frame
	var snap := _snap(false)
	view.apply_snapshot(snap, "spectator")
	for _i in 8:
		await process_frame
	_expect(view.spectator_followed_id() == "mittens", "initial follow is not the first living van (%s)" % view.spectator_followed_id())
	_expect(view.cam_pos.distance_to(Vector2(2000, 2400)) < 2.0, "camera did not start on Mittens %s" % view.cam_pos)
	var hud := _labels(view.get_node("GameplayHud"))
	_expect(hud.find("Mittens - Size: 9") >= 0, "HUD missed the followed van: %s" % hud)
	_expect(hud.find("Pets: 6/9") >= 0, "HUD missed pets: %s" % hud)
	_expect(hud.find("A/D") >= 0 and hud.find("Tap a van") >= 0, "HUD missed the original hint: %s" % hud)

	_key(view, KEY_RIGHT)
	_expect(view.spectator_followed_id() == "boots", "ArrowRight did not cycle to Boots (%s)" % view.spectator_followed_id())
	_expect(view.cam_pos.distance_to(Vector2(2600, 2400)) < 2.0, "ArrowRight did not snap the camera %s" % view.cam_pos)
	_key(view, KEY_RIGHT)
	_expect(view.spectator_follow_index() == 2, "second ArrowRight did not advance the index (%s)" % view.spectator_follow_index())
	_expect(view.spectator_followed_id() == "mittens", "index did not wrap with modulo (%s)" % view.spectator_followed_id())
	_key(view, KEY_LEFT)
	_expect(view.spectator_followed_id() == "boots", "ArrowLeft did not step back to Boots (%s)" % view.spectator_followed_id())
	_key(view, KEY_A)
	_expect(view.spectator_followed_id() == "mittens", "KeyA did not step back to Mittens (%s)" % view.spectator_followed_id())
	_key(view, KEY_A)
	_expect(view.spectator_follow_index() == 0, "KeyA wrapped below 0 (%s)" % view.spectator_follow_index())
	_key(view, KEY_D)
	_expect(view.spectator_followed_id() == "boots", "KeyD did not cycle to Boots (%s)" % view.spectator_followed_id())
	_key(view, KEY_SPACE)
	_key(view, KEY_UP)
	_key(view, KEY_W)
	_expect(view.spectator_followed_id() == "boots", "Space/Up/W changed the follow target (%s)" % view.spectator_followed_id())

	_click(view, _screen(view, Vector2(2000, 2400)))
	_expect(view.spectator_followed_id() == "mittens", "click on Mittens did not select that van (%s)" % view.spectator_followed_id())
	_expect(view.cam_pos.distance_to(Vector2(2000, 2400)) < 2.0, "click did not snap onto Mittens %s" % view.cam_pos)
	_click(view, _screen(view, Vector2(2000, 2000)))
	_expect(view.spectator_followed_id() == "mittens", "click on an eliminated van changed follow (%s)" % view.spectator_followed_id())
	_key(view, KEY_RIGHT)
	_click(view, _screen(view, Vector2(2071, 2400)))
	_expect(view.spectator_followed_id() == "boots", "click 71px from Mittens still selected a van (%s)" % view.spectator_followed_id())
	_click(view, _screen(view, Vector2(2070, 2400)))
	_expect(view.spectator_followed_id() == "mittens", "click at the 70px radius missed Mittens (%s)" % view.spectator_followed_id())

	_touch_swipe(view, Vector2(100, 400), Vector2(180, 400))
	_expect(view.spectator_followed_id() == "boots", "swipe right did not cycle (%s)" % view.spectator_followed_id())
	_touch_tap(view, _screen(view, Vector2(2000, 2400)))
	_expect(view.spectator_followed_id() == "mittens", "tap on Mittens did not select that van (%s)" % view.spectator_followed_id())

	view.pan_to_world(Vector2(3200, 2400))
	_expect(view.spectator_is_free_look(), "minimap click did not enter free look")
	_expect(view.spectator_followed_id() == "", "free look still reported a followed van")
	_expect(view.cam_pos.distance_to(Vector2(3200, 2400)) < 2.0, "free look camera missed the minimap point %s" % view.cam_pos)
	_key(view, KEY_LEFT)
	_expect(not view.spectator_is_free_look(), "ArrowLeft did not leave free look")
	_expect(view.spectator_followed_id() == "mittens", "leaving free look did not resume Mittens (%s)" % view.spectator_followed_id())

	view.apply_snapshot(_snap(false), "mittens")
	for _i in 6:
		await process_frame
	var driving: Vector2 = view._follow_point()
	_expect(driving.distance_to(Vector2(2000, 2400)) < 2.0, "driving follow left Mittens %s" % driving)
	_expect(view.spectator_followed_id() == "", "a driver was treated as a spectator")
	var cam_before: Vector2 = view.cam_pos
	_key(view, KEY_RIGHT)
	_key(view, KEY_D)
	_key(view, KEY_SPACE)
	_click(view, _screen(view, Vector2(2600, 2400)))
	_expect(view._follow_point().distance_to(driving) < 2.0, "driving keys or a click moved the follow target")
	_expect(view.cam_pos.distance_to(cam_before) < 2.0, "driving keys panned the camera %s -> %s" % [cam_before, view.cam_pos])
	view.pan_to_world(Vector2(2200, 2400))
	_expect(not view.spectator_is_free_look(), "driving minimap entered spectator free look")
	_expect(absf(view.drag_offset.x - 200.0) < 5.0, "driving minimap did not pan (offset %s)" % view.drag_offset)

	var elim := _snap(true)
	view.apply_snapshot(elim, "mittens")
	for _i in 4:
		await process_frame
	_expect(view.local_eliminated(), "eliminated flag did not stick")
	_expect(view.cam_pos.distance_to(Vector2(2000, 2400)) < 2.0, "eliminated camera did not start on the van %s" % view.cam_pos)
	var parked: Vector2 = view.cam_pos
	_drag(view, Vector2(40, 0))
	_expect(view.cam_pos.x < parked.x - 30.0, "eliminated drag did not pan (%s -> %s)" % [parked, view.cam_pos])
	_expect(view.cam_pos.distance_to(Vector2(2600, 2400)) > 200.0, "eliminated drag jumped to the other van")
	_key(view, KEY_RIGHT)
	_expect(view.spectator_followed_id() == "", "eliminated ArrowRight started spectator follow")

	if failed:
		quit(1)
		return
	print("SPECTATOR_FOLLOW_CHECK ok")
	print("KEYS ArrowLeft ArrowRight KeyA KeyD cycle; Space does not; tap radius 70; minimap free look")
	quit(0)


func _expect(ok: bool, message: String) -> void:
	if ok:
		return
	failed = true
	push_error(message)


func _key(view: Node, code: Key) -> void:
	var ev := InputEventKey.new()
	ev.pressed = true
	ev.echo = false
	ev.keycode = code
	ev.physical_keycode = code
	view._unhandled_input(ev)


func _click(view: Node, pos: Vector2) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = false
	ev.position = pos
	ev.global_position = pos
	view._unhandled_input(ev)


func _touch_swipe(view: Node, start: Vector2, end: Vector2) -> void:
	var down := InputEventScreenTouch.new()
	down.index = 0
	down.pressed = true
	down.position = start
	view._unhandled_input(down)
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = end
	drag.relative = end - start
	view._unhandled_input(drag)
	var up := InputEventScreenTouch.new()
	up.index = 0
	up.pressed = false
	up.position = end
	view._unhandled_input(up)


func _touch_tap(view: Node, pos: Vector2) -> void:
	var down := InputEventScreenTouch.new()
	down.index = 0
	down.pressed = true
	down.position = pos
	view._unhandled_input(down)
	var up := InputEventScreenTouch.new()
	up.index = 0
	up.pressed = false
	up.position = pos
	view._unhandled_input(up)


func _drag(view: Node, delta: Vector2) -> void:
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = Vector2(400, 400)
	down.global_position = down.position
	view._unhandled_input(down)
	var motion := InputEventMouseMotion.new()
	motion.relative = delta
	motion.position = Vector2(400, 400) + delta
	motion.global_position = motion.position
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	view._unhandled_input(motion)


func _screen(view: Node2D, world: Vector2) -> Vector2:
	var vp := view.get_viewport().get_visible_rect().size
	var zoom := Vector2.ONE
	if view.camera != null:
		zoom = view.camera.zoom
	return Vector2(
		(world.x - view.cam_pos.x) * zoom.x + vp.x * 0.5,
		(world.y - view.cam_pos.y) * zoom.y + vp.y * 0.5
	)


func _labels(node: Node) -> String:
	var text := ""
	if node is Label:
		text = (node as Label).text
	for child in node.get_children():
		var more := _labels(child)
		if more != "":
			text = text + " | " + more if text != "" else more
	return text


func _snap(mittens_out: bool) -> Dictionary:
	return {
		"tick": 40,
		"season": "summer",
		"players": [
			{
				"id": "mittens",
				"display_name": "Mittens",
				"x": 2000.0,
				"y": 2400.0,
				"vx": 0.0,
				"vy": 0.0,
				"size": 9,
				"pets_inside_count": 6,
				"money": 12,
				"eliminated": mittens_out,
			},
			{
				"id": "ghost",
				"display_name": "Ghost",
				"x": 2000.0,
				"y": 2000.0,
				"vx": 0.0,
				"vy": 0.0,
				"size": 3,
				"pets_inside_count": 0,
				"money": 0,
				"eliminated": true,
			},
			{
				"id": "boots",
				"display_name": "Boots",
				"x": 2600.0,
				"y": 2400.0,
				"vx": 0.0,
				"vy": 0.0,
				"size": 4,
				"pets_inside_count": 1,
				"money": 4,
				"eliminated": false,
			},
		],
		"pets": [],
		"shelters": [],
	}

extends SceneTree
## Headless proof for client juice.
## Two medium events 30ms apart must leave Engine.time_scale at 1,
## decay trauma to 0 within 1/decay seconds, and rest the pop at Vector2.ONE.
## Run: godot --headless --path godot --script res://tests/game_feel_check.gd

func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var failed := false
	Engine.max_fps = 60
	var feel: Node = load("res://client/game_feel.gd").new()
	feel.name = "GameFeel"
	root.add_child(feel)
	await process_frame
	if Engine.time_scale != 1.0:
		push_error("time scale was %s before the events" % Engine.time_scale)
		failed = true
	feel.adopt(Vector2.ZERO)
	await create_timer(0.03, true, false, true).timeout
	feel.adopt(Vector2.ZERO)
	var stacked: float = feel.trauma
	print("TRAUMA_AFTER %.4f time_scale=%.3f" % [stacked, Engine.time_scale])
	if Engine.time_scale != 1.0:
		push_error("time scale changed on the second medium event")
		failed = true
	if stacked <= 0.42:
		push_error("second medium event replaced trauma (%.4f) instead of adding" % stacked)
		failed = true
	var limit := 1.0 / float(feel.decay)
	var t0 := Time.get_ticks_msec()
	var cleared := -1.0
	while true:
		await process_frame
		var elapsed := float(Time.get_ticks_msec() - t0) / 1000.0
		if feel.trauma == 0.0:
			cleared = elapsed
			break
		if elapsed > limit + 0.05:
			cleared = elapsed
			break
	var pop: CanvasItem = feel.get_node("Juice/Pop")
	# The rise finishes after the scale. Give the rest callback this frame.
	await process_frame
	print("TRAUMA_CLEAR seconds=%.4f limit=%.4f trauma=%.4f scale=%s time_scale=%.3f" % [
		cleared, limit, feel.trauma, pop.scale, Engine.time_scale
	])
	if feel.trauma != 0.0:
		push_error("trauma was still %.4f after %.4f s (limit %.4f)" % [feel.trauma, cleared, limit])
		failed = true
	if cleared > limit + 0.05:
		push_error("trauma cleared at %.4f s, past 1/decay %.4f" % [cleared, limit])
		failed = true
	if pop.scale != Vector2.ONE:
		push_error("pop scale rested at %s" % pop.scale)
		failed = true
	if Engine.time_scale != 1.0:
		push_error("time scale was %s after the shake decayed" % Engine.time_scale)
		failed = true
	var rested: Vector2 = feel.apply_shake_offset(Vector2(4, 5))
	if rested != Vector2(4, 5):
		push_error("shake offset did not return to zero (%s)" % rested)
		failed = true
	if not await _hooks():
		failed = true
	if failed:
		quit(1)
		return
	print("GAME_FEEL_CHECK ok")
	quit(0)


func _hooks() -> bool:
	var ok := true
	var view: Node2D = load("res://client/world_view.gd").new()
	root.add_child(view)
	await process_frame
	var feel: Node = view.get_node_or_null("GameFeel")
	if feel == null:
		push_error("world view did not create GameFeel")
		return false
	var toggle := _find_shake(view)
	if toggle == null:
		push_error("screen shake toggle missing")
		return false
	print("SHAKE_TOGGLE pressed=%s text=%s" % [toggle.button_pressed, toggle.text])
	if not toggle.button_pressed:
		push_error("screen shake defaulted off")
		ok = false
	toggle.button_pressed = false
	if feel.strength != 0.0:
		push_error("toggle off left strength at %s" % feel.strength)
		ok = false
	toggle.button_pressed = true
	if feel.strength != 1.0:
		push_error("toggle on left strength at %s" % feel.strength)
		ok = false
	var mini := {"rescued": 0, "pet_count": 2, "ui_rev": 1, "ingredients": [], "is_mill": false, "ingredient_count": 1}
	view.apply_snapshot(_snap(2, 1, 10, 0, 0, [], mini, []), "p1")
	_expect(feel, 0, "baseline")
	view.apply_snapshot(_snap(1, 1, 10, 0, 0, [], _mini(1, 2), []), "p1")
	if not _expect(feel, 2, "port+hit"):
		ok = false
	var saw := false
	for _i in 8:
		feel._process(0.016)
		if view._cam_rig.shake_offset.length() > 0.2:
			saw = true
			break
	print("RIG_OFFSET %s" % view._cam_rig.shake_offset)
	if not saw:
		push_error("camera rig shake_offset stayed near zero during trauma")
		ok = false
	view.apply_snapshot(_snap(1, 1, 7, 0, 0, [], _mini(1, 3), []), "p1")
	if not _expect(feel, 3, "fail"):
		ok = false
	view.apply_snapshot(_snap(1, 1, 7, 0, 0, [], null, []), "p1")
	if not _expect(feel, 4, "camp clear"):
		ok = false
	var pet := [{"id": "pet1", "x": 2420.0, "y": 2400.0, "pet_type": 0}]
	view.apply_snapshot(_snap(1, 1, 7, 0, 0, pet, null, []), "p1")
	if not _expect(feel, 4, "pet appears"):
		ok = false
	view.apply_snapshot(_snap(1, 1, 7, 0, 1, [], null, []), "p1")
	if not _expect(feel, 5, "pickup"):
		ok = false
	view.apply_snapshot(_snap(1, 1, 7, 1, 0, [], null, []), "p1")
	if not _expect(feel, 6, "adopt"):
		ok = false
	view.apply_snapshot(_snap(1, 0, 7, 1, 0, [], null, []), "p1")
	if not _expect(feel, 7, "home"):
		ok = false
	var orb := [{"id": "orb1", "x": 2400.0, "y": 2400.0, "type": 0}]
	view.apply_snapshot(_snap(1, 0, 7, 1, 0, [], null, orb), "p1")
	if not _expect(feel, 7, "orb shown"):
		ok = false
	view.apply_snapshot(_snap(1, 0, 7, 1, 0, [], null, []), "p1")
	if not _expect(feel, 8, "orb pickup"):
		ok = false
	if Engine.time_scale != 1.0:
		push_error("time scale changed while hooking events")
		ok = false
	return ok


func _expect(feel: Node, count: int, label: String) -> bool:
	print("FIRED %s events=%d" % [label, feel.events_fired])
	if int(feel.events_fired) != count:
		push_error("%s fired %d events, wanted %d" % [label, feel.events_fired, count])
		return false
	return true


func _mini(rescued: int, rev: int) -> Dictionary:
	return {
		"rescued": rescued,
		"pet_count": 2,
		"ui_rev": rev,
		"ingredients": [],
		"is_mill": false,
		"ingredient_count": 1,
	}


func _snap(ports: int, homes: int, money: int, adopts: int, pets_n: int, pets: Array, mini, pickups: Array) -> Dictionary:
	var player := {
		"id": "p1",
		"x": 2400.0,
		"y": 2400.0,
		"vx": 0.0,
		"vy": 0.0,
		"size": 8,
		"pets_inside_count": pets_n,
		"money": money,
		"total_adoptions": adopts,
		"port_charges": ports,
		"shelter_port_charges": homes,
		"eliminated": false,
	}
	var games := {}
	if mini is Dictionary:
		games["p1"] = mini
	return {
		"tick": 20,
		"season": "fall",
		"players": [player],
		"pets": pets,
		"pickups": pickups,
		"shelters": [],
		"breeder_shelters": [],
		"adoption_events": [],
		"breeder_minigames": games,
	}


func _find_shake(node: Node) -> CheckButton:
	if node is CheckButton and node.name == "ShakeToggle":
		return node
	for child in node.get_children():
		var found := _find_shake(child)
		if found != null:
			return found
	return null

extends SceneTree
## Headless proof: strays at the map edge and the screen border stay in the
## draw list when the van is pinned in the corner. Still strays there are the
## emoji, not dropped by a HUD inset or by interpolation.
## Run: godot --headless --path godot --script res://tests/stray_edge_check.gd

func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var failed := false
	root.size = Vector2i(1280, 720)
	var view: Node2D = load("res://client/world_view.gd").new()
	root.add_child(view)
	await process_frame
	var van := Vector2(
		GameConstants.MAP_WIDTH - GameConstants.VAN_FIXED_RADIUS,
		GameConstants.MAP_HEIGHT - GameConstants.VAN_FIXED_RADIUS
	)
	var pets: Array = [
		_pet("under", van.x, van.y, 0.0, 0.0),
		_pet("beside", van.x - 24.0, van.y, 0.0, 0.0),
		_pet("corner", GameConstants.MAP_WIDTH - 2.0, GameConstants.MAP_HEIGHT - 2.0, 0.0, 0.0),
		_pet("north", GameConstants.MAP_WIDTH - 2.0, 2.0, 0.0, 0.0),
		_pet("west", 2.0, GameConstants.MAP_HEIGHT - 2.0, 0.0, 0.0),
		_pet("origin", 0.0, 0.0, 0.0, 0.0),
		_pet("wander", van.x - 16.0, van.y - 16.0, 3.5, 0.0),
	]
	view.apply_snapshot(_snap(van, pets), "p1")
	for _i in 8:
		await process_frame
	var view_rect: Rect2 = view._view_rect()
	var cull: Rect2 = view._stray_cull_rect()
	print("VIEW %s" % view_rect)
	print("CULL %s" % cull)
	print("CAM %s" % view.cam_pos)
	if cull.size.x + 0.01 < view_rect.size.x or cull.size.y + 0.01 < view_rect.size.y:
		push_error("stray cull is smaller than the camera view")
		failed = true
	if cull.position.x > view_rect.position.x + 0.01 or cull.position.y > view_rect.position.y + 0.01:
		push_error("stray cull starts inside the camera view")
		failed = true
	# Screen-border band, 8px inside each edge of the visible view.
	var border_pets: Array = [
		_pet("border_r", view_rect.end.x - 8.0, view_rect.position.y + view_rect.size.y * 0.5, 0.0, 0.0),
		_pet("border_l", view_rect.position.x + 8.0, view_rect.position.y + view_rect.size.y * 0.5, 0.0, 0.0),
		_pet("border_t", view_rect.position.x + view_rect.size.x * 0.5, view_rect.position.y + 8.0, 0.0, 0.0),
		_pet("border_b", view_rect.position.x + view_rect.size.x * 0.5, minf(view_rect.end.y - 8.0, GameConstants.MAP_HEIGHT - 2.0), 0.0, 0.0),
		_pet("margin", view_rect.end.x + 40.0, van.y, 0.0, 0.0),
	]
	pets.append_array(border_pets)
	view.apply_snapshot(_snap(van, pets), "p1")
	await process_frame
	var listed := {}
	for plan in view.stray_draw_list():
		listed[str(plan.get("id", ""))] = plan
		print("DRAW %s sprite=%s pos=%s" % [plan.id, plan.sprite, plan.pos])
	for id in ["under", "beside", "corner", "border_r", "border_l", "border_t", "border_b", "margin"]:
		if not listed.has(id):
			push_error("stray %s was culled" % id)
			failed = true
		elif not bool(listed[id].get("sprite", false)):
			push_error("still stray %s was a dot instead of the emoji" % id)
			failed = true
	if listed.has("north") or listed.has("west") or listed.has("origin"):
		push_error("a stray outside this view was drawn")
		failed = true
	if not listed.has("wander"):
		push_error("wandering stray next to the van was culled")
		failed = true
	elif bool(listed["wander"].get("sprite", false)):
		push_error("wandering stray past 500px was an emoji")
		failed = true
	# Server point is under the van. Interpolation is still off the view.
	var now := Time.get_ticks_msec()
	view._pets_motion["under"] = [
		Vector3(float(now - 200), 100.0, 100.0),
		Vector3(float(now), van.x, van.y),
	]
	var lagged: Dictionary = view.stray_draw_plan(_pet("under", van.x, van.y, 0.0, 0.0))
	print("LAGGED draw=%s pos=%s raw=%s" % [lagged.draw, lagged.pos, lagged.raw])
	if not bool(lagged.get("draw", false)):
		push_error("interpolation culled a stray whose server position is under the van")
		failed = true
	if Vector2(lagged.pos).distance_to(van) < 200.0:
		push_error("lag sample did not leave the van (pos %s)" % lagged.pos)
		failed = true
	if failed:
		quit(1)
		return
	print("STRAY_EDGE_CHECK ok")
	quit(0)


func _pet(id: String, x: float, y: float, vx: float, vy: float) -> Dictionary:
	return {"id": id, "x": x, "y": y, "vx": vx, "vy": vy, "pet_type": 0}


func _snap(van: Vector2, pets: Array) -> Dictionary:
	return {
		"tick": 40,
		"season": "fall",
		"players": [{
			"id": "p1",
			"x": van.x,
			"y": van.y,
			"vx": 0.0,
			"vy": 0.0,
			"size": 50,
			"pets_inside_count": 36,
		}],
		"pets": pets,
		"shelters": [],
		"pickups": [],
	}

extends SceneTree
## Headless check: an active adoption event has a minimap marker, and a center
## drop-off enters the walk-away animation. Event vans still empty in one tick.
## godot --headless --path godot --script res://tests/adoption_present_check.gd

func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var failed := false
	failed = _check_event() or failed
	failed = await _check_center_drop() or failed
	if failed:
		quit(1)
		return
	print("ADOPTION_PRESENT_CHECK ok")
	quit(0)


func _pocket(world: GameWorld, player_id: String, x: float, y: float, pet_type: int) -> String:
	var pid := world.debug_spawn_outdoor_pet(x, y, pet_type)
	var pet: Dictionary = world.pets[pid]
	pet.inside_shelter_id = player_id
	(world.players[player_id].pets_inside as Array).append(pid)
	return pid


func _check_event() -> bool:
	var failed := false
	var world := GameWorld.new()
	world.set_match_mode("solo")
	world.add_player("p1", "Tester")
	world.start_match()
	var ex := 960.0
	var ey := 1440.0
	world.debug_set_player_position("p1", ex, ey)
	world.set_input("p1", 0, 1)
	for typ in [GameConstants.PET_CAT, GameConstants.PET_DOG, GameConstants.PET_RABBIT]:
		_pocket(world, "p1", ex, ey, typ)
	var stray := world.debug_spawn_outdoor_pet(ex + 120.0, ey, GameConstants.PET_BIRD)
	world.adoption_events["event-1"] = {
		"id": "event-1",
		"type": "school_fair",
		"x": ex,
		"y": ey,
		"radius": 220.0,
		"total_needed": 166,
		"total_rescued": 0,
		"contributions": {},
		"start_tick": world.get_tick(),
		"duration_ticks": 2000,
		"rewards": {"top1": 100, "top2": 50, "top3": 25, "participation": 10},
	}
	var snap: Dictionary = world.get_snapshot()
	var events: Array = snap.adoption_events
	if events.is_empty():
		push_error("snapshot omitted the active adoption event")
		return true
	var ev: Dictionary = events[0]
	if not ev.has("start_tick") or not ev.has("duration_ticks"):
		push_error("snapshot event missing start_tick or duration_ticks")
		failed = true
	else:
		var remaining := maxi(0, int(ev.start_tick) + int(ev.duration_ticks) - int(snap.tick))
		var sec_left := int(ceil(float(remaining) / float(GameConstants.TICK_RATE)))
		print("EVENT_COUNTDOWN %ds start=%s dur=%s tick=%s" % [sec_left, ev.start_tick, ev.duration_ticks, snap.tick])
	var map: Control = GameplayHud.Minimap.new()
	map.snap = snap
	map.size = Vector2(120, 120)
	root.add_child(map)
	map.queue_redraw()
	var markers: Array = map.marker_centers()
	if markers.is_empty():
		push_error("active adoption event produced no minimap marker")
		failed = true
	else:
		var center: Vector2 = markers[0].center
		var expect := Vector2(ex, ey) * (120.0 / GameConstants.MAP_WIDTH)
		print("MINIMAP_MARKER %.2f %.2f r=%.2f" % [center.x, center.y, float(markers[0].radius)])
		if center.distance_to(expect) > 0.01 or center.x < 0.0 or center.y < 0.0 or center.x > 120.0 or center.y > 120.0:
			push_error("marker %.2f,%.2f is not the event on the 120px map (expected %.2f,%.2f)" % [center.x, center.y, expect.x, expect.y])
			failed = true
		if float(markers[0].radius) < 8.0 or float(markers[0].radius) > 14.0:
			push_error("marker radius %s outside the canvas 8-14px clamp" % markers[0].radius)
			failed = true
	var hud_src := FileAccess.get_file_as_string("res://client/gameplay_hud.gd")
	var draw_at := hud_src.find("func _draw()")
	var draw_body := hud_src.substr(draw_at, hud_src.find("func _draw_event_marker", draw_at) - draw_at)
	if draw_body.find("_draw_event_marker") == -1:
		push_error("minimap _draw does not paint the event marker")
		failed = true
	var before := (world.players["p1"].pets_inside as Array).size()
	world.tick_world()
	var after := (world.players["p1"].pets_inside as Array).size()
	var stray_pet: Dictionary = world.pets.get(stray, {})
	var adopts := int(world.players["p1"].total_adoptions)
	print("EVENT_INSTANT before=%d after=%d adopts=%d stray_outdoor=%s" % [before, after, adopts, str(stray_pet.get("inside_shelter_id", "missing")) == ""])
	if after != 0 or adopts < before:
		push_error("event did not adopt the van's pets in one tick (before=%d after=%d adopts=%d)" % [before, after, adopts])
		failed = true
	if stray_pet.is_empty() or str(stray_pet.inside_shelter_id) != "":
		push_error("outdoor stray inside the event was removed; only van pets are instant")
		failed = true
	return failed


func _check_center_drop() -> bool:
	var failed := false
	var world := GameWorld.new()
	world.set_match_mode("solo")
	world.add_player("p1", "Tester")
	world.start_match()
	var zone: Dictionary = world.adoption_zones[0]
	world.debug_set_player_position("p1", float(zone.x), float(zone.y))
	world.set_input("p1", 0, 1)
	_pocket(world, "p1", float(zone.x), float(zone.y), GameConstants.PET_DOG)
	var bird := _pocket(world, "p1", float(zone.x), float(zone.y), GameConstants.PET_BIRD)
	world.last_adoption_tick["p1"] = -10000
	var before: Dictionary = world.get_snapshot()
	var carried_before := int(before.players[0].pets_inside_count)
	world.tick_world()
	var after: Dictionary = world.get_snapshot()
	var carried_after := int(after.players[0].pets_inside_count)
	var view: Node2D = load("res://client/world_view.gd").new()
	root.add_child(view)
	view.present_snapshot(before, "p1")
	view.present_snapshot(after, "p1")
	view.queue_redraw()
	await process_frame
	var anims := int(view.adoption_anim_count())
	var types: Array = view.adoption_anim_types()
	var travel := 0.0
	if anims > 0:
		var anim: Dictionary = view._adopt_anims[0]
		travel = Vector2(anim.from).distance_to(Vector2(anim.to))
		print("CENTER_ANIM type=%s ms=%s travel=%.1f stagger_start=%s" % [anim.pet_type, anim.ms, travel, anim.start])
	print("CENTER_DROP carried %d -> %d anims=%d types=%s" % [carried_before, carried_after, anims, types])
	if carried_before - carried_after != 1:
		push_error("center drop adopted %d pets in one tick; doAdopt pops one" % (carried_before - carried_after))
		failed = true
	if anims != 1 or types != [GameConstants.PET_BIRD]:
		push_error("center drop did not enter one bird walk-away (anims=%d types=%s bird=%s)" % [anims, types, bird])
		failed = true
	elif int(view._adopt_anims[0].ms) != 2500 or travel < 180.0 or travel > 220.0:
		push_error("walk-away timing left the original 2500ms / 180-220px range (ms=%s travel=%s)" % [view._adopt_anims[0].ms, travel])
		failed = true
	var src := FileAccess.get_file_as_string("res://client/world_view.gd")
	if src.find("_draw_adoption_anims()") == -1:
		push_error("world view never draws the adoption animation")
		failed = true
	view.free()
	return failed

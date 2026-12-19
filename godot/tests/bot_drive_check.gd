extends SceneTree
## Headless: a CPU van with a goal on a clear field must keep moving, and must
## not flip intent more than twice a second.
##
## /home/jje/.local/bin/godot --headless --path /srv/www/games/io/rescueworld/godot --script res://tests/bot_drive_check.gd

const WorldScript = preload("res://server/world.gd")
const C = preload("res://shared/constants.gd")

## Collision length is 2 * VAN_FIXED_RADIUS. Half of that is the radius.
const HALF_VAN := C.VAN_FIXED_RADIUS


func _initialize() -> void:
	var failed := false
	if not _drive("camp"):
		failed = true
	if not _drive("stray"):
		failed = true
	if not _camp_over_stray():
		failed = true
	if not _cancel_still_moves():
		failed = true
	quit(1 if failed else 0)


func _drive(kind: String) -> bool:
	var world = _open_world()
	var id := "cpu-1"
	var goal := Vector2(1700, 3100)
	if kind == "camp":
		_arm_hunter(world, id)
		world.debug_set_player_position(id, 900.0, 2400.0)
		_put_camp(world, goal)
	else:
		world.players[id].size = 60.0
		world.players[id].speed_boost_until = 0
		world.debug_set_player_position(id, 900.0, 2400.0)
		world.debug_spawn_outdoor_pet(goal.x, goal.y, C.PET_CAT)
	var sample := _run(world, id, goal, kind)
	var ok := true
	if sample.min_move < HALF_VAN:
		push_error("%s moved %.1f px in a 2s window (half van is %.1f)" % [kind, sample.min_move, HALF_VAN])
		ok = false
	if int(sample.max_flips) > 2:
		push_error("%s intent flipped %d times in one second" % [kind, int(sample.max_flips)])
		ok = false
	if not bool(sample.reached):
		push_error("%s was not reached" % kind)
		ok = false
	print("%s half_van=%.1f min_2s_move=%.1f intent_changes=%d max_in_1s=%d rate_per_s=%.2f reached=%s step=%.2f" % [
		kind.to_upper(), HALF_VAN, sample.min_move, int(sample.flips), int(sample.max_flips),
		float(sample.rate), sample.reached, float(sample.step),
	])
	return ok


func _camp_over_stray() -> bool:
	var missed := 0
	for s in 10:
		seed(100 + s)
		var world = _open_world()
		var id := "cpu-1"
		_arm_hunter(world, id)
		world.debug_set_player_position(id, 900.0, 2400.0)
		world.debug_spawn_outdoor_pet(980.0, 2460.0, C.PET_DOG)
		var camp := Vector2(2000, 2400)
		_put_camp(world, camp)
		var saw := false
		var start := Vector2(world.players[id].x, world.players[id].y)
		for _i in 25:
			world.players[id].last_input_flags = C.INPUT_LEFT
			world.tick_world()
			var intent := str(world.cpu_targets.get(id, {}).get("intent", ""))
			if intent.begins_with("pickup:"):
				saw = true
		var moved_away := Vector2(world.players[id].x, world.players[id].y).x < start.x
		if not saw or moved_away:
			missed += 1
	print("CAMP_OVER_STRAY missed=%d/10" % missed)
	if missed > 0:
		push_error("CPU ignored a camp it could shut in %d/10 seeds" % missed)
		return false
	return true


func _cancel_still_moves() -> bool:
	seed(7)
	var world = _open_world()
	var id := "cpu-1"
	world.set_cpu_breeder_behavior(false)
	world.cpu_profiles[id].shelter_builder = false
	world.players[id].size = 60.0
	world.players[id].speed_boost_until = 0
	world.player_money[id] = 0
	world.debug_set_player_position(id, 2400.0, 2400.0)
	world.breeder_shelters["m1"] = {"x": 2400.0, "y": 2280.0, "level": 4, "last_spawn_tick": world.tick, "size": 50.0, "mill_count": 1}
	world.breeder_shelters["m2"] = {"x": 2400.0, "y": 2520.0, "level": 4, "last_spawn_tick": world.tick, "size": 50.0, "mill_count": 1}
	world.debug_spawn_outdoor_pet(3200.0, 2400.0, C.PET_CAT)
	var origin := Vector2(2400, 2400)
	var zeros := 0
	for _i in 50:
		var before := Vector2(world.players[id].x, world.players[id].y)
		world.tick_world()
		var now := Vector2(world.players[id].x, world.players[id].y)
		if now.distance_to(before) < 0.5:
			zeros += 1
	var moved := Vector2(world.players[id].x, world.players[id].y).distance_to(origin)
	print("CANCEL_AVOID move_2s=%.1f zero_ticks=%d half_van=%.1f" % [moved, zeros, HALF_VAN])
	if moved < HALF_VAN:
		push_error("opposing mill avoid froze the van (moved %.1f)" % moved)
		return false
	return true


func _run(world, id: String, goal: Vector2, kind: String) -> Dictionary:
	var positions: Array[Vector2] = []
	var intents: Array[String] = []
	var reached := false
	var steps: Array[float] = []
	for _i in 160:
		world.players[id].last_input_flags = C.INPUT_LEFT | C.INPUT_UP
		var before := Vector2(world.players[id].x, world.players[id].y)
		world.tick_world()
		var now := Vector2(world.players[id].x, world.players[id].y)
		positions.append(now)
		var intent := str(world.cpu_targets.get(id, {}).get("intent", "none"))
		intents.append(intent)
		steps.append(now.distance_to(before))
		if kind == "camp" and (world.cpu_at_breeder.has(id) or world.pending_cpu_breeder.has(id)):
			reached = true
			break
		if kind == "stray" and (world.players[id].pets_inside as Array).size() > 0:
			reached = true
			break
		if now.distance_to(goal) < HALF_VAN and positions.size() > 50:
			reached = true
			break
	var n := positions.size()
	var min_move := INF
	var windows := 0
	for i in n:
		if i + 50 >= n:
			break
		var away := positions[i].distance_to(goal) > HALF_VAN + 40.0
		if not away:
			continue
		windows += 1
		min_move = minf(min_move, positions[i + 50].distance_to(positions[i]))
	if windows == 0:
		min_move = 0.0
	var flips := 0
	var max_flips := 0
	for i in n:
		if i > 0 and intents[i] != intents[i - 1]:
			flips += 1
		if i + 1 >= C.TICK_RATE:
			var local := 0
			for j in C.TICK_RATE:
				var k := i + 1 - C.TICK_RATE + j
				if k > 0 and intents[k] != intents[k - 1]:
					local += 1
			max_flips = maxi(max_flips, local)
	var seconds := maxf(float(n) / float(C.TICK_RATE), 0.01)
	var step := 0.0
	if steps.size() > 0:
		step = steps[mini(steps.size() - 1, 5)]
	return {
		"min_move": min_move if windows > 0 else 0.0,
		"flips": flips,
		"max_flips": max_flips,
		"rate": float(flips) / seconds,
		"reached": reached,
		"step": step,
	}


func _open_world():
	var world = WorldScript.new()
	world.set_match_mode("ffa")
	world.set_difficulty("medium")
	world.set_cpu_breeder_behavior(true)
	world.add_cpu_player()
	var id := "cpu-1"
	world.cpu_profiles[id].hesitation_rate = 0.0
	world.cpu_profiles[id].optimal_targeting = 1.0
	world.cpu_profiles[id].shelter_builder = false
	world.start_match()
	world.pets.clear()
	world.pickups.clear()
	world.breeder_camps.clear()
	world.breeder_shelters.clear()
	world.spawn_pet_at = 1000000
	world.spawn_pickup_at = 1000000
	world.last_breeder_wave_tick = 1
	world.breeder_wave_spawned = false
	world.next_breeder_wave_interval = 1000000
	return world


func _arm_hunter(world, id: String) -> void:
	world.players[id].size = 60.0
	world.players[id].speed_boost_until = 0
	world.add_player_money(id, 800)
	world.debug_set_player_position(id, 400.0, 400.0)
	var built: Dictionary = world.build_shelter(id)
	if not bool(built.get("success", false)):
		push_error("shelter setup failed %s" % built)


func _put_camp(world, at: Vector2) -> void:
	var uid := "camp-probe"
	world.pickups[uid] = {"id": uid, "x": at.x, "y": at.y, "type": C.PICKUP_BREEDER, "level": 1}
	world.breeder_camps[uid] = {"x": at.x, "y": at.y, "spawn_tick": world.tick, "level": 1}

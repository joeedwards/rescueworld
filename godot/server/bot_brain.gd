extends RefCounted
class_name BotBrain
## CPU van driver. Perception, a small FSM, then steering.
## The world tick still applies the flags. This script does not touch RT costs.

const C = preload("res://shared/constants.gd")

const MIN_STATE_TICKS := 10
const STALL_TICKS := 50
const HOLD_RADIUS := 30.0
const AVOID_EXIT_MARGIN := 40.0
const WANDER_MIN := 400.0
const AVOID_SHARE := 0.7


static func decide(world, p: Dictionary) -> int:
	# Public positions only. last_input_flags is a human's unsent input.
	if world.adoption_zones.is_empty():
		return 0
	if bool(world.boss.get("active", false)):
		return world._cpu_boss_navigate(p)
	var pid := str(p.id)
	var mem := _mem(world, pid)
	var profile: Dictionary = world.cpu_profiles.get(pid, {})
	if world.tick < int(world.cpu_hesitate_till.get(pid, 0)):
		return 0
	var hesitation := float(profile.get("hesitation_rate", 0.0))
	if hesitation > 0.0 and randf() < hesitation:
		world.cpu_hesitate_till[pid] = world.tick + 12 + randi() % 26
	var zone: Dictionary = world.adoption_zones[0]
	var carried: Array = p.pets_inside
	if carried.size() > 0 and world._in_zone_aabb(p, zone):
		return 0
	var pos := Vector2(float(p.x), float(p.y))
	var step := _step(world, p)
	var hunting: bool = world._cpu_hunts() and world._has_shelter(pid)
	var capacity := mini(int(floor(float(p.size))), C.VAN_MAX_CAPACITY)
	var full: bool = carried.size() >= capacity and not bool(world._in_zone_aabb(p, zone))
	_choose(world, p, mem, hunting, full, pos, step)
	_refresh(world, mem)
	var goal := Vector2(float(mem.goal_x), float(mem.goal_y))
	_publish(world, pid, mem)
	var dist := pos.distance_to(goal)
	var arrive := maxf(HOLD_RADIUS, step)
	if str(mem.goal_key) == "":
		return 0
	if dist <= arrive or _inside_camp(world, mem, dist):
		mem.stall = 0
		mem.best = dist
		return 0
	var avoid := _avoid(world, p, mem, pos)
	var seek := (goal - pos).normalized()
	return _flags(_truncate(avoid, seek))


static func _choose(world, p: Dictionary, mem: Dictionary, hunting: bool, full: bool, pos: Vector2, step: float) -> void:
	if full:
		if str(mem.state) != "deliver":
			_apply(world, str(p.id), mem, _deliver_goal(world, p))
		return
	var alive := _goal_alive(world, p, mem, hunting)
	var dist := INF
	if alive:
		dist = pos.distance_to(Vector2(float(mem.goal_x), float(mem.goal_y)))
	var arrive := maxf(HOLD_RADIUS, step)
	var arrived: bool = alive and dist <= arrive
	if alive and not arrived:
		if dist < float(mem.best) - 1.0:
			mem.best = dist
			mem.stall = 0
		else:
			mem.stall = int(mem.stall) + 1
	elif alive:
		mem.stall = 0
		mem.best = dist
	var stalled := alive and int(mem.stall) >= STALL_TICKS
	if stalled:
		_block_current(mem, int(world.tick))
		alive = false
	var best := _best_goal(world, p, mem, hunting, pos, alive, arrived and str(mem.goal_type) == "wander")
	var upgrade := str(best.state) == "shutdown" and str(mem.state) != "shutdown"
	var age := int(world.tick) - int(mem.since)
	var switching := str(best.intent) != str(mem.goal_key)
	var replace := str(mem.goal_key) == "" or not alive or upgrade
	if not replace and switching and age >= MIN_STATE_TICKS and str(best.state) != "wander":
		replace = true
	if not replace and str(mem.goal_type) == "wander" and arrived and age >= MIN_STATE_TICKS:
		replace = true
	if replace and (switching or not alive or str(mem.goal_key) == ""):
		_apply(world, str(p.id), mem, best)


static func _best_goal(world, p: Dictionary, mem: Dictionary, hunting: bool, pos: Vector2, keep_current: bool, renew_wander: bool) -> Dictionary:
	var pid := str(p.id)
	if keep_current and str(mem.state) == "shutdown":
		return _current_goal(mem)
	if hunting:
		var camp := _nearest_camp(world, pid, mem, pos)
		if not camp.is_empty():
			return camp
		var mill := _nearest_mill(world, pid, mem, pos)
		if not mill.is_empty():
			return mill
	if keep_current and (str(mem.goal_type) == "stray" or (str(mem.goal_type) == "pickup" and str(mem.claim) == "")):
		return _current_goal(mem)
	var stray := _pick_stray(world, p, mem, hunting, pos)
	if not stray.is_empty():
		return stray
	var orb := _pick_orb(world, p, mem, pos)
	if not orb.is_empty():
		return orb
	if keep_current and str(mem.goal_type) == "wander" and not renew_wander:
		return _current_goal(mem)
	return _new_wander(mem, pos)


static func _current_goal(mem: Dictionary) -> Dictionary:
	return {
		"state": str(mem.state),
		"intent": str(mem.goal_key),
		"x": float(mem.goal_x),
		"y": float(mem.goal_y),
		"type": str(mem.goal_type),
		"claim": str(mem.claim),
		"mill_id": str(mem.mill_id),
		"stray_id": str(mem.stray_id),
		"orb_id": str(mem.orb_id),
	}


static func _nearest_camp(world, pid: String, mem: Dictionary, pos: Vector2) -> Dictionary:
	if int(world.tick) < int(world.cpu_breeder_cooldown.get(pid, 0)):
		return {}
	var best := {}
	var best_d := INF
	for uid in world.pickups.keys():
		var u: Dictionary = world.pickups[uid]
		if int(u.type) != C.PICKUP_BREEDER:
			continue
		if _blocked(mem, str(uid), int(world.tick)):
			continue
		if _camp_taken(world, pid, str(uid)):
			continue
		var camp: Dictionary = world.breeder_camps.get(uid, {})
		var level := int(camp.get("level", u.get("level", 1)))
		if world.get_player_money(pid) < world._min_rt_for_level(level):
			continue
		var d := pos.distance_to(Vector2(float(u.x), float(u.y)))
		if d < best_d:
			best_d = d
			best = {
				"state": "shutdown",
				"intent": "pickup:%s" % str(uid),
				"x": float(u.x),
				"y": float(u.y),
				"type": "pickup",
				"claim": str(uid),
				"mill_id": "",
				"stray_id": "",
				"orb_id": "",
			}
	return best


static func _nearest_mill(world, pid: String, mem: Dictionary, pos: Vector2) -> Dictionary:
	if int(world.tick) < int(world.cpu_breeder_cooldown.get(pid, 0)):
		return {}
	var best := {}
	var best_d := INF
	for mid in world.breeder_shelters.keys():
		if world.mill_in_combat.has(mid):
			continue
		if _blocked(mem, str(mid), int(world.tick)):
			continue
		if _mill_taken(world, pid, str(mid)):
			continue
		var mill: Dictionary = world.breeder_shelters[mid]
		if world.get_player_money(pid) < world._min_rt_for_level(int(mill.level)):
			continue
		var d := pos.distance_to(Vector2(float(mill.x), float(mill.y)))
		if d < best_d:
			best_d = d
			best = {
				"state": "shutdown",
				"intent": "mill:%s" % str(mid),
				"x": float(mill.x),
				"y": float(mill.y),
				"type": "mill",
				"claim": "",
				"mill_id": str(mid),
				"stray_id": "",
				"orb_id": "",
			}
	return best


static func _pick_stray(world, p: Dictionary, mem: Dictionary, hunting: bool, pos: Vector2) -> Dictionary:
	var found: Array = []
	for pet_id in world.pets.keys():
		var pet: Dictionary = world.pets[pet_id]
		if str(pet.inside_shelter_id) != "":
			continue
		if _blocked(mem, str(pet_id), int(world.tick)):
			continue
		if not hunting and world._near_mill(float(pet.x), float(pet.y), 60.0):
			continue
		found.append({
			"id": str(pet_id),
			"x": float(pet.x),
			"y": float(pet.y),
			"d": pos.distance_to(Vector2(float(pet.x), float(pet.y))),
		})
	found.sort_custom(func(a, b): return float(a.d) < float(b.d))
	var profile: Dictionary = world.cpu_profiles.get(str(p.id), {})
	var opt := float(profile.get("optimal_targeting", 0.5))
	var picked: Dictionary = world._cpu_pick_jitter(found, opt)
	if picked.is_empty():
		return {}
	return {
		"state": "rescue",
		"intent": "stray:%s" % str(picked.id),
		"x": float(picked.x),
		"y": float(picked.y),
		"type": "stray",
		"claim": "",
		"mill_id": "",
		"stray_id": str(picked.id),
		"orb_id": "",
	}


static func _pick_orb(world, p: Dictionary, mem: Dictionary, pos: Vector2) -> Dictionary:
	var found: Array = []
	for uid in world.pickups.keys():
		var u: Dictionary = world.pickups[uid]
		if int(u.type) == C.PICKUP_BREEDER:
			continue
		if _blocked(mem, str(uid), int(world.tick)):
			continue
		found.append({
			"id": str(uid),
			"x": float(u.x),
			"y": float(u.y),
			"d": pos.distance_to(Vector2(float(u.x), float(u.y))),
		})
	found.sort_custom(func(a, b): return float(a.d) < float(b.d))
	var profile: Dictionary = world.cpu_profiles.get(str(p.id), {})
	var opt := float(profile.get("optimal_targeting", 0.5))
	var picked: Dictionary = world._cpu_pick_jitter(found, opt)
	if picked.is_empty():
		return {}
	return {
		"state": "rescue",
		"intent": "orb:%s" % str(picked.id),
		"x": float(picked.x),
		"y": float(picked.y),
		"type": "pickup",
		"claim": "",
		"mill_id": "",
		"stray_id": "",
		"orb_id": str(picked.id),
	}


static func _new_wander(mem: Dictionary, pos: Vector2) -> Dictionary:
	var pt := pos
	for _i in 8:
		pt = Vector2(C.MAP_WIDTH * (0.15 + randf() * 0.7), C.MAP_HEIGHT * (0.15 + randf() * 0.7))
		if pt.distance_to(pos) >= WANDER_MIN:
			break
	var n := int(mem.get("wander_n", 0)) + 1
	mem.wander_n = n
	return {
		"state": "wander",
		"intent": "wander:%d" % n,
		"x": pt.x,
		"y": pt.y,
		"type": "wander",
		"claim": "",
		"mill_id": "",
		"stray_id": "",
		"orb_id": "",
	}


static func _deliver_goal(world, p: Dictionary) -> Dictionary:
	var pid := str(p.id)
	for other in world.players.values():
		if str(other.id) == pid or not world._is_ally(pid, str(other.id)):
			continue
		var shelter: Dictionary = world._player_shelter(str(other.id))
		if shelter.is_empty():
			continue
		var owner: Dictionary = world.players.get(str(shelter.owner_id), {})
		var max_pets := C.shelter_max_pets(float(owner.size)) if not owner.is_empty() else 25
		if (shelter.pets_inside as Array).size() < max_pets:
			return {
				"state": "deliver",
				"intent": "zone:%s" % str(shelter.id),
				"x": float(shelter.x),
				"y": float(shelter.y),
				"type": "zone",
				"claim": "",
				"mill_id": "",
				"stray_id": "",
				"orb_id": "",
			}
	var zone: Dictionary = world.adoption_zones[0]
	var edge: Vector2 = world._zone_edge(zone, float(p.x), float(p.y))
	var center := Vector2(float(zone.x), float(zone.y))
	var into := center - edge
	var point := edge
	if into.length() > 1.0:
		point = edge + into.normalized() * (C.VAN_FIXED_RADIUS * 0.5)
	return {
		"state": "deliver",
		"intent": "zone:edge",
		"x": point.x,
		"y": point.y,
		"type": "zone",
		"claim": "",
		"mill_id": "",
		"stray_id": "",
		"orb_id": "",
	}


static func _goal_alive(world, p: Dictionary, mem: Dictionary, hunting: bool) -> bool:
	if str(mem.goal_key) == "":
		return false
	var pid := str(p.id)
	var kind := str(mem.goal_type)
	if kind == "wander" or kind == "zone":
		return true
	if kind == "stray":
		var pet: Dictionary = world.pets.get(str(mem.stray_id), {})
		return not pet.is_empty() and str(pet.inside_shelter_id) == ""
	if kind == "pickup" and str(mem.claim) == "":
		return world.pickups.has(str(mem.orb_id))
	if kind == "pickup":
		return _camp_still_open(world, pid, str(mem.claim), hunting)
	if kind == "mill":
		return _mill_still_open(world, pid, str(mem.mill_id), hunting)
	return false


static func _camp_still_open(world, pid: String, uid: String, hunting: bool) -> bool:
	if not hunting:
		return false
	var u: Dictionary = world.pickups.get(uid, {})
	if u.is_empty() or int(u.get("type", -1)) != C.PICKUP_BREEDER:
		return false
	if int(world.tick) < int(world.cpu_breeder_cooldown.get(pid, 0)):
		return false
	var camp: Dictionary = world.breeder_camps.get(uid, {})
	var level := int(camp.get("level", u.get("level", 1)))
	return world.get_player_money(pid) >= world._min_rt_for_level(level)


static func _mill_still_open(world, pid: String, mid: String, hunting: bool) -> bool:
	if not hunting or mid == "" or not world.breeder_shelters.has(mid) or world.mill_in_combat.has(mid):
		return false
	if int(world.tick) < int(world.cpu_breeder_cooldown.get(pid, 0)):
		return false
	var mill: Dictionary = world.breeder_shelters[mid]
	return world.get_player_money(pid) >= world._min_rt_for_level(int(mill.level))


static func _refresh(world, mem: Dictionary) -> void:
	var kind := str(mem.goal_type)
	if kind == "stray" and world.pets.has(str(mem.stray_id)):
		var pet: Dictionary = world.pets[str(mem.stray_id)]
		if str(pet.inside_shelter_id) == "":
			mem.goal_x = float(pet.x)
			mem.goal_y = float(pet.y)
	elif kind == "pickup" and str(mem.claim) != "" and world.pickups.has(str(mem.claim)):
		var u: Dictionary = world.pickups[str(mem.claim)]
		mem.goal_x = float(u.x)
		mem.goal_y = float(u.y)
	elif kind == "mill" and world.breeder_shelters.has(str(mem.mill_id)):
		var mill: Dictionary = world.breeder_shelters[str(mem.mill_id)]
		mem.goal_x = float(mill.x)
		mem.goal_y = float(mill.y)
	elif kind == "pickup" and world.pickups.has(str(mem.orb_id)):
		var orb: Dictionary = world.pickups[str(mem.orb_id)]
		mem.goal_x = float(orb.x)
		mem.goal_y = float(orb.y)


static func _inside_camp(world, mem: Dictionary, dist: float) -> bool:
	if str(mem.goal_type) != "pickup" or str(mem.claim) == "":
		return false
	var reach := C.VAN_FIXED_RADIUS + C.GROWTH_ORB_RADIUS
	return dist < reach


static func _avoid(world, p: Dictionary, mem: Dictionary, pos: Vector2) -> Vector2:
	var engaged: Dictionary = mem.avoid_on
	var threats: Array = []
	if str(mem.state) != "shutdown":
		for mid in world.breeder_shelters.keys():
			if str(mid) == str(mem.mill_id):
				continue
			var mill: Dictionary = world.breeder_shelters[mid]
			var enter := 40.0 + float(mill.size) * 0.5 + 80.0
			threats.append(_threat("mill:" + str(mid), pos, float(mill.x), float(mill.y), enter))
	var pid := str(p.id)
	for shelter in world.shelters.values():
		if str(shelter.owner_id) == pid or world._is_ally(pid, str(shelter.owner_id)):
			continue
		var enter := minf(C.shelter_visual_radius(float(shelter.size)), 400.0) + 50.0
		threats.append(_threat("shelter:" + str(shelter.id), pos, float(shelter.x), float(shelter.y), enter))
	var active: Array = []
	for t in threats:
		if str(t.id) == "":
			continue
		var id := str(t.id)
		var on := bool(engaged.get(id, false))
		if on:
			if float(t.d) > float(t.exit):
				engaged.erase(id)
				on = false
		elif float(t.d) > 0.0 and float(t.d) < float(t.enter):
			engaged[id] = true
			on = true
		if on:
			active.append(t)
	if active.is_empty():
		mem.avoid_primary = ""
		return Vector2.ZERO
	var chosen: Dictionary = {}
	var primary := str(mem.avoid_primary)
	for t in active:
		if str(t.id) == primary:
			chosen = t
			break
	if chosen.is_empty():
		chosen = active[0]
		var best_d := float(chosen.d)
		for t in active:
			if float(t.d) < best_d:
				best_d = float(t.d)
				chosen = t
		mem.avoid_primary = str(chosen.id)
	var away: Vector2 = chosen.dir
	if away.length() < 0.001:
		return Vector2.ZERO
	return away.normalized()


static func _threat(id: String, pos: Vector2, x: float, y: float, enter: float) -> Dictionary:
	var away := pos - Vector2(x, y)
	return {"id": id, "d": away.length(), "enter": enter, "exit": enter + AVOID_EXIT_MARGIN, "dir": away}


static func _truncate(avoid: Vector2, seek: Vector2) -> Vector2:
	# Avoidance spends its share first. Seek keeps only the part that does not
	# point back into the avoid, so the two cannot sum to a stop.
	var total := Vector2.ZERO
	var budget := 1.0
	if avoid.length() > 0.001:
		var f := avoid.limit_length(AVOID_SHARE)
		total = f
		budget -= f.length()
	if budget > 0.001 and seek.length() > 0.001:
		var slide := seek.normalized()
		if total.length() > 0.001:
			var axis := total.normalized()
			var oppose := minf(slide.dot(axis), 0.0)
			slide = slide - axis * oppose
		if slide.length() > 0.001:
			total += slide.limit_length(budget)
	if total.length() < 0.05:
		if avoid.length() > 0.05:
			return avoid.normalized()
		if seek.length() > 0.05:
			return seek.normalized()
	return total


static func _flags(v: Vector2) -> int:
	if v.length() < 0.05:
		return 0
	var flags := 0
	var ax := absf(v.x)
	var ay := absf(v.y)
	if ax >= ay * 0.35:
		flags |= C.INPUT_RIGHT if v.x > 0.0 else C.INPUT_LEFT
	if ay >= ax * 0.35:
		flags |= C.INPUT_DOWN if v.y > 0.0 else C.INPUT_UP
	if flags == 0:
		flags |= C.INPUT_RIGHT if v.x >= 0.0 else C.INPUT_LEFT
	return flags


static func _step(world, p: Dictionary) -> float:
	var base_speed := C.SHELTER_SPEED
	if world._is_underdog(str(p.id)):
		base_speed *= C.UNDERDOG_SPEED_MULT
	if world.van_speed_upgrades.has(p.id):
		base_speed *= C.VAN_SPEED_MULT
	var season := C.get_current_season()
	base_speed *= float(C.SEASON_SPEED[season])
	if season == "spring" and C.is_in_vegetation_patch(float(p.x), float(p.y)):
		base_speed *= C.SPRING_VEGETATION_SPEED
	if season == "fall":
		base_speed *= C.get_wind_multiplier(int(world.tick))
	if int(p.speed_boost_until) > int(world.tick):
		base_speed *= C.SPEED_BOOST_MULTIPLIER
	return base_speed / float(C.TICK_RATE)


static func _apply(world, pid: String, mem: Dictionary, goal: Dictionary) -> void:
	mem.state = str(goal.state)
	mem.since = int(world.tick)
	mem.goal_key = str(goal.intent)
	mem.goal_x = float(goal.x)
	mem.goal_y = float(goal.y)
	mem.goal_type = str(goal.type)
	mem.claim = str(goal.get("claim", ""))
	mem.mill_id = str(goal.get("mill_id", ""))
	mem.stray_id = str(goal.get("stray_id", ""))
	mem.orb_id = str(goal.get("orb_id", ""))
	mem.best = INF
	mem.stall = 0
	_publish(world, pid, mem)


static func _publish(world, pid: String, mem: Dictionary) -> void:
	if str(mem.goal_key) == "":
		return
	var target := {
		"x": float(mem.goal_x),
		"y": float(mem.goal_y),
		"type": str(mem.goal_type),
		"intent": str(mem.goal_key),
	}
	if str(mem.claim) != "":
		target["breeder_claim_id"] = str(mem.claim)
	if str(mem.mill_id) != "":
		target["mill_shelter_id"] = str(mem.mill_id)
	if str(mem.stray_id) != "":
		target["stray_id"] = str(mem.stray_id)
	world._set_cpu_target(pid, target)


static func _block_current(mem: Dictionary, tick: int) -> void:
	var id := str(mem.claim)
	if id == "":
		id = str(mem.mill_id)
	if id == "":
		id = str(mem.stray_id)
	if id == "":
		id = str(mem.orb_id)
	if id != "":
		(mem.block as Dictionary)[id] = tick + STALL_TICKS


static func _blocked(mem: Dictionary, id: String, tick: int) -> bool:
	return tick < int((mem.block as Dictionary).get(id, 0))


static func _camp_taken(world, pid: String, uid: String) -> bool:
	var claim := str(world.breeder_claimed_by.get(uid, ""))
	if claim != "" and claim != pid:
		return true
	for cpu_id in world.cpu_targets.keys():
		if str(cpu_id) == pid:
			continue
		if str((world.cpu_targets[cpu_id] as Dictionary).get("breeder_claim_id", "")) == uid:
			return true
	return false


static func _mill_taken(world, pid: String, mid: String) -> bool:
	for cpu_id in world.cpu_targets.keys():
		if str(cpu_id) == pid:
			continue
		if str((world.cpu_targets[cpu_id] as Dictionary).get("mill_shelter_id", "")) == mid:
			return true
	return false


static func _mem(world, pid: String) -> Dictionary:
	if not world.has_meta(&"bot_mem"):
		world.set_meta(&"bot_mem", {})
	var all: Dictionary = world.get_meta(&"bot_mem")
	if not all.has(pid):
		all[pid] = {
			"state": "",
			"since": -1000,
			"goal_key": "",
			"goal_x": 0.0,
			"goal_y": 0.0,
			"goal_type": "",
			"claim": "",
			"mill_id": "",
			"stray_id": "",
			"orb_id": "",
			"best": INF,
			"stall": 0,
			"wander_n": 0,
			"block": {},
			"avoid_on": {},
			"avoid_primary": "",
		}
	return all[pid]

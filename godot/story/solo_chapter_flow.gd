extends RefCounted
## Solo chapters after the PetMall full clear. Round 1 stays in world.gd.
## Beats, lines, clocks, and win/loss rules follow res://story/SOLO_STORY.md.

const C = preload("res://shared/constants.gd")

const NAMES := {
	2: "Saturday on the Parkway",
	3: "The One-Day Outlet",
	4: "Ribbon Day",
}

var chapter := 1
var beat := ""
var beat_left := 0.0
var level_name := ""
var lines: Array = []
var time_mult := 1.0
var clock := 0.0
var loss_reason := ""
var last_delivery_by := ""
var sign_name := "Our Foundation"
var flag_up := false
var restocks := 0
var pad_time := 0.0
var drop_acc := 0.0
var spawned := 0
var booth_packed := false
var booth_ignore := 0.0
var booth_stopped := false
var truck_x := 0.0
var truck_dir := -1.0
var geo: Dictionary = {}
var pets: Array = []
var vans: Array = []
var carriers: Array = []
var pet_seq := 0


func captures_tick() -> bool:
	return chapter >= 2 and beat != "" and beat != "done"


func restore(state: Dictionary) -> void:
	import_state(state)


func finish_story(world) -> void:
	finish(world)


func continue_after_boss(world) -> void:
	if str(world.match_mode) != "solo" or chapter >= 2:
		return
	world.match_ended_early = false
	world.match_end_at = 0xFFFFFFFF
	world.winner_id = ""
	world.winning_team = ""
	world.stray_loss = false
	time_mult = _mult(world)
	sign_name = _sign_name(world)
	chapter = 2
	level_name = str(NAMES[2])
	beat = "bridge"
	beat_left = 24.0
	loss_reason = ""
	flag_up = false
	lines = [
		{"who": "Nell", "text": "All five shops. Every pet has a bowl that isn't a price tag."},
		{"who": "You", "text": "This hour did what it could. The door on the sticky note is still someday."},
		{"who": "Nell", "text": "He lost the mall. He did not lose his megaphone. First the parkway. Families are waiting, and it is still Saturday."},
		{"who": "You", "text": "I blocked the afternoon. Point me at the tent."},
	]
	_save(world)
	world._log("Solo story continues after the PetMall. Next: %s" % level_name)


func skip(world) -> void:
	if chapter < 2 or beat == "" or beat == "play" or beat == "done" or beat == "closing":
		return
	if beat == "bridge":
		_enter(world, 2, "leadin")
	elif beat == "leadin":
		beat = "play"
		beat_left = 0.0
		flag_up = false
		world._log("Solo level started: %s" % level_name)
	elif beat == "win_lines":
		if chapter >= 4:
			_begin_closing(world)
		else:
			_enter(world, chapter + 1, "leadin")
	elif beat == "loss_lines":
		_enter(world, chapter, "leadin")
	_save(world)


func finish(world) -> void:
	if beat != "closing":
		return
	beat = "done"
	var human := _human(world)
	world.winner_id = str(human.get("id", ""))
	world.stray_loss = false
	world.match_ended_early = true
	world.match_end_at = world.tick
	world._log("Foundation open. Solo story complete for %s" % sign_name)
	_save(world)


func on_shutdown(world, story_id: String, full: bool) -> void:
	if chapter == 2:
		for van in vans:
			if str(van.get("id", "")) != story_id:
				continue
			van.stopped = false
			van.ignore = 0.0
			if full:
				van.down = true
				van.stopped = true
				_spill_van(van)
			break
	elif chapter == 4 and story_id == "booth":
		booth_stopped = false
		booth_ignore = 0.0
		if full:
			booth_packed = true
	_save(world)


func tick(world) -> void:
	if chapter < 2 or beat == "" or beat == "done":
		return
	var dt := 1.0 / 25.0
	if beat != "play":
		if beat != "closing":
			beat_left -= dt
			if beat_left <= 0.0:
				skip(world)
				return
		_save(world)
		return
	_move(world)
	_move_props(world, dt)
	if beat != "play":
		_save(world)
		return
	_herd_and_carry(world, dt)
	if _won(world):
		_begin_win(world)
		_save(world)
		return
	clock -= dt
	if clock <= 0.0:
		_lose(world, "clock")
		_save(world)
		return
	if _over_cap():
		_lose(world, "cap")
		_save(world)
		return
	if chapter == 2 and _van_planted(world):
		_lose(world, "mill")
		_save(world)
		return
	if chapter == 4 and not booth_packed and not booth_stopped and not _in_story_game(world):
		booth_ignore += dt
		if booth_ignore >= 40.0 * time_mult:
			_lose(world, "booth")
			_save(world)
			return
	world._tick_breeder_timers()
	_save(world)


func snapshot(world) -> Dictionary:
	if chapter < 2:
		return {}
	var clock_label := ""
	if chapter == 2:
		clock_label = "Saturday left"
	elif chapter == 3:
		clock_label = "Evening left"
	else:
		clock_label = "Guests stay"
	return {
		"solo_chapter": chapter,
		"solo_level_name": level_name,
		"solo_beat": beat,
		"solo_beat_left": beat_left,
		"solo_lines": lines.duplicate(true),
		"solo_clock_label": clock_label,
		"solo_clock_sec": maxf(0.0, clock),
		"solo_goal": _goal_text(),
		"solo_status": _status_text(),
		"solo_sign": sign_name,
		"solo_outcome": "foundation" if beat == "closing" or beat == "done" else "",
		"solo_loss_reason": loss_reason,
		"solo_map": _map_snapshot(),
	}


func export_state() -> Dictionary:
	return {
		"chapter": chapter,
		"beat": beat,
		"beat_left": beat_left,
		"level_name": level_name,
		"lines": lines.duplicate(true),
		"time_mult": time_mult,
		"clock": clock,
		"loss_reason": loss_reason,
		"last_delivery_by": last_delivery_by,
		"sign_name": sign_name,
		"flag_up": flag_up,
		"restocks": restocks,
		"pad_time": pad_time,
		"drop_acc": drop_acc,
		"spawned": spawned,
		"booth_packed": booth_packed,
		"booth_ignore": booth_ignore,
		"booth_stopped": booth_stopped,
		"truck_x": truck_x,
		"truck_dir": truck_dir,
		"pets": pets.duplicate(true),
		"vans": vans.duplicate(true),
		"carriers": carriers.duplicate(true),
		"pet_seq": pet_seq,
	}


func import_state(state: Dictionary) -> void:
	chapter = int(state.get("chapter", 1))
	beat = str(state.get("beat", ""))
	beat_left = float(state.get("beat_left", 0.0))
	level_name = str(state.get("level_name", NAMES.get(chapter, "")))
	lines = _copy_arr(state.get("lines", []))
	time_mult = float(state.get("time_mult", 1.0))
	clock = float(state.get("clock", 0.0))
	loss_reason = str(state.get("loss_reason", ""))
	last_delivery_by = str(state.get("last_delivery_by", ""))
	sign_name = str(state.get("sign_name", "Our Foundation"))
	flag_up = bool(state.get("flag_up", false))
	restocks = int(state.get("restocks", 0))
	pad_time = float(state.get("pad_time", 0.0))
	drop_acc = float(state.get("drop_acc", 0.0))
	spawned = int(state.get("spawned", 0))
	booth_packed = bool(state.get("booth_packed", false))
	booth_ignore = float(state.get("booth_ignore", 0.0))
	booth_stopped = bool(state.get("booth_stopped", false))
	truck_x = float(state.get("truck_x", 0.0))
	truck_dir = float(state.get("truck_dir", -1.0))
	pets = _copy_arr(state.get("pets", []))
	vans = _copy_arr(state.get("vans", []))
	carriers = _copy_arr(state.get("carriers", []))
	pet_seq = int(state.get("pet_seq", 0))
	if chapter >= 2:
		_layout(chapter)


func _enter(world, which: int, next_beat: String) -> void:
	chapter = which
	level_name = str(NAMES.get(which, level_name))
	time_mult = _mult(world) if time_mult <= 0.0 else time_mult
	sign_name = _sign_name(world)
	_layout(which)
	_spawn(world)
	_place(world)
	beat = next_beat
	beat_left = 8.0 if next_beat == "leadin" else 0.0
	lines = _lead_lines()
	clock = _full_clock()
	loss_reason = ""
	last_delivery_by = ""
	flag_up = false
	pad_time = 0.0
	restocks = 0
	world._log("Solo lead-in: %s" % level_name)


func _begin_win(world) -> void:
	flag_up = true
	if chapter >= 4:
		_begin_closing(world)
		return
	beat = "win_lines"
	beat_left = 8.0
	loss_reason = ""
	lines = _win_lines()
	world._log("Solo level won: %s" % level_name)


func _begin_closing(world) -> void:
	chapter = 4
	level_name = str(NAMES[4])
	beat = "closing"
	beat_left = 15.0
	flag_up = true
	lines = [
		{"who": "You", "text": "We're open."},
		{"who": "Nell", "text": "Not someday. Today."},
		{"who": "You", "text": "The van can take a lunch hour again tomorrow. This door will be here when it gets back."},
	]
	world._log("Ribbon cut. The foundation is open.")


func _lose(world, reason: String) -> void:
	loss_reason = reason
	flag_up = false
	beat = "loss_lines"
	beat_left = 6.0
	lines = _loss_lines(reason)
	world._log("Solo level lost (%s): %s" % [reason, level_name])


func _layout(which: int) -> void:
	geo = {}
	if which == 2:
		geo = {
			"kind": "park",
			"min_x": 280.0, "min_y": 240.0, "max_x": 2920.0, "max_y": 2200.0,
			"spawn_x": 1500.0, "spawn_y": 1860.0,
			"tent_x": 1600.0, "tent_y": 520.0, "tent_r": 190.0,
			"shelter_x": 1600.0, "shelter_y": 1980.0,
			"loop_x": 1600.0, "loop_y": 1180.0, "rx": 780.0, "ry": 420.0,
		}
	elif which == 3:
		geo = {
			"kind": "outlet",
			"min_x": 200.0, "min_y": 360.0, "max_x": 3200.0, "max_y": 1960.0,
			"spawn_x": 520.0, "spawn_y": 1180.0,
			"pad_x": 820.0, "pad_y": 1180.0, "pad_r": 110.0,
			"truck_y": 1120.0, "truck_min": 1400.0, "truck_max": 3000.0,
			"docks": [
				{"id": "stable", "name": "Stable Dock", "x": 1680.0, "y": 760.0, "pen_x": 1680.0, "pen_y": 1080.0, "pen_r": 130.0},
				{"id": "paw", "name": "Paw Dock", "x": 2140.0, "y": 760.0, "pen_x": 2140.0, "pen_y": 1080.0, "pen_r": 130.0},
				{"id": "feather", "name": "Feather Dock", "x": 2600.0, "y": 760.0, "pen_x": 2600.0, "pen_y": 1080.0, "pen_r": 130.0},
			],
		}
	else:
		geo = {
			"kind": "ribbon",
			"min_x": 360.0, "min_y": 280.0, "max_x": 2920.0, "max_y": 2100.0,
			"spawn_x": 1500.0, "spawn_y": 1720.0,
			"door_x": 1500.0, "door_y": 1040.0, "door_r": 120.0,
			"found_x": 1500.0, "found_y": 860.0,
			"ribbon_y": 1360.0, "ribbon_x1": 1120.0, "ribbon_x2": 1880.0,
			"float_x": 2360.0, "float_y": 620.0,
			"booth_x": 2200.0, "booth_y": 820.0,
		}


func _spawn(world) -> void:
	pets.clear()
	vans.clear()
	carriers.clear()
	pet_seq = 0
	restocks = 0
	pad_time = 0.0
	drop_acc = 0.0
	booth_packed = false
	booth_ignore = 0.0
	booth_stopped = false
	spawned = 0
	if chapter == 2:
		for i in 12:
			var ang := float(i) / 12.0 * TAU
			_add_pet(float(geo.loop_x) + cos(ang) * 520.0, float(geo.loop_y) + sin(ang) * 260.0, "", i % 5)
		for i in 3:
			vans.append({
				"id": "van-%d" % i,
				"angle": float(i) * TAU / 3.0,
				"x": 0.0, "y": 0.0,
				"down": false, "stopped": false, "ignore": 0.0, "cargo": 2,
			})
		_place_vans()
	elif chapter == 3:
		truck_x = float(geo.truck_max)
		truck_dir = -1.0
		for dock in geo.get("docks", []):
			for n in 2:
				carriers.append({
					"id": "%s-%d" % [str(dock.id), n],
					"dock": str(dock.id),
					"x": float(dock.x) + float(n - 1) * 70.0,
					"y": float(dock.y),
					"open": false,
					"pets": 3,
				})
	else:
		spawned = 8
		for i in 8:
			_add_pet(float(geo.door_x) - 180.0 + float(i % 4) * 90.0, float(geo.ribbon_y) - 80.0 - float(i / 4) * 70.0, "", i % 5)


func _full_clock() -> float:
	var base := 180.0
	if chapter == 3:
		base = 240.0
	elif chapter == 4:
		base = 210.0
	return base * time_mult


func _lead_lines() -> Array:
	if chapter == 2:
		return [
			{"who": "Nell", "text": "The mall pets are safe. The parkway is not. Three striped vans are still circling."},
			{"who": "Nell", "text": "The fair tent stays up until the Saturday clock runs out."},
			{"who": "You", "text": "I can give it the afternoon."},
		]
	if chapter == 3:
		return [
			{"who": "Tycoon", "text": "Outlet prices! One day only! These pets are inventory!"},
			{"who": "You", "text": "They are not inventory."},
			{"who": "Nell", "text": "Empty the docks and stamp the pad. That lot can be your door."},
		]
	return [
		{"who": "Nell", "text": "Tables are up. Families are here. The sign is waiting on you."},
		{"who": "You", "text": "Pip's star belongs on that door."},
		{"who": "Tycoon", "text": "Parade special! Free strays with every confetti!"},
	]


func _win_lines() -> Array:
	if chapter == 2:
		return [
			{"who": "Nell", "text": "All booked! Listen to that. Every one of them has a name tag."},
			{"who": "You", "text": "Pip would have liked the balloons."},
			{"who": "Nell", "text": "Keep a evening free. Someone's flyer is still on your dash."},
		]
	if chapter == 3:
		return [
			{"who": "You", "text": "The corner lot. We could really build it."},
			{"who": "Nell", "text": "Then build it. I'll bring the ribbon."},
			{"who": "Tycoon", "text": "This was a limited-time offer anyway!"},
		]
	return []


func _loss_lines(reason: String) -> Array:
	if chapter == 2:
		if reason == "mill":
			return [{"who": "Nell", "text": "They planted a mill on the path. The fair packs up."}]
		if reason == "cap":
			return [{"who": "Nell", "text": "Too many pals on the path. The fair can't hold them."}]
		return [{"who": "Nell", "text": "The tent is folding. We can try another Saturday."}]
	if chapter == 3:
		return [
			{"who": "Tycoon", "text": "Sale extended! Come back when your evening is longer."},
			{"who": "Nell", "text": "The pad didn't stamp. The lot is still a flyer."},
		]
	if reason == "booth":
		return [{"who": "Nell", "text": "That booth got its table out. The permit takes a breath. We reset the chairs."}]
	if reason == "cap":
		return [{"who": "Nell", "text": "The yard is too full to cut a ribbon. We gather them and try the doors again."}]
	return [{"who": "Nell", "text": "Ribbon stays folded. The lot is still yours. We'll set the tables again."}]


func _move(world) -> void:
	var min_x := float(geo.get("min_x", 0.0)) + 36.0
	var max_x := float(geo.get("max_x", 4800.0)) - 36.0
	var min_y := float(geo.get("min_y", 0.0)) + 36.0
	var max_y := float(geo.get("max_y", 4800.0)) - 36.0
	for p in world.players.values():
		var pid := str(p.id)
		p["prev_x"] = float(p.x)
		p["prev_y"] = float(p.y)
		if world.pending_minigames.has(pid):
			p.vx = 0.0
			p.vy = 0.0
			continue
		var flags := int(p.last_input_flags)
		if world._is_cpu(pid):
			flags = _cpu_flags(world, p)
		world._apply_input(p, flags)
		p.x = clampf(float(p.x) + float(p.vx), min_x, max_x)
		p.y = clampf(float(p.y) + float(p.vy), min_y, max_y)


func _cpu_flags(world, p: Dictionary) -> int:
	var target := Vector2(float(p.x), float(p.y))
	var carried := _carried_by(str(p.id))
	if not carried.is_empty():
		target = _goal_for(carried[0], world)
	else:
		var loose := _nearest_loose(float(p.x), float(p.y))
		if not loose.is_empty():
			target = Vector2(float(loose.x), float(loose.y))
		elif chapter == 3:
			for carrier in carriers:
				if not bool(carrier.get("open", false)):
					target = Vector2(float(carrier.x), float(carrier.y))
					break
	if chapter == 3:
		var pad := Vector2(float(geo.get("pad_x", 0.0)), float(geo.get("pad_y", 0.0)))
		if Vector2(float(p.x), float(p.y)).distance_to(pad) < float(geo.get("pad_r", 80.0)):
			target = pad + Vector2(0, 220)
	return world._direction_toward(float(p.x), float(p.y), target.x, target.y)


func _move_props(world, dt: float) -> void:
	if chapter == 2:
		var busy := _in_story_game(world)
		for van in vans:
			if bool(van.get("down", false)):
				continue
			if not bool(van.get("stopped", false)):
				van.angle = float(van.angle) + dt * 0.42
				if not busy:
					van.ignore = float(van.ignore) + dt
			_place_van(van)
			_touch_shutdown(world, van, str(van.id), 2)
		_place_vans()
	elif chapter == 3:
		_open_carriers(world)
		truck_x += truck_dir * 110.0 * dt
		if truck_x <= float(geo.truck_min):
			truck_dir = 1.0
		elif truck_x >= float(geo.truck_max):
			truck_dir = -1.0
		_maybe_restock(world)
		var human := _human(world)
		if not human.is_empty() and _docks_empty() and _dist(human.x, human.y, geo.pad_x, geo.pad_y) <= float(geo.pad_r):
			pad_time += dt
		else:
			pad_time = 0.0
	elif chapter == 4:
		drop_acc += dt
		if spawned < 20 and drop_acc >= 30.0 * time_mult:
			drop_acc = 0.0
			for i in 4:
				if spawned >= 20:
					break
				_add_pet(float(geo.float_x) - 40.0 + float(i) * 28.0, float(geo.float_y) + 80.0, "", spawned % 5)
				spawned += 1
		if not booth_packed:
			_touch_shutdown(world, {"x": geo.booth_x, "y": geo.booth_y, "stopped": booth_stopped}, "booth", 3)


func _place_vans() -> void:
	for van in vans:
		_place_van(van)


func _place_van(van: Dictionary) -> void:
	if bool(van.get("down", false)) or bool(van.get("stopped", false)):
		if float(van.get("x", 0.0)) == 0.0 and float(van.get("y", 0.0)) == 0.0:
			var ang := float(van.get("angle", 0.0))
			van.x = float(geo.loop_x) + cos(ang) * float(geo.rx)
			van.y = float(geo.loop_y) + sin(ang) * float(geo.ry)
		return
	var ang := float(van.get("angle", 0.0))
	van.x = float(geo.loop_x) + cos(ang) * float(geo.rx)
	van.y = float(geo.loop_y) + sin(ang) * float(geo.ry)


func _touch_shutdown(world, thing: Dictionary, story_id: String, cargo: int) -> void:
	if bool(thing.get("down", false)) or bool(thing.get("stopped", false)):
		return
	var human := _human(world)
	if human.is_empty() or world.pending_minigames.has(str(human.id)):
		return
	if _dist(human.x, human.y, thing.x, thing.y) > 110.0:
		return
	thing.stopped = true
	if story_id == "booth":
		booth_stopped = true
		booth_ignore = 0.0
	else:
		thing.ignore = 0.0
	var count := cargo
	world.pending_minigames[str(human.id)] = {
		"pet_count": count,
		"start_tick": world.tick,
		"level": 1,
		"is_mill": false,
		"story_id": story_id,
		"start_sent": false,
		"pets": world._roll_breeder_pets(count),
		"ingredients": [],
		"armed": false,
		"timer_start": 0,
	}
	world._log("Story shutdown started: %s" % story_id)


func _open_carriers(world) -> void:
	for p in world.players.values():
		if world.pending_minigames.has(str(p.id)):
			continue
		for carrier in carriers:
			if bool(carrier.get("open", false)):
				continue
			if _dist(p.x, p.y, carrier.x, carrier.y) > 80.0:
				continue
			carrier.open = true
			for n in int(carrier.get("pets", 3)):
				_add_pet(float(carrier.x) + float(n - 1) * 18.0, float(carrier.y) + 64.0, str(carrier.dock), n)
			break


func _maybe_restock(world) -> void:
	for dock in geo.get("docks", []):
		if not _dock_empty(str(dock.id)):
			continue
		if _dist(truck_x, geo.truck_y, dock.x, dock.y) > 90.0:
			continue
		for carrier in carriers:
			if str(carrier.dock) == str(dock.id):
				carrier.open = false
		var kept: Array = []
		for pet in pets:
			if str(pet.get("dock", "")) != str(dock.id):
				kept.append(pet)
		pets = kept
		restocks += 1
		if restocks == 1:
			world.announcements.append("The tycoon restocked a dock!")
		elif restocks >= 2:
			_lose(world, "restock")
		return


func _herd_and_carry(world, dt: float) -> void:
	for pet in pets:
		if bool(pet.get("delivered", false)):
			var goal := _goal_for(pet, world)
			pet.x = goal.x
			pet.y = goal.y
			continue
		var holder := str(pet.get("carried_by", ""))
		if holder != "":
			var host: Dictionary = world.players.get(holder, {})
			if host.is_empty():
				pet.carried_by = ""
			else:
				pet.x = float(host.x)
				pet.y = float(host.y) + 22.0
			continue
		var near := _nearest_player(world, float(pet.x), float(pet.y), 220.0)
		if not near.is_empty():
			var dx := float(near.x) - float(pet.x)
			var dy := float(near.y) - float(pet.y)
			var dist := sqrt(dx * dx + dy * dy)
			if dist > 40.0:
				pet.x = float(pet.x) + dx / dist * 130.0 * dt
				pet.y = float(pet.y) + dy / dist * 130.0 * dt
				pet.vx = dx
				pet.vy = dy
	for p in world.players.values():
		var room := _room(world, p)
		if room <= 0:
			continue
		var pid := str(p.id)
		for pet in pets:
			if room <= 0:
				break
			if bool(pet.get("delivered", false)) or str(pet.get("carried_by", "")) != "":
				continue
			if _dist(p.x, p.y, pet.x, pet.y) > 78.0:
				continue
			pet.carried_by = pid
			room -= 1
	for p in world.players.values():
		_deliver(world, p)


func _deliver(world, p: Dictionary) -> void:
	var pid := str(p.id)
	var batch: Array = []
	for pet in pets:
		if str(pet.get("carried_by", "")) != pid or bool(pet.get("delivered", false)):
			continue
		if _dist(p.x, p.y, _goal_for(pet, world).x, _goal_for(pet, world).y) <= _goal_r(pet):
			batch.append(pet)
	if batch.is_empty():
		return
	var after := _undelivered() - batch.size()
	if chapter == 2 and after == 0 and _vans_down() and world._is_cpu(pid):
		for pet in batch:
			pet.carried_by = ""
			pet.x = float(geo.tent_x)
			pet.y = float(geo.tent_y) + float(geo.tent_r) + 24.0
		return
	for pet in batch:
		pet.delivered = true
		pet.carried_by = ""
	if _undelivered() == 0:
		last_delivery_by = pid


func _won(world) -> bool:
	if chapter == 2:
		return _undelivered() == 0 and _vans_down() and last_delivery_by != "" and not world._is_cpu(last_delivery_by)
	if chapter == 3:
		return _docks_empty() and pad_time >= 5.0 * time_mult
	var human := _human(world)
	if human.is_empty() or _undelivered() > 0 or not booth_packed:
		return false
	var prev_y := float(human.get("prev_y", human.y))
	var y := float(human.y)
	var ribbon := float(geo.ribbon_y)
	var crossed := (prev_y - ribbon) * (y - ribbon) <= 0.0 and absf(prev_y - y) > 0.5
	var on_span := float(human.x) >= float(geo.ribbon_x1) and float(human.x) <= float(geo.ribbon_x2)
	return crossed and on_span


func _over_cap() -> bool:
	var n := _undelivered()
	if chapter == 2:
		return n >= 80
	if chapter == 3:
		return _loose_outlet() >= 60
	return n >= 40


func _loose_outlet() -> int:
	var n := 0
	for pet in pets:
		if not bool(pet.get("delivered", false)):
			n += 1
	return n


func _van_planted(world) -> bool:
	if _in_story_game(world):
		return false
	for van in vans:
		if bool(van.get("down", false)) or bool(van.get("stopped", false)):
			continue
		if float(van.get("ignore", 0.0)) >= 45.0 * time_mult:
			return true
	return false


func _in_story_game(world) -> bool:
	for game in world.pending_minigames.values():
		if str(game.get("story_id", "")) != "":
			return true
	return false


func _spill_van(van: Dictionary) -> void:
	for n in int(van.get("cargo", 2)):
		_add_pet(float(van.x) + float(n) * 16.0 - 8.0, float(van.y) + 28.0, "", n)


func _add_pet(x: float, y: float, dock: String, kind: int) -> void:
	pet_seq += 1
	pets.append({
		"id": "sp-%d" % pet_seq,
		"x": x, "y": y, "vx": 0.0, "vy": 0.0,
		"pet_type": kind % 5,
		"delivered": false,
		"carried_by": "",
		"dock": dock,
	})


func _undelivered() -> int:
	var n := 0
	for pet in pets:
		if not bool(pet.get("delivered", false)):
			n += 1
	return n


func _vans_down() -> bool:
	if vans.is_empty():
		return false
	for van in vans:
		if not bool(van.get("down", false)):
			return false
	return true


func _dock_empty(dock_id: String) -> bool:
	var saw := false
	for carrier in carriers:
		if str(carrier.get("dock", "")) != dock_id:
			continue
		saw = true
		if not bool(carrier.get("open", false)):
			return false
	if not saw:
		return false
	for pet in pets:
		if str(pet.get("dock", "")) == dock_id and not bool(pet.get("delivered", false)):
			return false
	return true


func _docks_empty() -> bool:
	var docks: Array = geo.get("docks", [])
	if docks.is_empty():
		return false
	for dock in docks:
		if not _dock_empty(str(dock.id)):
			return false
	return true


func _goal_for(pet: Dictionary, _world) -> Vector2:
	if chapter == 2:
		return Vector2(float(geo.tent_x), float(geo.tent_y))
	if chapter == 3:
		for dock in geo.get("docks", []):
			if str(dock.id) == str(pet.get("dock", "")):
				return Vector2(float(dock.pen_x), float(dock.pen_y))
		return Vector2(float(geo.pad_x), float(geo.pad_y))
	return Vector2(float(geo.door_x), float(geo.door_y))


func _goal_r(pet: Dictionary) -> float:
	if chapter == 2:
		return float(geo.tent_r)
	if chapter == 3:
		for dock in geo.get("docks", []):
			if str(dock.id) == str(pet.get("dock", "")):
				return float(dock.pen_r)
		return 100.0
	return float(geo.door_r)


func _carried_by(pid: String) -> Array:
	var out: Array = []
	for pet in pets:
		if str(pet.get("carried_by", "")) == pid and not bool(pet.get("delivered", false)):
			out.append(pet)
	return out


func _room(world, p: Dictionary) -> int:
	var cap := maxi(1, int(floor(float(p.get("size", 1.0)))))
	cap = mini(cap, C.VAN_MAX_CAPACITY)
	return cap - _carried_by(str(p.id)).size()


func _nearest_loose(x: float, y: float) -> Dictionary:
	var best: Dictionary = {}
	var best_d := INF
	for pet in pets:
		if bool(pet.get("delivered", false)) or str(pet.get("carried_by", "")) != "":
			continue
		var d := _dist(x, y, pet.x, pet.y)
		if d < best_d:
			best_d = d
			best = pet
	return best


func _nearest_player(world, x: float, y: float, reach: float) -> Dictionary:
	var best: Dictionary = {}
	var best_d := reach
	for p in world.players.values():
		var d := _dist(x, y, p.x, p.y)
		if d <= best_d:
			best_d = d
			best = p
	return best


func _place(world) -> void:
	var i := 0
	for p in world.players.values():
		var x := float(geo.spawn_x)
		var y := float(geo.spawn_y)
		if world._is_cpu(str(p.id)):
			x += 80.0 + float(i) * 64.0
			y += 36.0
			i += 1
		p.x = x
		p.y = y
		p.vx = 0.0
		p.vy = 0.0
		p["prev_x"] = x
		p["prev_y"] = y


func _human(world) -> Dictionary:
	for p in world.players.values():
		if not world._is_cpu(str(p.id)):
			return p
	return {}


func _sign_name(world) -> String:
	var human := _human(world)
	var nick := str(human.get("display_name", "")).strip_edges()
	if nick == "":
		return "Our Foundation"
	return nick


func _mult(world) -> float:
	var boss: Dictionary = world.diff.get("boss", {})
	var mult := float(boss.get("time_mult", 1.0))
	return mult if mult > 0.0 else 1.0


func _goal_text() -> String:
	if chapter == 2:
		return "Get every stray into the fair tent and shut down all three vans before Saturday runs out."
	if chapter == 3:
		return "Empty all three docks at once, then hold the lot pad for 5 seconds."
	return "Bring every parade stray inside, pack the booth, and drive through the ribbon."


func _status_text() -> String:
	if chapter == 2:
		var circling := 0
		for van in vans:
			if not bool(van.get("down", false)):
				circling += 1
		return "Strays still out: %d. Vans still circling: %d." % [_undelivered(), circling]
	if chapter == 3:
		var empty := 0
		for dock in geo.get("docks", []):
			if _dock_empty(str(dock.id)):
				empty += 1
		return "Docks empty: %d/3. Pad: %0.1fs." % [empty, pad_time]
	var booth := "packed" if booth_packed else "still open"
	return "Strays outside: %d. Booth: %s." % [_undelivered(), booth]


func _map_snapshot() -> Dictionary:
	if geo.is_empty():
		return {}
	var pet_out: Array = []
	for pet in pets:
		pet_out.append({
			"id": str(pet.get("id", "")),
			"x": float(pet.get("x", 0.0)),
			"y": float(pet.get("y", 0.0)),
			"vx": float(pet.get("vx", 0.0)),
			"vy": float(pet.get("vy", 0.0)),
			"pet_type": int(pet.get("pet_type", 0)),
			"delivered": bool(pet.get("delivered", false)),
		})
	var van_out: Array = []
	for van in vans:
		van_out.append({
			"x": float(van.get("x", 0.0)),
			"y": float(van.get("y", 0.0)),
			"down": bool(van.get("down", false)),
			"stopped": bool(van.get("stopped", false)),
		})
	var dock_out: Array = []
	for dock in geo.get("docks", []):
		dock_out.append({
			"name": str(dock.name),
			"x": float(dock.x), "y": float(dock.y),
			"pen_x": float(dock.pen_x), "pen_y": float(dock.pen_y), "pen_r": float(dock.pen_r),
			"empty": _dock_empty(str(dock.id)),
		})
	var carrier_out: Array = []
	for carrier in carriers:
		carrier_out.append({
			"x": float(carrier.x), "y": float(carrier.y),
			"open": bool(carrier.open),
		})
	return {
		"kind": str(geo.get("kind", "")),
		"min_x": float(geo.get("min_x", 0.0)),
		"min_y": float(geo.get("min_y", 0.0)),
		"max_x": float(geo.get("max_x", 0.0)),
		"max_y": float(geo.get("max_y", 0.0)),
		"tent_x": float(geo.get("tent_x", 0.0)),
		"tent_y": float(geo.get("tent_y", 0.0)),
		"tent_r": float(geo.get("tent_r", 0.0)),
		"shelter_x": float(geo.get("shelter_x", 0.0)),
		"shelter_y": float(geo.get("shelter_y", 0.0)),
		"pad_x": float(geo.get("pad_x", 0.0)),
		"pad_y": float(geo.get("pad_y", 0.0)),
		"pad_r": float(geo.get("pad_r", 0.0)),
		"truck_x": truck_x,
		"truck_y": float(geo.get("truck_y", 0.0)),
		"door_x": float(geo.get("door_x", 0.0)),
		"door_y": float(geo.get("door_y", 0.0)),
		"door_r": float(geo.get("door_r", 0.0)),
		"found_x": float(geo.get("found_x", 0.0)),
		"found_y": float(geo.get("found_y", 0.0)),
		"ribbon_y": float(geo.get("ribbon_y", 0.0)),
		"ribbon_x1": float(geo.get("ribbon_x1", 0.0)),
		"ribbon_x2": float(geo.get("ribbon_x2", 0.0)),
		"float_x": float(geo.get("float_x", 0.0)),
		"float_y": float(geo.get("float_y", 0.0)),
		"booth_x": float(geo.get("booth_x", 0.0)),
		"booth_y": float(geo.get("booth_y", 0.0)),
		"booth_packed": booth_packed,
		"flag": flag_up,
		"sign": sign_name,
		"pets": pet_out,
		"vans": van_out,
		"docks": dock_out,
		"carriers": carrier_out,
	}


func _save(_world) -> void:
	pass


func _copy_arr(value) -> Array:
	if typeof(value) != TYPE_ARRAY:
		return []
	return (value as Array).duplicate(true)


func _dist(ax, ay, bx, by) -> float:
	var dx := float(ax) - float(bx)
	var dy := float(ay) - float(by)
	return sqrt(dx * dx + dy * dy)

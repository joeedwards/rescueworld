class_name GameWorld
extends RefCounted
## Authoritative match simulation.
## Headless check (project.godot is not modified):
## /home/jje/.local/bin/godot --headless --path /srv/www/games/io/rescueworld/godot --script res://server/headless_sim.gd
## Ported from server/src/game/World.ts (the code that runs), not from comments.
##
## Ambiguities copied from the executed path:
## - Boss comments say 5:00 and 7500 ticks. The tick uses BOSS_MODE_TIME_LIMIT_SECONDS = 180,
##   so 4500 ticks, then difficulty boss.timeMult (easy 1.4, medium 1.0, hard 0.8).
## - The boss-mode comment says normal gameplay is skipped. tickWorld does not return
##   after updateBossMode, so movement, spawns, and breeders still run. This port does the same.
## - hasAdvertising is purchased and stored. The tick never reads it. No spawn bonus is applied.
## - ADOPTION_MILESTONE_WIN, SESSION_DURATION_MS, GROUNDED_ZONE_RATIO, and SHELTER_SPEED_LARGE
##   are unused by the tick and are not win or movement rules here.
## - Clearing 1 boss mill does not end the match on that action. submitBossMeal ends the match
##   only at 5/5. Timeout calls endBossMode, which pays a bonus when mills_cleared >= 1 and
##   ends with no bonus at 0. Tycoon can rebuild a cleared mill before the timer expires.
## - transferPetsToAlliedShelter computes 30/70 scores and returns them. It does not add
##   those scores to totalAdoptions.
## - Time-limit FFA picks the most adoptions. Boss end with at least one mill cleared
##   prefers the human with the most adoptions. A zero-mill boss loss does not.
##   Team score ties go to red. A zero-adoption player can win the time cap, not a boss loss.
## - Outdoor stray snapshots in the old server were capped at 800. This sim counts every
##   outdoor stray for the loss check and includes all of them in the snapshot.

const C = preload("res://shared/constants.gd")
const SpatialGridScript = preload("res://server/spatial_grid.gd")

var tick: int = 0
var match_start_tick: int = 0
var match_start_msec: int = 0
var match_start_unix_ms: int = 0
var paused_duration_ms: int = 0
var frozen_at_ms: int = 0
var match_end_at: int = 0
var match_started: bool = false
var match_ended_early: bool = false
var boss_full_clear: bool = false
var boss_mode_played: bool = false
var match_mode: String = "ffa"
var difficulty: String = "medium"
var diff: Dictionary = C.difficulty_config("medium")
var stray_loss: bool = false
var winner_id: String = ""
var winning_team: String = ""
var total_match_adoptions: int = 0
var last_global_adoption_tick: int = 0
var scarcity_level: int = 0
var outdoor_stray_count: int = 0

var players: Dictionary = {}
var pets: Dictionary = {}
var pickups: Dictionary = {}
var shelters: Dictionary = {}
var adoption_zones: Array = []
var adoption_events: Dictionary = {}
var breeder_camps: Dictionary = {}
var breeder_shelters: Dictionary = {}

var pet_id_seq: int = 0
var pickup_id_seq: int = 0
var shelter_id_seq: int = 0
var breeder_shelter_seq: int = 0
var event_id_seq: int = 0
var cpu_seq: int = 0

var spawn_pet_at: int = 0
var spawn_pickup_at: int = 0
var last_adoption_tick: Dictionary = {}
var adopt_speed_until: Dictionary = {}
var adopt_speed_used_seconds: Dictionary = {}
var player_adopt_speed_boosts: Dictionary = {}
var grounded_ids: Dictionary = {}
var port_charges: Dictionary = {}
var shelter_port_charges: Dictionary = {}
var shelter_tier3_boosts: Dictionary = {}
var player_colors: Dictionary = {}
var player_money: Dictionary = {}
var eliminated_ids: Dictionary = {}
var disconnected_ids: Dictionary = {}
var last_ally_pairs: Dictionary = {}
var player_shelter_ids: Dictionary = {}
var van_speed_upgrades: Dictionary = {}
var van_lure_players: Dictionary = {}
var last_shelter_adopt_tick: Dictionary = {}
var player_teams: Dictionary = {}
var team_scores: Dictionary = {"red": 0, "blue": 0}
var triggered_events: Dictionary = {}

var cpu_profiles: Dictionary = {}
## Ids passed to the live tick as cpuIds. Pickup breeder handling uses this set.
var cpu_ids: Dictionary = {}
var cpu_targets: Dictionary = {}
var cpu_retarget_cooldown: Dictionary = {}
var cpu_hesitate_till: Dictionary = {}
var cpu_mill_flee_until: Dictionary = {}
var boss_mill_reentry_cooldown: Dictionary = {}
var cpu_can_shutdown_breeders: bool = true

var breeder_spawn_count: int = 0
var breeder_current_level: int = 1
var breeder_wave_count: int = 0
var last_breeder_wave_tick: int = 0
var next_breeder_wave_interval: int = 0
var breeder_wave_spawned: bool = false
var pending_minigames: Dictionary = {}
var breeder_result_queue: Array = []
var cpu_at_breeder: Dictionary = {}
var pending_cpu_breeder: Dictionary = {}
var breeder_claimed_by: Dictionary = {}
var cpu_breeder_cooldown: Dictionary = {}
var cpu_shelter_build_cooldown: Dictionary = {}
var cpu_boss_next_purchase: Dictionary = {}
var retreat_cooldown_until: Dictionary = {}
var mill_in_combat: Dictionary = {}
var active_mill_by_player: Dictionary = {}
var wild_stray_ids: Dictionary = {}
var wild_next_decision: Dictionary = {}
var next_adoption_event_tick: int = 0

var pet_grid = SpatialGridScript.new(200.0)
var grid_buf: Array = []
var announcements: Array = []
var boss: Dictionary = {}
var used_bot_names: Dictionary = {}
## Chapters after a solo PetMall full clear. Idle during round 1.
var solo_story_state: Dictionary = {}
var solo_flow = preload("res://story/solo_chapter_flow.gd").new()


func _init() -> void:
	adoption_zones.append({
		"id": "adopt-1",
		"x": C.MAP_WIDTH / 2.0,
		"y": C.MAP_HEIGHT / 2.0,
		"radius": C.ADOPTION_ZONE_RADIUS,
	})


func _log(message: String) -> void:
	var stamp := Time.get_datetime_string_from_system(true).replace("T", " ")
	print("[%s] [rescue] %s" % [stamp, message])


func set_match_mode(mode: String) -> void:
	match_mode = mode if mode == "solo" or mode == "teams" or mode == "ffa" else "ffa"


func set_difficulty(value: String) -> void:
	difficulty = C.normalize_difficulty(value)
	diff = C.difficulty_config(difficulty)


func set_cpu_breeder_behavior(can_shutdown: bool) -> void:
	cpu_can_shutdown_breeders = can_shutdown


func set_player_team(id: String, team: String) -> void:
	if team == "red" or team == "blue":
		player_teams[id] = team


func set_player_color(id: String, color: String) -> void:
	if players.has(id):
		player_colors[id] = color


func add_player(id: String, display_name: String = "", starting_rt: int = 0, starting_ports: int = 0, tier3_boosts: int = 0, adopt_boosts: int = 0) -> void:
	var pname := display_name.strip_edges()
	if pname == "" or pname == "<null>" or pname.to_lower() == "null":
		pname = "rescue%d" % (100 + randi() % 900)
	var p := {
		"id": id,
		"display_name": pname,
		"x": C.MAP_WIDTH * (0.2 + randf() * 0.6),
		"y": C.MAP_HEIGHT * (0.2 + randf() * 0.6),
		"vx": 0.0,
		"vy": 0.0,
		"size": float(C.INITIAL_SHELTER_SIZE),
		"total_adoptions": 0,
		"pets_inside": [],
		"speed_boost_until": 0,
		"input_seq": 0,
		"last_input_flags": 0,
	}
	players[id] = p
	if starting_rt > 0:
		player_money[id] = mini(starting_rt, C.MAX_RT_PER_MATCH)
	if starting_ports > 0:
		port_charges[id] = starting_ports
	if tier3_boosts > 0:
		shelter_tier3_boosts[id] = tier3_boosts
	if adopt_boosts > 0:
		player_adopt_speed_boosts[id] = adopt_boosts


func _pick_bot_name() -> String:
	var available: Array[String] = []
	for n in C.BOT_NAMES:
		if not used_bot_names.has(n):
			available.append(n)
	var name: String
	if available.size() > 0:
		name = available[randi() % available.size()]
	else:
		name = "%s%d" % [C.BOT_NAMES[randi() % C.BOT_NAMES.size()], randi() % 99 + 1]
	used_bot_names[name] = true
	return name


func _generate_bot_profile() -> Dictionary:
	var bot: Dictionary = diff["bot"]
	var hes: Array = bot["hesitation"]
	var tgt: Array = bot["targeting"]
	var bl: float = float(bot["boost_level"])
	var shelter_prob: float = float(bot["shelter_prob"])
	if match_mode == "teams":
		shelter_prob = minf(1.0, shelter_prob + 0.1)
	var ports := 0
	var port_roll := randf()
	if port_roll > 0.85 - bl * 0.25:
		ports = 2 + randi() % 2
	elif port_roll > 0.60 - bl * 0.25:
		ports = 1
	return {
		"starting_rt": int(floor(pow(randf(), float(bot["rt_skew"])) * 1001.0)),
		"shelter_builder": randf() < shelter_prob,
		"hesitation_rate": float(hes[0]) + randf() * (float(hes[1]) - float(hes[0])),
		"optimal_targeting": float(tgt[0]) + randf() * (float(tgt[1]) - float(tgt[0])),
		"boss_participant": randf() < float(bot["boss_prob"]),
		"shelter_build_threshold": 50 + randi() % 71,
		"size_bonus": int(floor(pow(randf(), 1.5) * 31.0 * bl)),
		"speed_boost": randf() < 0.25 + bl * 0.5,
		"ports": ports,
		"adopt_speed_boosts": mini(2, int(floor(randf() * 3.0 * (0.5 + bl)))),
	}


func add_cpu_player() -> String:
	cpu_seq += 1
	var id := "cpu-%d" % cpu_seq
	cpu_ids[id] = true
	var profile := _generate_bot_profile()
	cpu_profiles[id] = profile
	add_player(id, _pick_bot_name(), int(profile.starting_rt), int(profile.ports))
	var p: Dictionary = players[id]
	if int(profile.size_bonus) > 0:
		p.size = float(p.size) + float(profile.size_bonus)
	if profile.speed_boost:
		p.speed_boost_until = tick + C.SPEED_BOOST_DURATION_TICKS
	if int(profile.adopt_speed_boosts) > 0:
		player_adopt_speed_boosts[id] = int(player_adopt_speed_boosts.get(id, 0)) + int(profile.adopt_speed_boosts)
	_log("Bot %s joined %s profile: RT=%d size+=%d speed=%s shelter=%s" % [
		id, match_mode, int(profile.starting_rt), int(profile.size_bonus), profile.speed_boost, profile.shelter_builder,
	])
	return id


func remove_player(id: String) -> void:
	var p: Dictionary = players.get(id, {})
	if not p.is_empty():
		for pid in p.pets_inside:
			var pet: Dictionary = pets.get(pid, {})
			if not pet.is_empty():
				pet.inside_shelter_id = ""
				pet.x = p.x
				pet.y = p.y
	players.erase(id)
	cpu_ids.erase(id)
	cpu_profiles.erase(id)
	last_adoption_tick.erase(id)
	adopt_speed_until.erase(id)
	grounded_ids.erase(id)
	port_charges.erase(id)
	player_colors.erase(id)
	player_teams.erase(id)
	disconnected_ids.erase(id)


func set_input(id: String, flags: int, seq: int = 0) -> void:
	var p: Dictionary = players.get(id, {})
	if p.is_empty():
		return
	p.input_seq = seq
	p.last_input_flags = flags


func set_disconnected(id: String, disconnected: bool) -> void:
	if disconnected:
		disconnected_ids[id] = true
	else:
		disconnected_ids.erase(id)


func start_match() -> void:
	match_started = true
	match_start_tick = tick
	match_start_msec = Time.get_ticks_msec()
	match_start_unix_ms = int(Time.get_unix_time_from_system() * 1000.0)
	paused_duration_ms = 0
	frozen_at_ms = 0
	match_end_at = 0xFFFFFFFF
	last_global_adoption_tick = tick
	scarcity_level = 0
	total_match_adoptions = 0
	triggered_events.clear()
	winner_id = ""
	boss_full_clear = false
	shelters.clear()
	player_shelter_ids.clear()
	van_speed_upgrades.clear()
	last_shelter_adopt_tick.clear()
	cpu_targets.clear()
	cpu_mill_flee_until.clear()
	breeder_spawn_count = 0
	breeder_current_level = 1
	breeder_wave_count = 0
	last_breeder_wave_tick = 0
	next_breeder_wave_interval = 0
	breeder_wave_spawned = false
	pending_minigames.clear()
	breeder_result_queue.clear()
	cpu_at_breeder.clear()
	pending_cpu_breeder.clear()
	breeder_claimed_by.clear()
	cpu_breeder_cooldown.clear()
	retreat_cooldown_until.clear()
	breeder_camps.clear()
	breeder_shelters.clear()
	mill_in_combat.clear()
	active_mill_by_player.clear()
	wild_stray_ids.clear()
	wild_next_decision.clear()
	announcements.clear()
	adoption_events.clear()
	next_adoption_event_tick = tick + 1500
	adopt_speed_until.clear()
	adopt_speed_used_seconds.clear()
	if match_mode == "teams":
		_form_team_alliances()


func get_tick() -> int:
	return tick


func is_match_started() -> bool:
	return match_started


func is_match_over() -> bool:
	return tick >= match_end_at


func get_player_money(id: String) -> int:
	return int(player_money.get(id, 0))


func add_player_money(id: String, amount: int) -> void:
	player_money[id] = int(player_money.get(id, 0)) + amount


func deduct_tokens(id: String, amount: int) -> bool:
	var current := int(player_money.get(id, 0))
	if current < amount:
		return false
	player_money[id] = current - amount
	return true


func debug_set_player_position(id: String, x: float, y: float) -> void:
	var p: Dictionary = players.get(id, {})
	if p.is_empty():
		return
	p.x = x
	p.y = y


func debug_spawn_outdoor_pet(x: float, y: float, pet_type: int = 0) -> String:
	pet_id_seq += 1
	var pid := "pet-%d" % pet_id_seq
	pets[pid] = {
		"id": pid, "x": x, "y": y, "vx": 0.0, "vy": 0.0,
		"inside_shelter_id": "", "pet_type": pet_type,
	}
	return pid


func _dist(ax: float, ay: float, bx: float, by: float) -> float:
	return sqrt((bx - ax) * (bx - ax) + (by - ay) * (by - ay))


func _dist_sq(ax: float, ay: float, bx: float, by: float) -> float:
	var dx := bx - ax
	var dy := by - ay
	return dx * dx + dy * dy


func _clamp_map(v: float, margin: float, limit: float) -> float:
	return clampf(v, margin, limit - margin)


func _has_shelter(id: String) -> bool:
	return player_shelter_ids.has(id)


func _player_shelter(id: String) -> Dictionary:
	var sid: String = str(player_shelter_ids.get(id, ""))
	if sid == "":
		return {}
	return shelters.get(sid, {})


func _is_underdog(id: String) -> bool:
	if players.size() <= 1:
		return false
	var p: Dictionary = players.get(id, {})
	if p.is_empty():
		return false
	var total := 0
	for other in players.values():
		total += int(other.total_adoptions)
	var avg := float(total) / float(players.size())
	return float(p.total_adoptions) < avg * 0.5


func _pair_key(a: String, b: String) -> String:
	return a + "," + b if a < b else b + "," + a


func _is_ally(a: String, b: String) -> bool:
	if a == b:
		return false
	return last_ally_pairs.has(_pair_key(a, b))


func form_alliance(a: String, b: String) -> void:
	if a == b:
		return
	var key := _pair_key(a, b)
	if last_ally_pairs.has(key):
		return
	last_ally_pairs[key] = true


func _form_team_alliances() -> void:
	var red: Array[String] = []
	var blue: Array[String] = []
	for pid in player_teams.keys():
		if str(player_teams[pid]) == "red":
			red.append(str(pid))
		else:
			blue.append(str(pid))
	for i in red.size():
		for j in range(i + 1, red.size()):
			form_alliance(red[i], red[j])
	for i in blue.size():
		for j in range(i + 1, blue.size()):
			form_alliance(blue[i], blue[j])


func _adoption_interval(p: Dictionary, grounded_adoption: bool) -> int:
	var pets_n: int = (p.pets_inside as Array).size()
	var interval := C.ADOPTION_TICKS_GROUNDED if grounded_adoption else (C.ADOPTION_TICKS_INTERVAL_FAST if pets_n >= C.ADOPTION_FAST_PET_THRESHOLD else C.ADOPTION_TICKS_INTERVAL)
	var size_i := int(floor(float(p.size)))
	if not grounded_adoption:
		interval = maxi(8, int(floor(float(interval) / (1.0 + float(size_i) / 15.0))))
		if tick < int(adopt_speed_until.get(p.id, 0)):
			interval = maxi(5, int(floor(float(interval) * 0.5)))
	else:
		interval = maxi(15, int(floor(float(interval) / (1.0 + float(size_i) / 20.0))))
	if _is_underdog(str(p.id)):
		interval = int(floor(float(interval) * 0.9))
	return interval


func _in_zone_aabb(p: Dictionary, zone: Dictionary) -> bool:
	var sr := C.VAN_FIXED_RADIUS
	return absf(float(p.x) - float(zone.x)) <= float(zone.radius) + sr and absf(float(p.y) - float(zone.y)) <= float(zone.radius) + sr


func _inside_adoption_zone(x: float, y: float) -> bool:
	for zone in adoption_zones:
		if absf(x - float(zone.x)) <= float(zone.radius) and absf(y - float(zone.y)) <= float(zone.radius):
			return true
	return false


func _random_pos_outside_zone(margin: float) -> Vector2:
	for _i in 200:
		var x := C.MAP_WIDTH * randf()
		var y := C.MAP_HEIGHT * randf()
		var ok := true
		for zone in adoption_zones:
			if absf(x - float(zone.x)) <= float(zone.radius) + margin and absf(y - float(zone.y)) <= float(zone.radius) + margin:
				ok = false
				break
		if ok:
			for pickup in pickups.values():
				if int(pickup.type) == C.PICKUP_BREEDER and _dist_sq(x, y, pickup.x, pickup.y) < 80.0 * 80.0:
					ok = false
					break
		if ok:
			for shelter in breeder_shelters.values():
				var r := 40.0 + float(shelter.size) * 0.5 + 50.0
				if _dist_sq(x, y, shelter.x, shelter.y) < r * r:
					ok = false
					break
		if ok:
			for shelter in shelters.values():
				var r := minf(C.shelter_visual_radius(float(shelter.size)) + 100.0, 800.0)
				if _dist_sq(x, y, shelter.x, shelter.y) < r * r:
					ok = false
					break
		if ok:
			grid_buf.clear()
			pet_grid.query_radius(x, y, C.PET_RADIUS, grid_buf)
			if grid_buf.size() > 0:
				ok = false
		if ok:
			return Vector2(x, y)
	return Vector2(-1, -1)


func _spawn_pet_at(x: float, y: float, vx: float = 0.0, vy: float = 0.0) -> String:
	pet_id_seq += 1
	var pid := "pet-%d" % pet_id_seq
	pets[pid] = {
		"id": pid, "x": x, "y": y, "vx": vx, "vy": vy,
		"inside_shelter_id": "", "pet_type": C.random_pet_type(),
	}
	return pid


func _outdoor_count() -> int:
	var n := 0
	for pet in pets.values():
		if str(pet.inside_shelter_id) == "":
			n += 1
	return n


func _cpu_hunts() -> bool:
	return cpu_can_shutdown_breeders and bool(diff["bot"]["hunt_camps"])


func _player_in_breeder(id: String) -> bool:
	return pending_minigames.has(id) or cpu_at_breeder.has(id) or pending_cpu_breeder.has(id)


func _apply_input(p: Dictionary, flags: int) -> void:
	var dx := 0.0
	var dy := 0.0
	if flags & C.INPUT_LEFT:
		dx -= 1.0
	if flags & C.INPUT_RIGHT:
		dx += 1.0
	if flags & C.INPUT_UP:
		dy -= 1.0
	if flags & C.INPUT_DOWN:
		dy += 1.0
	if dx != 0.0 or dy != 0.0:
		var length := sqrt(dx * dx + dy * dy)
		var base_speed := C.SHELTER_SPEED
		if _is_underdog(str(p.id)):
			base_speed *= C.UNDERDOG_SPEED_MULT
		if van_speed_upgrades.has(p.id):
			base_speed *= C.VAN_SPEED_MULT
		var season := C.get_current_season()
		base_speed *= float(C.SEASON_SPEED[season])
		if season == "spring" and C.is_in_vegetation_patch(float(p.x), float(p.y)):
			base_speed *= C.SPRING_VEGETATION_SPEED
		if season == "fall":
			base_speed *= C.get_wind_multiplier(tick)
		var speed := base_speed * (C.SPEED_BOOST_MULTIPLIER if int(p.speed_boost_until) > tick else 1.0)
		var per := speed / float(C.TICK_RATE)
		p.vx = (dx / length) * per
		p.vy = (dy / length) * per
	else:
		p.vx = 0.0
		p.vy = 0.0


func _direction_toward(px: float, py: float, tx: float, ty: float) -> int:
	var flags := 0
	var dx := tx - px
	var dy := ty - py
	if absf(dx) > 2.0:
		flags |= C.INPUT_LEFT if dx < 0.0 else C.INPUT_RIGHT
	if absf(dy) > 2.0:
		flags |= C.INPUT_UP if dy < 0.0 else C.INPUT_DOWN
	return flags


func _zone_edge(zone: Dictionary, px: float, py: float) -> Vector2:
	var r := float(zone.radius)
	var zx := float(zone.x)
	var zy := float(zone.y)
	var clamp_x := clampf(px, zx - r, zx + r)
	var clamp_y := clampf(py, zy - r, zy + r)
	var options := [
		Vector2(zx - r, clamp_y), Vector2(zx + r, clamp_y),
		Vector2(clamp_x, zy - r), Vector2(clamp_x, zy + r),
	]
	var best: Vector2 = options[0]
	var best_d := _dist(px, py, best.x, best.y)
	for i in range(1, options.size()):
		var d := _dist(px, py, options[i].x, options[i].y)
		if d < best_d:
			best_d = d
			best = options[i]
	return best


func _set_cpu_target(pid: String, target: Dictionary) -> void:
	var old: Dictionary = cpu_targets.get(pid, {})
	if not old.is_empty() and str(old.get("breeder_claim_id", "")) != "" and str(old.get("breeder_claim_id", "")) != str(target.get("breeder_claim_id", "")):
		breeder_claimed_by.erase(old.breeder_claim_id)
	cpu_targets[pid] = target


func tick_world() -> void:
	if not match_started:
		return
	tick += 1
	if is_match_over():
		return
	# After a solo PetMall clear, the chapter flow owns the tick.
	# Round 1 still uses the block below, including camps, mills, and the boss.
	if solo_flow.captures_tick():
		solo_flow.tick(self)
		return
	if not match_ended_early and tick - match_start_tick >= C.MAX_MATCH_TICKS:
		_end_match_on_time_limit()
		return
	# Boss update runs, then the rest of the tick still runs. See file header.
	if bool(boss.get("active", false)):
		_update_boss_mode()
	if match_mode == "teams":
		_form_team_alliances()
	_tick_scarcity()
	_tick_wild_strays()
	_rebuild_grid()
	_push_away_from_breeders()
	_tick_adoption_events()
	_tick_regular_spawns()
	_tick_breeder_waves()
	_tick_camp_growth()
	_tick_mills()
	_tick_mill_contact()
	_tick_shelter_vs_mill()
	_tick_milestones()
	_tick_movement()
	_cpu_try_shelter_build()
	_tick_stray_end_checks()
	_tick_gravity_and_shelter_collect()
	_tick_van_delivery()
	_tick_cpu_breeders()
	_tick_pickups()
	_tick_breeder_timers()
	_tick_van_rescue()
	_tick_adoptions()
	_sync_carried_pets()
	if tick % 1500 == 0:
		for cid in cpu_breeder_cooldown.keys():
			if tick >= int(cpu_breeder_cooldown[cid]):
				cpu_breeder_cooldown.erase(cid)
		for pid in retreat_cooldown_until.keys():
			if tick >= int(retreat_cooldown_until[pid]):
				retreat_cooldown_until.erase(pid)


func _tick_scarcity() -> void:
	var since_start := tick - match_start_tick
	var since_adopt := tick - last_global_adoption_tick
	if since_start < C.INITIAL_SPAWN_PERIOD_TICKS and last_global_adoption_tick > 0 and since_adopt > C.SCARCITY_TRIGGER_TICKS:
		var new_level := mini(3, int(floor(float(since_adopt) / float(C.SCARCITY_TRIGGER_TICKS))))
		if new_level > scarcity_level:
			scarcity_level = new_level
			_log("Scarcity level %d activated at tick %d" % [scarcity_level, tick])
			if scarcity_level >= 2:
				for _i in scarcity_level * 5:
					var pos := _random_pos_outside_zone(C.ADOPTION_ZONE_RADIUS * 0.5)
					if pos.x >= 0.0:
						_spawn_pet_at(pos.x, pos.y)


func _tick_wild_strays() -> void:
	for pet_id in wild_stray_ids.keys():
		var pet: Dictionary = pets.get(pet_id, {})
		if pet.is_empty() or str(pet.inside_shelter_id) != "":
			wild_stray_ids.erase(pet_id)
			wild_next_decision.erase(pet_id)
			continue
		var is_bird := int(pet.pet_type) == C.PET_BIRD
		var next_decision := int(wild_next_decision.get(pet_id, 0))
		if tick >= next_decision:
			if is_bird:
				var moving := float(pet.vx) != 0.0 or float(pet.vy) != 0.0
				var heading := atan2(float(pet.vy), float(pet.vx)) if moving else randf() * TAU
				var angle := heading + (randf() - 0.5) * 0.9
				pet.vx = cos(angle) * C.BREEDER_STRAY_SPEED
				pet.vy = sin(angle) * C.BREEDER_STRAY_SPEED
				next_decision = tick + 40 + randi() % 40
			elif randf() < 0.4:
				pet.vx = 0.0
				pet.vy = 0.0
				next_decision = tick + 8 + randi() % 20
			else:
				var angle := randf() * TAU
				var speed := C.BREEDER_STRAY_SPEED * (1.1 + randf() * 0.5)
				pet.vx = cos(angle) * speed
				pet.vy = sin(angle) * speed
				next_decision = tick + 6 + randi() % 16
			wild_next_decision[pet_id] = next_decision
		pet.x = clampf(float(pet.x) + float(pet.vx), 50.0, C.MAP_WIDTH - 50.0)
		pet.y = clampf(float(pet.y) + float(pet.vy), 50.0, C.MAP_HEIGHT - 50.0)
		if float(pet.x) <= 50.0 or float(pet.x) >= C.MAP_WIDTH - 50.0:
			pet.vx = -float(pet.vx)
			wild_next_decision[pet_id] = mini(next_decision, tick + 4)
		if float(pet.y) <= 50.0 or float(pet.y) >= C.MAP_HEIGHT - 50.0:
			pet.vy = -float(pet.vy)
			wild_next_decision[pet_id] = mini(int(wild_next_decision[pet_id]), tick + 4)


func _rebuild_grid() -> void:
	pet_grid.clear()
	for pet in pets.values():
		if str(pet.inside_shelter_id) == "":
			pet_grid.insert(pet)


func _push_away_from_breeders() -> void:
	var r := C.BREEDER_NO_STRAY_RADIUS
	for pickup in pickups.values():
		if int(pickup.type) != C.PICKUP_BREEDER:
			continue
		grid_buf.clear()
		pet_grid.query_radius(pickup.x, pickup.y, r, grid_buf)
		for pet in grid_buf:
			var d := _dist(pet.x, pet.y, pickup.x, pickup.y)
			if d > 0.0:
				pet.x = float(pickup.x) + (float(pet.x) - float(pickup.x)) / d * r
				pet.y = float(pickup.y) + (float(pet.y) - float(pickup.y)) / d * r
	for shelter in breeder_shelters.values():
		grid_buf.clear()
		pet_grid.query_radius(shelter.x, shelter.y, r, grid_buf)
		for pet in grid_buf:
			var d := _dist(pet.x, pet.y, shelter.x, shelter.y)
			if d > 0.0:
				pet.x = float(shelter.x) + (float(pet.x) - float(shelter.x)) / d * r
				pet.y = float(shelter.y) + (float(pet.y) - float(shelter.y)) / d * r


func _tick_adoption_events() -> void:
	if tick >= next_adoption_event_tick and adoption_events.size() < 2:
		_spawn_adoption_event()
		next_adoption_event_tick = tick + 1500 + randi() % (3750 - 1500)
	var expired: Array[String] = []
	for eid in adoption_events.keys():
		var ev: Dictionary = adoption_events[eid]
		if tick >= int(ev.start_tick) + int(ev.duration_ticks) or int(ev.total_rescued) >= int(ev.total_needed):
			_resolve_adoption_event(ev)
			expired.append(str(eid))
	for eid in expired:
		adoption_events.erase(eid)


func _spawn_adoption_event() -> void:
	var types: Array[String] = ["school_fair", "farmers_market", "petco_weekend", "stadium_night"]
	var etype: String = types[randi() % types.size()]
	var radius := 150.0 + float(randi() % (350 - 150))
	var x := 0.0
	var y := 0.0
	for _attempt in 25:
		x = 200.0 + randf() * (C.MAP_WIDTH - 400.0)
		y = 200.0 + randf() * (C.MAP_HEIGHT - 400.0)
		if _valid_event_pos(x, y, radius):
			break
	var total_needed := 70 + randi() % (300 - 70 + 1)
	var duration := 1500 + randi() % (3750 - 1500)
	event_id_seq += 1
	var eid := "event-%d" % event_id_seq
	adoption_events[eid] = {
		"id": eid, "type": etype, "x": x, "y": y, "radius": radius,
		"total_needed": total_needed, "total_rescued": 0,
		"contributions": {}, "start_tick": tick, "duration_ticks": duration,
		"rewards": {"top1": 100, "top2": 50, "top3": 25, "participation": 10},
	}
	announcements.append("Adoption event: rescue %d pets!" % total_needed)


func _valid_event_pos(x: float, y: float, radius: float) -> bool:
	for s in breeder_shelters.values():
		if _dist_sq(x, y, s.x, s.y) < C.MIN_MILL_EVENT_DISTANCE * C.MIN_MILL_EVENT_DISTANCE:
			return false
	for ev in adoption_events.values():
		var min_d := radius + float(ev.radius) + 100.0
		if _dist_sq(x, y, ev.x, ev.y) < min_d * min_d:
			return false
	for zone in adoption_zones:
		if absf(x - float(zone.x)) <= float(zone.radius) + radius and absf(y - float(zone.y)) <= float(zone.radius) + radius:
			return false
	return true


func _resolve_adoption_event(ev: Dictionary) -> void:
	var totals: Array = []
	var contrib: Dictionary = ev.contributions
	for pid in contrib.keys():
		var total := 0
		for count in (contrib[pid] as Dictionary).values():
			total += int(count)
		if total > 0:
			totals.append({"id": str(pid), "total": total})
	totals.sort_custom(func(a, b): return int(a.total) > int(b.total))
	var rewards: Dictionary = ev.rewards
	for i in totals.size():
		var pid: String = totals[i].id
		var bonus := int(rewards.participation)
		if i == 0:
			bonus = int(rewards.top1)
		elif i == 1:
			bonus = int(rewards.top2)
		elif i == 2:
			bonus = int(rewards.top3)
		if players.has(pid):
			add_player_money(pid, bonus)


func _record_event(pid: String, pet_type: int, x: float, y: float) -> void:
	for ev in adoption_events.values():
		if _dist(float(ev.x), float(ev.y), x, y) <= float(ev.radius):
			if not (ev.contributions as Dictionary).has(pid):
				ev.contributions[pid] = {}
			var bag: Dictionary = ev.contributions[pid]
			bag[pet_type] = int(bag.get(pet_type, 0)) + 1
			ev.total_rescued = int(ev.total_rescued) + 1


func _tick_regular_spawns() -> void:
	if (tick - match_start_tick) < C.INITIAL_SPAWN_PERIOD_TICKS and tick >= spawn_pet_at:
		spawn_pet_at = tick + C.STRAY_SPAWN_TICKS
		for _i in C.STRAY_SPAWN_COUNT:
			var pos := _random_pos_outside_zone(C.ADOPTION_ZONE_RADIUS * 0.5)
			if pos.x >= 0.0:
				_spawn_pet_at(pos.x, pos.y)
	if tick >= spawn_pickup_at:
		spawn_pickup_at = tick + C.PICKUP_SPAWN_TICKS
		var pos := _random_pos_outside_zone(C.ADOPTION_ZONE_RADIUS * 0.5)
		if pos.x >= 0.0:
			pickup_id_seq += 1
			var uid := "pickup-%d" % pickup_id_seq
			var roll := randf()
			var ptype := C.PICKUP_GROWTH
			if roll >= 0.95:
				ptype = C.PICKUP_SHELTER_PORT
			elif roll >= 0.85:
				ptype = C.PICKUP_PORT
			elif roll >= 0.6:
				ptype = C.PICKUP_SPEED
			pickups[uid] = {"id": uid, "x": pos.x, "y": pos.y, "type": ptype}


func _tick_breeder_waves() -> void:
	var ticks_since := tick - match_start_tick
	var since_wave := tick - last_breeder_wave_tick
	var stray_n := _outdoor_count()
	var cleared := breeder_shelters.is_empty() and breeder_camps.is_empty()
	var victory := not shelters.is_empty() and stray_n == 0 and cleared
	var first_delay := int(round(float(C.BREEDER_FIRST_WAVE_DELAY_TICKS) * float(diff.first_wave_delay_mult)))
	var is_first := last_breeder_wave_tick == 0 and ticks_since >= first_delay
	var is_next := last_breeder_wave_tick > 0 and breeder_wave_spawned and next_breeder_wave_interval > 0 and since_wave >= next_breeder_wave_interval
	if (is_first or is_next) and not victory:
		if is_first:
			breeder_wave_count = 1
		else:
			breeder_wave_count += 1
			if (breeder_wave_count - 1) % int(diff.level_advance_every_waves) == 0:
				breeder_current_level = mini(breeder_current_level + 1, C.MAX_BREEDER_LEVEL)
				breeder_spawn_count = 0
		var level := breeder_current_level
		last_breeder_wave_tick = tick
		breeder_wave_spawned = false
		var wave_min := float(C.BREEDER_WAVE_MIN_TICKS) * float(diff.wave_interval_mult)
		var wave_max := float(C.BREEDER_WAVE_MAX_TICKS) * float(diff.wave_interval_mult)
		next_breeder_wave_interval = int(round(wave_min + randf() * (wave_max - wave_min)))
		var camps: Array = diff.camps_per_wave
		var count := int(camps[0]) + randi() % (int(camps[1]) - int(camps[0]) + 1)
		var spawned := 0
		for _i in count:
			var pos := _random_pos_outside_zone(C.ADOPTION_ZONE_RADIUS * 0.5)
			if pos.x < 0.0:
				continue
			pickup_id_seq += 1
			var uid := "pickup-%d" % pickup_id_seq
			pickups[uid] = {"id": uid, "x": pos.x, "y": pos.y, "type": C.PICKUP_BREEDER, "level": level}
			breeder_camps[uid] = {"x": pos.x, "y": pos.y, "spawn_tick": tick, "level": level}
			breeder_spawn_count += 1
			spawned += 1
		breeder_wave_spawned = true
		announcements.append("Level %d breeders have arrived! (%d camps)" % [level, spawned])
		_log("Breeder wave %d spawned: %d camps" % [level, spawned])


func _valid_mill_pos(x: float, y: float, exclude: Dictionary = {}) -> bool:
	for id in breeder_shelters.keys():
		if exclude.has(id):
			continue
		var s: Dictionary = breeder_shelters[id]
		if _dist_sq(x, y, s.x, s.y) < C.MIN_MILL_MILL_DISTANCE * C.MIN_MILL_MILL_DISTANCE:
			return false
	for ev in adoption_events.values():
		if _dist_sq(x, y, ev.x, ev.y) < C.MIN_MILL_EVENT_DISTANCE * C.MIN_MILL_EVENT_DISTANCE:
			return false
	for zone in adoption_zones:
		if absf(x - float(zone.x)) <= float(zone.radius) + 100.0 and absf(y - float(zone.y)) <= float(zone.radius) + 100.0:
			return false
	return true


func _find_mill_pos(cx: float, cy: float, exclude: Dictionary = {}) -> Vector2:
	if _valid_mill_pos(cx, cy, exclude):
		return Vector2(cx, cy)
	for _i in 16:
		var rx := 200.0 + randf() * (C.MAP_WIDTH - 400.0)
		var ry := 200.0 + randf() * (C.MAP_HEIGHT - 400.0)
		if _valid_mill_pos(rx, ry, exclude):
			return Vector2(rx, ry)
	return Vector2(cx, cy)


func _merge_closest_shelters() -> bool:
	var candidates: Array[String] = []
	for id in breeder_shelters.keys():
		if not mill_in_combat.has(id):
			candidates.append(str(id))
	if candidates.size() < 2:
		return false
	var best_d := INF
	var best_a := ""
	var best_b := ""
	for i in candidates.size():
		var a: Dictionary = breeder_shelters[candidates[i]]
		for j in range(i + 1, candidates.size()):
			var b: Dictionary = breeder_shelters[candidates[j]]
			var d2 := _dist_sq(a.x, a.y, b.x, b.y)
			if d2 < best_d:
				best_d = d2
				best_a = candidates[i]
				best_b = candidates[j]
	if best_a == "" or best_b == "":
		return false
	var a: Dictionary = breeder_shelters[best_a]
	var b: Dictionary = breeder_shelters[best_b]
	var pos := _find_mill_pos((float(a.x) + float(b.x)) / 2.0, (float(a.y) + float(b.y)) / 2.0, {best_a: true, best_b: true})
	breeder_shelter_seq += 1
	var merged_id := "breeder-shelter-%d" % breeder_shelter_seq
	breeder_shelters[merged_id] = {
		"x": pos.x, "y": pos.y,
		"level": maxi(int(a.level), int(b.level)),
		"last_spawn_tick": mini(int(a.last_spawn_tick), int(b.last_spawn_tick)),
		"size": maxf(float(a.size), float(b.size)),
		"mill_count": int(a.get("mill_count", 1)) + int(b.get("mill_count", 1)),
	}
	breeder_shelters.erase(best_a)
	breeder_shelters.erase(best_b)
	mill_in_combat.erase(best_a)
	mill_in_combat.erase(best_b)
	for pid in active_mill_by_player.keys():
		if str(active_mill_by_player[pid]) == best_a or str(active_mill_by_player[pid]) == best_b:
			active_mill_by_player[pid] = merged_id
	for pid in pending_minigames.keys():
		var data: Dictionary = pending_minigames[pid]
		if str(data.get("breeder_shelter_id", "")) == best_a or str(data.get("breeder_shelter_id", "")) == best_b:
			data.breeder_shelter_id = merged_id
	announcements.append("Breeder mills have merged into a Pet Mall!")
	return true


func _tick_camp_growth() -> void:
	var growth_threshold := int(round(float(C.BREEDER_GROWTH_TICKS) * float(diff.growth_ticks_mult)))
	for uid in breeder_camps.keys():
		if not pickups.has(uid):
			breeder_camps.erase(uid)
			continue
		var camp: Dictionary = breeder_camps[uid]
		if tick - int(camp.spawn_tick) < growth_threshold:
			continue
		var new_level := int(camp.level) + 1
		if new_level >= C.BREEDER_SHELTER_LEVEL:
			pickups.erase(uid)
			breeder_camps.erase(uid)
			if breeder_shelters.size() >= C.MAX_BREEDER_SHELTERS:
				_merge_closest_shelters()
			var pos := _find_mill_pos(float(camp.x), float(camp.y))
			breeder_shelter_seq += 1
			var sid := "breeder-shelter-%d" % breeder_shelter_seq
			breeder_shelters[sid] = {
				"x": pos.x, "y": pos.y, "level": new_level, "last_spawn_tick": tick,
				"size": 50.0 + float(new_level - C.BREEDER_SHELTER_LEVEL) * 20.0,
				"mill_count": 1,
			}
			announcements.append("BREEDER MILL FORMED! They're now breeding more strays!")
			_log("Breeder mill formed at (%d, %d) level %d" % [int(pos.x), int(pos.y), new_level])
		else:
			var placed := false
			var nx := 0.0
			var ny := 0.0
			for _attempt in 8:
				var angle := randf() * TAU
				nx = clampf(float(camp.x) + cos(angle) * C.BREEDER_GROWTH_RADIUS, 50.0, C.MAP_WIDTH - 50.0)
				ny = clampf(float(camp.y) + sin(angle) * C.BREEDER_GROWTH_RADIUS, 50.0, C.MAP_HEIGHT - 50.0)
				var blocked := false
				for shelter in shelters.values():
					var pr := minf(C.shelter_visual_radius(float(shelter.size)), 400.0) + 50.0
					if _dist_sq(nx, ny, shelter.x, shelter.y) < pr * pr:
						blocked = true
						break
				if not blocked:
					for bs in breeder_shelters.values():
						var min_d := C.MIN_MILL_MILL_DISTANCE * 0.5
						if _dist_sq(nx, ny, bs.x, bs.y) < min_d * min_d:
							blocked = true
							break
				if not blocked:
					for ev in adoption_events.values():
						var min_d := float(ev.radius) + 50.0
						if _dist_sq(nx, ny, ev.x, ev.y) < min_d * min_d:
							blocked = true
							break
				if not blocked:
					placed = true
					break
			if placed:
				pickup_id_seq += 1
				var new_uid := "pickup-%d" % pickup_id_seq
				pickups[new_uid] = {"id": new_uid, "x": nx, "y": ny, "type": C.PICKUP_BREEDER, "level": new_level}
				breeder_spawn_count += 1
				breeder_camps[new_uid] = {"x": nx, "y": ny, "spawn_tick": tick, "level": new_level}
				announcements.append("Level %d breeders are expanding!" % new_level)
			camp.spawn_tick = tick
			camp.level = new_level
			if pickups.has(uid):
				pickups[uid].level = new_level


func _tick_mills() -> void:
	for sid in breeder_shelters.keys():
		var shelter: Dictionary = breeder_shelters[sid]
		if int(shelter.level) < C.MAX_BREEDER_LEVEL:
			var interval := maxi(1, int(round(float(C.BREEDER_GROWTH_TICKS) * 2.0 * float(diff.growth_ticks_mult))))
			if tick % interval == 0:
				shelter.level = int(shelter.level) + 1
				shelter.size = float(shelter.size) + 20.0
		var spawn_interval := C.BREEDER_SHELTER_SPAWN_INTERVAL * 2
		if tick - int(shelter.last_spawn_tick) < spawn_interval:
			continue
		shelter.last_spawn_tick = tick
		var base_strays := 1 + (1 if int(shelter.level) >= 6 else 0)
		var num_strays := base_strays * int(shelter.get("mill_count", 1))
		for _i in num_strays:
			var placed := false
			var sx := 0.0
			var sy := 0.0
			for _attempt in 5:
				var angle := randf() * TAU
				var d := C.BREEDER_STRAY_MIN_SPAWN_DIST + randf() * 300.0
				sx = clampf(float(shelter.x) + cos(angle) * d, 50.0, C.MAP_WIDTH - 50.0)
				sy = clampf(float(shelter.y) + sin(angle) * d, 50.0, C.MAP_HEIGHT - 50.0)
				grid_buf.clear()
				pet_grid.query_radius(sx, sy, C.PET_RADIUS, grid_buf)
				if grid_buf.is_empty():
					placed = true
					break
			if not placed:
				continue
			var away := atan2(sy - float(shelter.y), sx - float(shelter.x))
			var pid := _spawn_pet_at(sx, sy, cos(away) * C.BREEDER_STRAY_SPEED, sin(away) * C.BREEDER_STRAY_SPEED)
			if wild_stray_ids.size() < C.WILD_STRAY_WANDER_CAP:
				wild_stray_ids[pid] = true
			else:
				pets[pid].vx = 0.0
				pets[pid].vy = 0.0


func _estimated_breeder_cost(level: int, pet_count: int) -> int:
	var ingredient_count := 1
	var avg_cost := 11
	if level >= 10:
		ingredient_count = 4
		avg_cost = 16
	elif level >= 6:
		ingredient_count = 3
		avg_cost = 13
	elif level >= 3:
		ingredient_count = 2
		avg_cost = 12
	return pet_count * ingredient_count * avg_cost


func _min_rt_for_level(level: int) -> int:
	if level >= 10:
		return 260
	if level >= 6:
		return 160
	if level >= 3:
		return 110
	return 55


func _tick_mill_contact() -> void:
	for sid in breeder_shelters.keys():
		if mill_in_combat.has(sid):
			continue
		var mill: Dictionary = breeder_shelters[sid]
		var bsr := 40.0 + float(mill.size) * 0.5
		var base_pets := 4 + int(floor(float(mill.level) / 2.0))
		var pet_count := mini(base_pets + (int(mill.get("mill_count", 1)) - 1) * 3, 12)
		for p in players.values():
			if eliminated_ids.has(p.id):
				continue
			if pending_minigames.has(p.id) or cpu_at_breeder.has(p.id) or pending_cpu_breeder.has(p.id):
				continue
			if not _has_shelter(str(p.id)):
				continue
			if tick < int(retreat_cooldown_until.get(p.id, 0)):
				continue
			var combat_r := C.VAN_FIXED_RADIUS + bsr
			if _dist_sq(p.x, p.y, mill.x, mill.y) > combat_r * combat_r:
				continue
			if str(p.id).begins_with("cpu-"):
				if not _cpu_hunts():
					continue
				var cost := _estimated_breeder_cost(int(mill.level), pet_count)
				var cpu_rt := get_player_money(str(p.id))
				if cpu_rt < cost:
					cpu_breeder_cooldown[p.id] = tick + C.TICK_RATE * 30
					var stuck: Dictionary = cpu_targets.get(p.id, {})
					if str(stuck.get("mill_shelter_id", "")) == str(sid):
						cpu_targets.erase(p.id)
					continue
				mill_in_combat[sid] = true
				active_mill_by_player[p.id] = sid
				player_money[p.id] = cpu_rt - cost
				complete_breeder_minigame(str(p.id), pet_count, pet_count, int(mill.level))
				var finished: Dictionary = cpu_targets.get(p.id, {})
				if str(finished.get("mill_shelter_id", "")) == str(sid):
					cpu_targets.erase(p.id)
				break
			mill_in_combat[sid] = true
			active_mill_by_player[p.id] = sid
			pending_minigames[p.id] = {
				"pet_count": pet_count, "start_tick": tick, "level": int(mill.level),
				"is_mill": true, "breeder_shelter_id": sid, "start_sent": false,
				"mill_count": int(mill.get("mill_count", 1)),
				"pets": _roll_breeder_pets(pet_count),
				"ingredients": [],
				"armed": false,
				"timer_start": 0,
			}
			_log("Player %s started mill mini-game vs %s" % [p.display_name, sid])
			break


func _aabb(ax: float, ay: float, ah: float, bx: float, by: float, bh: float) -> bool:
	return absf(ax - bx) <= ah + bh and absf(ay - by) <= ah + bh


func _tick_shelter_vs_mill() -> void:
	var destroyed: Array[String] = []
	for bid in breeder_shelters.keys():
		if mill_in_combat.has(bid):
			continue
		var mill: Dictionary = breeder_shelters[bid]
		var bsr := 40.0 + float(mill.size) * 0.5
		for shelter in shelters.values():
			var psr := minf(C.shelter_visual_radius(float(shelter.size)), 400.0)
			if not _aabb(mill.x, mill.y, bsr, shelter.x, shelter.y, psr):
				continue
			var pet_loss := 0
			if int(mill.level) >= 10:
				pet_loss = 3 * int(mill.level)
			elif int(mill.level) >= 3:
				pet_loss = int(mill.level)
			var inside: Array = shelter.pets_inside
			while pet_loss > 0 and inside.size() > 0:
				var pet_id: String = str(inside.pop_back())
				pets.erase(pet_id)
				pet_loss -= 1
			destroyed.append(str(bid))
			var owner: Dictionary = players.get(shelter.owner_id, {})
			var struct_name := "pet mall" if int(mill.get("mill_count", 1)) > 1 else "breeder mill"
			announcements.append("%s destroyed a Level %d %s!" % [str(owner.get("display_name", "A shelter")), int(mill.level), struct_name])
			break
	for id in destroyed:
		breeder_shelters.erase(id)


func _tick_milestones() -> void:
	for milestone in C.EVENT_MILESTONES:
		if total_match_adoptions >= milestone and not triggered_events.has(milestone):
			triggered_events[milestone] = true
			_log("Event triggered at %d total adoptions" % milestone)
			if milestone == 50:
				for _i in 10:
					var pos := _random_pos_outside_zone(C.ADOPTION_ZONE_RADIUS * 0.5)
					if pos.x >= 0.0:
						pickup_id_seq += 1
						var uid := "pickup-%d" % pickup_id_seq
						pickups[uid] = {"id": uid, "x": pos.x, "y": pos.y, "type": C.PICKUP_GROWTH}
			elif milestone == 100:
				for _i in 8:
					var pos := _random_pos_outside_zone(C.ADOPTION_ZONE_RADIUS * 0.5)
					if pos.x >= 0.0:
						_spawn_pet_at(pos.x, pos.y)
			elif milestone == 200:
				for _i in 20:
					var pos := _random_pos_outside_zone(C.ADOPTION_ZONE_RADIUS * 0.5)
					if pos.x >= 0.0:
						_spawn_pet_at(pos.x, pos.y)
			elif milestone == 300:
				for _i in 15:
					var pos := _random_pos_outside_zone(C.ADOPTION_ZONE_RADIUS * 0.5)
					if pos.x >= 0.0:
						_spawn_pet_at(pos.x, pos.y)
				for _i in 8:
					var pos := _random_pos_outside_zone(C.ADOPTION_ZONE_RADIUS * 0.5)
					if pos.x >= 0.0:
						pickup_id_seq += 1
						var uid := "pickup-%d" % pickup_id_seq
						var ptype := C.PICKUP_GROWTH if randf() < 0.5 else C.PICKUP_SPEED
						pickups[uid] = {"id": uid, "x": pos.x, "y": pos.y, "type": ptype}


func _tick_movement() -> void:
	for p in players.values():
		if eliminated_ids.has(p.id):
			p.vx = 0.0
			p.vy = 0.0
			continue
		var flags := int(p.last_input_flags)
		if disconnected_ids.has(p.id):
			flags = 0
		elif str(p.id).begins_with("cpu-"):
			flags = 0 if solo_flow.captures_tick() else preload("res://server/bot_brain.gd").decide(self, p)
		var in_breeder := _player_in_breeder(str(p.id))
		var grounded := grounded_ids.has(p.id)
		if grounded or in_breeder:
			p.vx = 0.0
			p.vy = 0.0
		if not grounded and not in_breeder:
			_apply_input(p, flags)
		var radius := C.VAN_FIXED_RADIUS
		p.x = clampf(float(p.x) + float(p.vx), radius, C.MAP_WIDTH - radius)
		p.y = clampf(float(p.y) + float(p.vy), radius, C.MAP_HEIGHT - radius)


func _tick_stray_end_checks() -> void:
	var stray_n := _outdoor_count()
	outdoor_stray_count = stray_n
	if not match_ended_early:
		for warn in C.STRAY_WARNINGS:
			if stray_n >= warn and not triggered_events.has("warn-%d" % warn):
				triggered_events["warn-%d" % warn] = true
				if warn == 400:
					announcements.append("Warning: 400 strays on the map! Rescue more pets!")
				elif warn == 1000:
					announcements.append("Danger: 1,000 strays! The situation is getting critical!")
				else:
					announcements.append("URGENT: 1,700 strays! Hurry and rescue more - game over at 2,000!")
	if not match_ended_early and stray_n > C.STRAY_LOSS_COUNT:
		match_ended_early = true
		match_end_at = tick
		winner_id = ""
		stray_loss = true
		_log("Match end: too many strays (%d)" % stray_n)
		return
	if not match_ended_early and not boss_mode_played and not shelters.is_empty() and not bool(boss.get("active", false)):
		if stray_n == 0 and breeder_shelters.is_empty() and breeder_camps.is_empty():
			_enter_boss_mode()
			_log("Boss Mode triggered in %s match at tick %d" % [match_mode, tick])


func _tick_gravity_and_shelter_collect() -> void:
	for shelter in shelters.values():
		if not bool(shelter.has_gravity):
			continue
		var sr := C.shelter_visual_radius(float(shelter.size))
		var gravity_r := minf(sr + 550.0, 900.0)
		grid_buf.clear()
		pet_grid.query_radius(shelter.x, shelter.y, gravity_r, grid_buf)
		for pet in grid_buf:
			var d := _dist(shelter.x, shelter.y, pet.x, pet.y)
			if d < 1.0:
				continue
			pet.x = float(pet.x) + (float(shelter.x) - float(pet.x)) / d * 3.0
			pet.y = float(pet.y) + (float(shelter.y) - float(pet.y)) / d * 3.0
	for shelter in shelters.values():
		if not bool(shelter.has_adoption_center):
			continue
		var owner: Dictionary = players.get(shelter.owner_id, {})
		var max_pets := C.shelter_max_pets(float(owner.size)) if not owner.is_empty() else 25
		var inside: Array = shelter.pets_inside
		if inside.size() >= max_pets:
			continue
		var sr := C.shelter_visual_radius(float(shelter.size))
		var collect_r := minf(sr + 30.0, 350.0)
		grid_buf.clear()
		pet_grid.query_radius(shelter.x, shelter.y, collect_r, grid_buf)
		for pet in grid_buf:
			if str(pet.inside_shelter_id) != "":
				continue
			if inside.size() >= max_pets:
				break
			var money := get_player_money(str(shelter.owner_id))
			if money < C.SHELTER_PET_UPKEEP:
				continue
			pet.inside_shelter_id = shelter.id
			inside.append(pet.id)
			player_money[shelter.owner_id] = money - C.SHELTER_PET_UPKEEP


func _tick_van_delivery() -> void:
	for p in players.values():
		if eliminated_ids.has(p.id):
			continue
		var carried: Array = p.pets_inside
		if carried.is_empty():
			continue
		for shelter in shelters.values():
			var is_own := str(shelter.owner_id) == str(p.id)
			var is_ally := _is_ally(str(p.id), str(shelter.owner_id))
			if not is_own and not is_ally:
				continue
			var delivery := minf(C.shelter_visual_radius(float(shelter.size)), 300.0)
			if _dist_sq(p.x, p.y, shelter.x, shelter.y) > delivery * delivery:
				continue
			var owner: Dictionary = players.get(shelter.owner_id, {})
			var max_pets := C.shelter_max_pets(float(owner.size)) if not owner.is_empty() else 25
			var inside: Array = shelter.pets_inside
			while carried.size() > 0 and inside.size() < max_pets:
				var deliver_money := get_player_money(str(p.id))
				var owner_money := get_player_money(str(shelter.owner_id))
				if is_own:
					if owner_money < C.SHELTER_PET_UPKEEP:
						break
					player_money[shelter.owner_id] = owner_money - C.SHELTER_PET_UPKEEP
				else:
					if deliver_money < 1 or owner_money < 1:
						break
					player_money[p.id] = deliver_money - 1
					player_money[shelter.owner_id] = owner_money - 1
				var pet_id: String = str(carried.pop_back())
				inside.append(pet_id)
				if pets.has(pet_id):
					pets[pet_id].inside_shelter_id = shelter.id
			break


func _tick_cpu_breeders() -> void:
	for pid in pending_cpu_breeder.keys():
		var data: Dictionary = pending_cpu_breeder[pid]
		if tick < int(data.complete_at):
			continue
		pending_cpu_breeder.erase(pid)
		var cost := _estimated_breeder_cost(int(data.level), int(data.pet_count))
		var current := get_player_money(str(pid))
		var rescued := int(data.pet_count) if current >= cost else 0
		if rescued > 0:
			player_money[pid] = current - cost
		complete_breeder_minigame(str(pid), rescued, int(data.pet_count), int(data.level))
	for pid in cpu_at_breeder.keys():
		var data: Dictionary = cpu_at_breeder[pid]
		var pickup: Dictionary = pickups.get(data.breeder_uid, {})
		var player: Dictionary = players.get(pid, {})
		if pickup.is_empty() or player.is_empty() or int(pickup.get("type", -1)) != C.PICKUP_BREEDER:
			cpu_at_breeder.erase(pid)
			breeder_claimed_by.erase(data.breeder_uid)
			continue
		var reach := C.VAN_FIXED_RADIUS + C.GROWTH_ORB_RADIUS
		if _dist_sq(player.x, player.y, pickup.x, pickup.y) > reach * reach:
			cpu_at_breeder.erase(pid)
			breeder_claimed_by.erase(data.breeder_uid)
			continue
		var best_tier := _highest_ally_tier(str(pid))
		var min_stay := 1 if best_tier >= 3 else (5 + int(data.level))
		if tick - int(data.arrival_tick) < min_stay * C.TICK_RATE:
			continue
		var camp: Dictionary = breeder_camps.get(data.breeder_uid, {})
		var level := int(camp.get("level", data.level))
		var pet_count := mini(2 + randi() % 2 + int(floor(float(level - 1) / 3.0)), 10)
		var cost := _estimated_breeder_cost(level, pet_count)
		var current := get_player_money(str(pid))
		if current < cost:
			cpu_at_breeder.erase(pid)
			breeder_claimed_by.erase(data.breeder_uid)
			cpu_breeder_cooldown[pid] = tick + C.TICK_RATE * 30
			cpu_targets.erase(pid)
			_log("CPU %s can't afford level %d breeder (need %d RT, have %d) - cooldown 30s" % [player.display_name, level, cost, current])
			continue
		pickups.erase(data.breeder_uid)
		breeder_camps.erase(data.breeder_uid)
		breeder_claimed_by.erase(data.breeder_uid)
		cpu_at_breeder.erase(pid)
		if best_tier >= 3:
			var result := complete_breeder_minigame(str(pid), pet_count, pet_count, level)
			var guaranteed := cost + int(floor(float(cost) * 0.2))
			var extra := maxi(0, guaranteed - int(result.token_bonus))
			if extra > 0:
				add_player_money(str(pid), extra)
			_log("CPU %s instant-rescued level %d breeder (tier %d shelter), %d pets" % [player.display_name, level, best_tier, pet_count])
			continue
		pending_cpu_breeder[pid] = {"level": level, "pet_count": pet_count, "complete_at": tick + C.TICK_RATE}
		_log("CPU %s started level %d breeder (resolves in 1s)" % [player.display_name, level])


func _tick_pickups() -> void:
	for p in players.values():
		if eliminated_ids.has(p.id):
			continue
		if solo_flow.captures_tick() and _is_cpu(str(p.id)):
			continue
		var radius := C.VAN_FIXED_RADIUS
		for uid in pickups.keys():
			if not pickups.has(uid):
				continue
			var u: Dictionary = pickups[uid]
			var reach := radius + C.GROWTH_ORB_RADIUS
			if _dist_sq(p.x, p.y, u.x, u.y) > reach * reach:
				continue
			if int(u.type) == C.PICKUP_BREEDER:
				if cpu_ids.has(str(p.id)):
					if cpu_at_breeder.has(p.id) or pending_cpu_breeder.has(p.id):
						continue
					var claim := str(breeder_claimed_by.get(uid, ""))
					if claim != "" and claim != str(p.id):
						continue
					if tick < int(cpu_breeder_cooldown.get(p.id, 0)):
						continue
					var camp: Dictionary = breeder_camps.get(uid, {})
					var level := int(camp.get("level", 1))
					if get_player_money(str(p.id)) < _min_rt_for_level(level):
						continue
					if not _has_shelter(str(p.id)):
						continue
					var taken := false
					for game in pending_minigames.values():
						if str(game.get("breeder_uid", "")) == str(uid):
							taken = true
							break
					if taken:
						continue
					breeder_claimed_by[uid] = p.id
					cpu_at_breeder[p.id] = {"breeder_uid": uid, "level": level, "arrival_tick": tick}
					continue
				if pending_minigames.has(p.id) or not _has_shelter(str(p.id)):
					continue
				if tick < int(retreat_cooldown_until.get(p.id, 0)):
					continue
				var existing := str(breeder_claimed_by.get(uid, ""))
				if existing != "" and existing != str(p.id):
					continue
				var taken_h := false
				for game in pending_minigames.values():
					if str(game.get("breeder_uid", "")) == str(uid):
						taken_h = true
						break
				if taken_h:
					continue
				breeder_claimed_by[uid] = p.id
			pickups.erase(uid)
			if int(u.type) == C.PICKUP_BREEDER:
				var camp: Dictionary = breeder_camps.get(uid, {})
				var level := int(camp.get("level", u.get("level", 1)))
				var pet_count := mini(2 + randi() % 2 + int(floor(float(level - 1) / 3.0)), 10)
				var camp_data := {}
				if not camp.is_empty():
					camp_data = {"x": camp.x, "y": camp.y, "spawn_tick": camp.spawn_tick}
				pending_minigames[p.id] = {
					"pet_count": pet_count, "start_tick": tick, "level": level,
					"breeder_uid": uid, "camp_data": camp_data, "is_mill": false, "start_sent": false,
					"pets": _roll_breeder_pets(pet_count),
					"ingredients": [],
					"armed": false,
					"timer_start": 0,
				}
				breeder_camps.erase(uid)
				_log("Player %s triggered level %d breeder mini-game" % [p.display_name, level])
			else:
				p.speed_boost_until = 0
				if int(u.type) == C.PICKUP_GROWTH:
					p.size = float(p.size) + float(C.GROWTH_ORB_VALUE)
				elif int(u.type) == C.PICKUP_SPEED:
					p.speed_boost_until = tick + C.SPEED_BOOST_DURATION_TICKS
				elif int(u.type) == C.PICKUP_PORT:
					port_charges[p.id] = int(port_charges.get(p.id, 0)) + 1
				elif int(u.type) == C.PICKUP_SHELTER_PORT:
					shelter_port_charges[p.id] = int(shelter_port_charges.get(p.id, 0)) + 1


func _tick_van_rescue() -> void:
	for p in players.values():
		if eliminated_ids.has(p.id):
			continue
		if solo_flow.captures_tick() and _is_cpu(str(p.id)):
			continue
		var grounded := grounded_ids.has(p.id)
		var capacity := int(floor(float(p.size))) if grounded else mini(int(floor(float(p.size))), C.VAN_MAX_CAPACITY)
		var carried: Array = p.pets_inside
		if carried.size() >= capacity:
			continue
		var lure := C.VAN_LURE_BONUS_RADIUS if van_lure_players.has(p.id) else 0.0
		var rescue_r := maxf(C.RESCUE_RADIUS + lure, C.VAN_FIXED_RADIUS + C.PET_RADIUS)
		grid_buf.clear()
		pet_grid.query_radius(p.x, p.y, rescue_r, grid_buf)
		if grid_buf.size() > 1:
			var px := float(p.x)
			var py := float(p.y)
			grid_buf.sort_custom(func(a, b):
				var da := (float(a.x) - px) * (float(a.x) - px) + (float(a.y) - py) * (float(a.y) - py)
				var db := (float(b.x) - px) * (float(b.x) - px) + (float(b.y) - py) * (float(b.y) - py)
				return da < db
			)
		var picked := false
		for pet in grid_buf:
			if carried.size() >= capacity:
				break
			if str(pet.inside_shelter_id) != "":
				continue
			pet.inside_shelter_id = p.id
			carried.append(pet.id)
			wild_stray_ids.erase(pet.id)
			picked = true
		if picked:
			p.speed_boost_until = 0


func _grant_adoption(pid: String, amount_rt: int) -> void:
	var p: Dictionary = players.get(pid, {})
	if p.is_empty():
		return
	p.total_adoptions = int(p.total_adoptions) + 1
	p.size = float(p.size) + float(C.GROWTH_PER_ADOPTION)
	add_player_money(pid, amount_rt)
	total_match_adoptions += 1
	last_global_adoption_tick = tick
	scarcity_level = 0
	if match_mode == "teams":
		var team := str(player_teams.get(pid, ""))
		if team != "":
			team_scores[team] = int(team_scores.get(team, 0)) + 1


func _tick_adoptions() -> void:
	for zone in adoption_zones:
		for p in players.values():
			if not _in_zone_aabb(p, zone):
				continue
			var carried: Array = p.pets_inside
			if carried.is_empty():
				continue
			var last := int(last_adoption_tick.get(p.id, 0))
			if tick - last < _adoption_interval(p, false):
				continue
			var pet_id: String = str(carried.pop_back())
			var pet: Dictionary = pets.get(pet_id, {})
			if not pet.is_empty():
				_record_event(str(p.id), int(pet.pet_type), float(zone.x), float(zone.y))
			pets.erase(pet_id)
			_grant_adoption(str(p.id), C.TOKENS_PER_ADOPTION)
			last_adoption_tick[p.id] = tick
	for shelter in shelters.values():
		var inside: Array = shelter.pets_inside
		if inside.is_empty() or not bool(shelter.has_adoption_center):
			continue
		var last := int(last_shelter_adopt_tick.get(shelter.id, 0))
		var interval := maxi(15, int(floor(float(C.ADOPTION_TICKS_GROUNDED) / (1.0 + float(shelter.size) / 20.0))))
		if tick - last < interval:
			continue
		var pet_id: String = str(inside.pop_back())
		var pet: Dictionary = pets.get(pet_id, {})
		if not pet.is_empty():
			_record_event(str(shelter.owner_id), int(pet.pet_type), float(shelter.x), float(shelter.y))
		pets.erase(pet_id)
		shelter.total_adoptions = int(shelter.get("total_adoptions", 0)) + 1
		shelter.size = float(shelter.size) + float(C.GROWTH_PER_ADOPTION)
		shelter.tier = C.shelter_tier(float(shelter.size))
		_grant_adoption(str(shelter.owner_id), C.SHELTER_TOKENS_PER_ADOPTION)
		last_shelter_adopt_tick[shelter.id] = tick
	for ev in adoption_events.values():
		if tick >= int(ev.start_tick) + int(ev.duration_ticks):
			continue
		for p in players.values():
			if eliminated_ids.has(p.id):
				continue
			var carried: Array = p.pets_inside
			if carried.is_empty():
				continue
			if _dist_sq(p.x, p.y, ev.x, ev.y) > float(ev.radius) * float(ev.radius):
				continue
			while carried.size() > 0:
				var pet_id: String = str(carried.pop_back())
				var pet: Dictionary = pets.get(pet_id, {})
				if not pet.is_empty():
					_record_event(str(p.id), int(pet.pet_type), float(ev.x), float(ev.y))
					pets.erase(pet_id)
				_grant_adoption(str(p.id), C.TOKENS_PER_ADOPTION)
			break


func _sync_carried_pets() -> void:
	for p in players.values():
		for pid in p.pets_inside:
			var pet: Dictionary = pets.get(pid, {})
			if pet.is_empty():
				continue
			pet.x = p.x
			pet.y = p.y
			pet.vx = p.vx
			pet.vy = p.vy


func _near_mill(x: float, y: float, buffer: float) -> bool:
	for shelter in breeder_shelters.values():
		var danger := 40.0 + float(shelter.size) * 0.5 + 80.0 + buffer
		if _dist(x, y, shelter.x, shelter.y) < danger:
			return true
	return false


func _cpu_ai(p: Dictionary) -> int:
	if adoption_zones.is_empty():
		return 0
	if bool(boss.get("active", false)):
		return _cpu_boss_navigate(p)
	var profile: Dictionary = cpu_profiles.get(p.id, {})
	if tick < int(cpu_hesitate_till.get(p.id, 0)):
		return 0
	var hesitation := float(profile.get("hesitation_rate", 0.02))
	if randf() < hesitation:
		cpu_hesitate_till[p.id] = tick + 12 + randi() % 26
	var zone: Dictionary = adoption_zones[0]
	var capacity := mini(int(floor(float(p.size))), C.VAN_MAX_CAPACITY)
	var carried: Array = p.pets_inside
	var is_full := carried.size() >= capacity
	var touching := _in_zone_aabb(p, zone)
	var hunting := _cpu_hunts() and _has_shelter(str(p.id))
	if not is_full and not touching:
		for shelter in shelters.values():
			if str(shelter.owner_id) == str(p.id) or _is_ally(str(p.id), str(shelter.owner_id)):
				continue
			var shelter_r := minf(C.shelter_visual_radius(float(shelter.size)), 400.0)
			var d := _dist(p.x, p.y, shelter.x, shelter.y)
			if d < shelter_r + 50.0 and d > 0.0:
				var flee_x := clampf(float(p.x) + (float(p.x) - float(shelter.x)) / d * 200.0, 50.0, C.MAP_WIDTH - 50.0)
				var flee_y := clampf(float(p.y) + (float(p.y) - float(shelter.y)) / d * 200.0, 50.0, C.MAP_HEIGHT - 50.0)
				_set_cpu_target(str(p.id), {"x": flee_x, "y": flee_y, "type": "wander"})
				return _direction_toward(p.x, p.y, flee_x, flee_y)
	if hunting:
		cpu_mill_flee_until.erase(p.id)
	else:
		var flee_until := int(cpu_mill_flee_until.get(p.id, 0))
		var fleeing := tick < flee_until
		if not is_full and not touching and not fleeing:
			var push_x := 0.0
			var push_y := 0.0
			var in_danger := false
			for mill in breeder_shelters.values():
				var danger := 40.0 + float(mill.size) * 0.5 + 80.0
				var d := _dist(p.x, p.y, mill.x, mill.y)
				if d < danger:
					in_danger = true
					var weight := 1.0 / maxf(d, 1.0)
					push_x += (float(p.x) - float(mill.x)) * weight
					push_y += (float(p.y) - float(mill.y)) * weight
			if in_danger:
				var length := sqrt(push_x * push_x + push_y * push_y)
				if length == 0.0:
					length = 1.0
				var flee_x := clampf(float(p.x) + push_x / length * 320.0, 50.0, C.MAP_WIDTH - 50.0)
				var flee_y := clampf(float(p.y) + push_y / length * 320.0, 50.0, C.MAP_HEIGHT - 50.0)
				cpu_mill_flee_until[p.id] = tick + int(round(float(C.TICK_RATE) * 2.5))
				_set_cpu_target(str(p.id), {"x": flee_x, "y": flee_y, "type": "wander"})
				return _direction_toward(p.x, p.y, flee_x, flee_y)
		if fleeing:
			var flee_target: Dictionary = cpu_targets.get(p.id, {})
			if not flee_target.is_empty() and str(flee_target.type) == "wander" and _dist(p.x, p.y, flee_target.x, flee_target.y) >= 30.0:
				return _direction_toward(p.x, p.y, flee_target.x, flee_target.y)
			cpu_mill_flee_until.erase(p.id)
	if touching and carried.size() > 0:
		cpu_targets.erase(p.id)
		return 0
	if is_full and not touching:
		for other in players.values():
			if str(other.id) == str(p.id) or not _is_ally(str(p.id), str(other.id)):
				continue
			var ally_shelter := _player_shelter(str(other.id))
			if not ally_shelter.is_empty() and (ally_shelter.pets_inside as Array).size() < C.shelter_max_pets(float(other.size)):
				_set_cpu_target(str(p.id), {"x": ally_shelter.x, "y": ally_shelter.y, "type": "zone"})
				return _direction_toward(p.x, p.y, ally_shelter.x, ally_shelter.y)
		var edge := _zone_edge(zone, p.x, p.y)
		_set_cpu_target(str(p.id), {"x": edge.x, "y": edge.y, "type": "zone"})
		return _direction_toward(p.x, p.y, edge.x, edge.y)
	var current: Dictionary = cpu_targets.get(p.id, {})
	if not current.is_empty():
		if _dist(p.x, p.y, current.x, current.y) < 30.0:
			cpu_targets.erase(p.id)
		else:
			var valid := str(current.type) == "wander"
			if str(current.type) == "stray":
				valid = hunting or not _near_mill(float(current.x), float(current.y), 60.0)
				if valid:
					valid = false
					for pet in pets.values():
						if str(pet.inside_shelter_id) == "" and _dist(pet.x, pet.y, current.x, current.y) < 20.0:
							valid = true
							break
			elif str(current.type) == "pickup":
				valid = false
				var claim := str(current.get("breeder_claim_id", ""))
				for u in pickups.values():
					if _dist(u.x, u.y, current.x, current.y) >= 20.0:
						continue
					if claim != "" and int(u.type) == C.PICKUP_BREEDER:
						var camp: Dictionary = breeder_camps.get(u.id, {})
						var breeder_level := int(camp.get("level", 1))
						if tick < int(cpu_breeder_cooldown.get(p.id, 0)) or get_player_money(str(p.id)) < _min_rt_for_level(breeder_level):
							valid = false
							break
					valid = true
					break
			elif str(current.type) == "mill":
				var mid := str(current.get("mill_shelter_id", ""))
				valid = false
				if mid != "" and breeder_shelters.has(mid) and not mill_in_combat.has(mid) and tick >= int(cpu_breeder_cooldown.get(p.id, 0)):
					var mill: Dictionary = breeder_shelters[mid]
					valid = get_player_money(str(p.id)) >= _min_rt_for_level(int(mill.level))
			if valid:
				return _direction_toward(p.x, p.y, current.x, current.y)
			if str(current.get("breeder_claim_id", "")) != "":
				breeder_claimed_by.erase(current.breeder_claim_id)
			cpu_targets.erase(p.id)
	return _cpu_pick_target(p, hunting)


func _cpu_pick_jitter(arr: Array, opt: float) -> Dictionary:
	if arr.is_empty():
		return {}
	if arr.size() == 1:
		return arr[0]
	var remaining := 1.0 - opt
	var roll := randf()
	var idx := 0
	if roll < opt:
		idx = 0
	elif roll < opt + remaining * 0.45:
		idx = mini(1, arr.size() - 1)
	elif roll < opt + remaining * 0.75:
		idx = mini(2, arr.size() - 1)
	else:
		idx = mini(int(floor(randf() * float(mini(5, arr.size())))), arr.size() - 1)
	return arr[idx]


func _cpu_pick_target(p: Dictionary, hunting: bool) -> int:
	var profile: Dictionary = cpu_profiles.get(p.id, {})
	if tick < int(cpu_retarget_cooldown.get(p.id, 0)):
		var prev: Dictionary = cpu_targets.get(p.id, {})
		if not prev.is_empty():
			return _direction_toward(p.x, p.y, prev.x, prev.y)
		var wx := clampf(float(p.x) + (randf() - 0.5) * 400.0, 50.0, C.MAP_WIDTH - 50.0)
		var wy := clampf(float(p.y) + (randf() - 0.5) * 400.0, 50.0, C.MAP_HEIGHT - 50.0)
		_set_cpu_target(str(p.id), {"x": wx, "y": wy, "type": "wander"})
		return _direction_toward(p.x, p.y, wx, wy)
	var opt := float(profile.get("optimal_targeting", 0.5))
	cpu_retarget_cooldown[p.id] = tick + int(floor(10.0 + (1.0 - opt) * 30.0)) + randi() % 10
	var strays: Array = []
	for pet in pets.values():
		if str(pet.inside_shelter_id) != "":
			continue
		if not hunting and _near_mill(float(pet.x), float(pet.y), 60.0):
			continue
		strays.append({"x": pet.x, "y": pet.y, "d": _dist(p.x, p.y, pet.x, pet.y)})
	strays.sort_custom(func(a, b): return float(a.d) < float(b.d))
	var cpu_rt := get_player_money(str(p.id))
	var can_target := tick >= int(cpu_breeder_cooldown.get(p.id, 0))
	var pickup_candidates: Array = []
	for uid in pickups.keys():
		var u: Dictionary = pickups[uid]
		if int(u.type) == C.PICKUP_BREEDER and not _cpu_hunts():
			continue
		if int(u.type) == C.PICKUP_BREEDER:
			if not _has_shelter(str(p.id)):
				continue
			var claim := str(breeder_claimed_by.get(uid, ""))
			if claim != "" and claim != str(p.id):
				continue
			var another := false
			for cpu_id in cpu_targets.keys():
				if str(cpu_id) != str(p.id) and str((cpu_targets[cpu_id] as Dictionary).get("breeder_claim_id", "")) == str(uid):
					another = true
					break
			if another or not can_target:
				continue
			var camp: Dictionary = breeder_camps.get(uid, {})
			if cpu_rt < _min_rt_for_level(int(camp.get("level", 1))):
				continue
		pickup_candidates.append({
			"x": u.x, "y": u.y, "d": _dist(p.x, p.y, u.x, u.y),
			"type": int(u.type), "id": str(uid),
		})
	pickup_candidates.sort_custom(func(a, b): return float(a.d) < float(b.d))
	if _cpu_hunts():
		var breeders: Array = []
		for candidate in pickup_candidates:
			if int(candidate.type) == C.PICKUP_BREEDER:
				breeders.append(candidate)
		if not breeders.is_empty() and (breeders.size() >= 2 or randf() < 0.6):
			var camp_target: Dictionary = breeders[0]
			_set_cpu_target(str(p.id), {"x": camp_target.x, "y": camp_target.y, "type": "pickup", "breeder_claim_id": camp_target.id})
			return _direction_toward(p.x, p.y, camp_target.x, camp_target.y)
	if hunting and can_target:
		var mill_candidates: Array = []
		for mid in breeder_shelters.keys():
			if mill_in_combat.has(mid):
				continue
			var mill: Dictionary = breeder_shelters[mid]
			if cpu_rt < _min_rt_for_level(int(mill.level)):
				continue
			var another_mill := false
			for cpu_id in cpu_targets.keys():
				if str(cpu_id) != str(p.id) and str((cpu_targets[cpu_id] as Dictionary).get("mill_shelter_id", "")) == str(mid):
					another_mill = true
					break
			if another_mill:
				continue
			mill_candidates.append({"x": mill.x, "y": mill.y, "d": _dist(p.x, p.y, mill.x, mill.y), "id": str(mid)})
		mill_candidates.sort_custom(func(a, b): return float(a.d) < float(b.d))
		if not mill_candidates.is_empty() and (mill_candidates.size() >= 2 or randf() < 0.6 or strays.is_empty()):
			var mill_target: Dictionary = mill_candidates[0]
			_set_cpu_target(str(p.id), {"x": mill_target.x, "y": mill_target.y, "type": "mill", "mill_shelter_id": mill_target.id})
			return _direction_toward(p.x, p.y, mill_target.x, mill_target.y)
	var stray_target := _cpu_pick_jitter(strays, opt)
	var pickup_target := _cpu_pick_jitter(pickup_candidates, opt)
	if not stray_target.is_empty():
		_set_cpu_target(str(p.id), {"x": stray_target.x, "y": stray_target.y, "type": "stray"})
		return _direction_toward(p.x, p.y, stray_target.x, stray_target.y)
	if not pickup_target.is_empty():
		_set_cpu_target(str(p.id), {"x": pickup_target.x, "y": pickup_target.y, "type": "pickup"})
		return _direction_toward(p.x, p.y, pickup_target.x, pickup_target.y)
	var wander_x := C.MAP_WIDTH * (0.1 + randf() * 0.8)
	var wander_y := C.MAP_HEIGHT * (0.1 + randf() * 0.8)
	_set_cpu_target(str(p.id), {"x": wander_x, "y": wander_y, "type": "wander"})
	return _direction_toward(p.x, p.y, wander_x, wander_y)


func _cpu_boss_navigate(p: Dictionary) -> int:
	if not bool(boss.get("active", false)):
		return 0
	var profile: Dictionary = cpu_profiles.get(p.id, {})
	if profile.is_empty() or not bool(profile.boss_participant):
		var current: Dictionary = cpu_targets.get(p.id, {})
		if current.is_empty() or str(current.type) != "wander" or _dist(p.x, p.y, current.x, current.y) < 30.0:
			var wx := C.MAP_WIDTH * (0.1 + randf() * 0.8)
			var wy := C.MAP_HEIGHT * (0.1 + randf() * 0.8)
			_set_cpu_target(str(p.id), {"x": wx, "y": wy, "type": "wander"})
		var t: Dictionary = cpu_targets.get(p.id, {})
		return _direction_toward(p.x, p.y, t.x, t.y) if not t.is_empty() else 0
	var at_mill := int((boss.player_at_mills as Dictionary).get(p.id, -1))
	if at_mill >= 0:
		var mills: Array = boss.mills
		if at_mill < mills.size() and int(boss.tycoon_target_mill) == at_mill:
			var mill: Dictionary = mills[at_mill]
			var tycoon_d := _dist(float(boss.tycoon_x), float(boss.tycoon_y), float(mill.x), float(mill.y))
			if tycoon_d < _boss_tycoon_speed() * float(C.TICK_RATE) * 3.0:
				var dx := float(p.x) - float(mill.x)
				var dy := float(p.y) - float(mill.y)
				var d := maxf(1.0, sqrt(dx * dx + dy * dy))
				var flee_d := C.BOSS_MILL_RADIUS + C.VAN_FIXED_RADIUS + 80.0
				var flee_x := clampf(float(mill.x) + dx / d * flee_d, 50.0, C.MAP_WIDTH - 50.0)
				var flee_y := clampf(float(mill.y) + dy / d * flee_d, 50.0, C.MAP_HEIGHT - 50.0)
				boss_mill_reentry_cooldown[p.id] = tick + 75
				return _direction_toward(p.x, p.y, flee_x, flee_y)
		return 0
	var occupied: Dictionary = {}
	for other_id in (boss.player_at_mills as Dictionary).keys():
		if str(other_id) != str(p.id):
			occupied[int(boss.player_at_mills[other_id])] = true
	var best: Dictionary = {}
	var best_d := INF
	var mills: Array = boss.mills
	for i in mills.size():
		var mill: Dictionary = mills[i]
		if bool(mill.completed) or occupied.has(i):
			continue
		if i == int(boss.tycoon_target_mill):
			continue
		var d := _dist(p.x, p.y, mill.x, mill.y)
		if d < best_d:
			best_d = d
			best = mill
	if best.is_empty():
		for i in mills.size():
			var mill: Dictionary = mills[i]
			if bool(mill.completed) or occupied.has(i):
				continue
			var d := _dist(p.x, p.y, mill.x, mill.y)
			if d < best_d:
				best_d = d
				best = mill
	if not best.is_empty():
		return _direction_toward(p.x, p.y, best.x, best.y)
	return 0


func _cpu_try_shelter_build() -> void:
	for p in players.values():
		if not str(p.id).begins_with("cpu-") or eliminated_ids.has(p.id) or _has_shelter(str(p.id)):
			continue
		var profile: Dictionary = cpu_profiles.get(p.id, {})
		if profile.is_empty() or not bool(profile.shelter_builder):
			continue
		if tick < int(cpu_shelter_build_cooldown.get(p.id, 0)):
			continue
		cpu_shelter_build_cooldown[p.id] = tick + 75 + randi() % 50
		if float(p.size) < float(profile.shelter_build_threshold):
			continue
		if get_player_money(str(p.id)) < C.SHELTER_BUILD_COST:
			continue
		if not adoption_zones.is_empty():
			var zone: Dictionary = adoption_zones[0]
			if _dist(p.x, p.y, zone.x, zone.y) < float(zone.radius) + 150.0:
				continue
		if bool(boss.get("active", false)):
			if _dist(p.x, p.y, C.MAP_WIDTH / 2.0, C.MAP_HEIGHT / 2.0) < C.BOSS_PETMALL_RADIUS + C.BOSS_MILL_RADIUS + 50.0:
				continue
		build_shelter(str(p.id))


func build_shelter(id: String) -> Dictionary:
	var p: Dictionary = players.get(id, {})
	if p.is_empty():
		return {"success": false, "reason": "Player not found"}
	if eliminated_ids.has(id):
		return {"success": false, "reason": "Player eliminated"}
	if _has_shelter(id):
		return {"success": false, "reason": "Already have a shelter"}
	if float(p.size) < 50.0:
		return {"success": false, "reason": "Size must be 50 or higher"}
	var money := get_player_money(id)
	if money < C.SHELTER_BUILD_COST:
		return {"success": false, "reason": "Need %d RT (have %d RT)" % [C.SHELTER_BUILD_COST, money]}
	if not adoption_zones.is_empty():
		var zone: Dictionary = adoption_zones[0]
		if _dist(p.x, p.y, zone.x, zone.y) < float(zone.radius) + 100.0:
			return {"success": false, "reason": "Too close to adoption center"}
	if bool(boss.get("active", false)):
		if _dist(p.x, p.y, C.MAP_WIDTH / 2.0, C.MAP_HEIGHT / 2.0) < C.BOSS_PETMALL_RADIUS + C.BOSS_MILL_RADIUS + 50.0:
			return {"success": false, "reason": "Can't build that close to the Adoption Center"}
	shelter_id_seq += 1
	var sid := "shelter-%d" % shelter_id_seq
	var has_tier3 := int(shelter_tier3_boosts.get(id, 0)) > 0
	var initial_size := 250.0 if has_tier3 else 10.0
	shelters[sid] = {
		"id": sid, "owner_id": id, "x": p.x, "y": p.y,
		"has_adoption_center": false, "has_gravity": false, "has_advertising": false,
		"pets_inside": [], "size": initial_size, "total_adoptions": 0,
		"tier": C.shelter_tier(initial_size),
	}
	if has_tier3:
		var remaining := int(shelter_tier3_boosts.get(id, 1)) - 1
		if remaining <= 0:
			shelter_tier3_boosts.erase(id)
		else:
			shelter_tier3_boosts[id] = remaining
	player_shelter_ids[id] = sid
	player_money[id] = money - C.SHELTER_BUILD_COST
	_log("Player %s built shelter" % p.display_name)
	return {"success": true}


func buy_adoption_center(id: String) -> Dictionary:
	var shelter := _player_shelter(id)
	if shelter.is_empty():
		return {"success": false, "reason": "No shelter built"}
	if bool(shelter.has_adoption_center):
		return {"success": false, "reason": "Already have adoption center"}
	var money := get_player_money(id)
	if money < C.ADOPTION_CENTER_COST:
		return {"success": false, "reason": "Need %d RT" % C.ADOPTION_CENTER_COST}
	shelter.has_adoption_center = true
	player_money[id] = money - C.ADOPTION_CENTER_COST
	return {"success": true}


func buy_gravity(id: String) -> Dictionary:
	var shelter := _player_shelter(id)
	if shelter.is_empty():
		return {"success": false, "reason": "No shelter built"}
	if not bool(shelter.has_adoption_center):
		return {"success": false, "reason": "Need adoption center first"}
	if bool(shelter.has_gravity):
		return {"success": false, "reason": "Already have gravity"}
	var money := get_player_money(id)
	if money < C.GRAVITY_COST:
		return {"success": false, "reason": "Need %d RT" % C.GRAVITY_COST}
	shelter.has_gravity = true
	player_money[id] = money - C.GRAVITY_COST
	return {"success": true}


func buy_advertising(id: String) -> Dictionary:
	# The live tick stores this flag and never reads it. Purchase still spends RT.
	var shelter := _player_shelter(id)
	if shelter.is_empty():
		return {"success": false, "reason": "No shelter built"}
	if bool(shelter.has_advertising):
		return {"success": false, "reason": "Already have advertising"}
	var money := get_player_money(id)
	if money < C.ADVERTISING_COST:
		return {"success": false, "reason": "Need %d RT" % C.ADVERTISING_COST}
	shelter.has_advertising = true
	player_money[id] = money - C.ADVERTISING_COST
	return {"success": true}


func buy_van_speed(id: String) -> Dictionary:
	if not players.has(id):
		return {"success": false, "reason": "Player not found"}
	if van_speed_upgrades.has(id):
		return {"success": false, "reason": "Already have van speed upgrade"}
	var money := get_player_money(id)
	if money < C.VAN_SPEED_COST:
		return {"success": false, "reason": "Need %d RT" % C.VAN_SPEED_COST}
	van_speed_upgrades[id] = true
	player_money[id] = money - C.VAN_SPEED_COST
	return {"success": true}


func use_port(id: String) -> bool:
	var p: Dictionary = players.get(id, {})
	if p.is_empty() or eliminated_ids.has(id):
		return false
	var charges := int(port_charges.get(id, 0))
	if charges <= 0:
		return false
	var pos := _random_pos_outside_zone(C.VAN_FIXED_RADIUS)
	if pos.x < 0.0:
		pos = Vector2(C.MAP_WIDTH * 0.15, C.MAP_HEIGHT * 0.15)
	p.x = clampf(pos.x, C.VAN_FIXED_RADIUS, C.MAP_WIDTH - C.VAN_FIXED_RADIUS)
	p.y = clampf(pos.y, C.VAN_FIXED_RADIUS, C.MAP_HEIGHT - C.VAN_FIXED_RADIUS)
	port_charges[id] = charges - 1
	grounded_ids.erase(id)
	return true


func use_shelter_port(id: String) -> bool:
	var p: Dictionary = players.get(id, {})
	var shelter := _player_shelter(id)
	if p.is_empty() or shelter.is_empty() or eliminated_ids.has(id):
		return false
	var charges := int(shelter_port_charges.get(id, 0))
	if charges <= 0:
		return false
	p.x = shelter.x
	p.y = shelter.y
	shelter_port_charges[id] = charges - 1
	grounded_ids.erase(id)
	return true


func use_adopt_speed_boost(id: String) -> Dictionary:
	var available := int(player_adopt_speed_boosts.get(id, 0))
	var used := int(adopt_speed_used_seconds.get(id, 0))
	var current_until := int(adopt_speed_until.get(id, 0))
	if available <= 0 or used >= 300:
		return {"success": false, "remaining": available, "active_until": current_until, "used_seconds": used}
	player_adopt_speed_boosts[id] = available - 1
	var new_until := maxi(current_until, tick) + 1500
	adopt_speed_until[id] = new_until
	adopt_speed_used_seconds[id] = used + 60
	return {"success": true, "remaining": available - 1, "active_until": new_until, "used_seconds": used + 60}


func transfer_to_shelter(van_id: String, shelter_id: String) -> Dictionary:
	var van: Dictionary = players.get(van_id, {})
	var shelter: Dictionary = shelters.get(shelter_id, {})
	if van.is_empty() or eliminated_ids.has(van_id):
		return {"success": false, "count": 0, "reason": "Invalid player"}
	if shelter.is_empty():
		return {"success": false, "count": 0, "reason": "Shelter not found"}
	if not _is_ally(van_id, str(shelter.owner_id)):
		return {"success": false, "count": 0, "reason": "Must be allied to transfer"}
	var sr := minf(C.shelter_visual_radius(float(shelter.size)), 300.0) + 100.0
	if _dist(van.x, van.y, shelter.x, shelter.y) > sr:
		return {"success": false, "count": 0, "reason": "Too far from shelter"}
	var carried: Array = van.pets_inside
	if carried.is_empty():
		return {"success": false, "count": 0, "reason": "No pets to transfer"}
	var count := carried.size()
	var inside: Array = shelter.pets_inside
	for pet_id in carried:
		inside.append(pet_id)
		if pets.has(pet_id):
			pets[pet_id].inside_shelter_id = shelter.id
			pets[pet_id].x = shelter.x
			pets[pet_id].y = shelter.y
	van.pets_inside = []
	var base_score := count * 10
	return {
		"success": true, "count": count,
		"sender_score": int(floor(float(base_score) * 0.3)),
		"receiver_score": int(floor(float(base_score) * 0.7)),
	}


func nearest_ally_shelter(id: String) -> String:
	var p: Dictionary = players.get(id, {})
	if p.is_empty():
		return ""
	var best := ""
	var best_d := INF
	for shelter in shelters.values():
		if str(shelter.owner_id) == id or not _is_ally(id, str(shelter.owner_id)):
			continue
		var d := _dist(p.x, p.y, shelter.x, shelter.y)
		if d < best_d:
			best_d = d
			best = str(shelter.id)
	return best


func _highest_ally_tier(id: String) -> int:
	var best := 0
	var own := _player_shelter(id)
	if not own.is_empty():
		best = int(own.tier)
	for other in players.values():
		if str(other.id) == id or not _is_ally(id, str(other.id)):
			continue
		var s := _player_shelter(str(other.id))
		if not s.is_empty() and int(s.tier) > best:
			best = int(s.tier)
	return best


func get_required_ingredients(level: int) -> int:
	# client/src/main.ts getRequiredIngredients
	if level <= 2:
		return 1
	if level <= 5:
		return 2
	if level <= 9:
		return 3
	return 4


func get_minimum_rt_per_pet(level: int) -> int:
	# client/src/main.ts getMinimumRTPerPet — warning threshold, not the instant-clear price.
	if level <= 2:
		return 5
	if level <= 5:
		return 10
	if level <= 9:
		return 30
	return 50


func calculate_minimum_rt_needed(pet_count: int, level: int) -> int:
	# client/src/main.ts calculateMinimumRTNeeded
	return pet_count * get_minimum_rt_per_pet(level)


func calculate_instant_rescue_cost(remaining_pets: int, level: int) -> int:
	# client/src/main.ts calculateInstantRescueCost
	var ingredients := get_required_ingredients(level)
	var avg := 8
	if level >= 10:
		avg = 12
	elif level >= 6:
		avg = 10
	return remaining_pets * ingredients * avg


func _food_works_on(food: String) -> Array:
	# client/src/main.ts FOOD_WORKS_ON
	match food:
		"apple":
			return ["horse", "rabbit"]
		"carrot":
			return ["horse", "bird", "rabbit"]
		"chicken":
			return ["dog", "cat"]
		"seeds":
			return ["bird"]
		_:
			return []


func _meal_recipes(ingredient_count: int) -> Array:
	# client/src/main.ts MEAL_RECIPES
	match ingredient_count:
		2:
			return [
				{"ingredients": ["chicken", "carrot"], "works": ["dog", "cat"]},
				{"ingredients": ["seeds", "apple"], "works": ["bird"]},
				{"ingredients": ["apple", "carrot"], "works": ["horse", "rabbit"]},
			]
		3:
			return [
				{"ingredients": ["water", "chicken", "carrot"], "works": ["dog", "cat"]},
				{"ingredients": ["water", "seeds", "apple"], "works": ["bird"]},
				{"ingredients": ["water", "apple", "carrot"], "works": ["horse", "rabbit"]},
			]
		4:
			return [
				{"ingredients": ["bowl", "water", "chicken", "carrot"], "works": ["dog", "cat"]},
				{"ingredients": ["bowl", "water", "seeds", "apple"], "works": ["bird"]},
				{"ingredients": ["bowl", "water", "apple", "carrot"], "works": ["horse", "rabbit"]},
			]
		_:
			return []


func check_meal_match(ingredients: Array, pet_type: String, level: int) -> bool:
	# client/src/main.ts checkMealMatch
	var recipes := _meal_recipes(get_required_ingredients(level))
	if recipes.is_empty():
		return false
	var sorted: Array = []
	for food in ingredients:
		sorted.append(str(food))
	sorted.sort()
	for recipe in recipes:
		var works: Array = recipe.works
		if not (pet_type in works):
			continue
		var ings: Array = []
		for food in recipe.ingredients:
			ings.append(str(food))
		ings.sort()
		if ings.size() != sorted.size():
			continue
		var same := true
		for i in ings.size():
			if str(ings[i]) != str(sorted[i]):
				same = false
				break
		if same:
			return true
	return false


func _roll_breeder_pets(count: int) -> Array:
	var kinds := ["dog", "cat", "horse", "bird", "rabbit"]
	var pets: Array = []
	for _i in maxi(0, count):
		pets.append({"type": kinds[randi() % kinds.size()], "rescued": false})
	return pets


func _ensure_breeder_pets(game: Dictionary) -> void:
	if not game.has("ingredients"):
		game.ingredients = []
	var pets: Array = game.get("pets", [])
	var count := int(game.get("pet_count", 0))
	if pets.is_empty() and count > 0:
		game.pets = _roll_breeder_pets(count)


func _unrescued(game: Dictionary) -> int:
	var n := 0
	for pet in game.get("pets", []):
		if not bool(pet.get("rescued", false)):
			n += 1
	return n


func _food_buttons(level: int) -> Array:
	# client/index.html #breeder-foods. Water at level 6+, bowl at level 10+.
	var rows := [
		{"id": "apple", "name": "Apple", "icon": "🍎"},
		{"id": "carrot", "name": "Carrot", "icon": "🥕"},
		{"id": "chicken", "name": "Chicken", "icon": "🍗"},
		{"id": "seeds", "name": "Seeds", "icon": "🌻"},
	]
	if level >= 6:
		rows.append({"id": "water", "name": "Water", "icon": "💧"})
	if level >= 10:
		rows.append({"id": "bowl", "name": "Bowl", "icon": "🥣"})
	var out: Array = []
	for row in rows:
		row["cost"] = int(C.FOOD_COSTS.get(row.id, 0))
		out.append(row)
	return out


func _instant_available(player_id: String, game: Dictionary) -> bool:
	# setupInstantRescueButton: mills any level, camps level 3+, tier 3+ shelter.
	var level := int(game.get("level", 1))
	var is_mill := bool(game.get("is_mill", false))
	if not is_mill and level < 3:
		return false
	return _highest_ally_tier(player_id) >= 3


func _breeder_limit_seconds(game: Dictionary) -> int:
	# World.getBreederTimeLimitSeconds / getBreederMillTimeLimitSeconds
	var level := int(game.get("level", 1))
	if bool(game.get("is_mill", false)):
		return 60 + level * 2
	return _camp_time_limit(level)


func _breeder_time_left(game: Dictionary) -> int:
	var limit := _breeder_limit_seconds(game)
	if not bool(game.get("armed", false)):
		return limit
	var elapsed := float(tick - int(game.get("timer_start", tick))) / float(C.TICK_RATE)
	return maxi(0, int(ceil(float(limit) - elapsed)))


func breeder_view(player_id: String) -> Dictionary:
	var game: Dictionary = pending_minigames.get(player_id, {})
	if game.is_empty():
		return {}
	_ensure_breeder_pets(game)
	var level := int(game.get("level", 1))
	var remaining := _unrescued(game)
	var pets: Array = []
	for pet in game.get("pets", []):
		pets.append({"type": str(pet.get("type", "")), "rescued": bool(pet.get("rescued", false))})
	var ingredients: Array = []
	for food in game.get("ingredients", []):
		ingredients.append(str(food))
	return {
		"level": level,
		"is_mill": bool(game.get("is_mill", false)),
		"mill_count": int(game.get("mill_count", 1)),
		"pet_count": int(game.get("pet_count", pets.size())),
		"rescued": int(game.get("pet_count", pets.size())) - remaining,
		"time_left": _breeder_time_left(game),
		"instant_cost": calculate_instant_rescue_cost(remaining, level),
		"instant_available": _instant_available(player_id, game),
		"min_rt": calculate_minimum_rt_needed(int(game.get("pet_count", pets.size())), level),
		"ingredient_count": get_required_ingredients(level),
		"foods": _food_buttons(level),
		"pets": pets,
		"ingredients": ingredients,
		"armed": bool(game.get("armed", false)),
		"ui_rev": int(game.get("ui_rev", 0)),
	}


func arm_breeder_timer(player_id: String) -> void:
	var game: Dictionary = pending_minigames.get(player_id, {})
	if game.is_empty() or bool(game.get("armed", false)):
		return
	game.armed = true
	game.timer_start = tick


func clear_breeder_meal(player_id: String) -> Dictionary:
	var game: Dictionary = pending_minigames.get(player_id, {})
	if game.is_empty():
		return {"breeder_ui": true, "cleared": false}
	game.ingredients = []
	_bump_breeder(game)
	return {"breeder_ui": true, "cleared": false, "view": breeder_view(player_id), "money": get_player_money(player_id)}


func _bump_breeder(game: Dictionary) -> void:
	game["ui_rev"] = int(game.get("ui_rev", 0)) + 1


func breeder_camp_cleared(uid: String) -> bool:
	if pickups.has(uid) or breeder_camps.has(uid):
		return false
	for game in pending_minigames.values():
		if str(game.get("breeder_uid", "")) == uid:
			return false
	return true


func use_breeder_food(player_id: String, food: String, pet_index: int) -> Dictionary:
	# client/src/main.ts useFood, with the server deduct from breederUseFood.
	var game: Dictionary = pending_minigames.get(player_id, {})
	if game.is_empty():
		return {"success": false, "reason": "No breeder", "cleared": false, "breeder_ui": true}
	_ensure_breeder_pets(game)
	var cost := int(C.FOOD_COSTS.get(food, 0))
	if cost <= 0:
		return {"success": false, "reason": "Unknown food", "cleared": false, "breeder_ui": true}
	if get_player_money(player_id) < cost:
		return _food_reply(player_id, {"success": false, "reason": "Not enough RT! Need %d RT" % cost, "cleared": false, "spent": 0})
	var level := int(game.level)
	var need := get_required_ingredients(level)
	if need == 1:
		var pets: Array = game.pets
		if pet_index < 0 or pet_index >= pets.size():
			return _food_reply(player_id, {"success": false, "cleared": false, "spent": 0})
		var pet: Dictionary = pets[pet_index]
		if bool(pet.get("rescued", false)):
			return _food_reply(player_id, {"success": false, "cleared": false, "spent": 0})
		if not deduct_tokens(player_id, cost):
			return _food_reply(player_id, {"success": false, "reason": "Not enough RT! Need %d RT" % cost, "cleared": false, "spent": 0})
		var fed_ok := str(pet.get("type", "")) in _food_works_on(food)
		if fed_ok:
			pet.rescued = true
			if _unrescued(game) == 0:
				return _finish_fed(player_id, game, cost, true)
			return _food_reply(player_id, {"success": true, "cleared": false, "fed_ok": true, "spent": cost})
		return _food_reply(player_id, {"success": false, "cleared": false, "fed_wrong": true, "spent": cost})
	var ingredients: Array = game.get("ingredients", [])
	if str(food) in ingredients:
		return _food_reply(player_id, {"success": false, "reason": "Already added to meal!", "cleared": false, "spent": 0})
	if not deduct_tokens(player_id, cost):
		return _food_reply(player_id, {"success": false, "reason": "Not enough RT! Need %d RT" % cost, "cleared": false, "spent": 0})
	ingredients.append(str(food))
	game.ingredients = ingredients
	if ingredients.size() < need:
		return _food_reply(player_id, {"success": true, "cleared": false, "spent": cost})
	# The on-screen order is ingredients, then the pet. Keep the paid meal until they pick one.
	var pets_m: Array = game.pets
	if pet_index < 0 or pet_index >= pets_m.size():
		return _food_reply(player_id, {"success": false, "reason": "Select a pet to feed this meal to!", "cleared": false, "spent": cost})
	if bool((pets_m[pet_index] as Dictionary).get("rescued", false)):
		return _food_reply(player_id, {"success": false, "reason": "Select a pet to feed this meal to!", "cleared": false, "spent": cost})
	return _resolve_meal(player_id, game, pet_index, cost)


func serve_breeder_meal(player_id: String, pet_index: int) -> Dictionary:
	# Level 3+ meals are finished by selecting the pet after the ingredients are in.
	var game: Dictionary = pending_minigames.get(player_id, {})
	if game.is_empty():
		return {"success": false, "cleared": false, "breeder_ui": true}
	_ensure_breeder_pets(game)
	var need := get_required_ingredients(int(game.get("level", 1)))
	var ingredients: Array = game.get("ingredients", [])
	if need <= 1 or ingredients.size() < need:
		return _food_reply(player_id, {"success": false, "cleared": false, "spent": 0})
	var pets_m: Array = game.pets
	if pet_index < 0 or pet_index >= pets_m.size():
		return _food_reply(player_id, {"success": false, "reason": "Select a pet to feed this meal to!", "cleared": false, "spent": 0})
	if bool((pets_m[pet_index] as Dictionary).get("rescued", false)):
		return _food_reply(player_id, {"success": false, "reason": "Select a pet to feed this meal to!", "cleared": false, "spent": 0})
	return _resolve_meal(player_id, game, pet_index, 0)


func _resolve_meal(player_id: String, game: Dictionary, pet_index: int, spent: int) -> Dictionary:
	var ingredients: Array = (game.get("ingredients", []) as Array).duplicate()
	var level := int(game.level)
	var pets_m: Array = game.pets
	game.ingredients = []
	if pet_index < 0 or pet_index >= pets_m.size():
		return _food_reply(player_id, {"success": false, "reason": "Select a pet to feed this meal to!", "cleared": false, "spent": spent})
	var target: Dictionary = pets_m[pet_index]
	if bool(target.get("rescued", false)):
		return _food_reply(player_id, {"success": false, "cleared": false, "spent": spent})
	var matched := check_meal_match(ingredients, str(target.get("type", "")), level)
	if matched:
		target.rescued = true
		if _unrescued(game) == 0:
			return _finish_fed(player_id, game, spent, true)
		return _food_reply(player_id, {"success": true, "cleared": false, "fed_ok": true, "spent": spent, "reason": "Meal complete! Pet rescued!"})
	return _food_reply(player_id, {"success": false, "cleared": false, "fed_wrong": true, "spent": spent, "reason": "Wrong meal! Try again."})


func _finish_fed(player_id: String, game: Dictionary, spent: int, fed_ok: bool) -> Dictionary:
	var total := int(game.pet_count)
	var level := int(game.level)
	var done := complete_breeder_minigame(player_id, total, total, level)
	done.cleared = true
	done.fed_ok = fed_ok
	done.spent = spent
	done.success = true
	done.breeder_ui = true
	done.money = get_player_money(player_id)
	return done


func _food_reply(player_id: String, extra: Dictionary) -> Dictionary:
	extra["breeder_ui"] = true
	extra["money"] = get_player_money(player_id)
	if pending_minigames.has(player_id):
		_bump_breeder(pending_minigames[player_id])
		extra["view"] = breeder_view(player_id)
	return extra


func finish_breeder_from_state(player_id: String) -> Dictionary:
	var game: Dictionary = pending_minigames.get(player_id, {})
	if game.is_empty():
		return {"success": false, "cleared": false, "breeder_ui": true}
	_ensure_breeder_pets(game)
	var total := int(game.pet_count)
	var rescued := total - _unrescued(game)
	var done := complete_breeder_minigame(player_id, rescued, total, int(game.level))
	done.cleared = total > 0 and rescued == total
	done.timed_out = not bool(done.cleared)
	done.breeder_ui = true
	done.money = get_player_money(player_id)
	return done


func _tick_breeder_timers() -> void:
	var expired: Array[String] = []
	for pid in pending_minigames.keys():
		var game: Dictionary = pending_minigames[pid]
		if not bool(game.get("armed", false)):
			continue
		var limit := _breeder_limit_seconds(game)
		if tick - int(game.get("timer_start", tick)) < limit * C.TICK_RATE:
			continue
		expired.append(str(pid))
	for pid in expired:
		if not pending_minigames.has(pid):
			continue
		var done := finish_breeder_from_state(pid)
		done.player_id = pid
		done.timed_out = true
		breeder_result_queue.append(done)


func pop_breeder_results() -> Array:
	var out := breeder_result_queue.duplicate()
	breeder_result_queue.clear()
	return out


func complete_breeder_minigame(player_id: String, rescued_count: int, total_pets: int, level: int = 1) -> Dictionary:
	var mini: Dictionary = pending_minigames.get(player_id, {})
	var story_id := str(mini.get("story_id", ""))
	if story_id != "":
		var full := rescued_count > 0 and rescued_count >= total_pets
		pending_minigames.erase(player_id)
		solo_flow.on_shutdown(self, story_id, full)
		return {"token_bonus": 0, "rewards": [], "rescued": rescued_count, "total": total_pets, "success": full}
	if not mini.is_empty() and str(mini.get("breeder_uid", "")) != "":
		breeder_claimed_by.erase(mini.breeder_uid)
	pending_minigames.erase(player_id)
	var mill_id := str(active_mill_by_player.get(player_id, ""))
	var is_mill := mill_id != ""
	if is_mill:
		active_mill_by_player.erase(player_id)
	var player: Dictionary = players.get(player_id, {})
	if player.is_empty():
		return {"token_bonus": 0, "rewards": [], "rescued": rescued_count, "total": total_pets}
	var rewards: Array = []
	var unrescued := total_pets - rescued_count
	if unrescued > 0:
		var penalty := unrescued * mini(2 + level, 10)
		player.size = maxf(1.0, float(player.size) - float(penalty))
		rewards.append({"type": "penalty", "amount": penalty})
	if rescued_count == 0:
		if is_mill and mill_id != "":
			mill_in_combat.erase(mill_id)
		return {"token_bonus": 0, "rewards": rewards, "rescued": 0, "total": total_pets}
	var success := float(rescued_count) / float(maxi(1, total_pets))
	var full := success >= 1.0
	var level_bonus := (level - 1) * 15
	var token_bonus := (30 + level_bonus + 50) if full else maxi(15, 30 + int(floor(float(level_bonus) * 0.5)) + int(floor(success * 25.0)))
	add_player_money(player_id, token_bonus)
	if match_mode == "teams":
		var team := str(player_teams.get(player_id, ""))
		if team != "":
			team_scores[team] = int(team_scores.get(team, 0)) + rescued_count
	var num_items := (3 if level >= 7 else 2) if full else 1
	var size_amount := 5 + int(floor(float(level) / 2.0))
	for _i in num_items:
		var roll := randf()
		if level >= 7:
			if roll < 0.30:
				player.size = float(player.size) + float(size_amount)
				rewards.append({"type": "size", "amount": size_amount})
			elif roll < 0.55:
				player.speed_boost_until = tick + C.SPEED_BOOST_DURATION_TICKS * 2
				rewards.append({"type": "speed", "amount": 1})
			elif roll < 0.80:
				port_charges[player_id] = int(port_charges.get(player_id, 0)) + 1
				rewards.append({"type": "port", "amount": 1})
			else:
				shelter_port_charges[player_id] = int(shelter_port_charges.get(player_id, 0)) + 1
				rewards.append({"type": "shelter_port", "amount": 1})
		else:
			if roll < 0.4:
				player.size = float(player.size) + float(size_amount)
				rewards.append({"type": "size", "amount": size_amount})
			elif roll < 0.7:
				player.speed_boost_until = tick + C.SPEED_BOOST_DURATION_TICKS * 2
				rewards.append({"type": "speed", "amount": 1})
			else:
				port_charges[player_id] = int(port_charges.get(player_id, 0)) + 1
				rewards.append({"type": "port", "amount": 1})
	if is_mill and mill_id != "":
		mill_in_combat.erase(mill_id)
		if rescued_count == total_pets and breeder_shelters.has(mill_id):
			var mc := int(breeder_shelters[mill_id].get("mill_count", 1))
			breeder_shelters.erase(mill_id)
			var structure := "pet mall" if mc > 1 else "breeder mill"
			announcements.append("%s shut down a Level %d %s!" % [player.display_name, level, structure])
	if level >= 15 and rescued_count == total_pets:
		player_adopt_speed_boosts[player_id] = int(player_adopt_speed_boosts.get(player_id, 0)) + 1
		rewards.append({"type": "adopt_speed", "amount": 1})
	return {"token_bonus": token_bonus, "rewards": rewards, "rescued": rescued_count, "total": total_pets}


func retreat_from_breeder(player_id: String) -> void:
	var mini: Dictionary = pending_minigames.get(player_id, {})
	if mini.is_empty():
		return
	var story_id := str(mini.get("story_id", ""))
	if story_id != "":
		pending_minigames.erase(player_id)
		solo_flow.on_shutdown(self, story_id, false)
		return
	var player: Dictionary = players.get(player_id, {})
	if not bool(mini.get("is_mill", false)) and str(mini.get("breeder_uid", "")) != "":
		var camp: Dictionary = mini.get("camp_data", {})
		if not camp.is_empty():
			var uid := str(mini.breeder_uid)
			breeder_camps[uid] = {"x": camp.x, "y": camp.y, "spawn_tick": camp.spawn_tick, "level": mini.level}
			pickups[uid] = {"id": uid, "x": camp.x, "y": camp.y, "type": C.PICKUP_BREEDER, "level": mini.level}
			if not player.is_empty():
				var dx := float(player.x) - float(camp.x)
				var dy := float(player.y) - float(camp.y)
				var d := sqrt(dx * dx + dy * dy)
				if d > 0.0:
					player.x = clampf(float(player.x) + dx / d * 80.0, 0.0, C.MAP_WIDTH)
					player.y = clampf(float(player.y) + dy / d * 80.0, 0.0, C.MAP_HEIGHT)
				else:
					player.x = clampf(float(player.x) + 80.0, 0.0, C.MAP_WIDTH)
	elif bool(mini.get("is_mill", false)):
		var mill_id := str(mini.get("breeder_shelter_id", active_mill_by_player.get(player_id, "")))
		var mill: Dictionary = breeder_shelters.get(mill_id, {})
		if not player.is_empty() and not mill.is_empty():
			var dx := float(player.x) - float(mill.x)
			var dy := float(player.y) - float(mill.y)
			var d := sqrt(dx * dx + dy * dy)
			if d > 0.0:
				player.x = clampf(float(player.x) + dx / d * 100.0, 0.0, C.MAP_WIDTH)
				player.y = clampf(float(player.y) + dy / d * 100.0, 0.0, C.MAP_HEIGHT)
		if mill_id != "":
			mill_in_combat.erase(mill_id)
		active_mill_by_player.erase(player_id)
	if str(mini.get("breeder_uid", "")) != "":
		breeder_claimed_by.erase(mini.breeder_uid)
	pending_minigames.erase(player_id)
	retreat_cooldown_until[player_id] = tick + C.TICK_RATE * 2


func instant_rescue(player_id: String, _client_cost: int = 0, _client_total: int = 0, _client_level: int = 1, _client_mill: bool = false) -> Dictionary:
	# GameServer instantRescue + client calculateInstantRescueCost.
	# The cost is the live remaining-pet total on this tick. Client numbers are ignored.
	var game: Dictionary = pending_minigames.get(player_id, {})
	if game.is_empty():
		return {"success": false, "reason": "No breeder", "cleared": false, "breeder_ui": true}
	_ensure_breeder_pets(game)
	var level := int(game.level)
	var is_mill := bool(game.get("is_mill", false))
	if not is_mill and level < 3:
		return {"success": false, "reason": "Camp level too low", "cleared": false, "breeder_ui": true}
	if _highest_ally_tier(player_id) < 3:
		return {"success": false, "reason": "Need a tier 3 shelter", "cleared": false, "breeder_ui": true}
	var remaining := _unrescued(game)
	var cost := calculate_instant_rescue_cost(remaining, level)
	if get_player_money(player_id) < cost or not deduct_tokens(player_id, cost):
		return {"success": false, "reason": "Not enough RT", "cleared": false, "cost": cost, "breeder_ui": true}
	var total := int(game.pet_count)
	var result := complete_breeder_minigame(player_id, total, total, level)
	var rescue_bonus := int(result.token_bonus)
	var guaranteed := cost + int(floor(float(cost) * 0.2))
	var extra := maxi(0, guaranteed - rescue_bonus)
	if extra > 0:
		add_player_money(player_id, extra)
	result.token_bonus = rescue_bonus + extra
	result.cost = cost
	result.spent = cost
	result.success = true
	result.cleared = true
	result.breeder_ui = true
	result.money = get_player_money(player_id)
	return result


func _boss_time_limit() -> int:
	return int(round(float(C.BOSS_MODE_TIME_LIMIT_TICKS) * float(diff["boss"]["time_mult"])))


func _boss_tycoon_speed() -> float:
	return C.BOSS_TYCOON_SPEED * float(diff["boss"]["tycoon_speed_mult"])


func _boss_rebuild_ticks(mills_cleared: int) -> int:
	var progress := 1.0 + float(maxi(0, mills_cleared)) * 0.5
	return int(round(float(C.BOSS_TYCOON_REBUILD_TICKS) * float(diff["boss"]["rebuild_mult"]) * progress))


func _boss_ingredient_cost(ingredient: String) -> int:
	var base := int(C.BOSS_INGREDIENT_COSTS.get(ingredient, 10))
	return maxi(1, int(round(float(base) * float(diff["boss"]["ingredient_cost_mult"]))))


func _boss_pet_count(pet_type: int) -> int:
	var base := int(C.BOSS_MILL_PET_COUNTS.get(pet_type, 5))
	return maxi(1, int(round(float(base) * float(diff["boss"]["pet_count_mult"]))))


func _enter_boss_mode() -> void:
	if bool(boss.get("active", false)):
		return
	boss_mode_played = true
	var mall_x := C.MAP_WIDTH / 2.0
	var mall_y := C.MAP_HEIGHT / 2.0
	var mill_types: Array[int] = [0, 1, 2, 3, 4]
	var mills: Array = []
	for i in 5:
		var angle := (float(i) / 5.0) * TAU - PI / 2.0
		var pet_type := mill_types[i]
		var pet_count := _boss_pet_count(pet_type)
		var per: Dictionary = C.BOSS_MILL_RECIPES.get(pet_type, {})
		var recipe := {}
		for ing in per.keys():
			recipe[ing] = int(per[ing]) * pet_count
		mills.append({
			"id": i, "pet_type": pet_type, "pet_count": pet_count, "recipe": recipe,
			"purchased": {}, "completed": false,
			"x": mall_x + cos(angle) * C.BOSS_PETMALL_RADIUS,
			"y": mall_y + sin(angle) * C.BOSS_PETMALL_RADIUS,
		})
	boss = {
		"active": true,
		"start_tick": tick,
		"time_limit": _boss_time_limit(),
		"mills": mills,
		"tycoon_x": mall_x,
		"tycoon_y": mall_y,
		"tycoon_target_mill": randi() % 5,
		"tycoon_move_at": tick + C.BOSS_TYCOON_DWELL_TICKS,
		"mills_cleared": 0,
		"mall_x": mall_x,
		"mall_y": mall_y,
		"player_at_mills": {},
		"player_purchases": {},
		"last_clear_tick": 0,
		"rebuilding_mill": -1,
		"rebuild_start_tick": 0,
		"visited": [],
		"events": [],
		"caught_until": {},
	}
	for p in players.values():
		if not str(p.id).begins_with("cpu-"):
			continue
		var profile: Dictionary = cpu_profiles.get(p.id, {})
		if profile.is_empty() or bool(profile.boss_participant):
			continue
		if match_mode == "teams" or randf() < 0.80:
			profile.boss_participant = true
	announcements.append("BOSS MODE: The Breeder Tycoon has arrived with the PetMall!")
	_log("Boss Mode started. Time limit %d ticks (%.0f s before this difficulty scale was %d)" % [int(boss.time_limit), float(C.BOSS_MODE_TIME_LIMIT_SECONDS), C.BOSS_MODE_TIME_LIMIT_TICKS])


func _update_boss_mode() -> void:
	if not bool(boss.get("active", false)):
		return
	var elapsed := tick - int(boss.start_tick)
	if elapsed >= int(boss.time_limit):
		_end_boss_mode(false)
		return
	if int(boss.mills_cleared) >= 5:
		_end_boss_mode(true)
		return
	_update_boss_proximity()
	_cpu_boss_purchase()
	_update_tycoon()


func _update_boss_proximity() -> void:
	var mills: Array = boss.mills
	var at: Dictionary = boss.player_at_mills
	var purchases: Dictionary = boss.player_purchases
	for p in players.values():
		if eliminated_ids.has(p.id):
			continue
		if _is_cpu(str(p.id)):
			var profile: Dictionary = cpu_profiles.get(p.id, {})
			if profile.is_empty() or not bool(profile.boss_participant):
				continue
			var reentry := int(boss_mill_reentry_cooldown.get(p.id, 0))
			if tick < reentry:
				continue
			if reentry > 0:
				boss_mill_reentry_cooldown.erase(p.id)
		var caught_until := int((boss.caught_until as Dictionary).get(p.id, 0))
		if tick < caught_until:
			continue
		if caught_until > 0:
			(boss.caught_until as Dictionary).erase(p.id)
		var near := -1
		for i in mills.size():
			var mill: Dictionary = mills[i]
			if bool(mill.completed):
				continue
			var reach := C.BOSS_MILL_RADIUS + C.VAN_FIXED_RADIUS
			if _dist_sq(p.x, p.y, mill.x, mill.y) <= reach * reach:
				near = i
				break
		if near >= 0:
			for other_id in at.keys():
				if str(other_id) != str(p.id) and int(at[other_id]) == near:
					near = -1
					break
		var prev := int(at.get(p.id, -1))
		if near >= 0 and prev < 0:
			at[p.id] = near
			purchases[p.id] = {}
			(boss.events as Array).append({"type": "boss_mill_enter", "player_id": p.id, "mill_id": near})
		elif near >= 0 and prev >= 0 and near != prev:
			at[p.id] = near
			purchases[p.id] = {}
			cpu_boss_next_purchase.erase(p.id)
			(boss.events as Array).append({"type": "boss_mill_exit", "player_id": p.id, "mill_id": prev})
			(boss.events as Array).append({"type": "boss_mill_enter", "player_id": p.id, "mill_id": near})
		elif near < 0 and prev >= 0:
			at.erase(p.id)
			purchases.erase(p.id)
			cpu_boss_next_purchase.erase(p.id)
			(boss.events as Array).append({"type": "boss_mill_exit", "player_id": p.id, "mill_id": prev})
	var gone: Array[String] = []
	for pid in at.keys():
		if not players.has(pid):
			gone.append(str(pid))
	for pid in gone:
		at.erase(pid)
		purchases.erase(pid)


func _cpu_boss_purchase() -> void:
	if not bool(boss.get("active", false)):
		return
	for p in players.values():
		if not str(p.id).begins_with("cpu-"):
			continue
		var profile: Dictionary = cpu_profiles.get(p.id, {})
		if profile.is_empty() or not bool(profile.boss_participant):
			continue
		var mill_id := int((boss.player_at_mills as Dictionary).get(p.id, -1))
		if mill_id < 0:
			continue
		var mill: Dictionary = (boss.mills as Array)[mill_id]
		if bool(mill.completed):
			continue
		var complete_tick := int(cpu_boss_next_purchase.get(p.id, 0))
		if complete_tick == 0:
			cpu_boss_next_purchase[p.id] = tick + 100 + randi() % 50
			continue
		if tick < complete_tick:
			continue
		var bought: Dictionary = (boss.player_purchases as Dictionary).get(p.id, {})
		boss.player_purchases[p.id] = bought
		for ing in (mill.recipe as Dictionary).keys():
			bought[ing] = int(mill.recipe[ing])
		submit_boss_meal(str(p.id))
		cpu_boss_next_purchase.erase(p.id)
		if not bool(boss.get("active", false)):
			return


func _pick_random_mill(current_mill: int) -> int:
	var visited: Array = boss.visited
	var pool: Array[int] = []
	for i in 5:
		if i == current_mill:
			continue
		if not visited.has(i):
			pool.append(i)
	if pool.is_empty():
		for i in 5:
			if i != current_mill:
				pool.append(i)
	var chosen: int = pool[randi() % pool.size()]
	visited.append(chosen)
	if visited.size() > 2:
		visited.pop_front()
	return chosen


func _update_tycoon() -> void:
	if not bool(boss.get("active", false)):
		return
	if int(boss.rebuilding_mill) >= 0:
		if tick - int(boss.rebuild_start_tick) >= _boss_rebuild_ticks(int(boss.mills_cleared)):
			var mill: Dictionary = (boss.mills as Array)[int(boss.rebuilding_mill)]
			if bool(mill.completed):
				mill.completed = false
				mill.purchased = {}
				boss.mills_cleared = maxi(0, int(boss.mills_cleared) - 1)
				var rebuilt_id := int(boss.rebuilding_mill)
				var at_rebuild: Dictionary = boss.player_at_mills
				var kicked: Array[String] = []
				for pid in at_rebuild.keys():
					if int(at_rebuild[pid]) == rebuilt_id:
						kicked.append(str(pid))
				for pid in kicked:
					at_rebuild.erase(pid)
					(boss.player_purchases as Dictionary).erase(pid)
					(boss.events as Array).append({"type": "boss_mill_kick", "player_id": pid, "mill_id": rebuilt_id, "reason": "rebuilt"})
				announcements.append("The Breeder Tycoon rebuilt %s!" % str(C.BOSS_MILL_NAMES.get(int(mill.pet_type), "a mill")))
			boss.rebuilding_mill = -1
			boss.tycoon_target_mill = _pick_random_mill(int(boss.tycoon_target_mill))
			boss.tycoon_move_at = tick + C.BOSS_TYCOON_DWELL_TICKS
		_tycoon_catch()
		return
	if tick >= int(boss.tycoon_move_at):
		boss.tycoon_target_mill = _pick_random_mill(int(boss.tycoon_target_mill))
		boss.tycoon_move_at = tick + C.BOSS_TYCOON_DWELL_TICKS
	var target: Dictionary = (boss.mills as Array)[int(boss.tycoon_target_mill)]
	var dx := float(target.x) - float(boss.tycoon_x)
	var dy := float(target.y) - float(boss.tycoon_y)
	var d := sqrt(dx * dx + dy * dy)
	var speed := _boss_tycoon_speed()
	if d > speed:
		boss.tycoon_x = float(boss.tycoon_x) + dx / d * speed
		boss.tycoon_y = float(boss.tycoon_y) + dy / d * speed
	else:
		boss.tycoon_x = target.x
		boss.tycoon_y = target.y
		_tycoon_catch()
		if bool(target.completed) and int(boss.rebuilding_mill) < 0:
			boss.rebuilding_mill = int(boss.tycoon_target_mill)
			boss.rebuild_start_tick = tick


func _tycoon_catch() -> void:
	var target_id := int(boss.tycoon_target_mill)
	var caught: Array[String] = []
	var at: Dictionary = boss.player_at_mills
	for pid in at.keys():
		if int(at[pid]) == target_id:
			caught.append(str(pid))
	if caught.is_empty():
		return
	for pid in caught:
		var bought: Dictionary = (boss.player_purchases as Dictionary).get(pid, {})
		for ing in bought.keys():
			bought[ing] = int(floor(float(bought[ing]) * (1.0 - C.BOSS_CAUGHT_PENALTY)))
			if int(bought[ing]) <= 0:
				bought.erase(ing)
		at.erase(pid)
		(boss.player_purchases as Dictionary).erase(pid)
		boss.caught_until[pid] = tick + C.TICK_RATE * 3
		(boss.events as Array).append({"type": "boss_caught", "player_id": pid, "mill_id": target_id, "purchased": bought.duplicate()})
	announcements.append("Caught by the Breeder Tycoon! You lost half your prepared ingredients!")


func purchase_boss_ingredient(player_id: String, ingredient: String, amount: int) -> Dictionary:
	if not bool(boss.get("active", false)):
		return {"success": false, "message": "Boss mode not active"}
	var mill_id := int((boss.player_at_mills as Dictionary).get(player_id, -1))
	if mill_id < 0:
		return {"success": false, "message": "Not at a mill"}
	var mill: Dictionary = (boss.mills as Array)[mill_id]
	if bool(mill.completed):
		return {"success": false, "message": "Mill completed"}
	var bought: Dictionary = (boss.player_purchases as Dictionary).get(player_id, {})
	boss.player_purchases[player_id] = bought
	var needed := int((mill.recipe as Dictionary).get(ingredient, 0))
	if needed <= 0:
		return {"success": false, "message": "Ingredient not needed"}
	var have := int(bought.get(ingredient, 0))
	var remaining := needed - have
	if remaining <= 0:
		return {"success": false, "message": "Already have enough"}
	var actual := mini(amount, remaining)
	var cost := _boss_ingredient_cost(ingredient) * actual
	if get_player_money(player_id) < cost:
		return {"success": false, "message": "Not enough RT (need %d)" % cost}
	deduct_tokens(player_id, cost)
	bought[ingredient] = have + actual
	return {"success": true, "message": "Purchased %d %s" % [actual, ingredient], "purchased": bought.duplicate()}


func submit_boss_meal(player_id: String) -> Dictionary:
	if not bool(boss.get("active", false)):
		return {"success": false, "message": "Boss mode not active", "rt_bonus": 0, "kp_awarded": false}
	var mill_id := int((boss.player_at_mills as Dictionary).get(player_id, -1))
	if mill_id < 0:
		return {"success": false, "message": "Not at a mill", "rt_bonus": 0, "kp_awarded": false}
	var mill: Dictionary = (boss.mills as Array)[mill_id]
	if bool(mill.completed):
		return {"success": false, "message": "Mill completed", "rt_bonus": 0, "kp_awarded": false}
	var bought: Dictionary = (boss.player_purchases as Dictionary).get(player_id, {})
	for ing in (mill.recipe as Dictionary).keys():
		if int(bought.get(ing, 0)) < int(mill.recipe[ing]):
			return {"success": false, "message": "Need more %s" % ing, "rt_bonus": 0, "kp_awarded": false}
	mill.completed = true
	boss.mills_cleared = int(boss.mills_cleared) + 1
	var at: Dictionary = boss.player_at_mills
	var leaving: Array[String] = []
	for pid in at.keys():
		if int(at[pid]) == mill_id:
			leaving.append(str(pid))
	for pid in leaving:
		at.erase(pid)
		(boss.player_purchases as Dictionary).erase(pid)
		if pid != player_id:
			(boss.events as Array).append({"type": "boss_mill_kick", "player_id": pid, "mill_id": mill_id, "reason": "completed"})
	if int(boss.rebuilding_mill) == mill_id:
		boss.rebuilding_mill = -1
	var rt_bonus := 0
	if int(boss.last_clear_tick) > 0 and tick - int(boss.last_clear_tick) < 750:
		rt_bonus += int(C.BOSS_REWARDS.speed_bonus_rt)
		add_player_money(player_id, rt_bonus)
	boss.last_clear_tick = tick
	var kp := int(boss.mills_cleared) >= 5
	var mill_name := str(C.BOSS_MILL_NAMES.get(int(mill.pet_type), "Mill"))
	announcements.append("%s cleared! (%d/5)" % [mill_name, int(boss.mills_cleared)])
	if kp:
		_end_boss_mode(true)
	return {"success": true, "message": "%s rescued!" % mill_name, "rt_bonus": rt_bonus, "kp_awarded": kp}


func _end_match_on_time_limit() -> void:
	if match_ended_early:
		return
	if bool(boss.get("active", false)):
		_end_boss_mode(int(boss.mills_cleared) >= 5)
		return
	match_ended_early = true
	match_end_at = tick
	_pick_winner(false, 0)
	announcements.append("Time's up! The match has reached its time limit.")
	_log("Match end: time cap. Winner: %s" % winner_id)


func _end_boss_mode(victory: bool) -> void:
	if boss.is_empty():
		return
	var cleared := int(boss.mills_cleared)
	boss.active = false
	var rt_bonus := 0
	if cleared >= 5:
		rt_bonus = int(C.BOSS_REWARDS.full_clear_rt)
	elif cleared >= 3:
		rt_bonus = cleared * int(C.BOSS_REWARDS.partial_clear_rt)
	elif cleared >= 1:
		rt_bonus = cleared * int(C.BOSS_REWARDS.minimal_clear_rt)
	match_ended_early = true
	match_end_at = tick
	if cleared > 0:
		for p in players.values():
			if not _is_cpu(str(p.id)):
				add_player_money(str(p.id), rt_bonus)
		if victory:
			boss_full_clear = true
			announcements.append("VICTORY! All pets rescued from the PetMall! Bonus: %d RT + 1 Karma Point!" % rt_bonus)
		else:
			announcements.append("Time's up! Rescued pets from %d mills. Bonus: %d RT" % [cleared, rt_bonus])
	else:
		announcements.append("You lost the boss! The Breeder Tycoon escaped with all the pets. No boss bonus.")
	_pick_winner(true, cleared)
	# Full solo clear keeps the victory, then the story bridge. Other endings stay on the match-end card.
	if match_mode == "solo" and victory and cleared >= 5:
		solo_flow.continue_after_boss(self)


func solo_skip() -> void:
	solo_flow.skip(self)


func solo_finish() -> void:
	solo_flow.finish(self)


func _is_cpu(id: String) -> bool:
	return id.begins_with("cpu-") or id.begins_with("cpu_")


func _pick_winner(from_boss: bool, mills_cleared: int) -> void:
	# Time cap counts a zero-adoption leader. Boss loss (0 mills) does not.
	# Boss clear prefers a human so a bot does not take the win screen.
	if match_mode == "teams":
		var red := int(team_scores.get("red", 0))
		var blue := int(team_scores.get("blue", 0))
		winning_team = "red" if red >= blue else "blue"
		var best := 0 if from_boss else -1
		winner_id = ""
		for p in players.values():
			if str(player_teams.get(p.id, "")) == winning_team and int(p.total_adoptions) > best:
				best = int(p.total_adoptions)
				winner_id = str(p.id)
		return
	if from_boss and mills_cleared > 0:
		var human_best := -1
		var human := ""
		for p in players.values():
			if _is_cpu(str(p.id)):
				continue
			if int(p.total_adoptions) > human_best:
				human_best = int(p.total_adoptions)
				human = str(p.id)
		if human != "":
			winner_id = human
			return
		var any_best := -1
		winner_id = ""
		for p in players.values():
			if int(p.total_adoptions) > any_best:
				any_best = int(p.total_adoptions)
				winner_id = str(p.id)
		return
	var best := 0 if from_boss else -1
	winner_id = ""
	for p in players.values():
		if int(p.total_adoptions) > best:
			best = int(p.total_adoptions)
			winner_id = str(p.id)


func pop_announcements() -> Array:
	var out := announcements.duplicate()
	announcements.clear()
	return out


func pop_minigame_starts() -> Array:
	var out: Array = []
	for pid in pending_minigames.keys():
		var game: Dictionary = pending_minigames[pid]
		if bool(game.get("start_sent", false)):
			continue
		game.start_sent = true
		var view := breeder_view(str(pid))
		view["player_id"] = pid
		out.append(view)
	return out


func _camp_time_limit(level: int) -> int:
	if level <= 5:
		return 15
	if level <= 9:
		return 30
	if level <= 14:
		return 40
	return 45


func pop_boss_events() -> Array:
	if boss.is_empty():
		return []
	var events: Array = boss.get("events", [])
	var out := events.duplicate()
	boss.events = []
	return out


func boss_state_for(player_id: String) -> Dictionary:
	if not bool(boss.get("active", false)):
		return {}
	var mills_out: Array = []
	for mill in boss.mills:
		mills_out.append({
			"id": mill.id, "pet_type": mill.pet_type, "pet_count": mill.pet_count,
			"recipe": (mill.recipe as Dictionary).duplicate(),
			"completed": mill.completed, "x": mill.x, "y": mill.y,
		})
	return {
		"active": true,
		"start_tick": boss.start_tick,
		"time_limit": boss.time_limit,
		"mills": mills_out,
		"tycoon_x": boss.tycoon_x,
		"tycoon_y": boss.tycoon_y,
		"tycoon_target_mill": boss.tycoon_target_mill,
		"mills_cleared": boss.mills_cleared,
		"mall_x": boss.mall_x,
		"mall_y": boss.mall_y,
		"rebuilding_mill": boss.rebuilding_mill,
		"player_at_mill": int((boss.player_at_mills as Dictionary).get(player_id, -1)),
		"purchased": ((boss.player_purchases as Dictionary).get(player_id, {}) as Dictionary).duplicate(),
		"elapsed": tick - int(boss.start_tick),
	}


func _carried_ids(id_list: Array) -> PackedStringArray:
	var ids := PackedStringArray()
	for pid in id_list:
		ids.append(str(pid))
	return ids


func _carried_types(id_list: Array) -> PackedInt32Array:
	var types := PackedInt32Array()
	for pid in id_list:
		var pet: Dictionary = pets.get(str(pid), {})
		types.append(int(pet.get("pet_type", 0)))
	return types


func _snapshot_breeder_games() -> Dictionary:
	var out := {}
	for pid in pending_minigames.keys():
		out[str(pid)] = breeder_view(str(pid))
	return out


func get_snapshot() -> Dictionary:
	outdoor_stray_count = _outdoor_count()
	var player_out: Array = []
	for p in players.values():
		var allies: Array[String] = []
		for other in players.values():
			if str(other.id) != str(p.id) and _is_ally(str(p.id), str(other.id)):
				allies.append(str(other.id))
		player_out.append({
			"id": p.id,
			"display_name": p.display_name,
			"x": p.x, "y": p.y, "vx": p.vx, "vy": p.vy,
			"size": p.size,
			"total_adoptions": p.total_adoptions,
			"pets_inside_count": (p.pets_inside as Array).size(),
			"money": get_player_money(str(p.id)),
			"speed_boost_until": p.speed_boost_until,
			"shelter_id": str(player_shelter_ids.get(p.id, "")),
			"van_speed": van_speed_upgrades.has(p.id),
			"van_lure": van_lure_players.has(p.id),
			"team": str(player_teams.get(p.id, "")),
			"color": str(player_colors.get(p.id, "")),
			"port_charges": int(port_charges.get(p.id, 0)),
			"shelter_port_charges": int(shelter_port_charges.get(p.id, 0)),
			"adopt_boosts": int(player_adopt_speed_boosts.get(p.id, 0)),
			"allies": allies,
			"eliminated": eliminated_ids.has(p.id),
			"pets_carried_ids": _carried_ids(p.pets_inside),
			"pets_carried_types": _carried_types(p.pets_inside),
		})
	var pet_out: Array = []
	for pet in pets.values():
		if str(pet.inside_shelter_id) != "":
			continue
		pet_out.append({
			"id": pet.id, "x": pet.x, "y": pet.y,
			"vx": pet.vx, "vy": pet.vy, "pet_type": pet.pet_type,
		})
	var shelter_out: Array = []
	for shelter in shelters.values():
		shelter_out.append({
			"id": shelter.id, "owner_id": shelter.owner_id,
			"x": shelter.x, "y": shelter.y,
			"has_adoption_center": shelter.has_adoption_center,
			"has_gravity": shelter.has_gravity,
			"has_advertising": shelter.has_advertising,
			"pets_inside_count": (shelter.pets_inside as Array).size(),
			"pets_carried_ids": _carried_ids(shelter.pets_inside),
			"pets_carried_types": _carried_types(shelter.pets_inside),
			"size": shelter.size, "tier": shelter.tier,
			"total_adoptions": shelter.get("total_adoptions", 0),
		})
	var pickup_out: Array = []
	for u in pickups.values():
		pickup_out.append({"id": u.id, "x": u.x, "y": u.y, "type": u.type, "level": int(u.get("level", 0))})
	var mill_out: Array = []
	for sid in breeder_shelters.keys():
		var s: Dictionary = breeder_shelters[sid]
		mill_out.append({
			"id": sid, "x": s.x, "y": s.y, "level": s.level,
			"size": s.size, "mill_count": int(s.get("mill_count", 1)),
		})
	var event_out: Array = []
	for ev in adoption_events.values():
		event_out.append({
			"id": ev.id, "type": ev.type, "x": ev.x, "y": ev.y,
			"radius": ev.radius, "total_needed": ev.total_needed,
			"total_rescued": ev.total_rescued,
			# drawAdoptionEvent countdown: startTick + durationTicks - tick.
			"start_tick": int(ev.start_tick),
			"duration_ticks": int(ev.duration_ticks),
		})
	var snap := {
		"tick": tick,
		"match_over": is_match_over(),
		"stray_loss": stray_loss,
		"winner_id": winner_id,
		"winning_team": winning_team,
		"boss_full_clear": boss_full_clear,
		"total_outdoor_strays": outdoor_stray_count,
		"total_adoptions": total_match_adoptions,
		"season": C.get_current_season(),
		"mode": match_mode,
		"difficulty": difficulty,
		"players": player_out,
		"pets": pet_out,
		"adoption_zones": adoption_zones.duplicate(true),
		"pickups": pickup_out,
		"shelters": shelter_out,
		"breeder_shelters": mill_out,
		"adoption_events": event_out,
		"team_scores": {"red": int(team_scores.get("red", 0)), "blue": int(team_scores.get("blue", 0))},
		"boss_active": bool(boss.get("active", false)),
		"breeder_minigames": _snapshot_breeder_games(),
	}
	snap.merge(solo_flow.snapshot(self))
	return snap


func is_stray_loss() -> bool:
	return stray_loss


func record_pause() -> void:
	if frozen_at_ms == 0:
		frozen_at_ms = int(Time.get_unix_time_from_system() * 1000.0)


func record_resume() -> void:
	if frozen_at_ms != 0:
		paused_duration_ms += int(Time.get_unix_time_from_system() * 1000.0) - frozen_at_ms
		frozen_at_ms = 0


func get_match_duration_ms() -> int:
	var now := int(Time.get_unix_time_from_system() * 1000.0)
	var origin := match_start_unix_ms if match_start_unix_ms > 0 else now
	if frozen_at_ms != 0:
		return maxi(0, frozen_at_ms - origin - paused_duration_ms)
	return maxi(0, now - origin - paused_duration_ms)


func finished() -> bool:
	if not match_started:
		return false
	return match_ended_early or stray_loss or tick >= match_end_at


const _SAVE_INTS: Array[String] = [
	"tick", "match_start_tick", "match_start_msec", "match_start_unix_ms",
	"paused_duration_ms", "frozen_at_ms", "match_end_at",
	"total_match_adoptions", "last_global_adoption_tick", "scarcity_level",
	"outdoor_stray_count", "pet_id_seq", "pickup_id_seq", "shelter_id_seq",
	"breeder_shelter_seq", "event_id_seq", "cpu_seq", "spawn_pet_at",
	"spawn_pickup_at", "breeder_spawn_count", "breeder_current_level",
	"breeder_wave_count", "last_breeder_wave_tick", "next_breeder_wave_interval",
	"next_adoption_event_tick",
]


func serialize() -> String:
	var state := {}
	for key in _SAVE_INTS:
		state[key] = get(key)
	for key in [
		"match_started", "match_ended_early", "boss_full_clear", "boss_mode_played",
		"stray_loss", "breeder_wave_spawned", "cpu_can_shutdown_breeders",
	]:
		state[key] = bool(get(key))
	for key in ["match_mode", "difficulty", "winner_id", "winning_team"]:
		state[key] = str(get(key))
	for key in [
		"players", "pets", "pickups", "shelters", "adoption_zones", "adoption_events",
		"breeder_camps", "breeder_shelters", "last_adoption_tick", "adopt_speed_until",
		"adopt_speed_used_seconds", "player_adopt_speed_boosts", "grounded_ids",
		"port_charges", "shelter_port_charges", "shelter_tier3_boosts", "player_colors",
		"player_money", "eliminated_ids", "disconnected_ids", "last_ally_pairs",
		"player_shelter_ids", "van_speed_upgrades", "van_lure_players",
		"last_shelter_adopt_tick", "player_teams", "team_scores", "triggered_events",
		"cpu_profiles", "cpu_ids", "cpu_targets", "cpu_retarget_cooldown",
		"cpu_hesitate_till", "cpu_mill_flee_until", "boss_mill_reentry_cooldown",
		"pending_minigames", "cpu_at_breeder", "pending_cpu_breeder", "breeder_claimed_by",
		"cpu_breeder_cooldown", "cpu_shelter_build_cooldown", "cpu_boss_next_purchase",
		"retreat_cooldown_until", "mill_in_combat", "active_mill_by_player",
		"wild_stray_ids", "wild_next_decision", 		"announcements", "boss", "used_bot_names",
	]:
		state[key] = _json_safe(get(key))
	state["solo_chapter"] = _json_safe(solo_flow.export_state())
	return JSON.stringify(state)


func deserialize(json: String) -> bool:
	var parsed = JSON.parse_string(json)
	if typeof(parsed) != TYPE_DICTIONARY:
		return false
	var state: Dictionary = parsed
	for key in _SAVE_INTS:
		if state.has(key):
			set(key, int(state[key]))
	for key in [
		"match_started", "match_ended_early", "boss_full_clear", "boss_mode_played",
		"stray_loss", "breeder_wave_spawned", "cpu_can_shutdown_breeders",
	]:
		if state.has(key):
			set(key, bool(state[key]))
	if state.has("match_mode"):
		set_match_mode(str(state.match_mode))
	if state.has("difficulty"):
		set_difficulty(str(state.difficulty))
	if state.has("winner_id"):
		winner_id = str(state.winner_id)
	if state.has("winning_team"):
		winning_team = str(state.winning_team)
	for key in [
		"players", "pets", "pickups", "shelters", "adoption_zones", "adoption_events",
		"breeder_camps", "breeder_shelters", "last_adoption_tick", "adopt_speed_until",
		"adopt_speed_used_seconds", "player_adopt_speed_boosts", "grounded_ids",
		"port_charges", "shelter_port_charges", "shelter_tier3_boosts", "player_colors",
		"player_money", "eliminated_ids", "disconnected_ids", "last_ally_pairs",
		"player_shelter_ids", "van_speed_upgrades", "van_lure_players",
		"last_shelter_adopt_tick", "player_teams", "team_scores", "triggered_events",
		"cpu_profiles", "cpu_ids", "cpu_targets", "cpu_retarget_cooldown",
		"cpu_hesitate_till", "cpu_mill_flee_until", "boss_mill_reentry_cooldown",
		"pending_minigames", "cpu_at_breeder", "pending_cpu_breeder", "breeder_claimed_by",
		"cpu_breeder_cooldown", "cpu_shelter_build_cooldown", "cpu_boss_next_purchase",
		"retreat_cooldown_until", "mill_in_combat", "active_mill_by_player",
		"wild_stray_ids", "wild_next_decision", "announcements", "boss", "used_bot_names",
	]:
		if state.has(key):
			set(key, state[key])
	if state.has("solo_chapter") and typeof(state.solo_chapter) == TYPE_DICTIONARY:
		solo_flow.restore(state.solo_chapter)
	pet_grid = SpatialGridScript.new(200.0)
	return true


func _json_safe(value):
	match typeof(value):
		TYPE_BOOL, TYPE_FLOAT, TYPE_STRING, TYPE_NIL:
			return value
		TYPE_INT:
			return int(value)
		TYPE_ARRAY:
			var out: Array = []
			for item in value:
				out.append(_json_safe(item))
			return out
		TYPE_DICTIONARY:
			var out := {}
			for k in value.keys():
				out[str(k)] = _json_safe(value[k])
			return out
		_:
			return str(value)

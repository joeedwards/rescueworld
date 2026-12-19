extends SceneTree
## Headless proof: a level-1 camp is the canvas tent (not a pink L1 circle),
## and a solo match with CPU help on spawns bot vans that shut a camp down.
##
## /home/jje/.local/bin/godot --headless --path godot --script res://tests/camp_bot_check.gd

const WorldScript = preload("res://server/world.gd")
const C = preload("res://shared/constants.gd")


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var failed := false
	if not _check_camps():
		failed = true
	if not _check_bots():
		failed = true
	quit(1 if failed else 0)


func _check_camps() -> bool:
	var ok := true
	var src := FileAccess.get_file_as_string("res://client/world_view.gd")
	var start := src.find("func _draw_pickup")
	var end := src.find("func _draw_breeder_camp")
	var body := src.substr(start, end - start)
	if body.find("_draw_breeder_camp") == -1 or body.find("L%d") != -1 or body.find("ff6b6b") != -1:
		push_error("breeder pickup is still the pink L circle")
		ok = false
	else:
		print("CAMP_DRAW_CALL _draw_breeder_camp (pink circle and L%%d removed from _draw_pickup)")
	var view: Node = load("res://client/world_view.gd").new()
	root.add_child(view)
	var summary: Dictionary = view.breeder_camp_summary(1)
	print("CAMP_SUMMARY %s" % summary)
	if bool(summary.pink_circle) or not bool(summary.tent) or int(summary.cages) < 1 or int(summary.pets) < 1 or not bool(summary.fence):
		push_error("level-1 camp is not the canvas tent")
		ok = false
	if str(summary.badge) != "1" or str(summary.label) != "Lv1 ~24RT":
		push_error("level-1 camp label is %s badge %s" % [summary.label, summary.badge])
		ok = false
	if bool(summary.mill_png):
		push_error("camp draw used the mill png")
		ok = false
	var ops: Array = view.breeder_camp_draw_ops(1, Vector2(800, 900))
	var animals := {}
	var tent_peak := Vector2.ZERO
	for op in ops:
		if tent_peak == Vector2.ZERO and str(op.get("role", "")) == "tent" and str(op.get("op", "")) == "poly":
			tent_peak = (op.pts as PackedVector2Array)[1]
		if str(op.get("op", "")) == "pet":
			animals[str(op.animal)] = true
		if str(op.get("op", "")) == "circle" and float(op.get("r", 0.0)) >= 14.0:
			push_error("camp ops still include a large circle")
			ok = false
	print("CAMP_OPS level=1 count=%d tent_peak=%s pets=%s" % [ops.size(), tent_peak, animals.keys()])
	if tent_peak.distance_to(Vector2(800, 894)) > 1.0:
		push_error("tent was not placed on the camp, peak=%s" % tent_peak)
		ok = false
	if animals.is_empty():
		push_error("camp cages have no pet art")
		ok = false
	var loaded := 0
	for tex in view._stray_tex:
		if tex != null:
			loaded += 1
	print("CAMP_PET_TEX %d MILL_TEX %s" % [loaded, view._mill_tex != null])
	if loaded < 4:
		push_error("stray art for camp cages did not load")
		ok = false
	if view._mill_tex == null:
		push_error("breeder-mill.png did not load for mills")
		ok = false
	var marks: Array = GameplayHud.minimap_breeder_ops(12.0, 18.0, 0)
	var brown := false
	var pink_disk := false
	for mark in marks:
		if str(mark.role) == "camp" and str(mark.color.to_html(false)) == "8b4513" and float(mark.r) == 4.0:
			brown = true
		var col: Color = mark.color
		if str(mark.op) == "circle" and float(mark.r) >= 14.0 and col.r > 0.9 and col.b < 0.6:
			pink_disk = true
	print("MINIMAP_CAMP brown=%s pink_disk=%s" % [brown, pink_disk])
	if not brown or pink_disk:
		push_error("minimap camp mark is not the brown breeder dot")
		ok = false
	view.queue_free()
	return ok


func _check_bots() -> bool:
	var ok := true
	var session_src := FileAccess.get_file_as_string("res://match_session.gd")
	if session_src.find("set_cpu_breeder_behavior(cpu_shutdown)") == -1 or session_src.find("menus.get(\"cpu_shutdown_breeders\")") == -1:
		push_error("CPU help checkbox is not on the match request")
		ok = false
	else:
		print("CPU_WIRE checkbox -> rpc_request_match -> set_cpu_breeder_behavior")
	var session: Node = load("res://match_session.gd").new()
	session.match_mode = "solo"
	session.bots_enabled = true
	session.world = WorldScript.new()
	session.world.set_match_mode("solo")
	session.world.set_difficulty("medium")
	session.world.set_cpu_breeder_behavior(true)
	session.world.add_player("p1", "Guest")
	session._spawn_mode_bots()
	session.world.start_match()
	var born := {}
	for id in session.world.cpu_ids.keys():
		born[str(id)] = Vector2(session.world.players[id].x, session.world.players[id].y)
	for _i in 40:
		session.world.tick_world()
	var moved := 0
	for id in born.keys():
		var now := Vector2(session.world.players[id].x, session.world.players[id].y)
		if now.distance_to(born[id]) > 5.0:
			moved += 1
	for _i in 230:
		session.world.tick_world()
	var snap: Dictionary = session.world.get_snapshot()
	var cpu_vans: Array = []
	for p in snap.players:
		if str(p.id).begins_with("cpu-"):
			cpu_vans.append(p)
	var camps := 0
	var camp_pos := Vector2.ZERO
	var camp_id := ""
	for u in snap.pickups:
		if int(u.type) == C.PICKUP_BREEDER:
			camps += 1
			if camp_id == "":
				camp_id = str(u.id)
				camp_pos = Vector2(float(u.x), float(u.y))
	print("SOLO_SNAPSHOT bots=%d moved=%d camps=%d cpu_help=%s" % [cpu_vans.size(), moved, camps, session.world.cpu_can_shutdown_breeders])
	for van in cpu_vans:
		print("CPU_VAN %s x=%.1f y=%.1f" % [van.id, float(van.x), float(van.y)])
	if cpu_vans.size() != 3 or not session.world.cpu_can_shutdown_breeders:
		push_error("solo with CPU help did not spawn 3 bot vans")
		ok = false
	if moved < 1:
		push_error("CPU vans did not drive")
		ok = false
	if camps < 1:
		push_error("level-1 wave spawned no camps")
		ok = false
	else:
		var hunter: String = str(cpu_vans[0].id)
		session.world.players[hunter].size = 60.0
		session.world.add_player_money(hunter, 800)
		session.world.debug_set_player_position(hunter, 400.0, 400.0)
		var built: Dictionary = session.world.build_shelter(hunter)
		print("CPU_SHELTER %s" % built)
		if not bool(built.get("success", false)):
			push_error("CPU could not build the shelter the original AI requires")
			ok = false
		else:
			session.world.debug_set_player_position(hunter, camp_pos.x, camp_pos.y)
			var before := camps
			for _i in 220:
				session.world.tick_world()
			var after := 0
			for u in session.world.get_snapshot().pickups:
				if int(u.type) == C.PICKUP_BREEDER:
					after += 1
			var started: bool = session.world.pending_cpu_breeder.has(hunter) or after < before
			print("CPU_SHUTDOWN hunter=%s camps %d -> %d pending=%s" % [hunter, before, after, session.world.pending_cpu_breeder.has(hunter)])
			if not started:
				push_error("CPU did not start a camp shutdown")
				ok = false
	session.free()
	var ffa: Node = load("res://match_session.gd").new()
	ffa.match_mode = "ffa"
	ffa.bots_enabled = true
	ffa.world = WorldScript.new()
	ffa.world.set_match_mode("ffa")
	ffa.world.set_difficulty("medium")
	ffa.world.add_player("p1", "Host")
	ffa._spawn_mode_bots()
	print("FFA_FILL players=%d" % ffa.world.players.size())
	if ffa.world.players.size() != C.MAX_FFA_PLAYERS:
		push_error("FFA did not fill to %d" % C.MAX_FFA_PLAYERS)
		ok = false
	ffa.free()
	var teams: Node = load("res://match_session.gd").new()
	teams.match_mode = "teams"
	teams.bots_enabled = true
	teams.world = WorldScript.new()
	teams.world.set_match_mode("teams")
	teams.world.set_difficulty("medium")
	teams.world.add_player("p1", "Lead")
	teams.world.set_player_team("p1", "red")
	teams._spawn_mode_bots()
	print("TEAMS_FILL players=%d" % teams.world.players.size())
	if teams.world.players.size() != C.MAX_FFA_PLAYERS:
		push_error("Teams did not fill to %d" % C.MAX_FFA_PLAYERS)
		ok = false
	teams.free()
	return ok

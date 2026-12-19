extends SceneTree
## Headless proof: one tick loop moves a van, and an adoption changes RT and size.
## Run:
## /home/jje/.local/bin/godot --headless --path /srv/www/games/io/rescueworld/godot --script res://server/headless_sim.gd
## Preload keeps this working before Godot's class cache picks up ServerApi.

const ServerApiScript = preload("res://server/server_api.gd")
const C = preload("res://shared/constants.gd")


func _initialize() -> void:
	var failed := _run()
	quit(1 if failed else 0)


func _run() -> bool:
	var failed := false
	var api: ServerApiScript = ServerApiScript.new()
	var pid := api.start_solo_match("Tester", "medium")
	api.world.debug_set_player_position(pid, 400.0, 400.0)
	api.submit_direction(pid, 1, 0, 1)
	var x0: float = float(api.world.players[pid].x)
	api.tick(10)
	var moved: Dictionary = api.snapshot()
	var x1: float = float((moved.vans[0] as Dictionary)["x"])
	if x1 <= x0:
		push_error("van did not move right: %s -> %s" % [x0, x1])
		failed = true
	else:
		print("MOVE_OK x %s -> %s after %d ticks" % [x0, x1, int(moved.tick)])
	api.submit_direction(pid, 0, 0, 2)
	api.world.debug_set_player_position(pid, 800.0, 800.0)
	api.world.debug_spawn_outdoor_pet(800.0, 800.0, C.PET_CAT)
	var size_before: float = float(api.world.players[pid].size)
	var money_before := api.world.get_player_money(pid)
	api.tick(1)
	var carried: int = (api.world.players[pid].pets_inside as Array).size()
	if carried < 1:
		push_error("van did not pick up the stray (carried=%d)" % carried)
		failed = true
	else:
		print("PICKUP_OK carried=%d" % carried)
	var zone: Dictionary = api.snapshot()["zone"]
	api.world.debug_set_player_position(pid, float(zone.x), float(zone.y))
	var adopted := false
	for _i in 80:
		api.tick(1)
		var view: Dictionary = api.snapshot()
		if float(view["size"]) > size_before and int(view["rt"]) > money_before:
			adopted = true
			print("ADOPT_OK size %s -> %s, RT %s -> %s, tick %d" % [size_before, view["size"], money_before, view["rt"], int(view.tick)])
			break
	if not adopted:
		var view2: Dictionary = api.snapshot()
		push_error("adoption did not change size/RT size %s->%s money %s->%s tick %d" % [size_before, view2["size"], money_before, view2["rt"], int(view2.tick)])
		failed = true
	if not _rules_hold(api):
		failed = true
	var teams: ServerApiScript = ServerApiScript.new()
	teams.start_teams_match("RedLead", "red")
	teams.world.team_scores = {"red": 3, "blue": 3}
	teams.world._pick_winner(false, 0)
	if str(teams.world.winning_team) != "red":
		push_error("tie did not go to red: %s" % teams.world.winning_team)
		failed = true
	else:
		print("TEAMS_TIE_OK red")
	var ffa: ServerApiScript = ServerApiScript.new()
	ffa.start_ffa_match("Host", 3, "medium")
	ffa.tick(5)
	if int(ffa.snapshot()["tick"]) != 5 or ffa.world.players.size() != 4:
		push_error("ffa tick players=%d tick=%s" % [ffa.world.players.size(), ffa.snapshot()["tick"]])
		failed = true
	else:
		print("FFA_TICK_OK players=4 tick=5")
	if not failed:
		print("TICK_LOOP_OK")
	return failed


func _rules_hold(api: ServerApiScript) -> bool:
	var ok := true
	if C.SHELTER_SPEED != 280.0:
		push_error("van speed %s" % C.SHELTER_SPEED)
		ok = false
	if C.SHELTER_BUILD_COST != 250 or C.ADOPTION_CENTER_COST != 250:
		push_error("shelter or adoption center cost")
		ok = false
	if C.GRAVITY_COST != 300 or C.ADVERTISING_COST != 200 or C.VAN_SPEED_COST != 150:
		push_error("upgrade costs")
		ok = false
	if C.TOKENS_PER_ADOPTION != 5 or C.SHELTER_TOKENS_PER_ADOPTION != 10 or C.SHELTER_PET_UPKEEP != 2:
		push_error("adoption RT")
		ok = false
	if C.BREEDER_GROWTH_TICKS != 4500 or C.MAX_MATCH_TICKS != 40 * 60 * 25 or C.STRAY_LOSS_COUNT != 2000:
		push_error("match timers or stray loss")
		ok = false
	if C.BOSS_MODE_TIME_LIMIT_TICKS != 180 * 25:
		push_error("boss tick constant")
		ok = false
	if api.world._boss_time_limit() != 4500:
		push_error("medium boss limit %d" % api.world._boss_time_limit())
		ok = false
	else:
		print("BOSS_TIMER_OK medium 4500 ticks (180s, not the 7500-tick comment)")
	api.world.set_difficulty("easy")
	if api.world._boss_time_limit() != int(round(4500.0 * 1.4)):
		push_error("easy boss scale %d" % api.world._boss_time_limit())
		ok = false
	api.world.set_difficulty("hard")
	if api.world._boss_time_limit() != int(round(4500.0 * 0.8)):
		push_error("hard boss scale %d" % api.world._boss_time_limit())
		ok = false
	return ok

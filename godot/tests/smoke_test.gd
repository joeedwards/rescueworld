extends Node
## Headless proof: a solo match ticks, the van moves, and an adoption changes RT and size.
## Run: godot --headless --path godot res://tests/smoke_test.tscn


func _ready() -> void:
	var failed := false
	var world := GameWorld.new()
	world.set_match_mode("solo")
	world.set_difficulty("medium")
	world.add_player("p1", "Tester")
	world.start_match()
	if not world.is_match_started():
		push_error("match did not start")
		get_tree().quit(1)
		return
	world.debug_set_player_position("p1", 400.0, 400.0)
	world.set_input("p1", GameConstants.INPUT_RIGHT, 1)
	var x0: float = world.players["p1"].x
	for _i in 10:
		world.tick_world()
	var x1: float = world.players["p1"].x
	if x1 <= x0:
		push_error("van did not move right: %s -> %s" % [x0, x1])
		failed = true
	else:
		print("MOVE_OK x %s -> %s after %d ticks" % [x0, x1, world.get_tick()])
	world.set_input("p1", 0, 2)
	world.debug_set_player_position("p1", 800.0, 800.0)
	world.debug_spawn_outdoor_pet(800.0, 800.0, GameConstants.PET_CAT)
	var size_before: float = world.players["p1"].size
	var money_before := world.get_player_money("p1")
	world.tick_world()
	var carried: int = (world.players["p1"].pets_inside as Array).size()
	if carried < 1:
		push_error("van did not pick up the stray (carried=%d outdoor=%d)" % [carried, world._outdoor_count()])
		failed = true
	else:
		print("PICKUP_OK carried=%d" % carried)
	world.debug_set_player_position("p1", GameConstants.MAP_WIDTH * 0.5, GameConstants.MAP_HEIGHT * 0.5)
	for _i in 80:
		world.tick_world()
		if world.players["p1"].size > size_before and world.get_player_money("p1") > money_before:
			break
	var size_after: float = world.players["p1"].size
	var money_after := world.get_player_money("p1")
	if size_after <= size_before or money_after <= money_before:
		push_error("adoption did not change size/RT size %s->%s money %s->%s tick %d" % [size_before, size_after, money_before, money_after, world.get_tick()])
		failed = true
	else:
		print("ADOPT_OK size %s -> %s, RT %s -> %s, tick %d, season %s" % [size_before, size_after, money_before, money_after, world.get_tick(), GameConstants.get_current_season()])
	# Boss timer the tick actually scales. Medium timeMult is 1, so 180s * 25 = 4500.
	var limit := world._boss_time_limit()
	if limit != GameConstants.BOSS_MODE_TIME_LIMIT_TICKS:
		push_error("medium boss limit %d != %d" % [limit, GameConstants.BOSS_MODE_TIME_LIMIT_TICKS])
		failed = true
	else:
		print("BOSS_TIMER_OK medium limit %d ticks (180s, not the 7500-tick comment)" % limit)
	print("TICK_LOOP_OK tick=%d outdoor=%d" % [world.get_tick(), world._outdoor_count()])
	get_tree().quit(1 if failed else 0)

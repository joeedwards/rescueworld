extends SceneTree
## Headless proof of the original breeder-camp feeding rules.
## Correct food (chicken on a dog) clears the camp. Wrong food (apple) does not.
## Instant clear spends calculateInstantRescueCost from the live tick, not a guessed per-pet price.
##
## /home/jje/.local/bin/godot --headless --path godot --script res://tests/camp_feed_check.gd

const WorldScript = preload("res://server/world.gd")
const C = preload("res://shared/constants.gd")
const _SessionParse = preload("res://match_session.gd")


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var failed := false
	if not _check_foods():
		failed = true
	if not _check_level4_meal():
		failed = true
	if not _check_instant():
		failed = true
	if not _check_ui_uses_tick_cost():
		failed = true
	if not _check_drive():
		failed = true
	quit(1 if failed else 0)


func _engage(level: int, tier3: bool) -> Object:
	var world = WorldScript.new()
	world.set_match_mode("solo")
	world.set_difficulty("medium")
	world.set_cpu_breeder_behavior(false)
	world.add_player("p1", "Tester", 4000, 0, 1 if tier3 else 0)
	world.players["p1"].size = 60.0
	world.players["p1"].x = 400.0
	world.players["p1"].y = 400.0
	world.start_match()
	var built: Dictionary = world.build_shelter("p1")
	if not bool(built.get("success", false)):
		push_error("shelter build failed: %s" % str(built.get("reason", "")))
		return null
	world.debug_set_player_position("p1", 400.0, 400.0)
	world.breeder_camps["camp-test"] = {"x": 400.0, "y": 400.0, "spawn_tick": world.tick, "level": level}
	world.pickups["camp-test"] = {"id": "camp-test", "x": 400.0, "y": 400.0, "type": C.PICKUP_BREEDER, "level": level}
	world.tick_world()
	return world


func _check_foods() -> bool:
	var ok := true
	var world = _engage(1, false)
	if world == null or not world.pending_minigames.has("p1"):
		push_error("level-1 camp did not open a minigame")
		return false
	var game: Dictionary = world.pending_minigames["p1"]
	game.pets = [{"type": "dog", "rescued": false}]
	game.pet_count = 1
	var view: Dictionary = world.breeder_view("p1")
	var foods: Array = view.get("foods", [])
	var offered: Array = []
	for food in foods:
		offered.append("%s:%d" % [str(food.get("id", "")), int(food.get("cost", 0))])
	print("FOODS %s" % ", ".join(offered))
	var expect := ["apple:5", "carrot:8", "chicken:15", "seeds:5"]
	if offered != expect:
		push_error("level-1 foods are %s" % offered)
		ok = false
	if world.check_meal_match(["carrot", "chicken"], "dog", 3) != true or world.check_meal_match(["apple", "seeds"], "dog", 3) != false:
		push_error("meal recipes do not match MEAL_RECIPES")
		ok = false
	var before: int = world.get_player_money("p1")
	var wrong: Dictionary = world.use_breeder_food("p1", "apple", 0)
	var after_wrong: int = world.get_player_money("p1")
	var pet_rescued := bool(world.pending_minigames["p1"].pets[0].rescued)
	print("WRONG_FOOD food=apple spent=%s cleared=%s rescued=%s rt %d->%d" % [str(wrong.get("spent", "")), str(wrong.get("cleared", "")), pet_rescued, before, after_wrong])
	if bool(wrong.get("cleared", false)) or pet_rescued or world.breeder_camp_cleared("camp-test"):
		push_error("apple cleared the dog camp")
		ok = false
	if int(wrong.get("spent", 0)) != int(C.FOOD_COSTS.apple) or after_wrong != before - int(C.FOOD_COSTS.apple):
		push_error("wrong food did not spend the apple cost")
		ok = false
	var before_right: int = world.get_player_money("p1")
	var right: Dictionary = world.use_breeder_food("p1", "chicken", 0)
	var after_right: int = world.get_player_money("p1")
	print("RIGHT_FOOD food=chicken spent=%s cleared=%s camp_cleared=%s bonus=%s rt %d->%d" % [str(right.get("spent", "")), str(right.get("cleared", "")), world.breeder_camp_cleared("camp-test"), str(right.get("token_bonus", "")), before_right, after_right])
	if not bool(right.get("cleared", false)) or not world.breeder_camp_cleared("camp-test"):
		push_error("chicken did not clear the dog camp")
		ok = false
	if int(right.get("spent", 0)) != int(C.FOOD_COSTS.chicken):
		push_error("right food did not spend the chicken cost")
		ok = false
	if after_right != before_right - int(C.FOOD_COSTS.chicken) + int(right.get("token_bonus", 0)):
		push_error("right-food RT change is not cost plus the rescue bonus")
		ok = false
	if world.pending_minigames.has("p1") or world.pickups.has("camp-test") or world.breeder_camps.has("camp-test"):
		push_error("cleared camp is still on the map or in a minigame")
		ok = false
	return ok


func _check_instant() -> bool:
	var ok := true
	var world = _engage(3, true)
	if world == null or not world.pending_minigames.has("p1"):
		push_error("level-3 camp did not open a minigame")
		return false
	var game: Dictionary = world.pending_minigames["p1"]
	var remaining := 0
	for pet in game.pets:
		if not bool(pet.get("rescued", false)):
			remaining += 1
	var level := int(game.level)
	# client/src/main.ts calculateInstantRescueCost: remaining * ingredients * avg.
	# Level 3 uses 2 ingredients at 8 RT. The old UI guessed 10 RT per pet.
	var ingredients := 2
	var avg := 8
	var expected := remaining * ingredients * avg
	var guessed := remaining * 10
	var before: int = world.get_player_money("p1")
	var result: Dictionary = world.instant_rescue("p1", 1, 999, 1, false)
	var after: int = world.get_player_money("p1")
	print("INSTANT level=%d remaining=%d cost=%s expected=%d guessed=%d cleared=%s camp_cleared=%s rt %d->%d" % [level, remaining, str(result.get("cost", "")), expected, guessed, str(result.get("cleared", "")), world.breeder_camp_cleared("camp-test"), before, after])
	if int(result.get("cost", -1)) != expected:
		push_error("instant clear charged %s, live cost is %d" % [str(result.get("cost", "")), expected])
		ok = false
	if int(result.get("cost", -1)) == guessed or int(result.get("cost", -1)) == 1:
		push_error("instant clear used a guessed cost")
		ok = false
	if not bool(result.get("cleared", false)) or not world.breeder_camp_cleared("camp-test"):
		push_error("instant clear did not clear the camp")
		ok = false
	if after != before - int(result.get("cost", 0)) + int(result.get("token_bonus", 0)):
		push_error("instant RT change is not the live cost plus the rescue bonus")
		ok = false
	if int(world._highest_ally_tier("p1")) < 3:
		push_error("instant path ran without a tier 3 shelter")
		ok = false
	return ok


func _check_ui_uses_tick_cost() -> bool:
	var ui: Control = load("res://ui/breeder_minigame.gd").new()
	root.add_child(ui)
	var foods: Array = [
		{"id": "apple", "name": "Apple", "icon": "Apple", "cost": 5},
		{"id": "carrot", "name": "Carrot", "icon": "Carrot", "cost": 8},
		{"id": "chicken", "name": "Chicken", "icon": "Chicken", "cost": 15},
		{"id": "seeds", "name": "Seeds", "icon": "Seeds", "cost": 5},
	]
	ui.open_from_server({
		"level": 3,
		"is_mill": false,
		"mill_count": 1,
		"pet_count": 2,
		"pets": [{"type": "dog", "rescued": false}, {"type": "cat", "rescued": false}],
		"instant_cost": 77,
		"instant_available": true,
		"min_rt": 20,
		"ingredient_count": 2,
		"time_left": 15,
		"foods": foods,
		"ingredients": [],
	}, 500)
	var text := str(ui.instant_button_text())
	var ids: Array = ui.visible_food_ids()
	print("UI_BUTTON %s foods=%s" % [text, ids])
	var ok := true
	if text.find("(77 RT)") == -1:
		push_error("instant button did not show the tick cost")
		ok = false
	if ids != ["apple", "carrot", "chicken", "seeds"]:
		push_error("minigame offered %s" % ids)
		ok = false
	if not ui.icons_valid():
		push_error("camp tiles have no picture")
		ok = false
	ui.apply_result({
		"view": {
			"ui_rev": 2,
			"ingredient_count": 2,
			"ingredients": ["apple", "carrot"],
			"pets": [{"type": "dog", "rescued": false}, {"type": "cat", "rescued": false}],
			"foods": foods,
			"time_left": 10,
			"instant_cost": 77,
			"instant_available": true,
		},
	})
	ui.apply_live({
		"ui_rev": 0,
		"ingredient_count": 2,
		"ingredients": [],
		"pets": [{"type": "dog", "rescued": false}, {"type": "cat", "rescued": false}],
		"foods": foods,
		"time_left": 9,
		"instant_cost": 77,
		"instant_available": true,
	}, 500)
	var kept: Array = ui._view.get("ingredients", [])
	if kept != ["apple", "carrot"]:
		push_error("stale snapshot wiped the meal: %s" % kept)
		ok = false
	ui.apply_result({
		"timed_out": true,
		"cleared": false,
		"rescued": 0,
		"total": 2,
		"rewards": [{"type": "penalty", "amount": 18}],
	})
	if not ui.visible or not ui.blocks_drive():
		push_error("time-up result did not stay on screen")
		ok = false
	ui.press_continue()
	if ui.visible or ui.blocks_drive():
		push_error("Continue did not dismiss the camp panel")
		ok = false
	ui.queue_free()
	return ok


func _check_level4_meal() -> bool:
	var ok := true
	var world = _engage(4, false)
	if world == null or not world.pending_minigames.has("p1"):
		push_error("level-4 camp did not open a minigame")
		return false
	var game: Dictionary = world.pending_minigames["p1"]
	game.pets = [{"type": "horse", "rescued": false}, {"type": "dog", "rescued": false}]
	game.pet_count = 2
	if world.get_required_ingredients(4) != 2:
		push_error("level 4 is not a two-ingredient meal")
		ok = false
	var before: int = world.get_player_money("p1")
	world.use_breeder_food("p1", "chicken", -1)
	world.use_breeder_food("p1", "carrot", -1)
	var wrong: Dictionary = world.serve_breeder_meal("p1", 0)
	var after_wrong: int = world.get_player_money("p1")
	var horse_rescued := bool(world.pending_minigames["p1"].pets[0].rescued)
	print("LEVEL4_WRONG spent_rt %d->%d rescued=%s cleared=%s" % [before, after_wrong, horse_rescued, str(wrong.get("cleared", ""))])
	if horse_rescued or bool(wrong.get("cleared", false)) or not bool(wrong.get("fed_wrong", false)):
		push_error("chicken+carrot freed the horse")
		ok = false
	if after_wrong != before - int(C.FOOD_COSTS.chicken) - int(C.FOOD_COSTS.carrot):
		push_error("wrong meal did not spend both ingredients")
		ok = false
	var before_right: int = world.get_player_money("p1")
	world.use_breeder_food("p1", "apple", -1)
	var held: Dictionary = world.use_breeder_food("p1", "carrot", -1)
	if bool(world.pending_minigames["p1"].pets[0].rescued):
		push_error("meal rescued the horse before the pet was selected")
		ok = false
	if (world.pending_minigames["p1"].ingredients as Array).size() != 2:
		push_error("finished meal was dropped before the pet click: %s" % held)
		ok = false
	var fed: Dictionary = world.serve_breeder_meal("p1", 0)
	var after_right: int = world.get_player_money("p1")
	print("LEVEL4_HORSE fed_ok=%s cleared=%s rt %d->%d" % [str(fed.get("fed_ok", "")), str(fed.get("cleared", "")), before_right, after_right])
	if not bool(world.pending_minigames["p1"].pets[0].rescued) or bool(fed.get("cleared", false)):
		push_error("apple+carrot did not free only the horse")
		ok = false
	if after_right != before_right - int(C.FOOD_COSTS.apple) - int(C.FOOD_COSTS.carrot):
		push_error("right meal did not spend apple and carrot")
		ok = false
	world.use_breeder_food("p1", "chicken", -1)
	world.use_breeder_food("p1", "carrot", -1)
	var done: Dictionary = world.serve_breeder_meal("p1", 1)
	print("LEVEL4_CLEAR cleared=%s camp=%s" % [str(done.get("cleared", "")), world.breeder_camp_cleared("camp-test")])
	if not bool(done.get("cleared", false)) or not world.breeder_camp_cleared("camp-test"):
		push_error("freeing both pets did not clear the level-4 camp")
		ok = false
	if world.pending_minigames.has("p1"):
		push_error("cleared level-4 camp left the minigame open")
		ok = false
	return ok


func _check_drive() -> bool:
	var ok := true
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.pressed = true
	mouse.position = Vector2(40, 40)
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	touch.index = 0
	touch.position = Vector2(40, 40)
	if _SessionParse.is_drive_stick_event(mouse) or not _SessionParse.is_drive_stick_event(touch):
		push_error("desktop click was treated as the touch stick")
		ok = false
	var keys := GameConstants.INPUT_UP | GameConstants.INPUT_LEFT
	var stick := GameConstants.INPUT_RIGHT
	if ClientInputDriver.combine_drive_flags(keys, stick) != keys:
		push_error("touch stick replaced the keyboard")
		ok = false
	if ClientInputDriver.combine_drive_flags(0, stick) != stick:
		push_error("touch stick did not drive when the keyboard was up")
		ok = false
	var driver := ClientInputDriver.new()
	root.add_child(driver)
	var down := InputEventKey.new()
	down.physical_keycode = KEY_W
	down.keycode = KEY_W
	down.pressed = true
	Input.parse_input_event(down)
	Input.flush_buffered_events()
	var flags := driver.movement_flags()
	print("DRIVE_KEY flags=%d" % flags)
	if flags & GameConstants.INPUT_UP == 0:
		push_error("W did not set the up flag")
		ok = false
	var up := InputEventKey.new()
	up.physical_keycode = KEY_W
	up.keycode = KEY_W
	up.pressed = false
	Input.parse_input_event(up)
	Input.flush_buffered_events()
	driver.queue_free()
	return ok

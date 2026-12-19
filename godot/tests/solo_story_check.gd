extends SceneTree
## Skip ends the opening and starts solo. A PetMall full clear advances to
## Saturday on the Parkway instead of stopping on the match-end card.


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var failed := false
	if not await _skip_paths():
		failed = true
	if not _boss_advances():
		failed = true
	if not await _skip_starts_solo():
		failed = true
	if failed:
		push_error("SOLO_STORY_FAIL")
		quit(1)
		return
	print("SOLO_STORY_OK")
	quit(0)


func _skip_paths() -> bool:
	var play = load("res://story/story_playback.gd").new()
	root.add_child(play)
	var hits: Array = []
	play.finished.connect(func() -> void: hits.append("esc"))
	play.play_intro()
	if not play.visible or play.skip_button.text != "Skip":
		push_error("intro did not show a Skip button")
		return false
	var key := InputEventKey.new()
	key.pressed = true
	key.keycode = KEY_ESCAPE
	play._unhandled_input(key)
	if play.playing or play.visible or hits.size() != 1:
		push_error("Esc did not end the intro")
		return false
	print("INTRO_ESC_OK")
	play.queue_free()
	var tapped = load("res://story/story_playback.gd").new()
	root.add_child(tapped)
	var taps: Array = []
	tapped.finished.connect(func() -> void: taps.append("button"))
	tapped.play_intro()
	tapped.skip_button.pressed.emit()
	if tapped.playing or taps.size() != 1:
		push_error("Skip button did not end the intro")
		return false
	print("INTRO_BUTTON_OK")
	tapped.queue_free()
	return true


func _boss_advances() -> bool:
	var world := GameWorld.new()
	world.set_match_mode("solo")
	world.set_difficulty("medium")
	world.add_player("p1", "Ada")
	world.start_match()
	world.boss = {"active": true, "mills_cleared": 5, "events": []}
	world._end_boss_mode(true)
	var snap: Dictionary = world.get_snapshot()
	if bool(snap.get("match_over", true)):
		push_error("boss win still ended the match")
		return false
	if int(snap.get("solo_chapter", 0)) != 2:
		push_error("boss win did not advance to level 2")
		return false
	if str(snap.get("solo_level_name", "")) != "Saturday on the Parkway":
		push_error("level 2 name mismatch: %s" % str(snap.get("solo_level_name", "")))
		return false
	if str(snap.get("solo_beat", "")) != "bridge":
		push_error("bridge did not start")
		return false
	if world.finished():
		push_error("story continuation was treated as a finished match")
		return false
	print("BOSS_ADVANCES %s" % str(snap.get("solo_level_name", "")))
	var ffa := GameWorld.new()
	ffa.set_match_mode("ffa")
	ffa.add_player("p1", "Ada")
	ffa.start_match()
	ffa.boss = {"active": true, "mills_cleared": 5, "events": []}
	ffa._end_boss_mode(true)
	if not ffa.is_match_over():
		push_error("ffa boss win no longer ends")
		return false
	print("FFA_BOSS_ENDS")
	world.solo_skip()
	if str(world.solo_flow.beat) != "leadin" or world.solo_flow.chapter != 2:
		push_error("bridge skip did not enter level 2")
		return false
	world.solo_skip()
	if str(world.solo_flow.beat) != "play":
		push_error("lead-in skip did not start the clock")
		return false
	world.solo_flow.clock = 0.01
	world.solo_flow.tick(world)
	if str(world.solo_flow.beat) != "loss_lines" or world.solo_flow.chapter != 2:
		push_error("Saturday clock did not retry level 2")
		return false
	world.solo_skip()
	world.solo_skip()
	for pet in world.solo_flow.pets:
		pet.delivered = true
	for van in world.solo_flow.vans:
		van.down = true
	world.solo_flow.last_delivery_by = "p1"
	world.solo_flow.tick(world)
	if str(world.solo_flow.beat) != "win_lines":
		push_error("parkway win did not fire")
		return false
	world.solo_skip()
	if world.solo_flow.chapter != 3 or str(world.solo_flow.level_name) != "The One-Day Outlet":
		push_error("level 3 name mismatch: %s" % world.solo_flow.level_name)
		return false
	world.solo_skip()
	for carrier in world.solo_flow.carriers:
		carrier.open = true
	world.solo_flow.pets.clear()
	var human: Dictionary = world.players["p1"]
	human.x = float(world.solo_flow.geo.pad_x)
	human.y = float(world.solo_flow.geo.pad_y)
	human.prev_x = human.x
	human.prev_y = human.y
	world.solo_flow.pad_time = 5.0
	world.solo_flow.tick(world)
	if str(world.solo_flow.beat) != "win_lines" or world.solo_flow.chapter != 3:
		push_error("outlet stamp did not win")
		return false
	world.solo_skip()
	if world.solo_flow.chapter != 4 or str(world.solo_flow.level_name) != "Ribbon Day":
		push_error("level 4 name mismatch: %s" % world.solo_flow.level_name)
		return false
	world.solo_skip()
	for pet in world.solo_flow.pets:
		pet.delivered = true
	world.solo_flow.booth_packed = true
	var ribbon := float(world.solo_flow.geo.ribbon_y)
	human.x = (float(world.solo_flow.geo.ribbon_x1) + float(world.solo_flow.geo.ribbon_x2)) * 0.5
	human.y = ribbon + 8.0
	human.prev_y = human.y
	human.last_input_flags = GameConstants.INPUT_UP
	world.solo_flow.tick(world)
	if str(world.solo_flow.beat) != "closing":
		push_error("ribbon did not open the foundation, beat=%s" % world.solo_flow.beat)
		return false
	print("LEVELS Saturday on the Parkway | The One-Day Outlet | Ribbon Day")
	return true


func _skip_starts_solo() -> bool:
	var match: Node = load("res://scenes/client.tscn").instantiate()
	root.add_child(match)
	var menus: Node = null
	for _i in 30:
		await process_frame
		menus = match.find_child("PlayerMenus", true, false)
		if menus != null:
			break
	if menus == null:
		push_error("client menu missing")
		return false
	var landing := menus.find_child("LandingPlay", true, false)
	var solo := menus.find_child("Solo", true, false)
	var play := menus.find_child("ModePlay", true, false)
	if landing == null or solo == null or play == null:
		push_error("solo menu buttons missing")
		return false
	landing.pressed.emit()
	await process_frame
	solo.pressed.emit()
	await process_frame
	play.pressed.emit()
	await process_frame
	var skip := match.find_child("StorySkip", true, false)
	if skip == null or not skip.visible or str(skip.text) != "Skip":
		push_error("Skip was not on the opening")
		return false
	if str(match.get("my_id")) != "":
		push_error("solo started before Skip")
		return false
	skip.pressed.emit()
	var frames := 0
	while str(match.get("my_id")) == "" and frames < 500:
		await process_frame
		frames += 1
	if str(match.get("my_id")) == "":
		push_error("Skip did not start solo")
		return false
	var view: Node = match.get("world_view")
	var snap: Dictionary = view.get("snap") if view != null else {}
	print("SKIP_STARTS_SOLO id=%s mode=%s" % [str(match.get("my_id")), str(snap.get("mode", ""))])
	if str(snap.get("mode", "")) != "" and str(snap.get("mode", "")) != "solo":
		push_error("Skip joined %s" % str(snap.get("mode", "")))
		return false
	return true

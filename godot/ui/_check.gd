extends SceneTree
## Loads the menus and checks the four signals the match will connect.


func _init() -> void:
	call_deferred("_check")


func _check() -> void:
	var exit_code := 1
	var menus: Node = load("res://ui/menus.tscn").instantiate()
	root.add_child(menus)
	var wanted: PackedStringArray = ["start_solo", "start_ffa", "start_teams", "build_requested"]
	var found: PackedStringArray = []
	for entry in menus.get_signal_list():
		var signal_name := str(entry["name"])
		if signal_name in wanted:
			found.append(signal_name)
	print("signals ", " ".join(found))
	var problems: PackedStringArray = []
	for signal_name in wanted:
		if signal_name not in found:
			problems.append("missing " + signal_name)
	if menus.get_script() == null:
		problems.append("menus script did not parse")
	if problems.is_empty():
		var hits: Array[String] = []
		menus.start_solo.connect(func(nick: String) -> void: hits.append("solo:" + nick))
		menus.start_ffa.connect(func(nick: String) -> void: hits.append("ffa:" + nick))
		menus.start_teams.connect(func(nick: String) -> void: hits.append("teams:" + nick))
		menus.build_requested.connect(func(item: String) -> void: hits.append("build:" + item))
		menus.find_child("LandingPlay", true, false).emit_signal("pressed")
		menus.find_child("ModePlay", true, false).emit_signal("pressed")
		menus.find_child("Solo", true, false).emit_signal("pressed")
		menus.find_child("ModePlay", true, false).emit_signal("pressed")
		menus.find_child("Nick", true, false).text = "Paws"
		menus.find_child("Teams", true, false).emit_signal("pressed")
		menus.find_child("ModePlay", true, false).emit_signal("pressed")
		if hits.slice(0, 3) != ["ffa:Guest", "solo:Guest", "teams:Paws"]:
			problems.append("starts " + " ".join(hits))
		menus.set_in_match(true)
		var ev := InputEventKey.new()
		ev.pressed = true
		ev.keycode = KEY_E
		menus._unhandled_input(ev)
		menus.find_child("ShelterButton", true, false).emit_signal("pressed")
		menus.find_child("AdoptionButton", true, false).emit_signal("pressed")
		menus.find_child("GravityButton", true, false).emit_signal("pressed")
		menus.find_child("AdvertisingButton", true, false).emit_signal("pressed")
		menus.find_child("VanSpeedButton", true, false).emit_signal("pressed")
		var got := " ".join(hits.slice(3))
		if got != "build:shelter build:adoption_center build:gravity build:advertising build:van_speed":
			problems.append("builds " + got)
	if problems.is_empty():
		print("UI_CHECK_OK")
		exit_code = 0
	else:
		for problem in problems:
			push_error(problem)
		print("UI_CHECK_FAIL")
	quit(exit_code)

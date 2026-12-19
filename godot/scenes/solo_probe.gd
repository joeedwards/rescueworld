extends SceneTree
## Headless glue check. Loads the client scene, confirms the menu, then asks
## the already-running dedicated server for a solo match and waits for a van.


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var match: Node = load("res://scenes/client.tscn").instantiate()
	root.add_child(match)
	await process_frame
	var menus := match.get_node_or_null("UI/PlayerMenus")
	if menus == null or not menus.has_signal("start_solo"):
		push_error("client scene has no PlayerMenus")
		quit(1)
		return
	print("CLIENT_MENU_READY")
	menus.start_solo.emit("Probe")
	var skip := match.find_child("StorySkip", true, false)
	if skip is BaseButton and skip.visible:
		skip.pressed.emit()
	var frames := 0
	while str(match.get("my_id")) == "" and frames < 400:
		await process_frame
		frames += 1
	var my_id := str(match.get("my_id"))
	if my_id == "":
		push_error("solo join timed out")
		quit(1)
		return
	print("SOLO_JOINED %s" % my_id)
	var view: Node = match.get("world_view")
	frames = 0
	while frames < 200:
		await process_frame
		frames += 1
		var snap: Dictionary = view.get("snap")
		for p in snap.get("players", []):
			if typeof(p) != TYPE_DICTIONARY:
				continue
			if str(p.get("id", "")) != my_id:
				continue
			print("SOLO_VAN x=%.1f y=%.1f size=%s rt=%s" % [float(p.get("x", 0)), float(p.get("y", 0)), p.get("size", 0), p.get("money", 0)])
			quit(0)
			return
	push_error("snapshot had no van for %s" % my_id)
	quit(1)

extends SceneTree
## Phone Options panel height, wait countdown text, guest null names, and notice width.
## Run: godot --headless --path godot --script res://tests/options_wait_font_check.gd

func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var failed := false
	root.size = Vector2i(390, 844)
	var hud: CanvasLayer = load("res://client/gameplay_hud.gd").new()
	root.add_child(hud)
	hud.visible = true
	await process_frame
	await process_frame
	if hud.has_method("_apply_layout"):
		hud.call("_apply_layout")
	await process_frame
	var options: Button = hud.find_child("Options", true, false) as Button
	var settings: Control = null
	var root_hud := hud.find_child("HudRoot", true, false)
	if root_hud != null:
		for child in root_hud.get_children():
			if child is PanelContainer:
				settings = child
	if options == null or settings == null:
		push_error("options or settings missing")
		failed = true
	else:
		options.pressed.emit()
		await process_frame
		if hud.has_method("_apply_layout"):
			hud.call("_apply_layout")
		await process_frame
		print("SETTINGS_SIZE ", settings.size, " visible ", settings.visible)
		if not settings.visible:
			push_error("options did not open settings")
			failed = true
		elif settings.size.y < 160.0:
			push_error("phone settings panel collapsed to %s" % settings.size.y)
			failed = true
		else:
			print("OPTIONS_PANEL ok")
	if hud.has_method("notice_rect"):
		var spec: Dictionary = hud.notice_rect()
		var view := root.get_visible_rect().size
		print("NOTICE_RECT ", spec, " view ", view)
		if float(spec.get("w", 0.0)) > view.x - 120.0:
			push_error("notice still runs under the minimap: %s" % spec.get("w"))
			failed = true
		else:
			print("NOTICE_WIDTH ok")
	var wait_line := MatchDirector.wait_notice(1, 9.2)
	print("WAIT_LINE ", wait_line)
	if wait_line != "Waiting for players (1) — start in 10s":
		push_error("wait notice did not ceil remaining seconds")
		failed = true
	elif MatchDirector.wait_notice(2, 4.0) != "Waiting for players (2) — start in 4s":
		push_error("wait notice player count stuck")
		failed = true
	else:
		print("WAIT_NOTICE ok")
	var landing: Control = load("res://ui/landing.tscn").instantiate()
	root.add_child(landing)
	await process_frame
	if landing.has_method("_apply_auth"):
		landing.call("_apply_auth", "{\"displayName\":null,\"signedIn\":false,\"userId\":null}")
		var nick := landing.get_node("%Nick") as LineEdit
		var profile := landing.get_node("%ProfileName") as Label
		print("GUEST_NAME nick=", nick.text, " profile=", profile.text)
		if nick.text == "<null>" or profile.text == "<null>":
			push_error("guest auth still writes <null>")
			failed = true
		elif landing.has_method("nickname") and str(landing.call("nickname")) == "<null>":
			push_error("nickname() still returns <null>")
			failed = true
		else:
			print("GUEST_NAME ok")
	var font: Font = UiStyle.regular()
	print("FONT ", font, " class ", font.get_class() if font else "null")
	if font == null or font is SystemFont:
		push_error("UI font is still a SystemFont")
		failed = true
	else:
		print("FONT ok")
	if failed:
		quit(1)
		return
	print("OPTIONS_WAIT_FONT_CHECK ok")
	quit(0)

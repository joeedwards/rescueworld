extends SceneTree
## Headless proof that the build menu sits between the HUD bars.
## The card rect stays inside the viewport minus the measured top and bottom
## bars, and the Van Speed button's bottom stays above the bottom bar.
## Run: godot --headless --path godot --script res://tests/build_menu_fit_check.gd

func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var failed := false
	root.size = Vector2i(1280, 720)
	await process_frame
	await process_frame
	var hud: CanvasLayer = load("res://client/gameplay_hud.gd").new()
	root.add_child(hud)
	var menu: Control = load("res://ui/build_menu.tscn").instantiate()
	menu.theme = load("res://ui/ui_style.gd").theme()
	menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu.show()
	root.add_child(menu)
	for _i in 8:
		await process_frame
	var vp: Vector2 = menu.get_viewport().get_visible_rect().size
	var bars := _bars(hud)
	if bars.is_empty():
		push_error("HUD bars were not found")
		quit(1)
		return
	var top: Rect2 = bars[0]
	var bottom: Rect2 = bars[1]
	var gap := bottom.position.y - top.end.y
	print("HUD_BARS top_h=%.1f y=%.1f..%.1f bottom_h=%.1f y=%.1f..%.1f const=%.0f/%.0f" % [
		top.size.y, top.position.y, top.end.y,
		bottom.size.y, bottom.position.y, bottom.end.y,
		GameplayHud.HUD_TOP_PX, GameplayHud.HUD_BOTTOM_PX,
	])
	if absf(top.size.y - GameplayHud.HUD_TOP_PX) > 0.5 or absf(bottom.size.y - GameplayHud.HUD_BOTTOM_PX) > 0.5:
		push_error("measured bar heights do not match the HUD constants")
		failed = true
	var card := menu.get_node("%Card") as Control
	var cr := card.get_global_rect()
	print("MENU_VS_GAP menu_h=%.1f gap=%.1f card_y=%.1f..%.1f viewport=%.0fx%.0f" % [
		cr.size.y, gap, cr.position.y, cr.end.y, vp.x, vp.y,
	])
	if cr.position.y < top.end.y - 0.5:
		push_error("menu overlaps the top bar (%.1f < %.1f)" % [cr.position.y, top.end.y])
		failed = true
	if cr.end.y > bottom.position.y + 0.5:
		push_error("menu overlaps the bottom bar (%.1f > %.1f)" % [cr.end.y, bottom.position.y])
		failed = true
	if cr.position.y < 0.0 or cr.end.y > vp.y + 0.5 or cr.position.x < 0.0 or cr.end.x > vp.x + 0.5:
		push_error("menu leaves the viewport %s" % cr)
		failed = true
	var close := menu.get_node("%Close") as Button
	var xr := close.get_global_rect()
	print("CLOSE y=%.1f..%.1f visible=%s filter=%s" % [xr.position.y, xr.end.y, close.visible, close.mouse_filter])
	if not close.visible or close.mouse_filter != Control.MOUSE_FILTER_STOP:
		push_error("close button is not visible and clickable")
		failed = true
	if xr.position.y < top.end.y - 0.5 or xr.end.y > bottom.position.y + 0.5:
		push_error("close button is covered by a HUD bar")
		failed = true
	var options := _options_button(hud)
	if options != null and options.get_global_rect().intersects(xr):
		push_error("close button sits under the Options button")
		failed = true
	var costs := {
		"%ShelterCost": "250 RT",
		"%AdoptionCost": "250 RT",
		"%GravityCost": "300 RT",
		"%AdvertisingCost": "200 RT",
		"%VanSpeedCost": "150 RT",
	}
	for path in costs.keys():
		var label := menu.get_node(path) as Label
		if label.text != str(costs[path]):
			push_error("%s cost changed to %s" % [path, label.text])
			failed = true
	var rule := menu.get_node("%ShelterRule") as Label
	if rule.text != "Need Size 50 & 250 RT":
		push_error("shelter rule changed to %s" % rule.text)
		failed = true
	var sends := {
		"%ShelterButton": ["Build", "shelter"],
		"%AdoptionButton": ["Buy", "adoption_center"],
		"%GravityButton": ["Buy", "gravity"],
		"%AdvertisingButton": ["Buy", "advertising"],
		"%VanSpeedButton": ["Buy", "van_speed"],
	}
	var got: Array[String] = []
	menu.build_requested.connect(func(item: String) -> void: got.append(item))
	for path in sends.keys():
		var button := menu.get_node(path) as Button
		var br := button.get_global_rect()
		print("ROW %s text=%s y=%.1f..%.1f" % [path, button.text, br.position.y, br.end.y])
		if button.text != str(sends[path][0]):
			push_error("%s label changed" % path)
			failed = true
		if br.position.y < top.end.y - 0.5 or br.end.y > bottom.position.y + 0.5:
			push_error("%s is outside the gap (%.1f..%.1f)" % [path, br.position.y, br.end.y])
			failed = true
		if br.end.y > cr.end.y + 0.5 or br.position.y < cr.position.y - 0.5:
			push_error("%s is clipped by the card" % path)
			failed = true
		button.emit_signal("pressed")
		if got.is_empty() or got[got.size() - 1] != str(sends[path][1]):
			push_error("%s did not emit %s" % [path, sends[path][1]])
			failed = true
	var van := menu.get_node("%VanSpeedButton") as Button
	var van_bottom := van.get_global_rect().end.y
	print("VAN_SPEED_BOTTOM %.1f BAR_TOP %.1f" % [van_bottom, bottom.position.y])
	if van_bottom > bottom.position.y + 0.5:
		push_error("Van Speed button bottom is behind the bottom bar (%.1f > %.1f)" % [van_bottom, bottom.position.y])
		failed = true
	# Overflow still has to stay in the gap, and scrolling must reach Van Speed.
	var items := menu.get_node("%Items") as Control
	items.custom_minimum_size.y = 1400.0
	menu._queue_fit()
	for _i in 4:
		await process_frame
	var cr2 := card.get_global_rect()
	print("OVERFLOW card_y=%.1f..%.1f h=%.1f gap=%.1f" % [cr2.position.y, cr2.end.y, cr2.size.y, gap])
	if cr2.position.y < top.end.y - 0.5 or cr2.end.y > bottom.position.y + 0.5:
		push_error("overflowing menu leaves the gap")
		failed = true
	var scroll := menu.get_node("%Scroll") as ScrollContainer
	scroll.ensure_control_visible(van)
	for _i in 3:
		await process_frame
	var van2 := van.get_global_rect().end.y
	var close2 := close.get_global_rect()
	print("OVERFLOW_VAN bottom=%.1f bar_top=%.1f close_y=%.1f..%.1f" % [van2, bottom.position.y, close2.position.y, close2.end.y])
	if van2 > bottom.position.y + 0.5:
		push_error("scrolled Van Speed button is still behind the bottom bar")
		failed = true
	if close2.position.y < top.end.y - 0.5 or not close.visible:
		push_error("close button left the gap while the list scrolled")
		failed = true
	if failed:
		quit(1)
		return
	print("BUILD_MENU_FIT ok menu_h=%.1f gap=%.1f" % [cr.size.y, gap])
	quit(0)


func _bars(hud: CanvasLayer) -> Array:
	var found: Array[Rect2] = []
	var root_ui := hud.get_node_or_null("HudRoot")
	if root_ui == null:
		return found
	for child in root_ui.get_children():
		if child is ColorRect:
			found.append((child as Control).get_global_rect())
	found.sort_custom(func(a: Rect2, b: Rect2) -> bool: return a.position.y < b.position.y)
	return found


func _options_button(hud: CanvasLayer) -> Button:
	var root_ui := hud.get_node_or_null("HudRoot")
	if root_ui == null:
		return null
	for child in root_ui.get_children():
		if child is Button and str((child as Button).text) == "Options":
			return child
	return null

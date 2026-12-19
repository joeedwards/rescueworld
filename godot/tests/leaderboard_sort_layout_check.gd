extends SceneTree
## Sort row stays one line at desktop and phone widths.
## Run: godot --headless --path godot --script res://tests/leaderboard_sort_layout_check.gd

const VIEWS := [Vector2i(900, 700), Vector2i(390, 800)]


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var code := 1
	var problems: PackedStringArray = []
	for area in VIEWS:
		var measured: bool = await _measure(area, problems)
		if not measured:
			problems.append("measure failed %dx%d" % [area.x, area.y])
	if problems.is_empty():
		print("SORT_LAYOUT_OK")
		code = 0
	else:
		for problem in problems:
			push_error(problem)
		print("SORT_LAYOUT_FAIL")
	quit(code)


func _measure(area: Vector2i, problems: PackedStringArray) -> bool:
	var vp := SubViewport.new()
	vp.name = "SortViewport"
	vp.size = area
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(vp)
	var modal: Control = load("res://ui/leaderboard_modal.gd").new()
	modal.theme = load("res://ui/ui_style.gd").theme()
	modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vp.add_child(modal)
	modal.open_board()
	await process_frame
	await process_frame
	var label := modal.find_child("SortLabel", true, false) as Label
	var drop := modal.find_child("SortBy", true, false) as Control
	var tab := modal.find_child("Tab_alltime", true, false) as Control
	var scroll := _find_scroll(modal)
	var ok := true
	if label == null or drop == null:
		problems.append("missing sort controls at %dx%d" % [area.x, area.y])
		_free(modal, vp)
		await process_frame
		return false
	var font := label.get_theme_font("font")
	var font_size := label.get_theme_font_size("font_size")
	var line := font.get_height(font_size)
	print("VIEW %dx%d viewport=%s" % [area.x, area.y, vp.size])
	print("SORT_LABEL size=%s line=%.1f" % [label.size, line])
	print("SORT_DROP size=%s tab=%s" % [drop.size, tab.size if tab != null else Vector2.ZERO])
	if scroll != null:
		print("SORT_LIST size=%s" % scroll.size)
	if label.size.y > line * 1.5 + 1.0:
		problems.append("label height %.1f exceeds 1.5 lines (%.1f) at %dx%d" % [label.size.y, line * 1.5, area.x, area.y])
		ok = false
	if label.size.x < 40.0:
		problems.append("label width %.1f is a one-letter slot at %dx%d" % [label.size.x, area.x, area.y])
		ok = false
	if drop.size.y > 64.0:
		problems.append("dropdown height %.1f exceeds 64px at %dx%d" % [drop.size.y, area.x, area.y])
		ok = false
	if tab != null and drop.size.y > tab.size.y + 8.0:
		problems.append("dropdown %.1f is taller than the tab %.1f at %dx%d" % [drop.size.y, tab.size.y, area.x, area.y])
		ok = false
	if scroll != null and scroll.size.y < 120.0:
		problems.append("standings list height %.1f lost the remaining space at %dx%d" % [scroll.size.y, area.x, area.y])
		ok = false
	_free(modal, vp)
	await process_frame
	return ok


func _find_scroll(node: Node) -> ScrollContainer:
	if node is ScrollContainer:
		return node
	for child in node.get_children():
		var hit := _find_scroll(child)
		if hit != null:
			return hit
	return null


func _free(modal: Node, vp: Node) -> void:
	if is_instance_valid(modal):
		modal.queue_free()
	if is_instance_valid(vp):
		vp.queue_free()

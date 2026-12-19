extends SceneTree
## Lobby Leaderboard button opens the standings, and power-up marks are drawn.
## Run: godot --headless --path godot --script res://tests/lobby_board_icons_check.gd

func _init() -> void:
	call_deferred("_check")


func _check() -> void:
	var exit_code := 1
	var problems: PackedStringArray = []
	var landing: Node = load("res://ui/landing.tscn").instantiate()
	root.add_child(landing)
	var button := landing.get_node("%LeaderboardBtn") as Button
	var handlers := button.get_signal_connection_list("pressed").size()
	print("LEADERBOARD_BTN disabled=%s handlers=%d" % [str(button.disabled), handlers])
	if button.disabled:
		problems.append("leaderboard button is disabled")
	if handlers < 1:
		problems.append("leaderboard button has no pressed handler")
	button.pressed.emit()
	var modal := landing.get_node("%LeaderboardModal")
	print("LEADERBOARD_VISIBLE %s" % str(modal.visible))
	print("LEADERBOARD_STATUS %s" % str(modal.status_text()))
	if not modal.visible:
		problems.append("leaderboard panel stayed hidden")
	var sample := {
		"ok": true,
		"status": 200,
		"body": JSON.stringify({
			"type": "alltime",
			"entries": [{
				"rank": 1,
				"userId": "u1",
				"displayName": "Ada",
				"wins": 4,
				"rtEarned": 1200,
				"gamesPlayed": 9,
				"losses": 2,
				"shelterColor": "#7bed9f",
			}],
		}),
	}
	modal._on_board(sample)
	var showed_ada := _find_text(modal, "Ada")
	print("LEADERBOARD_ROW %s" % ("Ada" if showed_ada else "missing"))
	if not showed_ada:
		problems.append("standings row was not drawn")
	modal._on_board({"ok": false, "status": 503, "body": "", "error": "HTTP 503"})
	var error_text := str(modal.status_text())
	print("LEADERBOARD_ERROR %s" % error_text)
	if error_text.find("HTTP 503") < 0:
		problems.append("failed request did not show on the panel")
	if not modal.visible:
		problems.append("error hid the panel")
	var escape := InputEventKey.new()
	escape.pressed = true
	escape.echo = false
	escape.keycode = KEY_ESCAPE
	escape.physical_keycode = KEY_ESCAPE
	modal._input(escape)
	if modal.visible:
		problems.append("escape did not dismiss the leaderboard")
	button.pressed.emit()
	var close := modal.find_child("CloseBoard", true, false) as BaseButton
	if close == null or close.get_signal_connection_list("pressed").size() < 1:
		problems.append("leaderboard has no close control")
	else:
		close.pressed.emit()
		if modal.visible:
			problems.append("close control did not dismiss the leaderboard")
	var marks := landing.get_tree().get_nodes_in_group("powerup_mark")
	if marks.size() != 3:
		problems.append("expected 3 power-up marks, found %d" % marks.size())
	var shapes := {"plus": false, "chevrons": false, "arrow": false}
	for mark in marks:
		var points: PackedInt32Array = mark.call("glyph_points")
		var shape := str(mark.get("shape"))
		var kind := str(mark.get("kind"))
		var listed := ""
		for point in points:
			listed += "U+%04X " % int(point)
		print("POWERUP %s shape=%s kind=%s points=%s" % [mark.name, shape, kind, listed])
		if points.size() != 0:
			problems.append("%s uses glyph code points" % mark.name)
		if not shapes.has(shape):
			problems.append("%s shape %s" % [mark.name, shape])
		else:
			shapes[shape] = true
		if not mark.has_method("_draw"):
			problems.append("%s does not draw" % mark.name)
	for shape in shapes.keys():
		if not bool(shapes[shape]):
			problems.append("missing %s icon" % shape)
	var howto := landing.find_child("HowToPlay", true, false)
	var copy := ""
	if howto != null and howto.has_node("%Copy"):
		copy = str(howto.get_node("%Copy").text)
	var bad := _bad_points(landing)
	if bad.is_empty():
		print("LOBBY_GLYPHS none")
	else:
		for item in bad:
			print("LOBBY_GLYPH %s" % item)
			problems.append("broken glyph " + item)
	if copy.find("●") >= 0 or copy.find("Power-ups") >= 0 and copy.find("+Size") >= 0 and copy.find("●") >= 0:
		problems.append("how-to-play copy still uses the circle glyph")
	var mark_src := FileAccess.get_file_as_string("res://ui/powerup_mark.gd")
	var howto_src := FileAccess.get_file_as_string("res://ui/how_to_play.gd")
	if mark_src.find("func _draw") < 0 or mark_src.find("draw_line") < 0:
		problems.append("power-up mark script does not draw")
	if howto_src.find("●") >= 0 or mark_src.find("●") >= 0:
		problems.append("source still contains the missing circle glyph")
	if problems.is_empty():
		print("LOBBY_FIX_OK")
		exit_code = 0
	else:
		for problem in problems:
			push_error(problem)
		print("LOBBY_FIX_FAIL")
	quit(exit_code)


func _find_text(node: Node, needle: String) -> bool:
	if node is Label and str((node as Label).text).find(needle) >= 0:
		return true
	for child in node.get_children():
		if _find_text(child, needle):
			return true
	return false


func _bad_points(node: Node) -> PackedStringArray:
	var bad: PackedStringArray = []
	_walk_points(node, bad)
	return bad


func _walk_points(node: Node, bad: PackedStringArray) -> void:
	var chunks: PackedStringArray = []
	if node is Label:
		chunks.append((node as Label).text)
	elif node is RichTextLabel:
		chunks.append((node as RichTextLabel).text)
	elif node is Button:
		chunks.append((node as Button).text)
	for chunk in chunks:
		var i := 0
		while i < chunk.length():
			var cp := chunk.unicode_at(i)
			if cp == 0x25CF or cp == 0x25A0 or cp == 0xFFFD or (cp >= 0x2600 and cp <= 0x27BF) or cp >= 0x1F000:
				bad.append("%s U+%04X" % [node.name, cp])
			i += 1
	for child in node.get_children():
		_walk_points(child, bad)

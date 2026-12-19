extends Control
const UiStyle = preload("res://ui/ui_style.gd")
## Match-end card from client/index.html #leaderboard and the title rules in
## client/src/main.ts. The server still decides the outcome. This only presents it.

signal lobby_pressed
signal play_again_pressed

var title_label: Label
var over_label: Label
var reason_label: Label
var scores_label: RichTextLabel
var standings_label: RichTextLabel
var tokens_label: Label
var again_button: Button
var lobby_button: Button
var card: PanelContainer

var _stray := false
var _i_won := false
var _mode := ""


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build()


func ended_mode() -> String:
	return _mode


func is_end_announcement(text: String) -> bool:
	return text.begins_with("Time's up!") or text.begins_with("VICTORY!") or text.begins_with("You lost the boss!")


func present(snap: Dictionary, my_id: String, spectating: bool) -> void:
	if title_label == null:
		_build()
	var copy := compose(snap, my_id)
	_stray = bool(snap.get("stray_loss", false))
	_i_won = my_id != "" and my_id != "spectator" and str(snap.get("winner_id", "")) == my_id
	_mode = str(snap.get("mode", ""))
	title_label.text = str(copy.get("title", "Match over"))
	over_label.text = str(copy.get("over", ""))
	_set_line(reason_label, str(copy.get("reason", "")))
	_set_line(scores_label, str(copy.get("scores", "")))
	_set_line(standings_label, str(copy.get("standings", "")))
	_set_line(tokens_label, str(copy.get("tokens", "")))
	var watching := spectating or my_id == "spectator"
	again_button.visible = not watching
	lobby_button.visible = true
	visible = true
	_fit_width()
	lobby_button.grab_focus()


func hide_screen() -> void:
	visible = false
	_stray = false
	_i_won = false
	_mode = ""


func apply_server_line(text: String) -> bool:
	# Announcements are the server's own ending sentences. Stray loss has none.
	if not is_end_announcement(text):
		return false
	if _stray or title_label == null:
		return true
	if text.begins_with("You lost the boss"):
		title_label.text = "You lost the boss!"
	elif text.begins_with("VICTORY!") and _i_won:
		title_label.text = "You won!"
	_set_line(reason_label, text)
	return true


static func compose(snap: Dictionary, my_id: String) -> Dictionary:
	var players: Array = snap.get("players", [])
	var me := _find_player(players, my_id)
	var stray := bool(snap.get("stray_loss", false))
	var eliminated := not me.is_empty() and bool(me.get("eliminated", false))
	var mode := str(snap.get("mode", ""))
	var winning := str(snap.get("winning_team", ""))
	var winner_id := str(snap.get("winner_id", ""))
	var boss_clear := bool(snap.get("boss_full_clear", false))
	var title := "Match over"
	var reason := ""
	var tokens := ""
	if stray:
		title = "Match lost \u2014 too many strays!"
		reason = "Too many strays. Everyone loses."
		tokens = "No RT \u2014 too many strays!"
	elif eliminated:
		title = "You were consumed"
	elif (mode == "teams" or winning != "") and winning != "":
		var team_name := _team_name(winning)
		if str(me.get("team", "")) == winning:
			title = "Your team won! (Team %s)" % team_name
		else:
			title = "Team %s won!" % team_name
		if boss_clear:
			reason = "All pets rescued from the PetMall."
		else:
			reason = "Most adoptions."
	elif boss_clear and winner_id == my_id and my_id != "":
		title = "You won!"
		reason = "All pets rescued from the PetMall."
	elif winner_id != "":
		title = "%s won!" % _display_name(players, winner_id, my_id)
		if boss_clear:
			reason = "All pets rescued from the PetMall."
		else:
			reason = "Most adoptions."
	var scores := ""
	if mode == "teams" or winning != "":
		var board: Dictionary = snap.get("team_scores", {})
		scores = "[color=#e74c3c]Red: %d[/color] vs [color=#3498db]Blue: %d[/color]" % [int(board.get("red", 0)), int(board.get("blue", 0))]
	return {
		"title": title,
		"over": "The match is over. The van has stopped.",
		"reason": reason,
		"scores": scores,
		"standings": _standings(players, my_id),
		"tokens": tokens,
	}


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey or event is InputEventMouseButton or event is InputEventScreenTouch or event is InputEventScreenDrag:
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and visible:
		_fit_width()


func _build() -> void:
	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.color = Color(0.04, 0.05, 0.09, 1.0)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	card = PanelContainer.new()
	card.name = "Card"
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	card.add_theme_stylebox_override("panel", _card_style())
	center.add_child(card)

	var box := VBoxContainer.new()
	box.name = "Body"
	box.add_theme_constant_override("separation", 10)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(box)

	title_label = _label("Title", 26, Color("7bed9f"), true)
	box.add_child(title_label)
	over_label = _label("Over", 18, Color(1, 1, 1, 0.95), true)
	box.add_child(over_label)
	reason_label = _label("Reason", 22, Color.WHITE, true)
	box.add_child(reason_label)
	tokens_label = _label("Tokens", 18, Color.WHITE, true)
	box.add_child(tokens_label)
	scores_label = _rich("Scores", 18)
	box.add_child(scores_label)

	var scroll := ScrollContainer.new()
	scroll.name = "StandingsScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(420, 120)
	scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	box.add_child(scroll)
	standings_label = _rich("Standings", 16)
	standings_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(standings_label)

	var row := HBoxContainer.new()
	row.name = "Buttons"
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(row)
	again_button = Button.new()
	again_button.name = "PlayAgain"
	again_button.text = "Play again"
	again_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	again_button.custom_minimum_size = Vector2(0, 46)
	UiStyle.paint_primary(again_button, 16)
	again_button.pressed.connect(func() -> void: play_again_pressed.emit())
	row.add_child(again_button)
	lobby_button = Button.new()
	lobby_button.name = "Lobby"
	lobby_button.text = "Back to lobby"
	lobby_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lobby_button.custom_minimum_size = Vector2(0, 46)
	_paint_lobby(lobby_button)
	lobby_button.pressed.connect(func() -> void: lobby_pressed.emit())
	row.add_child(lobby_button)


func _fit_width() -> void:
	var width := 480.0
	var vp := get_viewport_rect().size.x
	if vp > 40.0:
		width = clampf(vp * 0.9, 320.0, 560.0)
	if card != null:
		card.custom_minimum_size.x = width
	if standings_label != null:
		standings_label.custom_minimum_size.x = maxf(280.0, width - 80.0)


func _set_line(node: Control, text: String) -> void:
	if node is RichTextLabel:
		(node as RichTextLabel).text = text
	elif node is Label:
		(node as Label).text = text
	node.visible = text != ""


func _label(node_name: String, size: int, color: Color, heavy: bool) -> Label:
	var label := Label.new()
	label.name = node_name
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	if heavy:
		label.add_theme_font_override("font", UiStyle.bold())
	return label


func _rich(node_name: String, size: int) -> RichTextLabel:
	var label := RichTextLabel.new()
	label.name = node_name
	label.bbcode_enabled = true
	label.fit_content = true
	label.scroll_active = false
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("normal_font_size", size)
	label.add_theme_color_override("default_color", Color.WHITE)
	label.add_theme_font_override("normal_font", UiStyle.regular())
	return label


func _paint_lobby(button: Button) -> void:
	var fill := Color("ff6b6b")
	button.add_theme_stylebox_override("normal", UiStyle.button_box(fill, fill.darkened(0.12)))
	button.add_theme_stylebox_override("hover", UiStyle.button_box(fill.lightened(0.08), Color.WHITE))
	button.add_theme_stylebox_override("pressed", UiStyle.button_box(fill.darkened(0.1), fill.darkened(0.2)))
	button.add_theme_stylebox_override("focus", UiStyle.focus_box())
	button.add_theme_color_override("font_color", Color.WHITE)
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_pressed_color", Color.WHITE)
	button.add_theme_font_override("font", UiStyle.bold())
	button.add_theme_font_size_override("font_size", 16)


func _card_style() -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(35.0 / 255.0, 42.0 / 255.0, 60.0 / 255.0, 0.98)
	box.border_color = Color(1, 1, 1, 0.2)
	box.set_border_width_all(2)
	box.set_corner_radius_all(16)
	box.content_margin_left = 32
	box.content_margin_right = 32
	box.content_margin_top = 28
	box.content_margin_bottom = 28
	box.shadow_color = Color(0, 0, 0, 0.5)
	box.shadow_size = 16
	box.shadow_offset = Vector2(0, 8)
	return box


static func _standings(players: Array, my_id: String) -> String:
	var living: Array = []
	var gone: Array = []
	for p in players:
		if typeof(p) != TYPE_DICTIONARY:
			continue
		if bool(p.get("eliminated", false)):
			gone.append(p)
		else:
			living.append(p)
	living.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var aa := int(a.get("total_adoptions", 0))
		var bb := int(b.get("total_adoptions", 0))
		if aa != bb:
			return aa > bb
		return float(a.get("size", 0.0)) > float(b.get("size", 0.0))
	)
	gone.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("total_adoptions", 0)) > int(b.get("total_adoptions", 0))
	)
	living.append_array(gone)
	var lines: PackedStringArray = []
	for i in living.size():
		var p: Dictionary = living[i]
		var name := _display_name(players, str(p.get("id", "")), my_id)
		var tag := _team_tag(str(p.get("team", "")))
		var size_text := "\u2014" if bool(p.get("eliminated", false)) else str(int(floor(float(p.get("size", 0)))))
		lines.append("%d. %s%s: size %s (%d adoptions)" % [i + 1, _esc(name), tag, size_text, int(p.get("total_adoptions", 0))])
	return "\n".join(lines)


static func _find_player(players: Array, id: String) -> Dictionary:
	if id == "" or id == "spectator":
		return {}
	for p in players:
		if typeof(p) == TYPE_DICTIONARY and str(p.get("id", "")) == id:
			return p
	return {}


static func _display_name(players: Array, id: String, my_id: String) -> String:
	if id != "" and id == my_id:
		return "You"
	for p in players:
		if typeof(p) == TYPE_DICTIONARY and str(p.get("id", "")) == id:
			var name := str(p.get("display_name", "")).strip_edges()
			return name if name != "" else "Someone"
	return "Someone"


static func _team_name(team: String) -> String:
	if team == "red":
		return "Red"
	if team == "blue":
		return "Blue"
	if team == "":
		return ""
	return team.substr(0, 1).to_upper() + team.substr(1)


static func _team_tag(team: String) -> String:
	if team == "red":
		return " [color=#e74c3c][R][/color]"
	if team == "blue":
		return " [color=#3498db][B][/color]"
	return ""


static func _esc(text: String) -> String:
	return text.replace("[", "(").replace("]", ")")

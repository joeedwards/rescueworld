extends Control
## Standings modal opened by the lobby Leaderboard button.
## Same board as openLeaderboardModal() in client/src/main.ts: All-Time, Today,
## Weekly, Season, Games, and Match History, from /api/leaderboard,
## /api/leaderboard/my-rank, and /api/match-history.

const UiStyle = preload("res://ui/ui_style.gd")

const BOARD_TYPES: Array = [
	["alltime", "All-Time"],
	["daily", "Today"],
	["weekly", "Weekly"],
	["season", "Season"],
	["games", "Games"],
	["history", "Match History"],
]
const MONTHS := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
const RESULT_LABELS := {
	"win": "Win",
	"loss": "Loss",
	"stray_loss": "Stray loss",
	"quit": "Quit",
}
const RESULT_COLORS := {
	"win": Color("7bed9f"),
	"loss": Color("ff9f43"),
	"stray_loss": Color("ff6b6b"),
	"quit": Color(1, 1, 1, 0.65),
}

var _type := "alltime"
var _sort_value := "score"
var _generation := 0
var _next_id := 1
var _pending := {}

var _dim: ColorRect
var _card: PanelContainer
var _tab_row: HFlowContainer
var _tab_buttons := {}
var _sort_row: HFlowContainer
var _sort: OptionButton
var _scroll: ScrollContainer
var _status: Label
var _rows: VBoxContainer
var _rank: Label
var _close: Button


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	z_index = 20
	set_process(false)
	_build()
	resized.connect(_layout_card)
	_layout_card()


func is_open() -> bool:
	return visible


func status_text() -> String:
	if _status == null:
		return ""
	return _status.text


func open_board() -> void:
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_layout_card()
	_paint_tabs()
	refresh()
	if _close != null:
		_close.grab_focus()


func close_board() -> void:
	_generation += 1
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func refresh() -> void:
	_generation += 1
	var gen := _generation
	_rank.text = ""
	_show_status("Loading…", Color(1, 1, 1, 0.7))
	if _type == "history":
		_sort_row.visible = false
		_fetch("/api/match-history?limit=50", gen, _on_history)
		return
	_sort_row.visible = true
	var sort := _sort_value
	if _type == "games" and sort == "score":
		sort = "games"
	_fetch("/api/leaderboard?type=%s&sort=%s" % [_type, sort], gen, _on_board)
	if _type == "alltime" or _type == "daily":
		_fetch("/api/leaderboard/my-rank", gen, _on_rank)


func _input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if key.pressed and not key.echo and (key.keycode == KEY_ESCAPE or key.physical_keycode == KEY_ESCAPE):
		close_board()
		var vp := get_viewport()
		if vp != null:
			vp.set_input_as_handled()


func _build() -> void:
	_dim = ColorRect.new()
	_dim.name = "Dim"
	_dim.color = Color(0, 0, 0, 0.55)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.gui_input.connect(_on_dim_input)
	add_child(_dim)

	_card = PanelContainer.new()
	_card.name = "BoardCard"
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_card.set_anchors_preset(Control.PRESET_CENTER)
	_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_card.grow_vertical = Control.GROW_DIRECTION_BOTH
	var style := UiStyle.panel_box(Color(0.098, 0.275, 0.255, 0.98), UiStyle.MINT)
	style.set_corner_radius_all(16)
	style.content_margin_left = 16
	style.content_margin_right = 16
	style.content_margin_top = 14
	style.content_margin_bottom = 14
	_card.add_theme_stylebox_override("panel", style)
	add_child(_card)

	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 10)
	_card.add_child(box)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	box.add_child(header)
	var title := Label.new()
	title.text = "Leaderboard"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	UiStyle.paint_title(title, UiStyle.MINT, 22)
	header.add_child(title)
	_close = Button.new()
	_close.name = "CloseBoard"
	_close.text = "Close"
	_close.focus_mode = Control.FOCUS_ALL
	UiStyle.paint_outline(_close)
	_close.pressed.connect(close_board)
	header.add_child(_close)

	_tab_row = HFlowContainer.new()
	_tab_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_row.add_theme_constant_override("h_separation", 6)
	_tab_row.add_theme_constant_override("v_separation", 6)
	_tab_row.alignment = FlowContainer.ALIGNMENT_CENTER
	box.add_child(_tab_row)
	for spec in BOARD_TYPES:
		var type_id := str(spec[0])
		var tab := Button.new()
		tab.name = "Tab_" + type_id
		tab.text = str(spec[1])
		tab.focus_mode = Control.FOCUS_ALL
		tab.pressed.connect(_select_type.bind(type_id))
		_tab_row.add_child(tab)
		_tab_buttons[type_id] = tab
	_paint_tabs()

	# One horizontal row, matching .leaderboard-sort in the original page.
	# paint_muted() turns autowrap on. In a box that width collapses to 1px,
	# so "Sort by:" stacked one letter per line and the dropdown filled that height.
	_sort_row = HFlowContainer.new()
	_sort_row.name = "SortRow"
	_sort_row.alignment = FlowContainer.ALIGNMENT_CENTER
	_sort_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sort_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_sort_row.add_theme_constant_override("h_separation", 8)
	_sort_row.add_theme_constant_override("v_separation", 6)
	box.add_child(_sort_row)
	var sort_label := Label.new()
	sort_label.name = "SortLabel"
	sort_label.text = "Sort by:"
	sort_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	sort_label.clip_text = false
	sort_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	sort_label.add_theme_font_size_override("font_size", 12)
	sort_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.8))
	sort_label.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	sort_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sort_font := sort_label.get_theme_font("font")
	var sort_text_w := sort_font.get_string_size(sort_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	sort_label.custom_minimum_size = Vector2(ceili(sort_text_w), 0)
	_sort_row.add_child(sort_label)
	_sort = OptionButton.new()
	_sort.name = "SortBy"
	_sort.custom_minimum_size = Vector2(148, 0)
	_sort.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_sort.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_sort.add_theme_font_size_override("font_size", 12)
	_sort.fit_to_longest_item = true
	var sorts := [["score", "Score"], ["wins", "Wins"], ["losses", "Losses"], ["games", "Games played"]]
	for i in sorts.size():
		_sort.add_item(str(sorts[i][1]))
		_sort.set_item_metadata(i, str(sorts[i][0]))
	_sort.select(0)
	_sort.item_selected.connect(_on_sort_selected)
	_sort_row.add_child(_sort)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(_scroll)
	var inner := VBoxContainer.new()
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inner.add_theme_constant_override("separation", 6)
	_scroll.add_child(inner)
	_status = Label.new()
	_status.name = "BoardStatus"
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiStyle.paint_muted(_status)
	inner.add_child(_status)
	_rows = VBoxContainer.new()
	_rows.name = "Rows"
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 6)
	inner.add_child(_rows)

	_rank = Label.new()
	_rank.name = "MyRank"
	_rank.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rank.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UiStyle.paint_muted(_rank)
	box.add_child(_rank)


func _layout_card() -> void:
	if _card == null:
		return
	var area := size
	if area.x < 2.0 or area.y < 2.0:
		area = _viewport_size()
	var w := clampf(area.x * 0.92, 300.0, 520.0)
	var h := clampf(area.y * 0.86, 300.0, 560.0)
	_card.offset_left = -w * 0.5
	_card.offset_right = w * 0.5
	_card.offset_top = -h * 0.5
	_card.offset_bottom = h * 0.5


func _viewport_size() -> Vector2:
	var vp := get_viewport()
	if vp == null:
		return Vector2(1280, 720)
	var rect := vp.get_visible_rect().size
	if rect.x < 2.0 or rect.y < 2.0:
		return Vector2(1280, 720)
	return rect


func _on_dim_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT:
			close_board()


func _select_type(type_id: String) -> void:
	_type = type_id
	_paint_tabs()
	refresh()


func _on_sort_selected(index: int) -> void:
	_sort_value = str(_sort.get_item_metadata(index))
	refresh()


func _paint_tabs() -> void:
	for type_id in _tab_buttons.keys():
		UiStyle.paint_choice(_tab_buttons[type_id], str(type_id) == _type, 12)


func _on_board(packet: Dictionary) -> void:
	var parsed: Variant = _decode(packet)
	if typeof(parsed) == TYPE_STRING:
		_show_status("Couldn't load the leaderboard: %s" % str(parsed), Color("ffb4b4"))
		return
	var data := parsed as Dictionary
	var entries: Variant = data.get("entries", [])
	if typeof(entries) != TYPE_ARRAY:
		_show_status("Couldn't load the leaderboard: response was not valid", Color("ffb4b4"))
		return
	_clear_rows()
	if (entries as Array).is_empty():
		_show_status("No rankings yet. Play to be the first!", Color(1, 1, 1, 0.7))
		return
	_status.hide()
	var shown := 0
	for entry in entries as Array:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		_rows.add_child(_rank_row(entry as Dictionary))
		shown += 1
		if shown >= 50:
			break


func _on_history(packet: Dictionary) -> void:
	var parsed: Variant = _decode(packet)
	if typeof(parsed) == TYPE_STRING:
		_show_status("Couldn't load match history: %s" % str(parsed), Color("ffb4b4"))
		return
	var data := parsed as Dictionary
	var matches: Variant = data.get("matches", [])
	if typeof(matches) != TYPE_ARRAY:
		_show_status("Couldn't load match history: response was not valid", Color("ffb4b4"))
		return
	_clear_rows()
	if (matches as Array).is_empty():
		_show_status("No match history yet. Play matches to see them here!", Color(1, 1, 1, 0.7))
		_rank.text = "Your recent matches" if _signed_in() else "Sign in to see your match history"
		return
	_status.hide()
	var shown := 0
	for match in matches as Array:
		if typeof(match) != TYPE_DICTIONARY:
			continue
		_rows.add_child(_history_row(match as Dictionary))
		shown += 1
		if shown >= 50:
			break
	_rank.text = "Your last %d matches" % shown


func _on_rank(packet: Dictionary) -> void:
	if _type != "alltime" and _type != "daily":
		return
	var parsed: Variant = _decode(packet)
	if typeof(parsed) == TYPE_STRING:
		_rank.text = "Couldn't load your rank: %s" % str(parsed)
		return
	var data := parsed as Dictionary
	var block: Variant = data.get(_type, {})
	var rank := 0
	if typeof(block) == TYPE_DICTIONARY:
		rank = int((block as Dictionary).get("rank", 0))
	if rank > 0 and rank <= 10:
		_rank.text = "Your rank: #%d (Top 10 gets daily rewards!)" % rank
	elif rank > 10:
		_rank.text = "Your rank: #%d - Get into top 10 for daily rewards!" % rank
	else:
		_rank.text = "Win matches to appear on the leaderboard!"


func _show_status(message: String, color: Color) -> void:
	_clear_rows()
	_status.text = message
	_status.add_theme_color_override("font_color", color)
	_status.show()


func _clear_rows() -> void:
	if _rows == null:
		return
	for child in _rows.get_children():
		child.free()


func _rank_row(entry: Dictionary) -> PanelContainer:
	var rank := int(entry.get("rank", 0))
	var row := PanelContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := UiStyle.row_box()
	var uid := str(entry.get("userId", ""))
	if uid != "" and uid == _viewer_id():
		style.bg_color = Color(0.482, 0.929, 0.624, 0.22)
		style.border_color = UiStyle.MINT
		style.set_border_width_all(1)
	row.add_theme_stylebox_override("panel", style)
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(box)
	var rank_label := Label.new()
	rank_label.text = "#%d" % rank
	rank_label.custom_minimum_size = Vector2(36, 0)
	rank_label.add_theme_font_override("font", UiStyle.bold())
	rank_label.add_theme_font_size_override("font_size", 16)
	rank_label.add_theme_color_override("font_color", _rank_color(rank))
	box.add_child(rank_label)
	var shelter_v: Variant = entry.get("shelterColor", "")
	var shelter := ""
	if typeof(shelter_v) == TYPE_STRING:
		shelter = str(shelter_v)
	if shelter.begins_with("#") and shelter.length() >= 7:
		var dot := ColorRect.new()
		dot.custom_minimum_size = Vector2(14, 14)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dot.color = Color.from_string(shelter, Color("7bed9f"))
		box.add_child(dot)
	var person := Label.new()
	person.text = str(entry.get("displayName", "Player"))
	person.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	person.clip_text = true
	person.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	person.add_theme_font_size_override("font_size", 14)
	person.add_theme_color_override("font_color", Color.WHITE)
	box.add_child(person)
	var stats := VBoxContainer.new()
	stats.alignment = BoxContainer.ALIGNMENT_CENTER
	stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats.size_flags_stretch_ratio = 1.15
	box.add_child(stats)
	var wins := Label.new()
	wins.text = _record_line(entry)
	wins.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	wins.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	wins.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wins.add_theme_font_override("font", UiStyle.bold())
	wins.add_theme_font_size_override("font_size", 12)
	wins.add_theme_color_override("font_color", UiStyle.MINT)
	stats.add_child(wins)
	var rt := Label.new()
	rt.text = "%s RT" % _comma(int(entry.get("rtEarned", 0)))
	rt.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	rt.add_theme_font_size_override("font_size", 12)
	rt.add_theme_color_override("font_color", Color(1, 1, 1, 0.75))
	stats.add_child(rt)
	return row


func _history_row(match: Dictionary) -> PanelContainer:
	var row := PanelContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_stylebox_override("panel", UiStyle.row_box())
	var result := str(match.get("result", ""))
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_font_size_override("font_size", 13)
	label.add_theme_color_override("font_color", RESULT_COLORS.get(result, Color.WHITE))
	var result_text := str(RESULT_LABELS.get(result, result))
	label.text = "%s  ·  %s  ·  %s RT  ·  %d adoptions  ·  %s  ·  %s" % [
		result_text,
		str(match.get("mode", "")),
		_comma(int(match.get("rt_earned", 0))),
		int(match.get("adoptions", 0)),
		_duration(int(match.get("duration_seconds", 0))),
		_ago(int(match.get("played_at", 0))),
	]
	row.add_child(label)
	return row


func _record_line(entry: Dictionary) -> String:
	var parts: PackedStringArray = ["%d wins" % int(entry.get("wins", 0))]
	if entry.has("gamesPlayed"):
		parts.append("%d games" % int(entry.get("gamesPlayed", 0)))
	if entry.has("losses"):
		parts.append("%d losses" % int(entry.get("losses", 0)))
	return " · ".join(parts)


func _rank_color(rank: int) -> Color:
	if rank == 1:
		return Color("ffd700")
	if rank == 2:
		return Color("c0c0c0")
	if rank == 3:
		return Color("cd7f32")
	return Color("ffd93d")


func _comma(value: int) -> String:
	var negative := value < 0
	var digits := str(absi(value))
	var groups: PackedStringArray = []
	while digits.length() > 3:
		groups.insert(0, digits.substr(digits.length() - 3, 3))
		digits = digits.substr(0, digits.length() - 3)
	groups.insert(0, digits)
	var text := ",".join(groups)
	if negative:
		return "-" + text
	return text


func _duration(seconds: int) -> String:
	if seconds < 60:
		return "%ds" % seconds
	var minutes := int(seconds / 60.0)
	var rest := seconds % 60
	if rest == 0:
		return "%dm" % minutes
	return "%dm %ds" % [minutes, rest]


func _ago(played_at: int) -> String:
	var now_ms := int(Time.get_unix_time_from_system() * 1000.0)
	var diff := now_ms - played_at
	if diff < 60000:
		return "Just now"
	if diff < 3600000:
		return "%dm ago" % int(diff / 60000.0)
	if diff < 86400000:
		return "%dh ago" % int(diff / 3600000.0)
	var dict := Time.get_datetime_dict_from_unix_time(int(played_at / 1000.0))
	var month := clampi(int(dict.get("month", 1)), 1, 12)
	return "%s %d" % [MONTHS[month - 1], int(dict.get("day", 1))]


func _viewer_id() -> String:
	var node := get_parent()
	if node != null and node.get("auth_user_id") != null:
		return str(node.get("auth_user_id"))
	return ""


func _signed_in() -> bool:
	var node := get_parent()
	if node != null and node.get("auth_signed_in") != null:
		return bool(node.get("auth_signed_in"))
	return false


func _decode(packet: Dictionary) -> Variant:
	if not _packet_ok(packet):
		var reason := str(packet.get("error", "")).strip_edges()
		var status := int(packet.get("status", 0))
		if reason == "" and status > 0:
			reason = "HTTP %d" % status
		if reason == "":
			reason = "request failed"
		return reason
	var parsed: Variant = JSON.parse_string(str(packet.get("body", "")))
	if typeof(parsed) != TYPE_DICTIONARY:
		return "response was not valid"
	return parsed


func _packet_ok(packet: Dictionary) -> bool:
	var ok_v: Variant = packet.get("ok", false)
	if typeof(ok_v) == TYPE_BOOL:
		return bool(ok_v)
	if typeof(ok_v) == TYPE_INT or typeof(ok_v) == TYPE_FLOAT:
		return int(ok_v) != 0
	return false


func _fetch(path: String, gen: int, done: Callable) -> void:
	var id := _next_id
	_next_id += 1
	var web := _start_web(id, path)
	_pending[id] = {"gen": gen, "done": done, "t0": Time.get_ticks_msec(), "web": web}
	if web:
		set_process(true)
		return
	_start_http(id, path)


func _finish(id: int, packet: Dictionary) -> void:
	if not _pending.has(id):
		return
	var job: Dictionary = _pending[id]
	_pending.erase(id)
	if _pending.is_empty():
		set_process(false)
	if int(job.get("gen", -1)) != _generation or not visible:
		return
	var done: Callable = job["done"]
	done.call(packet)


func _process(_delta: float) -> void:
	if _pending.is_empty():
		set_process(false)
		return
	var bridge: Object = null
	if ClassDB.class_exists("JavaScriptBridge"):
		bridge = Engine.get_singleton("JavaScriptBridge")
	var now := Time.get_ticks_msec()
	var ready: Array = []
	for id in _pending.keys():
		var job: Dictionary = _pending[id]
		if not bool(job.get("web", false)):
			continue
		var raw := ""
		if bridge != null:
			raw = _read_web(int(id), bridge)
		if raw == "":
			if now - int(job.get("t0", now)) > 8000:
				ready.append([id, {"ok": false, "status": 0, "body": "", "error": "timed out"}])
			continue
		var parsed: Variant = JSON.parse_string(raw)
		if typeof(parsed) != TYPE_DICTIONARY:
			ready.append([id, {"ok": false, "status": 0, "body": "", "error": "response was not valid"}])
		else:
			ready.append([id, parsed])
	for item in ready:
		_finish(int(item[0]), item[1])


func _start_web(id: int, path: String) -> bool:
	if not OS.has_feature("web") or not ClassDB.class_exists("JavaScriptBridge"):
		return false
	var bridge: Object = Engine.get_singleton("JavaScriptBridge")
	if bridge == null:
		return false
	var code := "(function(){window.__adoptarFetchOut=window.__adoptarFetchOut||{};var key=%s;fetch(%s,{credentials:'include'}).then(function(r){return r.text().then(function(t){window.__adoptarFetchOut[key]=JSON.stringify({ok:!!r.ok,status:r.status,body:t,error:r.ok?'':('HTTP '+r.status)});});}).catch(function(e){window.__adoptarFetchOut[key]=JSON.stringify({ok:false,status:0,body:'',error:String((e&&e.message)||e||'request failed')});});return '';})()" % [JSON.stringify(str(id)), JSON.stringify(path)]
	bridge.call("eval", code, true)
	return true


func _read_web(id: int, bridge: Object) -> String:
	var code := "(function(){var bag=window.__adoptarFetchOut||{};var key=%s;var v=bag[key]||'';if(v)delete bag[key];return v;})()" % JSON.stringify(str(id))
	var value: Variant = bridge.call("eval", code, true)
	if value == null:
		return ""
	return str(value)


func _start_http(id: int, path: String) -> void:
	var http := HTTPRequest.new()
	http.timeout = 8.0
	http.name = "BoardRequest%d" % id
	add_child(http)
	http.request_completed.connect(_on_http.bind(id, http))
	var err := http.request(_origin() + path)
	if err != OK:
		_finish(id, {"ok": false, "status": 0, "body": "", "error": "request failed (%s)" % error_string(err)})
		http.queue_free()


func _on_http(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray, id: int, http: HTTPRequest) -> void:
	if is_instance_valid(http):
		http.queue_free()
	if result != HTTPRequest.RESULT_SUCCESS:
		_finish(id, {"ok": false, "status": code, "body": "", "error": _http_error(result)})
		return
	if code < 200 or code >= 300:
		_finish(id, {"ok": false, "status": code, "body": body.get_string_from_utf8(), "error": "HTTP %d" % code})
		return
	_finish(id, {"ok": true, "status": code, "body": body.get_string_from_utf8(), "error": ""})


func _http_error(result: int) -> String:
	match result:
		HTTPRequest.RESULT_CANT_CONNECT:
			return "could not connect"
		HTTPRequest.RESULT_CANT_RESOLVE:
			return "could not resolve host"
		HTTPRequest.RESULT_CONNECTION_ERROR:
			return "connection error"
		HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR:
			return "TLS handshake failed"
		HTTPRequest.RESULT_NO_RESPONSE:
			return "no response"
		HTTPRequest.RESULT_TIMEOUT:
			return "timed out"
		_:
			return "request failed"


func _origin() -> String:
	if OS.has_feature("web") and ClassDB.class_exists("JavaScriptBridge"):
		var bridge: Object = Engine.get_singleton("JavaScriptBridge")
		if bridge != null:
			var value: Variant = bridge.call("eval", "window.location.origin", true)
			if typeof(value) == TYPE_STRING and str(value).begins_with("http"):
				return str(value)
	return "https://adoptar.io"

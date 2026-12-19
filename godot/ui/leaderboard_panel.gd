extends PanelContainer
## Right-hand landing column: daily board, game stats, server clock, referrals.

const UiStyle = preload("res://ui/ui_style.gd")

var _clock_wait := 0.0


func _ready() -> void:
	add_theme_stylebox_override("panel", UiStyle.lobby_card())
	for section in [$Body/Board, $Body/Stats, $Body/ClockPanel, $Body/Referrals]:
		(section as PanelContainer).add_theme_stylebox_override("panel", UiStyle.inset_box())
	_title($Body/Board/BoardBox/Title)
	_title($Body/Stats/StatsBox/Title)
	_title($Body/Referrals/ReferralBox/Title)
	UiStyle.paint_muted($Body/Board/BoardBox/Status)
	UiStyle.paint_muted($Body/Stats/StatsBox/Status)
	UiStyle.paint_muted($Body/Referrals/ReferralBox/Status)
	var clock_label := $Body/ClockPanel/ClockBox/ClockLabel as Label
	clock_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.6))
	clock_label.add_theme_font_size_override("font_size", 12)
	var clock := $Body/ClockPanel/ClockBox/Clock as Label
	clock.add_theme_font_override("font", UiStyle.bold())
	clock.add_theme_font_size_override("font_size", 13)
	clock.add_theme_color_override("font_color", Color("5eead4"))
	var gift := $Body/ClockPanel/ClockBox/NextGift as Label
	UiStyle.paint_muted(gift)
	gift.add_theme_font_size_override("font_size", 12)
	var stats_grid := $Body/Stats/StatsBox/Grid as GridContainer
	stats_grid.columns = 1
	stats_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_paint_stat($Body/Stats/StatsBox/Grid/StatOnline, Color("7bed9f"))
	_paint_stat($Body/Stats/StatsBox/Grid/StatQueue, Color("ffd93d"))
	_paint_stat($Body/Stats/StatsBox/Grid/StatSolo, Color("70a3ff"))
	_paint_stat($Body/Stats/StatsBox/Grid/StatFfa, Color("c77dff"))
	_paint_stat($Body/Stats/StatsBox/Grid/StatTeams, Color("ff9f43"))
	for node in [$Body/Stats/StatsBox/Total, $Body/Stats/StatsBox/Popular, $Body/Stats/StatsBox/NewPlayers]:
		(node as Label).add_theme_font_size_override("font_size", 12)
		(node as Label).add_theme_color_override("font_color", Color(1, 1, 1, 0.88))
	_tick_clock()
	if OS.has_feature("web"):
		_fetch("/api/leaderboard?type=daily&limit=8", _on_board)
		_fetch("/api/game-stats", _on_stats)


func _process(delta: float) -> void:
	_clock_wait += delta
	if _clock_wait >= 1.0:
		_clock_wait = 0.0
		_tick_clock()


func _title(node: Node) -> void:
	var label := node as Label
	UiStyle.paint_title(label, UiStyle.MINT, 14)


func _paint_stat(node: Node, color: Color) -> void:
	var label := node as Label
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", color)
	# Grid columns size to the label minimum. Autowrap reports a 0px minimum,
	# so each column collapsed to one character and the line stacked vertically.
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.clip_text = false


func _tick_clock() -> void:
	var utc := Time.get_datetime_dict_from_system(true)
	($Body/ClockPanel/ClockBox/Clock as Label).text = "%02d:%02d:%02d UTC" % [utc.hour, utc.minute, utc.second]


func _origin() -> String:
	if OS.has_feature("web"):
		var value: Variant = JavaScriptBridge.eval("window.location.origin", true)
		if typeof(value) == TYPE_STRING and str(value).begins_with("http"):
			return str(value)
	return "https://adoptar.io"


func _fetch(path: String, cb: Callable) -> void:
	var http := HTTPRequest.new()
	http.timeout = 8.0
	add_child(http)
	http.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
		http.queue_free()
		if result != HTTPRequest.RESULT_SUCCESS or code != 200:
			return
		var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
		if typeof(parsed) == TYPE_DICTIONARY:
			cb.call(parsed)
	)
	var err := http.request(_origin() + path)
	if err != OK:
		http.queue_free()


func _on_board(data: Dictionary) -> void:
	var entries: Variant = data.get("entries", [])
	var rows := $Body/Board/BoardBox/Rows as VBoxContainer
	for child in rows.get_children():
		child.queue_free()
	if typeof(entries) != TYPE_ARRAY or (entries as Array).is_empty():
		($Body/Board/BoardBox/Status as Label).text = "No scores yet. Play to appear!"
		($Body/Board/BoardBox/Status as Label).show()
		return
	($Body/Board/BoardBox/Status as Label).hide()
	var shown := 0
	for entry in entries as Array:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		rows.add_child(_rank_row(entry as Dictionary))
		shown += 1
		if shown >= 8:
			break


func _rank_row(entry: Dictionary) -> PanelContainer:
	var rank := int(entry.get("rank", 0))
	var row := PanelContainer.new()
	row.add_theme_stylebox_override("panel", UiStyle.row_box())
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	row.add_child(box)
	var rank_label := Label.new()
	rank_label.text = "#%d" % rank
	rank_label.custom_minimum_size = Vector2(28, 0)
	var rank_color := Color("ffd93d")
	if rank == 1:
		rank_color = Color("ffd700")
	elif rank == 2:
		rank_color = Color("c0c0c0")
	elif rank == 3:
		rank_color = Color("cd7f32")
	rank_label.add_theme_font_override("font", UiStyle.bold())
	rank_label.add_theme_color_override("font_color", rank_color)
	rank_label.add_theme_font_size_override("font_size", 13)
	box.add_child(rank_label)
	var shelter := str(entry.get("shelterColor", ""))
	if shelter.begins_with("#") and shelter.length() >= 7:
		var dot := ColorRect.new()
		dot.custom_minimum_size = Vector2(10, 10)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot.color = Color.from_string(shelter, Color("7bed9f"))
		box.add_child(dot)
	var name := Label.new()
	name.text = str(entry.get("displayName", "Player"))
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name.clip_text = true
	name.add_theme_font_size_override("font_size", 13)
	box.add_child(name)
	var score := Label.new()
	var value: Variant = entry.get("adoptionScore", entry.get("rtEarned", 0))
	score.text = str(int(value))
	score.add_theme_font_override("font", UiStyle.bold())
	score.add_theme_font_size_override("font_size", 13)
	score.add_theme_color_override("font_color", Color(1, 1, 1, 0.8))
	box.add_child(score)
	return row


func _on_stats(data: Dictionary) -> void:
	var realtime: Variant = data.get("realtime", {})
	var historical: Variant = data.get("historical", {})
	if typeof(realtime) != TYPE_DICTIONARY or typeof(historical) != TYPE_DICTIONARY:
		($Body/Stats/StatsBox/Status as Label).text = "Stats unavailable"
		return
	var live := realtime as Dictionary
	var past := historical as Dictionary
	($Body/Stats/StatsBox/Status as Label).hide()
	($Body/Stats/StatsBox/Grid as GridContainer).show()
	($Body/Stats/StatsBox/Total as Label).show()
	($Body/Stats/StatsBox/Popular as Label).show()
	($Body/Stats/StatsBox/NewPlayers as Label).show()
	# JSON.parse_string stores every number as a float. str(0.0) is "0.0".
	# These counts are whole players or games.
	($Body/Stats/StatsBox/Grid/StatOnline as Label).text = "%d online now" % _whole(live.get("onlinePlayers", 0))
	($Body/Stats/StatsBox/Grid/StatQueue as Label).text = "%d in FFA queue" % _whole(live.get("ffaWaiting", 0))
	($Body/Stats/StatsBox/Grid/StatSolo as Label).text = "%d playing Solo" % _whole(live.get("playingSolo", 0))
	($Body/Stats/StatsBox/Grid/StatFfa as Label).text = "%d playing FFA" % _whole(live.get("playingFfa", 0))
	($Body/Stats/StatsBox/Grid/StatTeams as Label).text = "%d playing Teams" % _whole(live.get("playingTeams", 0))
	($Body/Stats/StatsBox/Total as Label).text = "%d total games played" % _whole(past.get("totalGamesPlayed", 0))
	var popular: Variant = past.get("mostPopularMode", null)
	($Body/Stats/StatsBox/Popular as Label).text = "Popular mode: %s" % ("N/A" if popular == null else str(popular))
	($Body/Stats/StatsBox/NewPlayers as Label).text = "%d new players today" % _whole(past.get("newUsersToday", 0))


func _whole(value: Variant) -> int:
	return int(value)

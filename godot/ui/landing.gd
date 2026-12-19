extends Control
## Guest landing laid out like the original page. Play opens mode select.

const UiStyle = preload("res://ui/ui_style.gd")

signal play_pressed
signal music_volume_changed(percent: float)
signal join_live(match_id: String, mode: String)
signal watch_live(match_id: String)
signal resume_solo(match_id: String)
signal rejoin_live(match_id: String, mode: String)

const DIFFICULTY_DESC := {
	"easy": "Fewer breeder camps, mills form slowly, and the boss and rival vans are weaker. Great for learning the game.",
	"medium": "Balanced camps, mill growth, boss, and rival skill. The standard challenge.",
	"hard": "More camps, mills form fast, an aggressive boss, and rival vans skilled enough to win. For experts.",
}

const SWATCHES := ["7bed9f", "70a3ff", "ff9f43"]

# Same targets as the header anchors in client/index.html.
const HEADER_LINKS := {
	"Privacy": "privacy.html",
	"Cookies": "cookies.html",
	"Terms": "terms.html",
	"Contact": "contact.html",
	"PrivacySettings": "privacy-settings.html",
	"IOParty": "https://iogames.party/",
}
const GOOGLE_AUTH_PATH := "/auth/google"
const DISCORD_AUTH_PATH := "/auth/discord"
const SIGNOUT_PATH := "/auth/signout"

var music_percent := 100.0
var picked_mode := "ffa"
var picked_difficulty := "medium"
var picked_color := "7bed9f"
var saved_solo_id := ""
var _live: Array = []
var _rejoin: Array = []
var _live_key := ""
var _resume_button: Button
var _resume_id: Label
var _live_list: VBoxContainer
var _auth_poll := 0.0
var _auth_wait := 0.0
var auth_signed_in := false
var auth_user_id := ""
var _discord: Button
var _type_theme: Theme


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_paint_chrome()
	_wire_header_links()
	_wire_google()
	_wire_discord()
	_start_auth_fetch()
	%Nick.max_length = 20
	%SaveNick.pressed.connect(_save_nick)
	%LandingPlay.pressed.connect(func() -> void: play_pressed.emit())
	%Music.value_changed.connect(_on_music_slider)
	music_percent = %Music.value
	%LandFfa.pressed.connect(func() -> void: _select_mode("ffa"))
	%LandTeams.pressed.connect(func() -> void: _select_mode("teams"))
	%LandSolo.pressed.connect(func() -> void: _select_mode("solo"))
	%LandEasy.pressed.connect(func() -> void: _select_difficulty("easy"))
	%LandMedium.pressed.connect(func() -> void: _select_difficulty("medium"))
	%LandHard.pressed.connect(func() -> void: _select_difficulty("hard"))
	%LeaderboardBtn.pressed.connect(_open_leaderboard)
	for hex in SWATCHES:
		var swatch := %ColorRow.get_node("Swatch" + hex) as Button
		swatch.pressed.connect(_select_color.bind(hex))
		swatch.focus_mode = Control.FOCUS_NONE
	_select_mode("ffa")
	_select_difficulty("medium")
	_select_color("7bed9f")
	_build_live_controls()
	%Scroll.resized.connect(_fit_page)
	if not get_viewport().size_changed.is_connected(_fit_page):
		get_viewport().size_changed.connect(_fit_page)
	_fit_page()


func has_saved_solo() -> bool:
	return saved_solo_id != ""


func apply_lobby(state: Dictionary) -> void:
	var key := JSON.stringify(state)
	saved_solo_id = str(state.get("saved_solo_id", ""))
	_live = state.get("live", [])
	_rejoin = state.get("rejoin", [])
	_sync_resume()
	if key == _live_key:
		return
	_live_key = key
	_rebuild_live()


func nickname() -> String:
	var typed: String = %Nick.text.strip_edges()
	if typed.is_empty():
		return "Guest"
	return typed


func match_setup() -> Dictionary:
	return {
		"mode": picked_mode,
		"difficulty": picked_difficulty,
		"cpu": %LandCpu.button_pressed,
		"bots": %LandBots.button_pressed,
	}


func _save_nick() -> void:
	var name := nickname()
	%ProfileName.text = name
	%Avatar.text = "?" if name == "Guest" else name.substr(0, 1).to_upper()
	if not OS.has_feature("web"):
		return
	var path := "/auth/profile" if auth_signed_in else "/auth/guest/name"
	var body := JSON.stringify({"nickname": name})
	_js_eval("(function(){fetch(%s,{method:'POST',credentials:'include',headers:{'Content-Type':'application/json'},body:%s}).catch(function(){});return '';})()" % [JSON.stringify(path), JSON.stringify(body)])


func _paint_chrome() -> void:
	%Header.add_theme_stylebox_override("panel", UiStyle.header_box())
	%LeftCard.add_theme_stylebox_override("panel", UiStyle.lobby_card())
	%CenterCard.add_theme_stylebox_override("panel", UiStyle.lobby_card())
	%AvatarBadge.add_theme_stylebox_override("panel", UiStyle.circle_badge())
	UiStyle.paint_title(%Logo, UiStyle.MINT, 22)
	UiStyle.paint_title(%Avatar, UiStyle.MINT, 24)
	%Avatar.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	%Avatar.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	UiStyle.paint_title(%ProfileName, Color.WHITE, 16)
	%ProfileName.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiStyle.paint_muted(%GuestHint)
	%GuestHint.add_theme_font_size_override("font_size", 11)
	%GuestHint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiStyle.paint_primary(%LandingPlay, 18)
	UiStyle.paint_primary(%SaveNick, 12)
	UiStyle.paint_outline(%GoogleButton)
	%FacebookButton.disabled = true
	%FacebookButton.hide()
	for node_name in ["NickLabel", "MusicLabel", "ModeTitle", "LiveTitle", "ColorTitle", "BoostTitle", "DiffTitle"]:
		var label := get_node("%" + node_name) as Label
		UiStyle.paint_title(label, UiStyle.MINT if node_name in ["ModeTitle", "LiveTitle", "ColorTitle"] else Color(1, 1, 1, 0.85), 13 if node_name != "ModeTitle" and node_name != "LiveTitle" else 14)
	%ModeTitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	%LiveTitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	%ColorTitle.add_theme_font_size_override("font_size", 12)
	%ColorTitle.add_theme_color_override("font_color", Color(1, 1, 1, 0.8))
	%BoostTitle.add_theme_font_size_override("font_size", 11)
	%BoostTitle.add_theme_color_override("font_color", Color(1, 1, 1, 0.6))
	UiStyle.paint_muted(%LiveEmpty)
	%LiveEmpty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiStyle.paint_muted(%LandNote)
	%LandNote.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiStyle.paint_muted(%LandDiffDesc)
	%LandDiffDesc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for node_name in ["BuySize", "BuySpeed", "UnlockPresets", "CustomColor", "GradientColor"]:
		var buy := get_node("%" + node_name) as Button
		buy.disabled = true
		buy.focus_mode = Control.FOCUS_NONE
		UiStyle.paint_buy(buy)
	var gift_icon: Texture2D = load("res://assets/lobby/icon-gift.png")
	var trophy_icon: Texture2D = load("res://assets/lobby/icon-trophy.png")
	%DailyGiftBtn.icon = gift_icon
	%LeaderboardBtn.icon = trophy_icon
	%DailyGiftBtn.add_theme_constant_override("icon_max_width", 18)
	%LeaderboardBtn.add_theme_constant_override("icon_max_width", 18)
	UiStyle.paint_locked(%DailyGiftBtn, Color("8e44ad"), Color("ffd93d"))
	_paint_leaderboard_button()


func _open_leaderboard() -> void:
	%LeaderboardModal.open_board()


func _paint_leaderboard_button() -> void:
	var button := %LeaderboardBtn as Button
	button.disabled = false
	button.focus_mode = Control.FOCUS_ALL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var fill := Color("2980b9")
	button.add_theme_stylebox_override("normal", UiStyle.button_box(fill, UiStyle.MINT))
	button.add_theme_stylebox_override("hover", UiStyle.button_box(Color("3498db"), UiStyle.MINT))
	button.add_theme_stylebox_override("pressed", UiStyle.button_box(fill.darkened(0.15), Color("1d6b40")))
	button.add_theme_stylebox_override("disabled", UiStyle.button_box(fill, UiStyle.MINT))
	button.add_theme_stylebox_override("focus", UiStyle.focus_box())
	button.add_theme_color_override("font_color", Color.WHITE)
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_pressed_color", Color.WHITE)
	button.add_theme_font_override("font", UiStyle.bold())
	button.add_theme_font_size_override("font_size", 12)
	button.disabled = false


func _select_mode(mode: String) -> void:
	picked_mode = mode
	UiStyle.paint_choice(%LandFfa, mode == "ffa", 13)
	UiStyle.paint_choice(%LandTeams, mode == "teams", 13)
	UiStyle.paint_choice(%LandSolo, mode == "solo", 13)
	var solo := mode == "solo"
	%LandDifficulty.visible = solo
	%LandCpu.visible = solo
	%LandBots.visible = not solo
	%LandNote.visible = not solo
	_sync_resume()
	_refresh_scale()


func _select_difficulty(level: String) -> void:
	picked_difficulty = level
	UiStyle.paint_choice(%LandEasy, level == "easy", 12)
	UiStyle.paint_choice(%LandMedium, level == "medium", 12)
	UiStyle.paint_choice(%LandHard, level == "hard", 12)
	%LandDiffDesc.text = str(DIFFICULTY_DESC[level])
	_refresh_scale()


func _select_color(hex: String) -> void:
	picked_color = hex
	for entry in SWATCHES:
		var swatch := %ColorRow.get_node("Swatch" + entry) as Button
		swatch.add_theme_stylebox_override("normal", UiStyle.swatch(Color(entry), entry == hex))
		swatch.add_theme_stylebox_override("hover", UiStyle.swatch(Color(entry), true))
		swatch.add_theme_stylebox_override("pressed", UiStyle.swatch(Color(entry), true))
		swatch.add_theme_stylebox_override("focus", UiStyle.swatch(Color(entry), entry == hex))


func _build_live_controls() -> void:
	var box := %LiveEmpty.get_parent()
	_resume_button = Button.new()
	_resume_button.text = "Resume Match"
	_resume_button.visible = false
	_resume_button.focus_mode = Control.FOCUS_NONE
	UiStyle.paint_primary(_resume_button, 16)
	_resume_button.pressed.connect(func() -> void:
		if saved_solo_id != "":
			resume_solo.emit(saved_solo_id)
	)
	box.add_child(_resume_button)
	box.move_child(_resume_button, %LiveTitle.get_index())
	_resume_id = Label.new()
	_resume_id.visible = false
	_resume_id.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_resume_id.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UiStyle.paint_muted(_resume_id)
	box.add_child(_resume_id)
	box.move_child(_resume_id, _resume_button.get_index() + 1)
	_live_list = VBoxContainer.new()
	_live_list.add_theme_constant_override("separation", 6)
	box.add_child(_live_list)
	box.move_child(_live_list, %LiveEmpty.get_index() + 1)


func _sync_resume() -> void:
	if _resume_button == null:
		return
	var show := picked_mode == "solo" and saved_solo_id != ""
	_resume_button.visible = show
	_resume_id.visible = show
	_resume_id.text = saved_solo_id


func _rebuild_live() -> void:
	if _live_list == null:
		return
	for child in _live_list.get_children():
		child.queue_free()
	var mine := {}
	for seat in _rejoin:
		mine[str(seat.get("match_id", ""))] = str(seat.get("mode", "ffa"))
	%LiveEmpty.visible = _live.is_empty() and mine.is_empty()
	var shown := {}
	for entry in _live:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var match_id := str(entry.get("match_id", ""))
		if match_id == "":
			continue
		shown[match_id] = true
		var mode := str(entry.get("mode", "ffa"))
		var humans := int(entry.get("player_count", 0))
		var bots := int(entry.get("bot_count", 0))
		var parts: PackedStringArray = []
		if mine.has(match_id):
			parts.append("you")
		elif humans > 0:
			parts.append("%d player%s" % [humans, "" if humans == 1 else "s"])
		if bots > 0:
			parts.append("%d bot%s" % [bots, "" if bots == 1 else "s"])
		var counts := ", ".join(parts)
		var waiting := bool(entry.get("waiting", false))
		var clock := "waiting for players.."
		if not waiting:
			var secs := int(int(entry.get("duration_ms", 0)) / 1000)
			clock = "%d:%02d" % [int(secs / 60.0), secs % 60]
		var text := "%s   %s   %s" % [mode.to_upper(), counts, clock]
		var action := "Rejoin" if mine.has(match_id) else ("Join" if waiting or bool(entry.get("can_hot_join", false)) else "")
		_live_list.add_child(_live_row(match_id, mode, text, action, not waiting and not mine.has(match_id)))
	for match_id in mine.keys():
		if shown.has(match_id):
			continue
		_live_list.add_child(_live_row(str(match_id), str(mine[match_id]), "%s   you" % str(mine[match_id]).to_upper(), "Rejoin", false))
	_refresh_scale()


func _live_row(match_id: String, mode: String, text: String, action: String, watch: bool) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var info := Label.new()
	info.text = text
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UiStyle.paint_muted(info)
	row.add_child(info)
	if action == "Join":
		var join := Button.new()
		join.text = "Join"
		join.focus_mode = Control.FOCUS_NONE
		UiStyle.paint_primary(join, 12)
		join.pressed.connect(func() -> void: join_live.emit(match_id, mode))
		row.add_child(join)
	elif action == "Rejoin":
		var rejoin := Button.new()
		rejoin.text = "Rejoin"
		rejoin.focus_mode = Control.FOCUS_NONE
		UiStyle.paint_primary(rejoin, 12)
		rejoin.pressed.connect(func() -> void: rejoin_live.emit(match_id, mode))
		row.add_child(rejoin)
	if watch:
		var watch_button := Button.new()
		watch_button.text = "Watch"
		watch_button.focus_mode = Control.FOCUS_NONE
		UiStyle.paint_outline(watch_button)
		watch_button.pressed.connect(func() -> void: watch_live.emit(match_id))
		row.add_child(watch_button)
	return row


func _wire_header_links() -> void:
	for node in %Policy.get_children():
		if not node is BaseButton:
			continue
		var button := node as BaseButton
		var href := str(HEADER_LINKS.get(str(button.name), ""))
		button.set_meta("href", href)
		button.focus_mode = Control.FOCUS_NONE
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		_paint_header_link(button)
		if href != "":
			button.pressed.connect(_open_href.bind(href))


func _on_music_slider(v: float) -> void:
	music_percent = v
	music_volume_changed.emit(v)


func _wire_google() -> void:
	%GoogleButton.disabled = false
	%GoogleButton.focus_mode = Control.FOCUS_NONE
	%GoogleButton.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	%GoogleButton.set_meta("href", GOOGLE_AUTH_PATH)
	%GoogleButton.pressed.connect(_on_google_pressed)


func _wire_discord() -> void:
	var google := %GoogleButton as Button
	var parent := google.get_parent()
	var row := HBoxContainer.new()
	row.name = "AuthRow"
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(row)
	parent.move_child(row, google.get_index())
	google.reparent(row)
	google.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_discord = Button.new()
	_discord.name = "DiscordButton"
	_discord.text = "Sign in with Discord"
	_discord.focus_mode = Control.FOCUS_NONE
	_discord.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_discord.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_discord.set_meta("href", DISCORD_AUTH_PATH)
	UiStyle.paint_outline(_discord)
	row.add_child(_discord)
	_discord.pressed.connect(_on_discord_pressed)


func _paint_header_link(button: BaseButton) -> void:
	var empty := StyleBoxEmpty.new()
	empty.content_margin_left = 2
	empty.content_margin_right = 2
	empty.content_margin_top = 2
	empty.content_margin_bottom = 2
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		button.add_theme_stylebox_override(state, empty)
	button.add_theme_font_override("font", UiStyle.bold())
	button.add_theme_font_size_override("font_size", 12)
	button.add_theme_color_override("font_color", Color(1, 1, 1, 0.8))
	button.add_theme_color_override("font_hover_color", UiStyle.MINT)
	button.add_theme_color_override("font_pressed_color", UiStyle.MINT)
	button.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.45))


func _on_google_pressed() -> void:
	var href := str(%GoogleButton.get_meta("href", GOOGLE_AUTH_PATH))
	if href == GOOGLE_AUTH_PATH:
		href = _with_ref(href)
	_open_href(href)


func _on_discord_pressed() -> void:
	var href := DISCORD_AUTH_PATH
	if _discord != null:
		href = str(_discord.get_meta("href", DISCORD_AUTH_PATH))
	if href == DISCORD_AUTH_PATH:
		href = _with_ref(href)
	_open_href(href)


func _with_ref(href: String) -> String:
	var ref := _js_eval("(function(){try{return localStorage.getItem('rescueworld_ref')||'';}catch(e){return '';}})()")
	if ref == "":
		return href
	return href + "?ref=" + ref.uri_encode()


func _open_href(url: String) -> void:
	if url == "":
		return
	if OS.has_feature("web"):
		var opened := _js_eval("window.location.assign(%s)" % JSON.stringify(url))
		if opened != "__no_js__":
			return
	OS.shell_open(url)


func _start_auth_fetch() -> void:
	if not OS.has_feature("web"):
		set_process(false)
		return
	_js_eval("(function(){if(window.__adoptarAuthStarted)return '';window.__adoptarAuthStarted=true;window.__adoptarAuthJson=window.__adoptarAuthJson||'';fetch('/auth/me',{credentials:'include'}).then(function(r){return r.json()}).then(function(data){window.__adoptarAuthJson=JSON.stringify(data)}).catch(function(){window.__adoptarAuthJson='{}'});return '';})()")


func _process(delta: float) -> void:
	if not OS.has_feature("web"):
		set_process(false)
		return
	_auth_wait += delta
	_auth_poll += delta
	if _auth_poll < 0.2:
		return
	_auth_poll = 0.0
	var raw := _js_eval("(function(){try{return window.__adoptarAuthJson||'';}catch(e){return '';}})()")
	if raw == "":
		if _auth_wait > 8.0:
			set_process(false)
		return
	set_process(false)
	_apply_auth(raw)


func _apply_auth(raw: String) -> void:
	var parsed: Variant = JSON.parse_string(raw)
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var data := parsed as Dictionary
	auth_signed_in = bool(data.get("signedIn", false))
	auth_user_id = _auth_text(data.get("userId", ""))
	var name := _auth_text(data.get("displayName", ""))
	if name != "":
		%ProfileName.text = name
		%Avatar.text = name.substr(0, 1).to_upper()
		if %Nick.text.strip_edges() == "":
			%Nick.text = name
	if auth_signed_in:
		%GoogleButton.text = "Sign out"
		%GoogleButton.set_meta("href", SIGNOUT_PATH)
		if _discord != null:
			_discord.hide()
	else:
		%GoogleButton.text = "Sign in with Google"
		%GoogleButton.set_meta("href", GOOGLE_AUTH_PATH)
		%GoogleButton.disabled = false
		if _discord != null:
			_discord.show()
			_discord.disabled = false
			_discord.text = "Sign in with Discord"
			_discord.set_meta("href", DISCORD_AUTH_PATH)


func _auth_text(value: Variant) -> String:
	# JSON null becomes the literal "<null>" through str(), which then filled
	# the guest name, nickname field, and match join name.
	if value == null:
		return ""
	var text := str(value).strip_edges()
	if text == "" or text == "<null>" or text.to_lower() == "null":
		return ""
	return text


func _js_eval(code: String) -> String:
	if not OS.has_feature("web"):
		return ""
	if not ClassDB.class_exists("JavaScriptBridge"):
		return "__no_js__"
	var bridge = Engine.get_singleton("JavaScriptBridge")
	if bridge == null:
		return "__no_js__"
	var value = bridge.call("eval", code, true)
	if value == null:
		return ""
	return str(value).strip_edges()


func _fit_page() -> void:
	var avail := size.x
	if avail <= 1.0 and get_viewport() != null:
		avail = get_viewport().get_visible_rect().size.x
	if avail <= 1.0:
		return
	var css := GameplayHud.css_window()
	if css.x < 2.0 and get_viewport() != null:
		css = Vector2(get_viewport().size)
	var phone := css.x > 2.0 and css.y > 2.0 and minf(css.x, css.y) < 560.0
	# Desktop stretches the page to the scroll. Phone must not feed the
	# scroll's content width back in, or the cards grow past the screen.
	if phone:
		%Page.custom_minimum_size.x = 0
	else:
		var scroll_w: float = %Scroll.size.x
		%Page.custom_minimum_size.x = maxf(scroll_w - 8.0, 0.0) if scroll_w > 1.0 else 0.0
	_stack_columns(phone, avail)
	_apply_safe_insets()
	var factor := 1.0
	if phone:
		factor = maxf(GameplayHud.design_per_css(get_viewport()), 1.0)
	_apply_type_scale(factor, phone)
	if has_node("%LandingPlay"):
		var play := %LandingPlay as Control
		var tap := GameplayHud.px_for(get_viewport(), 48.0) if phone else 0.0
		play.custom_minimum_size = Vector2(maxf(220.0, play.custom_minimum_size.x), maxf(56.0, tap))


func _stack_columns(stack: bool, view: float) -> void:
	if not has_node("%Columns"):
		return
	var columns := %Columns as GridContainer
	var left := columns.get_node_or_null("LeftCard") as Control
	var center := columns.get_node_or_null("CenterCard") as Control
	var right := columns.get_node_or_null("LeaderboardPanel") as Control
	if left == null or center == null or right == null:
		return
	if stack:
		columns.columns = 1
		columns.move_child(center, 0)
		columns.move_child(left, 1)
		columns.move_child(right, 2)
		for card in [center, left, right]:
			card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			card.custom_minimum_size.x = 0
	else:
		columns.columns = 3
		columns.move_child(left, 0)
		columns.move_child(center, 1)
		columns.move_child(right, 2)
		left.custom_minimum_size.x = 300
		center.custom_minimum_size.x = 420
		right.custom_minimum_size.x = 280
		for card in [left, center, right]:
			card.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _refresh_scale() -> void:
	if not is_inside_tree():
		return
	var css := GameplayHud.css_window()
	if css.x < 2.0 and get_viewport() != null:
		css = Vector2(get_viewport().size)
	var phone := css.x > 2.0 and css.y > 2.0 and minf(css.x, css.y) < 560.0
	var factor := maxf(GameplayHud.design_per_css(get_viewport()), 1.0) if phone else 1.0
	_apply_type_scale(factor, phone)


func _apply_safe_insets() -> void:
	var k := GameplayHud.design_per_css(get_viewport())
	var insets := GameplayHud.safe_insets_css()
	offset_left = insets.x * k
	offset_top = insets.y * k
	offset_right = -insets.z * k
	offset_bottom = -insets.w * k


func _apply_type_scale(factor: float, phone: bool) -> void:
	if _type_theme == null:
		_type_theme = theme.duplicate() if theme != null else UiStyle.theme().duplicate()
	var floor := GameplayHud.font_floor(get_viewport(), phone)
	_type_theme.default_font_size = maxi(int(round(15.0 * factor)), floor)
	theme = _type_theme
	_scale_font_tree(self, factor, floor)
	_scale_tap_targets(self)


func _scale_font_tree(node: Node, factor: float, floor: int) -> void:
	if node is Control:
		var c := node as Control
		if c.has_theme_font_size_override("font_size"):
			if not c.has_meta("_base_font"):
				c.set_meta("_base_font", c.get_theme_font_size("font_size"))
			var base := int(c.get_meta("_base_font"))
			if base > 0:
				c.add_theme_font_size_override("font_size", maxi(floor, int(round(float(base) * factor))))
	for child in node.get_children():
		_scale_font_tree(child, factor, floor)


func _scale_tap_targets(node: Node) -> void:
	if node is BaseButton:
		var btn := node as BaseButton
		if not btn.has_meta("_base_min"):
			btn.set_meta("_base_min", btn.custom_minimum_size)
		var base: Vector2 = btn.get_meta("_base_min")
		var tap := float(GameplayHud.font_px(get_viewport(), 48.0))
		btn.custom_minimum_size = Vector2(maxf(base.x, tap), maxf(base.y, tap))
	for child in node.get_children():
		_scale_tap_targets(child)

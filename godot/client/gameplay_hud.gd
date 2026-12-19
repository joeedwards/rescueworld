extends CanvasLayer
class_name GameplayHud

const UiStyle = preload("res://ui/ui_style.gd")
## In-match HUD from client/index.html and the render() stats in client/src/main.ts.
## Top: size, match clock, season, adoption/shelter timer, team score, options.
## Bottom: pets carried, rescue tokens, adoption count and outdoor strays.
## Minimap is the 120px canvas. Options mute music and effects and leave the match.

signal exit_to_lobby
signal random_port_pressed
signal home_port_pressed
signal build_pressed

const MAP_PX := 120.0
# client/index.html .top-bar height and .bottom-bar height. The world camera
# uses these so a van on the map edge is not drawn inside the bars.
# Phone layout grows the bars; bar_pad() is the live height.
const HUD_TOP_PX := 48.0
const HUD_BOTTOM_PX := 72.0
const FPS_STORAGE_KEY := "rescueworld_fps"
# Shorter side under this CSS height/width uses the thumb layout.
const PHONE_CSS := 560.0


static func minimap_breeder_ops(px: float, py: float, now_ms: int) -> Array:
	# client/src/main.ts minimap breeder camps: 4px #8B4513 disc, red stroke, red glow.
	var glow := 0.5 + 0.5 * sin(float(now_ms) / 200.0)
	var at := Vector2(px, py)
	return [
		{"op": "circle", "at": at, "r": 6.0 + glow * 2.0, "color": Color(1.0, 68.0 / 255.0, 68.0 / 255.0, 0.28), "role": "glow"},
		{"op": "circle", "at": at, "r": 4.0, "color": Color("8B4513"), "role": "camp"},
		{"op": "arc", "at": at, "r": 4.0, "color": Color(1.0, 68.0 / 255.0, 68.0 / 255.0, 0.7 + glow * 0.3), "width": 2.0, "role": "stroke"},
	]

var _audio: Node
var _size: Label
var _clock: Label
var _season_box: PanelContainer
var _season: Label
var _timer: Label
var _teams: Label
var _pets: Label
var _tokens: Label
var _adoptions: Label
var _settings: PanelContainer
var _music: CheckButton
var _sfx: CheckButton
var _shake: CheckButton
var _hide: CheckButton
var _van: OptionButton
var _fps: OptionButton
var _map: Minimap
var _map_at := 0
var _random_port: Button
var _home_port: Button
var _build: Button
var _home_locked := false
var _driving := false
var _touch_play := false
var _top_bar: ColorRect
var _bottom_bar: ColorRect
var _top_stack: Control
var _top_row: HFlowContainer
var _options: Button
var _map_wrap: Panel
var _port_row: HBoxContainer
var _pad := Vector2(HUD_TOP_PX, HUD_BOTTOM_PX)
var _layout_key := ""
var _fitting := false


func _ready() -> void:
	layer = 12
	var root := Control.new()
	root.name = "HudRoot"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Project default filter is nearest for world sprites. UI text needs linear
	# sampling or stretched glyphs drop pixels and look broken.
	root.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(root)
	_build_top(root)
	_build_bottom(root)
	_build_ports(root)
	_build_minimap(root)
	_build_settings(root)
	visible = false
	if not get_viewport().size_changed.is_connected(_apply_layout):
		get_viewport().size_changed.connect(_apply_layout)
	_apply_layout()


func bind_audio(node: Node) -> void:
	_audio = node
	if _audio == null:
		return
	if _music != null and _audio.has_method("is_music_muted"):
		_music.set_pressed_no_signal(not _audio.is_music_muted())
	if _sfx != null and _audio.has_method("is_sfx_muted"):
		_sfx.set_pressed_no_signal(not _audio.is_sfx_muted())
	if _van != null and _audio.has_method("get_van_sound_type"):
		_select_van(str(_audio.get_van_sound_type()))


func apply_music_mute(muted: bool) -> void:
	if _audio != null and _audio.has_method("set_music_muted"):
		_audio.set_music_muted(muted)


func apply_sfx_mute(muted: bool) -> void:
	if _audio != null and _audio.has_method("set_sfx_muted"):
		_audio.set_sfx_muted(muted)


func hide_match() -> void:
	visible = false
	if _settings != null:
		_settings.hide()


func update_from(snap: Dictionary, player_id: String) -> void:
	if _size == null:
		return
	if bool(snap.get("match_over", false)):
		visible = false
		if _settings != null:
			_settings.hide()
		return
	var me := {}
	for p in snap.get("players", []):
		if typeof(p) == TYPE_DICTIONARY and str(p.get("id", "")) == player_id:
			me = p
			break
	visible = true
	var season := str(snap.get("season", GameConstants.get_current_season()))
	_paint_season(season)
	_clock.text = _clock_text(int(snap.get("tick", 0)))
	var stray := int(snap.get("total_outdoor_strays", (snap.get("pets", []) as Array).size()))
	if me.is_empty():
		var followed := _spectator_followed(player_id)
		if not followed.is_empty():
			var size_n := int(floor(float(followed.get("size", 0))))
			var cap := mini(size_n, int(GameConstants.VAN_MAX_CAPACITY))
			var inside := int(followed.get("pets_inside_count", followed.get("petsInsideCount", 0)))
			var name := str(followed.get("display_name", followed.get("displayName", followed.get("id", "Van"))))
			_size.text = "%s - Size: %d" % [name, size_n]
			_pets.text = "Pets: %d/%d" % [inside, cap]
			_tokens.text = "%s RT" % _format_number(int(followed.get("money", followed.get("rt", 0))))
		else:
			_size.text = "Spectating" if player_id == "spectator" else "Size: --"
			_pets.text = ""
			_tokens.text = "-- RT"
		_timer.text = ""
		_teams.text = ""
		if player_id == "spectator":
			# client/index.html #observer-overlay, plus A/D from onKeyDown.
			_adoptions.text = "← → or A/D: cycle vans | Tap a van | Minimap: free look"
		else:
			_adoptions.text = "Strays: %d" % stray
		_show_ports({}, true)
	else:
		var eliminated := bool(me.get("eliminated", false))
		var size_n := int(floor(float(me.get("size", 0))))
		var cap := mini(size_n, int(GameConstants.VAN_MAX_CAPACITY))
		var inside := int(me.get("pets_inside_count", me.get("petsInsideCount", 0)))
		var adopts := int(me.get("total_adoptions", me.get("totalAdoptions", 0)))
		var rt := int(me.get("money", me.get("rt", 0)))
		_size.text = "Observer Mode" if eliminated else "Size: %d" % size_n
		_pets.text = "WASD to pan | Drag to move" if eliminated else "Pets: %d/%d" % [inside, cap]
		_tokens.text = "%s RT" % _format_number(rt)
		_timer.text = "Pts %d   %s" % [adopts, _shelter_label(snap, me)]
		var boost := ""
		var until := int(me.get("speed_boost_until", me.get("speedBoostUntil", 0)))
		var tick := int(snap.get("tick", 0))
		if until > tick:
			boost = "  |  Speed: %.1fs" % (float(until - tick) / float(GameConstants.TICK_RATE))
		_adoptions.text = "Adoptions: %d  |  Strays: %d%s" % [adopts, stray, boost]
		_show_ports(me, eliminated)
		var team := str(me.get("team", ""))
		var scores: Dictionary = snap.get("team_scores", {})
		if team != "":
			_teams.text = "Red: %d   Blue: %d" % [int(scores.get("red", 0)), int(scores.get("blue", 0))]
		else:
			_teams.text = ""
	var now := Time.get_ticks_msec()
	if _map != null and now - _map_at >= 80:
		_map_at = now
		_map.snap = snap
		_map.local_id = player_id
		_map.queue_redraw()
	_relayout_if_text_changed()


func _spectator_followed(player_id: String) -> Dictionary:
	if player_id != "spectator":
		return {}
	var view := get_parent()
	if view == null or not view.has_method("spectator_hud_player"):
		return {}
	var got = view.spectator_hud_player()
	if typeof(got) != TYPE_DICTIONARY:
		return {}
	return got


func _build_top(root: Control) -> void:
	_top_bar = ColorRect.new()
	_top_bar.color = Color(30.0 / 255.0, 35.0 / 255.0, 50.0 / 255.0, 0.72)
	_top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_top_bar.offset_bottom = HUD_TOP_PX
	root.add_child(_top_bar)
	_top_stack = Control.new()
	_top_stack.set_anchors_preset(Control.PRESET_FULL_RECT)
	_top_stack.offset_left = 12
	_top_stack.offset_right = -88
	_top_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_bar.add_child(_top_stack)
	_top_row = HFlowContainer.new()
	_top_row.set_anchors_preset(Control.PRESET_FULL_RECT)
	_top_row.alignment = FlowContainer.ALIGNMENT_CENTER
	_top_row.add_theme_constant_override("h_separation", 16)
	_top_row.add_theme_constant_override("v_separation", 8)
	_top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_stack.add_child(_top_row)
	_size = _text(Color("7bed9f"), 15)
	_size.text = "Size: 1"
	_top_row.add_child(_size)
	_clock = _text(Color(1, 1, 1, 0.75), 14)
	_clock.text = "00:00:00"
	_top_row.add_child(_clock)
	_season_box = PanelContainer.new()
	_season_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_row.add_child(_season_box)
	_season = _text(Color("fff3b0"), 12)
	_season.text = "Summer"
	_season_box.add_child(_season)
	_timer = _text(Color.WHITE, 14)
	_timer.text = "Pts 0   Shelter --"
	_top_row.add_child(_timer)
	_teams = _text(Color.WHITE, 14)
	_top_row.add_child(_teams)
	_options = Button.new()
	_options.name = "Options"
	_options.text = "Options"
	_options.focus_mode = Control.FOCUS_NONE
	_options.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_options.offset_left = -100
	_options.offset_top = 8
	_options.offset_right = -12
	_options.offset_bottom = 40
	_options.pressed.connect(func() -> void: _settings.visible = not _settings.visible)
	root.add_child(_options)


func _build_bottom(root: Control) -> void:
	_bottom_bar = ColorRect.new()
	_bottom_bar.color = Color(22.0 / 255.0, 26.0 / 255.0, 38.0 / 255.0, 0.55)
	_bottom_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bottom_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_bottom_bar.offset_top = -HUD_BOTTOM_PX
	root.add_child(_bottom_bar)
	var col := Control.new()
	col.name = "BottomCol"
	col.set_anchors_preset(Control.PRESET_FULL_RECT)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bottom_bar.add_child(col)
	_pets = _text(Color("ffd93d"), 14)
	_pets.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pets.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pets.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_pets.text = "Pets: 0/1"
	col.add_child(_pets)
	_tokens = _text(Color("ffd93d"), 14)
	_tokens.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tokens.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tokens.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_tokens.text = "0 RT"
	col.add_child(_tokens)
	_adoptions = _text(Color(1, 1, 1, 0.75), 12)
	_adoptions.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_adoptions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_adoptions.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_adoptions.text = "Adoptions: 0  |  Strays: 0"
	col.add_child(_adoptions)


func _build_ports(root: Control) -> void:
	# client/index.html .bottom-action-bar: bottom 90px, right 16px.
	# port-btn is Random [P] (n). shelter-port-btn is Home [H] (n).
	_port_row = HBoxContainer.new()
	_port_row.name = "PortRow"
	_port_row.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_port_row.offset_left = -360
	_port_row.offset_top = -90.0 - 40.0
	_port_row.offset_right = -16
	_port_row.offset_bottom = -90
	_port_row.alignment = BoxContainer.ALIGNMENT_END
	_port_row.add_theme_constant_override("separation", 6)
	_port_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_port_row)
	# Above the port row and the 72px bottom bar, on the right. The left half
	# stays clear for the touch stick, and the van stays in the middle.
	_build = _port_button(
		"Build",
		Color(60.0 / 255.0, 55.0 / 255.0, 30.0 / 255.0, 0.85),
		Color("e6c235"),
		Color("ffd93d")
	)
	_build.text = "E / Build"
	_build.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_build.offset_left = -148
	_build.offset_top = -176
	_build.offset_right = -16
	_build.offset_bottom = -136
	_build.pressed.connect(func() -> void: build_pressed.emit())
	root.add_child(_build)
	_random_port = _port_button(
		"RandomPort",
		Color(60.0 / 255.0, 40.0 / 255.0, 80.0 / 255.0, 0.85),
		Color("a855f7"),
		Color("c77dff")
	)
	_random_port.pressed.connect(func() -> void: random_port_pressed.emit())
	_port_row.add_child(_random_port)
	_home_port = _port_button(
		"HomePort",
		Color(20.0 / 255.0, 60.0 / 255.0, 50.0 / 255.0, 0.85),
		Color("047857"),
		Color("10b981")
	)
	_home_port.pressed.connect(_on_home_port)
	_port_row.add_child(_home_port)


func _port_button(node_name: String, bg: Color, border: Color, font: Color) -> Button:
	var btn := Button.new()
	btn.name = node_name
	btn.focus_mode = Control.FOCUS_NONE
	btn.visible = false
	btn.add_theme_color_override("font_color", font)
	btn.add_theme_color_override("font_hover_color", font)
	btn.add_theme_color_override("font_pressed_color", font)
	btn.add_theme_font_size_override("font_size", 12)
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(2)
	box.set_corner_radius_all(8)
	box.content_margin_left = 12
	box.content_margin_right = 12
	box.content_margin_top = 8
	box.content_margin_bottom = 8
	btn.add_theme_stylebox_override("normal", box)
	btn.add_theme_stylebox_override("hover", box)
	btn.add_theme_stylebox_override("pressed", box)
	btn.add_theme_stylebox_override("disabled", box)
	return btn


func _show_ports(me: Dictionary, eliminated: bool) -> void:
	# client/src/main.ts render(): Random [P] (portCharges) while playing,
	# Home [H] (shelterPortCharges), locked until the player has a shelter.
	if _random_port == null or _home_port == null:
		return
	if me.is_empty() or eliminated:
		_driving = false
		_random_port.visible = false
		_home_port.visible = false
		_refresh_build()
		return
	_driving = true
	var ports := int(me.get("port_charges", me.get("portCharges", 0)))
	var homes := int(me.get("shelter_port_charges", me.get("shelterPortCharges", 0)))
	_random_port.text = "Random [P] (%d)" % ports
	_random_port.visible = ports > 0
	var sid := str(me.get("shelter_id", me.get("shelterId", "")))
	_home_locked = sid == ""
	_home_port.text = "Home [H] (%d)%s" % [homes, " 🔒" if _home_locked else ""]
	_home_port.modulate.a = 0.6 if _home_locked else 1.0
	_home_port.visible = homes > 0
	_refresh_build()


func note_touch_play() -> void:
	# A real touch shows the build button. Keyboard driving stays on.
	_touch_play = true
	_refresh_build()


func _refresh_build() -> void:
	if _build == null:
		return
	var touch := _touch_play or DisplayServer.is_touchscreen_available()
	_build.visible = _driving and touch


func _on_home_port() -> void:
	if _home_locked:
		return
	home_port_pressed.emit()


func _build_minimap(root: Control) -> void:
	_map_wrap = Panel.new()
	_map_wrap.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_map_wrap.offset_left = -148
	_map_wrap.offset_top = 56
	_map_wrap.offset_right = -12
	_map_wrap.offset_bottom = 192
	_map_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_map_wrap)
	_map = Minimap.new()
	_map.position = Vector2(6, 6)
	_map.size = Vector2(MAP_PX, MAP_PX)
	_map.custom_minimum_size = Vector2(MAP_PX, MAP_PX)
	_map.pan_world.connect(_on_minimap_pan)
	_map_wrap.add_child(_map)


func _build_settings(root: Control) -> void:
	_settings = PanelContainer.new()
	_settings.visible = false
	_settings.z_index = 5
	_settings.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_settings.offset_left = -260
	_settings.offset_top = 56
	_settings.offset_right = -12
	_settings.offset_bottom = 560
	_settings.mouse_filter = Control.MOUSE_FILTER_STOP
	var box_style := StyleBoxFlat.new()
	box_style.bg_color = Color(35.0 / 255.0, 42.0 / 255.0, 60.0 / 255.0, 0.94)
	box_style.border_color = Color(1, 1, 1, 0.2)
	box_style.set_border_width_all(2)
	box_style.set_corner_radius_all(12)
	box_style.content_margin_left = 12
	box_style.content_margin_right = 12
	box_style.content_margin_top = 10
	box_style.content_margin_bottom = 10
	_settings.add_theme_stylebox_override("panel", box_style)
	root.add_child(_settings)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	_settings.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 6)
	scroll.add_child(box)
	var title := _text(Color("7bed9f"), 14)
	title.text = "Options"
	box.add_child(title)
	_music = CheckButton.new()
	_music.text = "Music"
	_music.button_pressed = true
	_music.focus_mode = Control.FOCUS_NONE
	_music.toggled.connect(func(on: bool) -> void: apply_music_mute(not on))
	box.add_child(_music)
	_sfx = CheckButton.new()
	_sfx.text = "Sound effects"
	_sfx.button_pressed = true
	_sfx.focus_mode = Control.FOCUS_NONE
	_sfx.toggled.connect(func(on: bool) -> void: apply_sfx_mute(not on))
	box.add_child(_sfx)
	_shake = CheckButton.new()
	_shake.name = "ShakeToggle"
	_shake.text = "Screen shake"
	_shake.button_pressed = true
	_shake.focus_mode = Control.FOCUS_NONE
	_shake.toggled.connect(_on_screen_shake)
	box.add_child(_shake)
	_hide = CheckButton.new()
	_hide.text = "Hide strays on minimap"
	_hide.focus_mode = Control.FOCUS_NONE
	_hide.toggled.connect(_on_hide_strays)
	box.add_child(_hide)
	var van_label := _text(Color(1, 1, 1, 0.9), 13)
	van_label.text = "Van sound"
	box.add_child(van_label)
	_van = OptionButton.new()
	_van.focus_mode = Control.FOCUS_NONE
	_van.add_item("Off")
	_van.set_item_metadata(0, "off")
	_van.add_item("1969 Camaro Z28")
	_van.set_item_metadata(1, "camaro")
	_van.add_item("Silent EV")
	_van.set_item_metadata(2, "ev")
	_van.select(1)
	_van.item_selected.connect(_on_van)
	box.add_child(_van)
	var fps_label := _text(Color(1, 1, 1, 0.9), 13)
	fps_label.text = "Frame rate"
	box.add_child(fps_label)
	_fps = OptionButton.new()
	_fps.focus_mode = Control.FOCUS_NONE
	_fps.add_item("60 FPS")
	_fps.set_item_metadata(0, 60)
	_fps.add_item("30 FPS")
	_fps.set_item_metadata(1, 30)
	_fps.item_selected.connect(_on_fps)
	box.add_child(_fps)
	_apply_stored_fps()
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	box.add_child(buttons)
	var leave := Button.new()
	leave.text = "Exit to lobby"
	leave.focus_mode = Control.FOCUS_NONE
	leave.add_theme_color_override("font_color", Color("ff6b6b"))
	leave.pressed.connect(func() -> void:
		_settings.hide()
		exit_to_lobby.emit()
	)
	buttons.add_child(leave)
	var close := Button.new()
	close.text = "Close"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(func() -> void: _settings.hide())
	buttons.add_child(close)


func _on_screen_shake(on: bool) -> void:
	var view := get_parent()
	if view == null:
		return
	var feel := view.get_node_or_null("GameFeel")
	if feel != null and feel.has_method("set_shake_enabled"):
		feel.set_shake_enabled(on)


func _on_hide_strays(on: bool) -> void:
	if _map != null:
		_map.hide_strays = on
		_map.queue_redraw()


func _on_van(index: int) -> void:
	if _audio != null and _audio.has_method("set_van_sound_type") and _van != null:
		_audio.set_van_sound_type(str(_van.get_item_metadata(index)))


func _on_fps(index: int) -> void:
	if _fps == null:
		return
	_set_fps(int(_fps.get_item_metadata(index)))


func _apply_stored_fps() -> void:
	var fps := _read_stored_fps()
	if _fps != null:
		_fps.set_block_signals(true)
		_fps.select(1 if fps == 30 else 0)
		_fps.set_block_signals(false)
	_set_fps(fps)


func _read_stored_fps() -> int:
	# client/src/main.ts getStoredFps: only the stored value "30" selects 30. Default is 60.
	if _js_local("get") == "30":
		return 30
	return 60


func _set_fps(fps: int) -> void:
	var chosen := 30 if fps == 30 else 60
	Engine.max_fps = chosen
	_write_stored_fps(chosen)


func _write_stored_fps(fps: int) -> void:
	if not OS.has_feature("web") or not ClassDB.class_exists("JavaScriptBridge"):
		return
	var bridge = Engine.get_singleton("JavaScriptBridge")
	if bridge == null:
		return
	var code := "(function(){try{localStorage.setItem('%s','%d');}catch(e){}return '%d';})()" % [FPS_STORAGE_KEY, fps, fps]
	bridge.call("eval", code, true)


func _js_local(_op: String) -> String:
	if not OS.has_feature("web") or not ClassDB.class_exists("JavaScriptBridge"):
		return ""
	var bridge = Engine.get_singleton("JavaScriptBridge")
	if bridge == null:
		return ""
	var code := "(function(){try{return localStorage.getItem('%s')||'';}catch(e){return '';}})()" % FPS_STORAGE_KEY
	var value = bridge.call("eval", code, true)
	if value == null:
		return ""
	return str(value).strip_edges()


func _on_minimap_pan(world_pos: Vector2) -> void:
	var view := get_parent()
	if view != null and view.has_method("pan_to_world"):
		view.pan_to_world(world_pos)


func _select_van(kind: String) -> void:
	if _van == null:
		return
	for i in _van.item_count:
		if str(_van.get_item_metadata(i)) == kind:
			_van.select(i)
			return


func _paint_season(season: String) -> void:
	var names := {"winter": "Winter", "spring": "Spring", "summer": "Summer", "fall": "Fall"}
	var colors := {
		"winter": [Color(100.0 / 255.0, 150.0 / 255.0, 220.0 / 255.0, 0.45), Color("d0e8ff")],
		"spring": [Color(80.0 / 255.0, 180.0 / 255.0, 80.0 / 255.0, 0.45), Color("a8f0a8")],
		"summer": [Color(220.0 / 255.0, 180.0 / 255.0, 50.0 / 255.0, 0.45), Color("fff3b0")],
		"fall": [Color(200.0 / 255.0, 120.0 / 255.0, 50.0 / 255.0, 0.45), Color("ffd8a8")],
	}
	_season.text = str(names.get(season, season.capitalize()))
	var pair: Array = colors.get(season, colors["summer"])
	_season.add_theme_color_override("font_color", pair[1])
	var box := StyleBoxFlat.new()
	box.bg_color = pair[0]
	box.set_corner_radius_all(4)
	box.content_margin_left = 8
	box.content_margin_right = 8
	box.content_margin_top = 2
	box.content_margin_bottom = 2
	_season_box.add_theme_stylebox_override("panel", box)


func _shelter_label(snap: Dictionary, me: Dictionary) -> String:
	var sid := str(me.get("shelter_id", me.get("shelterId", "")))
	if sid == "":
		return "Shelter --"
	for s in snap.get("shelters", []):
		if typeof(s) != TYPE_DICTIONARY or str(s.get("id", "")) != sid:
			continue
		var tier := int(s.get("tier", 0))
		if tier <= 0:
			tier = GameConstants.shelter_tier(float(s.get("size", 0)))
		return "Shelter lvl%d" % tier
	return "Shelter --"


func _clock_text(tick: int) -> String:
	var total := int(floor(float(tick) / float(GameConstants.TICK_RATE)))
	var hours := int(total / 3600)
	var mins := int((total % 3600) / 60)
	var secs := total % 60
	return "%02d:%02d:%02d" % [hours, mins, secs]


func _format_number(n: int) -> String:
	var sign := "-" if n < 0 else ""
	var v := absi(n)
	if v < 1000:
		return "%s%d" % [sign, v]
	if v < 1000000:
		var k := float(v) / 1000.0
		if k >= 100.0:
			return "%s%dk" % [sign, int(round(k))]
		if k >= 10.0:
			return "%s%.1fk" % [sign, k]
		return "%s%.2fk" % [sign, k]
	var m := float(v) / 1000000.0
	if m >= 100.0:
		return "%s%dm" % [sign, int(round(m))]
	if m >= 10.0:
		return "%s%.1fm" % [sign, m]
	return "%s%.2fm" % [sign, m]


static func event_marker_centers(snap: Dictionary) -> Array:
	## Canvas minimap: scale 120/MAP_WIDTH, marker clamped to 8–14px.
	## client/src/main.ts draws these after boss mode and before players.
	var scale := 120.0 / GameConstants.MAP_WIDTH
	var out: Array = []
	for ev in snap.get("adoption_events", []):
		if typeof(ev) != TYPE_DICTIONARY:
			continue
		var radius := float(ev.get("radius", 300.0))
		out.append({
			"center": Vector2(float(ev.get("x", 0.0)) * scale, float(ev.get("y", 0.0)) * scale),
			"radius": minf(14.0, maxf(8.0, radius * scale)),
		})
	return out


static func css_window() -> Vector2:
	# Visual viewport in CSS pixels. Headless and desktop fall back to the window.
	if OS.has_feature("web") and ClassDB.class_exists("JavaScriptBridge"):
		var bridge = Engine.get_singleton("JavaScriptBridge")
		if bridge != null:
			var raw = bridge.call("eval", "(function(){var vv=window.visualViewport;var w=(vv&&vv.width)?vv.width:window.innerWidth;var h=(vv&&vv.height)?vv.height:window.innerHeight;return w+','+h;})()", true)
			var parts := str(raw).split(",")
			if parts.size() == 2:
				var w := float(parts[0])
				var h := float(parts[1])
				if w > 1.0 and h > 1.0:
					return Vector2(w, h)
	var win := Vector2(DisplayServer.window_get_size())
	if win.x > 2.0 and win.y > 2.0:
		return win
	return Vector2.ZERO


static func safe_insets_css() -> Vector4:
	# left, top, right, bottom in CSS pixels from env(safe-area-inset-*).
	if OS.has_feature("web") and ClassDB.class_exists("JavaScriptBridge"):
		var bridge = Engine.get_singleton("JavaScriptBridge")
		if bridge != null:
			var raw = bridge.call("eval", "(function(){var s=getComputedStyle(document.documentElement);function n(name){var v=parseFloat(s.getPropertyValue(name));return isNaN(v)?0:v;}return [n('--sal'),n('--sat'),n('--sar'),n('--sab')].join(',');})()", true)
			var parts := str(raw).split(",")
			if parts.size() == 4:
				return Vector4(float(parts[0]), float(parts[1]), float(parts[2]), float(parts[3]))
	return Vector4.ZERO


static func design_per_css(vp: Viewport) -> float:
	# How many viewport pixels make one CSS pixel after stretch.
	if vp == null:
		return 1.0
	var view := vp.get_visible_rect().size
	var css := css_window()
	if css.y < 2.0:
		css = Vector2(vp.size)
	if css.y < 2.0 or view.y < 2.0:
		return 1.0
	return maxf(view.y / css.y, 0.01)


static func px_for(vp: Viewport, css_px: float) -> float:
	return css_px * design_per_css(vp)


static func font_px(vp: Viewport, css_px: float) -> int:
	return maxi(1, int(ceil(px_for(vp, css_px) - 0.001)))


static func window_css(vp: Viewport) -> Vector2:
	var css := css_window()
	if (css.x < 2.0 or css.y < 2.0) and vp != null:
		css = Vector2(vp.size)
	if css.x < 2.0 or css.y < 2.0:
		return Vector2(1280, 720)
	return css


static func font_floor(vp: Viewport, phone: bool) -> int:
	# Phone: 18 CSS px. Desktop: 18 px when the window is 1080 tall.
	var css := window_css(vp)
	var target := 18.0 if phone else 18.0 * css.y / 1080.0
	return font_px(vp, target)


func bar_pad() -> Vector2:
	return _pad


func notice_rect() -> Dictionary:
	var view := get_viewport().get_visible_rect().size if get_viewport() != null else Vector2(1280, 720)
	var safe := _safe()
	var phone := _phone_layout()
	var font := font_floor(get_viewport(), phone)
	if not phone:
		font = maxi(16, font)
	var left := 16.0 + safe.x
	var reserve := 16.0 + safe.z
	if visible and _map_wrap != null and _map_wrap.visible:
		reserve = maxf(reserve, -_map_wrap.offset_left + 8.0)
	return {
		"x": left,
		"y": _pad.x + 8.0,
		"w": maxf(80.0, view.x - left - reserve),
		"font": font,
	}


func _phone_layout() -> bool:
	var css := css_window()
	if css.x < 2.0 or css.y < 2.0:
		var vp := get_viewport()
		if vp != null:
			css = Vector2(vp.size)
	if css.x < 2.0 or css.y < 2.0:
		return false
	return minf(css.x, css.y) < PHONE_CSS


func _apply_layout() -> void:
	if _top_bar == null or _bottom_bar == null or _options == null:
		return
	var view := get_viewport().get_visible_rect().size if get_viewport() != null else Vector2(1280, 720)
	if _phone_layout():
		_layout_phone(view)
	else:
		_layout_desktop()
	_notify_notice()
	if not _fitting:
		_fitting = true
		call_deferred("_contain_stats")


func _safe() -> Vector4:
	var css := safe_insets_css()
	var k := design_per_css(get_viewport())
	return Vector4(maxf(0.0, css.x) * k, maxf(0.0, css.y) * k, maxf(0.0, css.z) * k, maxf(0.0, css.w) * k)


func _px(css_px: float) -> float:
	return px_for(get_viewport(), css_px)


func _css_px(css_px: float) -> int:
	return font_px(get_viewport(), css_px)


func _view_size() -> Vector2:
	var vp := get_viewport()
	if vp == null:
		return Vector2(1280, 720)
	return vp.get_visible_rect().size


func _relayout_if_text_changed() -> void:
	var key := "%s|%s|%s|%s|%s|%s|%s|%s|%s" % [
		_size.text, _clock.text, _season.text, _timer.text, _teams.text,
		_pets.text, _tokens.text, _adoptions.text, _phone_layout(),
	]
	if key == _layout_key:
		return
	_layout_key = key
	_apply_layout()


func _sync_stat_visibility() -> void:
	_size.visible = _size.text.strip_edges() != ""
	_clock.visible = _clock.text.strip_edges() != ""
	_season_box.visible = _season.text.strip_edges() != ""
	_timer.visible = _timer.text.strip_edges() != ""
	_teams.visible = _teams.text.strip_edges() != ""


func _stat_nodes() -> Array:
	var out: Array = []
	for node in [_size, _clock, _season_box, _timer, _teams]:
		var c := node as Control
		if c != null and c.visible:
			out.append(c)
	return out


func _prepare_stat_wrap(_avail: float) -> void:
	# Whole labels wrap onto the next row. Per-glyph autowrap is measured
	# only for the bottom lines, where the width is known.
	for node in [_size, _clock, _timer, _teams]:
		var label := node as Label
		if label == null:
			continue
		label.autowrap_mode = TextServer.AUTOWRAP_OFF
		label.custom_minimum_size.x = 0
	if _season_box != null:
		_season_box.custom_minimum_size.x = 0


func _wrap_height(nodes: Array, width: float, h_sep: float, v_sep: float) -> float:
	var x := 0.0
	var row := 0.0
	var total := 0.0
	var any := false
	for node in nodes:
		var c := node as Control
		if c == null:
			continue
		var ms := c.get_combined_minimum_size()
		ms.x = minf(ms.x, width)
		if any and x > 0.0 and x + ms.x > width + 0.5:
			total += row + v_sep
			x = 0.0
			row = 0.0
		x += ms.x + h_sep
		row = maxf(row, ms.y)
		any = true
	if any:
		total += row
	return total


func _stack_width() -> float:
	var view := _view_size()
	if _top_stack == null:
		return view.x
	return maxf(40.0, view.x - _top_stack.offset_left + _top_stack.offset_right)


func _fit_bottom_labels(safe: Vector4) -> float:
	# Measure with wrapping off. Autowrap's minimum height is wrong until the
	# label has been drawn at a real width, and a container would grow to it.
	var width := maxf(40.0, _view_size().x - safe.x - safe.z)
	var y := 0.0
	for node in [_pets, _tokens, _adoptions]:
		var label := node as Label
		var on := label.text.strip_edges() != ""
		label.visible = on
		label.autowrap_mode = TextServer.AUTOWRAP_OFF
		label.custom_minimum_size = Vector2.ZERO
		if not on:
			continue
		var natural := label.get_combined_minimum_size()
		var lines := 1
		if natural.x > width and natural.y > 0.0:
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			lines = int(ceili(natural.x / width))
		var h := natural.y * float(lines)
		label.position = Vector2(0, y)
		label.size = Vector2(width, h)
		y += h
	return y


func _center_bottom_labels(safe: Vector4, gap: float, body: float) -> void:
	var inner := maxf(0.0, _pad.y - safe.w - gap)
	var y0 := maxf(0.0, (inner - body) * 0.5)
	for node in [_pets, _tokens, _adoptions]:
		var label := node as Label
		if label.visible:
			label.position.y += y0


func _place_bottom_column(safe: Vector4, gap: float) -> void:
	var bottom_col := _pets.get_parent() as Control
	if bottom_col == null:
		return
	bottom_col.offset_left = safe.x
	bottom_col.offset_right = -safe.z
	bottom_col.offset_top = gap * 0.5
	bottom_col.offset_bottom = -(safe.w + gap * 0.5)


func _place_actions(safe: Vector4, gap: float, phone: bool) -> void:
	var view := _view_size()
	var right := safe.z + (float(_css_px(12.0)) if phone else 16.0)
	var btn_h := float(_css_px(56.0)) if phone else maxf(56.0, float(font_px(get_viewport(), 48.0)))
	var build_bottom := _pad.y + gap
	var text_w := _build.get_combined_minimum_size().x
	var build_w := maxf(btn_h, text_w)
	if phone:
		var limit_left := view.x * 0.52
		build_w = minf(maxf(build_w, btn_h * 2.2), maxf(btn_h, view.x - limit_left - right))
	else:
		build_w = maxf(build_w, 132.0)
	_build.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_build.offset_right = -right
	_build.offset_bottom = -build_bottom
	_build.offset_top = -(build_bottom + btn_h)
	_build.offset_left = -(right + build_w)
	_build.custom_minimum_size = Vector2(btn_h, btn_h)
	var action_font := font_floor(get_viewport(), phone)
	if not phone:
		action_font = maxi(15, action_font)
	_font(_build, action_font)
	if _port_row == null:
		return
	var port_h := float(_css_px(48.0)) if phone else maxf(48.0, float(font_px(get_viewport(), 48.0)))
	var port_bottom := build_bottom + btn_h + gap
	var port_w := minf(float(_css_px(420.0)) if phone else 420.0, view.x * 0.46)
	_port_row.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_port_row.offset_right = -right
	_port_row.offset_bottom = -port_bottom
	_port_row.offset_top = -(port_bottom + port_h)
	_port_row.offset_left = -(right + maxf(port_w, port_h))
	var port_font := action_font if phone else maxi(12, font_floor(get_viewport(), false))
	_font(_random_port, port_font)
	_font(_home_port, port_font)
	_random_port.custom_minimum_size = Vector2(0, port_h)
	_home_port.custom_minimum_size = Vector2(0, port_h)


func _place_map(safe: Vector4, gap: float, phone: bool) -> void:
	var view := _view_size()
	var right := safe.z + (float(_css_px(12.0)) if phone else 12.0)
	if not phone:
		if _map != null:
			_map.scale = Vector2.ONE
		if _map_wrap != null:
			_map_wrap.offset_top = _pad.x + 8.0
			_map_wrap.offset_right = -(12.0 + safe.z)
			_map_wrap.offset_left = -(148.0 + safe.z)
			_map_wrap.offset_bottom = _pad.x + 8.0 + 136.0
		return
	var map_px := clampf(float(_css_px(104.0)), MAP_PX * 0.85, view.y * 0.22)
	var build_top := view.y + _build.offset_top
	var map_top := _pad.x + gap
	var room := build_top - map_top - gap
	if room < map_px + float(_css_px(12.0)):
		map_px = maxf(72.0, room - float(_css_px(12.0)))
	if _map != null:
		_map.scale = Vector2.ONE * (map_px / MAP_PX)
	if _map_wrap != null:
		var map_box := map_px + float(_css_px(12.0))
		_map_wrap.offset_top = map_top
		_map_wrap.offset_right = -right
		_map_wrap.offset_left = -(right + map_box)
		_map_wrap.offset_bottom = map_top + map_box


func _place_settings(safe: Vector4, gap: float, phone: bool) -> void:
	if _settings == null:
		return
	var view := _view_size()
	var right := safe.z + (float(_css_px(12.0)) if phone else 12.0)
	if phone:
		var panel_w := minf(float(_css_px(300.0)), view.x * 0.72)
		# Settings anchors are TOP_RIGHT, so offset_bottom is measured from the
		# top of the HUD. A negative bottom offset collapsed the panel to ~20px
		# and Options looked like it did nothing.
		_settings.offset_top = _pad.x + gap
		_settings.offset_bottom = maxf(_settings.offset_top + 160.0, view.y - _pad.y - gap)
		_settings.offset_right = -right
		_settings.offset_left = -(right + panel_w)
		return
	_settings.offset_top = _pad.x + 8.0
	_settings.offset_right = -(12.0 + safe.z)
	_settings.offset_left = -(260.0 + safe.z)
	_settings.offset_bottom = minf(_pad.x + 8.0 + 504.0, view.y - _pad.y - 8.0)


func _tune_settings(phone: bool) -> void:
	if _settings == null:
		return
	var font := font_floor(get_viewport(), phone)
	if not phone:
		font = maxi(16, font)
	var tap := float(font_px(get_viewport(), 48.0))
	if not phone:
		tap = maxf(48.0, tap)
	_tune_settings_node(_settings, font, tap)


func _tune_settings_node(node: Node, font: int, tap: float) -> void:
	if node is Label or node is BaseButton:
		_font(node, font)
	if node is BaseButton:
		var btn := node as BaseButton
		if not btn.has_meta("_base_min_y"):
			btn.set_meta("_base_min_y", btn.custom_minimum_size.y)
		btn.custom_minimum_size.y = maxf(float(btn.get_meta("_base_min_y")), tap)
	for child in node.get_children():
		_tune_settings_node(child, font, tap)


func _layout_rows(avail: float, h_sep: float, v_sep: float, content_h: float) -> void:
	_top_row.add_theme_constant_override("h_separation", int(h_sep))
	_top_row.add_theme_constant_override("v_separation", int(v_sep))
	_prepare_stat_wrap(avail)
	var row_h := _wrap_height(_stat_nodes(), avail, h_sep, v_sep)
	var y0 := maxf(0.0, (content_h - row_h) * 0.5)
	_top_row.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_top_row.offset_left = 0
	_top_row.offset_right = 0
	_top_row.offset_top = y0
	_top_row.offset_bottom = y0 + maxf(row_h, 1.0)


func _layout_desktop() -> void:
	var safe := _safe()
	var floor_px := font_floor(get_viewport(), false)
	_font(_size, maxi(15, floor_px))
	_font(_clock, maxi(14, floor_px))
	_font(_season, maxi(12, floor_px))
	_font(_timer, maxi(14, floor_px))
	_font(_teams, maxi(14, floor_px))
	_font(_pets, maxi(14, floor_px))
	_font(_tokens, maxi(14, floor_px))
	_font(_adoptions, maxi(12, floor_px))
	_sync_stat_visibility()
	var gap := 8.0
	_pad = Vector2(HUD_TOP_PX + safe.y, HUD_BOTTOM_PX + safe.w)
	var body := _fit_bottom_labels(safe)
	if body + gap > HUD_BOTTOM_PX:
		_pad.y = safe.w + body + gap
	_center_bottom_labels(safe, gap, body)
	_top_bar.offset_left = 0
	_top_bar.offset_right = 0
	_top_bar.offset_top = 0
	_top_bar.offset_bottom = _pad.x
	if _top_stack != null:
		_top_stack.offset_left = 12.0 + safe.x
		_top_stack.offset_top = safe.y
		_top_stack.offset_right = -(112.0 + safe.z)
		_top_stack.offset_bottom = 0
	_layout_rows(_stack_width(), 16.0, gap, HUD_TOP_PX)
	_options.offset_right = -(12.0 + safe.z)
	_options.offset_left = _options.offset_right - 100.0
	_options.offset_top = safe.y
	_options.offset_bottom = safe.y + HUD_TOP_PX
	_options.custom_minimum_size = Vector2(100, HUD_TOP_PX)
	_font(_options, maxi(15, floor_px))
	_bottom_bar.offset_left = 0
	_bottom_bar.offset_right = 0
	_bottom_bar.offset_bottom = 0
	_bottom_bar.offset_top = -_pad.y
	_place_bottom_column(safe, gap)
	_place_actions(safe, gap, false)
	_place_map(safe, gap, false)
	_place_settings(safe, gap, false)
	_tune_settings(false)


func _layout_phone(view: Vector2) -> void:
	var safe := _safe()
	var font := font_floor(get_viewport(), true)
	var gap := float(_css_px(8.0))
	var opt_h := float(_css_px(48.0))
	var opt_w := maxf(float(_css_px(108.0)), opt_h)
	var side := float(_css_px(10.0))
	for label in [_size, _clock, _season, _timer, _teams, _pets, _tokens, _adoptions]:
		_font(label, font)
	_sync_stat_visibility()
	_top_bar.offset_left = 0
	_top_bar.offset_right = 0
	_top_bar.offset_top = 0
	if _top_stack != null:
		_top_stack.offset_left = safe.x + side
		_top_stack.offset_top = safe.y
		_top_stack.offset_right = -(safe.z + opt_w + gap)
		_top_stack.offset_bottom = -gap
	var avail := _stack_width()
	_prepare_stat_wrap(avail)
	var row_h := _wrap_height(_stat_nodes(), avail, gap, gap)
	var content_h := maxf(row_h, opt_h)
	_pad.x = safe.y + content_h + gap
	_top_bar.offset_bottom = _pad.x
	_layout_rows(avail, gap, gap, content_h)
	_options.offset_right = -(safe.z + float(_css_px(8.0)))
	_options.offset_left = _options.offset_right - opt_w
	_options.offset_top = safe.y
	_options.offset_bottom = safe.y + opt_h
	_options.custom_minimum_size = Vector2(opt_w, opt_h)
	_font(_options, font)
	var body := _fit_bottom_labels(safe)
	_pad.y = safe.w + body + gap
	_center_bottom_labels(safe, gap, body)
	_bottom_bar.offset_left = 0
	_bottom_bar.offset_right = 0
	_bottom_bar.offset_bottom = 0
	_bottom_bar.offset_top = -_pad.y
	_place_bottom_column(safe, gap)
	_place_actions(safe, gap, true)
	_place_map(safe, gap, true)
	_place_settings(safe, gap, true)
	_tune_settings(true)


func _contain_stats() -> void:
	_fitting = false
	if _top_row == null or not is_inside_tree():
		return
	var phone := _phone_layout()
	var safe := _safe()
	var gap := float(_css_px(8.0)) if phone else 8.0
	var lowest := 0.0
	for child in _top_row.get_children():
		var c := child as Control
		if c == null or not c.is_visible_in_tree():
			continue
		lowest = maxf(lowest, c.position.y + c.get_combined_minimum_size().y)
	var slack := lowest - _top_row.size.y
	var moved := slack > 1.0
	if slack > 1.0:
		_pad.x += slack
		_top_bar.offset_bottom = _pad.x
		_top_row.offset_bottom = _top_row.offset_top + lowest
	var width := maxf(40.0, _view_size().x - safe.x - safe.z)
	var y := -1.0
	for node in [_pets, _tokens, _adoptions]:
		var label := node as Label
		if not label.visible:
			continue
		if y < 0.0:
			y = label.position.y
		if label.autowrap_mode != TextServer.AUTOWRAP_OFF:
			var h := label.get_combined_minimum_size().y
			if h < 1.0 or h > label.size.y * 3.0:
				h = label.size.y
			label.custom_minimum_size = Vector2(0, h)
			label.size = Vector2(width, h)
			moved = true
		label.position = Vector2(0, y)
		y += label.size.y
	if moved:
		_place_actions(safe, gap, phone)
		_place_map(safe, gap, phone)
		_place_settings(safe, gap, phone)
		_notify_notice()


func _font(node: CanvasItem, size: int) -> void:
	if node == null:
		return
	node.add_theme_font_size_override("font_size", size)
	if node is Label or node is BaseButton:
		node.add_theme_font_override("font", UiStyle.bold())


func _notify_notice() -> void:
	var host: Node = self
	while host != null:
		if host.has_method("_place_notice"):
			host.call("_place_notice")
			return
		host = host.get_parent()


func _text(color: Color, size: int) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", UiStyle.bold())
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
	label.add_theme_constant_override("outline_size", 3)
	return label


class Minimap extends Control:
	## 120×120 map. Click or drag pans the camera, matching #minimap in client/index.html.
	signal pan_world(world_pos: Vector2)
	var snap: Dictionary = {}
	var local_id := ""
	var hide_strays := false
	var _dragging := false

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		custom_minimum_size = Vector2(120, 120)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			_dragging = event.pressed
			if event.pressed:
				_emit_pan(event.position)
			accept_event()
		elif event is InputEventMouseMotion and _dragging:
			_emit_pan(event.position)
			accept_event()
		elif event is InputEventScreenTouch:
			_dragging = event.pressed
			if event.pressed:
				_emit_pan(event.position)
			accept_event()
		elif event is InputEventScreenDrag and _dragging:
			_emit_pan(event.position)
			accept_event()

	func _emit_pan(pos: Vector2) -> void:
		var scale := GameConstants.MAP_WIDTH / 120.0
		pan_world.emit(Vector2(clampf(pos.x, 0.0, 120.0) * scale, clampf(pos.y, 0.0, 120.0) * scale))

	func marker_centers() -> Array:
		return GameplayHud.event_marker_centers(snap)

	func _draw() -> void:
		var season := str(snap.get("season", "summer"))
		var bg := {
			"winter": Color(140.0 / 255.0, 160.0 / 255.0, 180.0 / 255.0, 0.9),
			"spring": Color(30.0 / 255.0, 80.0 / 255.0, 30.0 / 255.0, 0.9),
			"summer": Color(70.0 / 255.0, 90.0 / 255.0, 45.0 / 255.0, 0.9),
			"fall": Color(55.0 / 255.0, 75.0 / 255.0, 45.0 / 255.0, 0.9),
		}
		draw_rect(Rect2(0, 0, 120, 120), bg.get(season, bg["summer"]))
		var scale := 120.0 / GameConstants.MAP_WIDTH
		var zones: Array = snap.get("adoption_zones", [])
		if zones.is_empty():
			zones = [{"x": GameConstants.MAP_WIDTH * 0.5, "y": GameConstants.MAP_HEIGHT * 0.5, "radius": GameConstants.ADOPTION_ZONE_RADIUS}]
		for z in zones:
			if typeof(z) != TYPE_DICTIONARY:
				continue
			var r := maxf(3.0, float(z.get("radius", GameConstants.ADOPTION_ZONE_RADIUS)) * scale)
			var zx := float(z.get("x", 0)) * scale
			var zy := float(z.get("y", 0)) * scale
			draw_rect(Rect2(zx - r, zy - r, r * 2.0, r * 2.0), Color(123.0 / 255.0, 237.0 / 255.0, 159.0 / 255.0, 0.6))
		if not hide_strays and local_id != "spectator":
			for pet in snap.get("pets", []):
				if typeof(pet) != TYPE_DICTIONARY:
					continue
				draw_rect(Rect2(float(pet.get("x", 0)) * scale - 2.0, float(pet.get("y", 0)) * scale - 2.0, 4, 4), Color("c9a86c"))
		for u in snap.get("pickups", []):
			if typeof(u) != TYPE_DICTIONARY:
				continue
			var t := int(u.get("type", 0))
			var px := float(u.get("x", 0)) * scale
			var py := float(u.get("y", 0)) * scale
			if t == GameConstants.PICKUP_BREEDER:
				# client/src/main.ts minimap: brown camp dot, red pulse. Not a pink circle.
				for op in GameplayHud.minimap_breeder_ops(px, py, Time.get_ticks_msec()):
					if str(op.get("op", "")) == "circle":
						draw_circle(op.at, float(op.r), op.color)
					elif str(op.get("op", "")) == "arc":
						draw_arc(op.at, float(op.r), 0, TAU, 16, op.color, float(op.width))
				continue
			var col := Color("7bed9f")
			if t == GameConstants.PICKUP_SPEED:
				col = Color("70a3ff")
			elif t == GameConstants.PICKUP_PORT or t == GameConstants.PICKUP_SHELTER_PORT:
				col = Color("c77dff")
			draw_rect(Rect2(px - 2.0, py - 2.0, 4, 4), col)
		for s in snap.get("shelters", []):
			if typeof(s) != TYPE_DICTIONARY:
				continue
			var mine := str(s.get("owner_id", "")) == local_id and local_id != ""
			draw_rect(Rect2(float(s.get("x", 0)) * scale - 4.0, float(s.get("y", 0)) * scale - 4.0, 8, 8), Color("e8d5b7") if mine else Color("d4c4a8"))
		for m in snap.get("breeder_shelters", []):
			if typeof(m) != TYPE_DICTIONARY:
				continue
			draw_rect(Rect2(float(m.get("x", 0)) * scale - 4.0, float(m.get("y", 0)) * scale - 4.0, 8, 8), Color("cc2222"))
		var now_ms := Time.get_ticks_msec()
		for marker in marker_centers():
			_draw_event_marker(marker.center, float(marker.radius), now_ms)
		for p in snap.get("players", []):
			if typeof(p) != TYPE_DICTIONARY:
				continue
			var mine_p := str(p.get("id", "")) == local_id and local_id != ""
			var col := Color("7bed9f") if mine_p else Color.WHITE
			var team := str(p.get("team", ""))
			if not mine_p and team == "red":
				col = Color("e74c3c")
			elif not mine_p and team == "blue":
				col = Color("3498db")
			draw_circle(Vector2(float(p.get("x", 0)) * scale, float(p.get("y", 0)) * scale), 3.0 if mine_p else 2.0, col)

	func _draw_event_marker(center: Vector2, r: float, now_ms: int) -> void:
		# client/src/main.ts minimap adoption events: cyan fill, three pulses, white star.
		draw_circle(center, r + 2.0, Color(0, 1, 200.0 / 255.0, 0.5))
		_event_pulse(center, r, now_ms, 0, Color(0, 1, 200.0 / 255.0, 1), 4.0)
		_event_pulse(center, r, now_ms, 750, Color(0, 1, 200.0 / 255.0, 1), 4.0)
		_event_pulse(center, r, now_ms, 500, Color(1, 215.0 / 255.0, 0, 0.7), 3.0)
		draw_arc(center, r, 0, TAU, 24, Color("00ffcc"), 3.0)
		_draw_star(center, 4.5, Color.WHITE)

	func _event_pulse(center: Vector2, r: float, now_ms: int, offset_ms: int, color: Color, max_width: float) -> void:
		var prog := float(posmod(now_ms + offset_ms, 1500)) / 1500.0
		var width := maxf(1.0, max_width - prog * (max_width - 1.0))
		draw_arc(center, r + prog * 12.0, 0, TAU, 24, Color(color.r, color.g, color.b, (1.0 - prog) * color.a), width)

	func _draw_star(center: Vector2, outer: float, color: Color) -> void:
		var pts := PackedVector2Array()
		var inner := outer * 0.45
		for i in 10:
			var ang := -PI * 0.5 + float(i) * PI / 5.0
			var rad := outer if i % 2 == 0 else inner
			pts.append(center + Vector2(cos(ang), sin(ang)) * rad)
		draw_colored_polygon(pts, color)

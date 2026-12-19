class_name PlayerMenus
extends Control

const UiStyle = preload("res://ui/ui_style.gd")
## Root menu. The match connects the four signals; nothing here simulates the world.

signal start_solo(nickname: String)
signal start_ffa(nickname: String)
signal start_teams(nickname: String)
signal build_requested(item: String)
signal join_live(match_id: String, mode: String)
signal watch_live(match_id: String)
signal resume_solo(match_id: String)
signal rejoin_live(match_id: String, mode: String)
signal request_music
signal music_volume_changed(percent: float)

var nickname := "Guest"
var selected_mode := "ffa"
var difficulty := "medium"
var cpu_shutdown_breeders := true
var bots_enabled := true
var in_match := false


func _ready() -> void:
	theme = UiStyle.theme()
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	mouse_filter = Control.MOUSE_FILTER_STOP
	%Landing.play_pressed.connect(_open_modes)
	%Landing.play_pressed.connect(func() -> void: request_music.emit())
	%Landing.music_volume_changed.connect(func(percent: float) -> void: music_volume_changed.emit(percent))
	%ModeSelect.start_pressed.connect(_on_start)
	%ModeSelect.back_pressed.connect(_show_landing)
	%BuildMenu.build_requested.connect(func(item: String) -> void: build_requested.emit(item))
	%Landing.join_live.connect(func(match_id: String, mode: String) -> void: join_live.emit(match_id, mode))
	%Landing.watch_live.connect(func(match_id: String) -> void: watch_live.emit(match_id))
	%Landing.resume_solo.connect(func(match_id: String) -> void: resume_solo.emit(match_id))
	%Landing.rejoin_live.connect(func(match_id: String, mode: String) -> void: rejoin_live.emit(match_id, mode))
	%BuildMenu.hide()
	%InMatchHelp.hide()
	%ModeSelect.hide()
	set_anchors_preset(Control.PRESET_FULL_RECT)


func nickname_text() -> String:
	return %Landing.nickname()


func picked_color() -> String:
	return str(%Landing.picked_color)


func apply_lobby(state: Dictionary) -> void:
	%Landing.apply_lobby(state)
	if %ModeSelect.has_method("set_saved_solo"):
		%ModeSelect.set_saved_solo(%Landing.has_saved_solo())


func should_abandon_solo() -> bool:
	return selected_mode == "solo" and %Landing.has_saved_solo()


func set_in_match(active: bool) -> void:
	in_match = active
	if active:
		%Landing.hide()
		%ModeSelect.hide()
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var vp := get_viewport()
		if vp != null:
			var focus := vp.gui_get_focus_owner()
			if focus is LineEdit or focus is TextEdit:
				vp.gui_release_focus()
	else:
		%BuildMenu.hide()
		%InMatchHelp.hide()
		%ModeSelect.hide()
		%Landing.show()
		mouse_filter = Control.MOUSE_FILTER_STOP


func show_in_match_help(open: bool) -> void:
	%InMatchHelp.visible = open


func toggle_build_menu() -> void:
	%BuildMenu.visible = not %BuildMenu.visible


func _open_modes() -> void:
	nickname = %Landing.nickname()
	%ModeSelect.set_nickname(nickname)
	var setup: Dictionary = %Landing.match_setup()
	%ModeSelect.apply_setup(
		str(setup.get("mode", "ffa")),
		str(setup.get("difficulty", "medium")),
		bool(setup.get("cpu", true)),
		bool(setup.get("bots", true))
	)
	%Landing.hide()
	%ModeSelect.show()


func _show_landing() -> void:
	%ModeSelect.hide()
	%Landing.show()


func _on_start(mode: String) -> void:
	selected_mode = mode
	nickname = %Landing.nickname()
	difficulty = %ModeSelect.difficulty
	cpu_shutdown_breeders = %ModeSelect.cpu_shutdown_breeders()
	bots_enabled = %ModeSelect.bots_enabled()
	match mode:
		"solo":
			start_solo.emit(nickname)
		"teams":
			start_teams.emit(nickname)
		_:
			start_ffa.emit(nickname)


func _unhandled_input(event: InputEvent) -> void:
	if not in_match:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_E:
		toggle_build_menu()
		get_viewport().set_input_as_handled()

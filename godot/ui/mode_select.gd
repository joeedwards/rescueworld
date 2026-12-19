extends Control
## Mode screen. Play emits the selected mode; this node does not open a socket.

const UiStyle = preload("res://ui/ui_style.gd")

signal start_pressed(mode: String)
signal back_pressed

var selected_mode := "ffa"
var difficulty := "medium"
var has_saved_solo := false
var _type_theme: Theme

const DIFFICULTY_DESC := {
	"easy": "Fewer breeder camps, mills form slowly, and the boss and rival vans are weaker. Great for learning the game.",
	"medium": "Balanced camps, mill growth, boss, and rival skill. The standard challenge.",
	"hard": "More camps, mills form fast, an aggressive boss, and rival vans skilled enough to win. For experts.",
}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	$Center/Card.add_theme_stylebox_override("panel", UiStyle.lobby_card())
	UiStyle.paint_title(%Heading, UiStyle.MINT, 26)
	UiStyle.paint_title(%ModeHeading, UiStyle.MINT, 16)
	UiStyle.paint_muted(%PlayingAs)
	UiStyle.paint_muted(%DifficultyNote)
	UiStyle.paint_muted(%DifficultyDesc)
	UiStyle.paint_primary(%ModePlay, 20)
	%Solo.pressed.connect(func() -> void: _select_mode("solo"))
	%Ffa.pressed.connect(func() -> void: _select_mode("ffa"))
	%Teams.pressed.connect(func() -> void: _select_mode("teams"))
	%Easy.pressed.connect(func() -> void: _select_difficulty("easy"))
	%Medium.pressed.connect(func() -> void: _select_difficulty("medium"))
	%Hard.pressed.connect(func() -> void: _select_difficulty("hard"))
	%ModePlay.pressed.connect(func() -> void: start_pressed.emit(selected_mode))
	%Back.pressed.connect(func() -> void: back_pressed.emit())
	_select_mode("ffa")
	_select_difficulty("medium")
	resized.connect(_fit_mode)
	if not get_viewport().size_changed.is_connected(_fit_mode):
		get_viewport().size_changed.connect(_fit_mode)
	_fit_mode()


func set_nickname(nick: String) -> void:
	%PlayingAs.text = "Playing as %s" % nick


func apply_setup(mode: String, level: String, cpu: bool, bots: bool) -> void:
	_select_mode(mode)
	_select_difficulty(level)
	%CpuShutdown.button_pressed = cpu
	%Bots.button_pressed = bots


func set_saved_solo(saved: bool) -> void:
	has_saved_solo = saved
	_select_mode(selected_mode)


func cpu_shutdown_breeders() -> bool:
	return %CpuShutdown.button_pressed


func bots_enabled() -> bool:
	return %Bots.button_pressed


func _select_mode(mode: String) -> void:
	selected_mode = mode
	_paint_choice(%Solo, mode == "solo")
	_paint_choice(%Ffa, mode == "ffa")
	_paint_choice(%Teams, mode == "teams")
	var solo := mode == "solo"
	%DifficultyBox.visible = solo
	%DifficultyNote.visible = not solo
	%CpuShutdown.visible = solo
	%Bots.visible = not solo
	match mode:
		"solo":
			%ModePlay.text = "Start new game" if has_saved_solo else "Play Solo"
		"teams":
			%ModePlay.text = "Play Teams"
		_:
			%ModePlay.text = "Play Free-for-all"
	_fit_mode()


func _select_difficulty(level: String) -> void:
	difficulty = level
	_paint_choice(%Easy, level == "easy")
	_paint_choice(%Medium, level == "medium")
	_paint_choice(%Hard, level == "hard")
	%DifficultyDesc.text = str(DIFFICULTY_DESC[level])
	_fit_mode()


func _paint_choice(button: Button, selected: bool) -> void:
	UiStyle.paint_choice(button, selected, 14)


func _fit_mode() -> void:
	if not is_inside_tree():
		return
	var view := get_viewport_rect().size
	var card := $Center/Card as Control
	card.custom_minimum_size.x = minf(560.0, maxf(view.x - 32.0, 0.0))
	var css := GameplayHud.css_window()
	if css.x < 2.0:
		css = Vector2(get_viewport().size)
	var phone := css.x > 2.0 and css.y > 2.0 and minf(css.x, css.y) < 560.0
	var factor := maxf(GameplayHud.design_per_css(get_viewport()), 1.0) if phone else 1.0
	if _type_theme == null:
		var base := theme if theme != null else UiStyle.theme()
		_type_theme = base.duplicate()
	var floor := GameplayHud.font_floor(get_viewport(), phone)
	_type_theme.default_font_size = maxi(int(round(15.0 * factor)), floor)
	theme = _type_theme
	var safe := GameplayHud.safe_insets_css()
	var k := GameplayHud.design_per_css(get_viewport())
	var inset := (safe.x + safe.z) * k + 48.0
	if phone:
		card.custom_minimum_size.x = maxf(0.0, view.x - inset)
	_scale_tree(self, factor, floor)
	var tap := float(GameplayHud.font_px(get_viewport(), 48.0))
	%ModePlay.custom_minimum_size.y = maxf(56.0, tap)


func _scale_tree(node: Node, factor: float, floor: int) -> void:
	if node is Control:
		var c := node as Control
		if c.has_theme_font_size_override("font_size"):
			if not c.has_meta("_base_font"):
				c.set_meta("_base_font", c.get_theme_font_size("font_size"))
			var base_size := int(c.get_meta("_base_font"))
			if base_size > 0:
				c.add_theme_font_size_override("font_size", maxi(floor, int(round(float(base_size) * factor))))
		if node is BaseButton:
			var btn := node as BaseButton
			if not btn.has_meta("_base_min"):
				btn.set_meta("_base_min", btn.custom_minimum_size)
			var base: Vector2 = btn.get_meta("_base_min")
			var tap := float(GameplayHud.font_px(get_viewport(), 48.0))
			btn.custom_minimum_size = Vector2(maxf(base.x, tap), maxf(base.y, tap))
	for child in node.get_children():
		_scale_tree(child, factor, floor)

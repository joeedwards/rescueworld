class_name UiStyle
extends RefCounted
## Bright cartoon chrome for the Adoptar.io menus.
## Mint, gold, and navy match the live page; corners and borders are chunky on purpose.

const NAVY := Color("1a1a2e")
const PANEL := Color("2c3a5e")
const INK := Color("1a1a2e")
const MINT := Color("7bed9f")
const MINT_DEEP := Color("1d6b40")
const GOLD := Color("ffd93d")
const CREAM := Color("f7f4ea")
const CARD_INK := Color("333333")

const REGULAR_PATH := "res://assets/fonts/DejaVuSans.ttf"
const BOLD_PATH := "res://assets/fonts/DejaVuSans-Bold.ttf"

static var _regular: Font
static var _bold: Font
static var _theme: Theme


static func regular() -> Font:
	if _regular == null:
		_regular = _load_font(REGULAR_PATH, 400)
	return _regular


static func bold() -> Font:
	if _bold == null:
		_bold = _load_font(BOLD_PATH, 700)
	return _bold


static func _load_font(path: String, weight: int) -> Font:
	# SystemFont is unimplemented on web and falls back to the default theme font.
	if ResourceLoader.exists(path):
		var loaded: Variant = load(path)
		if loaded is Font:
			return loaded as Font
	var sys := SystemFont.new()
	sys.font_names = PackedStringArray(["DejaVu Sans"])
	sys.font_weight = weight
	return sys


static func theme() -> Theme:
	if _theme == null:
		var built := Theme.new()
		built.default_font = regular()
		built.default_font_size = 15
		built.set_color("font_color", "Label", Color(1, 1, 1, 0.92))
		built.set_color("font_color", "CheckBox", Color(1, 1, 1, 0.92))
		built.set_color("font_hover_color", "CheckBox", Color.WHITE)
		built.set_color("font_pressed_color", "CheckBox", MINT)
		built.set_color("font_color", "Button", Color.WHITE)
		built.set_color("font_hover_color", "Button", Color.WHITE)
		built.set_color("font_pressed_color", "Button", INK)
		built.set_color("font_disabled_color", "Button", Color(1, 1, 1, 0.45))
		built.set_color("font_color", "LineEdit", Color.WHITE)
		built.set_color("font_placeholder_color", "LineEdit", Color(1, 1, 1, 0.45))
		built.set_color("caret_color", "LineEdit", MINT)
		built.set_color("font_color", "OptionButton", Color.WHITE)
		built.set_color("font_disabled_color", "OptionButton", Color(1, 1, 1, 0.45))
		built.set_color("default_color", "RichTextLabel", Color(1, 1, 1, 0.9))
		var normal := button_box(Color(0.09, 0.11, 0.18, 0.92), Color(1, 1, 1, 0.28))
		var hover := button_box(Color(0.16, 0.22, 0.34, 0.96), MINT)
		var pressed := button_box(Color("3d8f62"), MINT_DEEP)
		var disabled := button_box(Color(0.22, 0.23, 0.26, 0.85), Color(0.4, 0.4, 0.42))
		built.set_stylebox("normal", "Button", normal)
		built.set_stylebox("hover", "Button", hover)
		built.set_stylebox("pressed", "Button", pressed)
		built.set_stylebox("disabled", "Button", disabled)
		built.set_stylebox("focus", "Button", focus_box())
		built.set_stylebox("normal", "LineEdit", field_box())
		built.set_stylebox("focus", "LineEdit", field_box(MINT))
		built.set_stylebox("read_only", "LineEdit", field_box())
		built.set_stylebox("panel", "Panel", panel_box())
		built.set_stylebox("panel", "PanelContainer", panel_box())
		built.set_stylebox("slider", "HSlider", slider_track())
		built.set_stylebox("grabber_area", "HSlider", slider_fill())
		built.set_stylebox("grabber_area_highlight", "HSlider", slider_fill())
		built.set_stylebox("normal", "OptionButton", button_box(Color(0.09, 0.11, 0.18, 0.92), Color(1, 1, 1, 0.28)))
		built.set_stylebox("hover", "OptionButton", button_box(Color(0.16, 0.22, 0.34, 0.96), MINT))
		built.set_stylebox("disabled", "OptionButton", button_box(Color(0.22, 0.23, 0.26, 0.85), Color(0.4, 0.4, 0.42)))
		_theme = built
	return _theme


static func panel_box(bg: Color = PANEL, border: Color = MINT) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(4)
	box.set_corner_radius_all(18)
	box.content_margin_left = 14
	box.content_margin_right = 14
	box.content_margin_top = 12
	box.content_margin_bottom = 12
	box.shadow_color = Color(0, 0, 0, 0.28)
	box.shadow_size = 6
	box.shadow_offset = Vector2(0, 3)
	return box


static func button_box(fill: Color, border: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(3)
	box.set_corner_radius_all(14)
	box.content_margin_left = 14
	box.content_margin_right = 14
	box.content_margin_top = 8
	box.content_margin_bottom = 8
	return box


static func focus_box() -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0, 0, 0, 0)
	box.border_color = GOLD
	box.set_border_width_all(3)
	box.set_corner_radius_all(14)
	box.content_margin_left = 0
	box.content_margin_right = 0
	box.content_margin_top = 0
	box.content_margin_bottom = 0
	return box


static func field_box(border: Color = Color(1, 1, 1, 0.28)) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0, 0, 0, 0.35)
	box.border_color = border
	box.set_border_width_all(2)
	box.set_corner_radius_all(10)
	box.content_margin_left = 10
	box.content_margin_right = 10
	box.content_margin_top = 6
	box.content_margin_bottom = 6
	return box


static func slider_track() -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(1, 1, 1, 0.16)
	box.set_corner_radius_all(6)
	box.content_margin_top = 5
	box.content_margin_bottom = 5
	return box


static func slider_fill() -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = MINT
	box.set_corner_radius_all(6)
	return box


static func paint_primary(button: Button, font_size: int = 20) -> void:
	button.add_theme_stylebox_override("normal", button_box(MINT, MINT_DEEP))
	button.add_theme_stylebox_override("hover", button_box(Color("9bffbf"), MINT_DEEP))
	button.add_theme_stylebox_override("pressed", button_box(Color("5fd88a"), Color("145232")))
	button.add_theme_stylebox_override("disabled", button_box(Color(0.35, 0.4, 0.38), Color(0.3, 0.3, 0.3)))
	button.add_theme_color_override("font_color", INK)
	button.add_theme_color_override("font_hover_color", INK)
	button.add_theme_color_override("font_pressed_color", INK)
	button.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.55))
	button.add_theme_font_override("font", bold())
	button.add_theme_font_size_override("font_size", font_size)


static func paint_auth(button: Button, fill: Color, ink: Color) -> void:
	button.add_theme_stylebox_override("normal", button_box(fill, fill.darkened(0.15)))
	button.add_theme_stylebox_override("hover", button_box(fill, MINT))
	button.add_theme_stylebox_override("pressed", button_box(fill.darkened(0.08), fill.darkened(0.2)))
	button.add_theme_stylebox_override("disabled", button_box(fill.darkened(0.25), Color(0.35, 0.35, 0.35)))
	button.add_theme_color_override("font_color", ink)
	button.add_theme_color_override("font_hover_color", ink)
	button.add_theme_color_override("font_pressed_color", ink)
	button.add_theme_color_override("font_disabled_color", ink.darkened(0.35))
	button.add_theme_font_size_override("font_size", 14)


static func paint_title(label: Label, color: Color = MINT, size: int = 22) -> void:
	label.add_theme_font_override("font", bold())
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)


static func paint_muted(label: Label) -> void:
	label.add_theme_color_override("font_color", Color(1, 1, 1, 0.7))
	label.add_theme_font_size_override("font_size", 13)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


static func lobby_card() -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(35.0 / 255.0, 42.0 / 255.0, 60.0 / 255.0, 0.78)
	box.border_color = Color(1, 1, 1, 0.12)
	box.set_border_width_all(2)
	box.set_corner_radius_all(12)
	box.content_margin_left = 18
	box.content_margin_right = 18
	box.content_margin_top = 16
	box.content_margin_bottom = 16
	return box


static func inset_box(bg: Color = Color(0, 0, 0, 0.28), border: Color = Color(1, 1, 1, 0.15)) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(1)
	box.set_corner_radius_all(10)
	box.content_margin_left = 10
	box.content_margin_right = 10
	box.content_margin_top = 10
	box.content_margin_bottom = 10
	return box


static func header_box() -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(30.0 / 255.0, 35.0 / 255.0, 50.0 / 255.0, 0.97)
	box.border_color = Color(1, 1, 1, 0.12)
	box.border_width_bottom = 2
	box.content_margin_left = 20
	box.content_margin_right = 20
	box.content_margin_top = 10
	box.content_margin_bottom = 10
	return box


static func flat_box() -> StyleBoxEmpty:
	var box := StyleBoxEmpty.new()
	box.content_margin_left = 0
	box.content_margin_right = 0
	box.content_margin_top = 0
	box.content_margin_bottom = 0
	return box


static func row_box() -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(1, 1, 1, 0.06)
	box.set_corner_radius_all(6)
	box.content_margin_left = 8
	box.content_margin_right = 8
	box.content_margin_top = 5
	box.content_margin_bottom = 5
	return box


static func circle_badge() -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(123.0 / 255.0, 237.0 / 255.0, 159.0 / 255.0, 0.2)
	box.border_color = MINT
	box.set_border_width_all(2)
	box.set_corner_radius_all(28)
	return box


static func swatch(fill: Color, selected: bool) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = Color.WHITE if selected else Color(1, 1, 1, 0.35)
	box.set_border_width_all(3 if selected else 2)
	box.set_corner_radius_all(6)
	return box


static func paint_outline(button: Button) -> void:
	var fill := Color(0, 0, 0, 0.15)
	var border := Color(1, 1, 1, 0.3)
	button.add_theme_stylebox_override("normal", button_box(fill, border))
	button.add_theme_stylebox_override("hover", button_box(fill, MINT))
	button.add_theme_stylebox_override("pressed", button_box(Color(0.08, 0.12, 0.1, 0.9), MINT))
	button.add_theme_stylebox_override("disabled", button_box(fill, Color(1, 1, 1, 0.18)))
	button.add_theme_color_override("font_color", Color(1, 1, 1, 0.92))
	button.add_theme_color_override("font_hover_color", MINT)
	button.add_theme_color_override("font_pressed_color", MINT)
	button.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.55))
	button.add_theme_font_override("font", bold())
	button.add_theme_font_size_override("font_size", 13)


static func paint_buy(button: Button) -> void:
	var fill := Color(0, 0, 0, 0.35)
	var border := Color(1, 1, 1, 0.28)
	var normal := button_box(fill, border)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", button_box(fill, MINT))
	button.add_theme_stylebox_override("pressed", button_box(fill, MINT))
	button.add_theme_stylebox_override("disabled", button_box(Color(0, 0, 0, 0.28), Color(1, 1, 1, 0.16)))
	button.add_theme_color_override("font_color", Color.WHITE)
	button.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.72))
	button.add_theme_font_size_override("font_size", 12)


static func paint_choice(button: Button, selected: bool, font_size: int = 14) -> void:
	if selected:
		paint_primary(button, font_size)
		return
	button.add_theme_stylebox_override("normal", button_box(Color(0, 0, 0, 0.3), Color(1, 1, 1, 0.2)))
	button.add_theme_stylebox_override("hover", button_box(Color(0, 0, 0, 0.35), Color(1, 1, 1, 0.45)))
	button.add_theme_stylebox_override("pressed", button_box(Color(0.08, 0.14, 0.12), MINT))
	button.add_theme_stylebox_override("disabled", button_box(Color(0, 0, 0, 0.25), Color(1, 1, 1, 0.12)))
	button.add_theme_color_override("font_color", Color(1, 1, 1, 0.92))
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_pressed_color", Color.WHITE)
	button.add_theme_font_override("font", bold())
	button.add_theme_font_size_override("font_size", font_size)


static func paint_locked(button: Button, fill: Color, border: Color, ink: Color = Color.WHITE) -> void:
	var box := button_box(fill, border)
	button.add_theme_stylebox_override("normal", box)
	button.add_theme_stylebox_override("hover", box)
	button.add_theme_stylebox_override("pressed", box)
	button.add_theme_stylebox_override("disabled", box)
	button.add_theme_color_override("font_color", ink)
	button.add_theme_color_override("font_disabled_color", ink)
	button.add_theme_font_override("font", bold())
	button.add_theme_font_size_override("font_size", 12)
	button.disabled = true

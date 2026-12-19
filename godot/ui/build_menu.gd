extends Control
## E build menu shell. Emits build_requested. Does not spend RT or place buildings.
## The card is kept between the gameplay HUD bars. Rows scroll if the gap is short.

const UiStyle = preload("res://ui/ui_style.gd")
const Costs = preload("res://shared/constants.gd")

## Clearance past the 48px top bar and 72px bottom bar, including the card shadow.
const EDGE := 10.0

signal build_requested(item: String)

var _fit_queued := false
var _fit_pass := 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	%Safe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	%Safe.set_anchors_preset(Control.PRESET_FULL_RECT)
	%Card.mouse_filter = Control.MOUSE_FILTER_STOP
	%Card.clip_contents = true
	var box := UiStyle.panel_box()
	box.content_margin_top = 8
	box.content_margin_bottom = 8
	%Card.add_theme_stylebox_override("panel", box)
	%Scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	%Scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	%Scroll.follow_focus = true
	UiStyle.paint_title(%Title, UiStyle.GOLD, 20)
	UiStyle.paint_muted(%Hint)
	var shelter_cost: int = Costs.SHELTER_BUILD_COST
	var adoption_cost: int = Costs.ADOPTION_CENTER_COST
	var gravity_cost: int = Costs.GRAVITY_COST
	var advertising_cost: int = Costs.ADVERTISING_COST
	var van_speed_cost: int = Costs.VAN_SPEED_COST
	%ShelterCost.text = "%d RT" % shelter_cost
	%AdoptionCost.text = "%d RT" % adoption_cost
	%GravityCost.text = "%d RT" % gravity_cost
	%AdvertisingCost.text = "%d RT" % advertising_cost
	%VanSpeedCost.text = "%d RT" % van_speed_cost
	%ShelterRule.text = "Need Size 50 & %d RT" % shelter_cost
	for label in [%ShelterCost, %AdoptionCost, %GravityCost, %AdvertisingCost, %VanSpeedCost]:
		label.add_theme_color_override("font_color", UiStyle.GOLD)
		label.add_theme_font_override("font", UiStyle.bold())
	for button in [%ShelterButton, %AdoptionButton, %GravityButton, %AdvertisingButton, %VanSpeedButton]:
		UiStyle.paint_primary(button, 15)
	%Close.pressed.connect(hide)
	%ShelterButton.pressed.connect(func() -> void: build_requested.emit("shelter"))
	%AdoptionButton.pressed.connect(func() -> void: build_requested.emit("adoption_center"))
	%GravityButton.pressed.connect(func() -> void: build_requested.emit("gravity"))
	%AdvertisingButton.pressed.connect(func() -> void: build_requested.emit("advertising"))
	%VanSpeedButton.pressed.connect(func() -> void: build_requested.emit("van_speed"))
	resized.connect(_queue_fit)
	visibility_changed.connect(_queue_fit)
	_queue_fit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED:
		_queue_fit()


func _queue_fit() -> void:
	_fit_pass = 0
	if _fit_queued:
		return
	_fit_queued = true
	call_deferred("_fit")


func _fit() -> void:
	_fit_queued = false
	if not is_inside_tree():
		return
	var bars := _bar_insets()
	var top := bars.x + EDGE
	var bottom := bars.y + EDGE
	%Safe.offset_left = 0
	%Safe.offset_right = 0
	%Safe.offset_top = top
	%Safe.offset_bottom = -bottom
	var safe_h := size.y - top - bottom
	if safe_h < 80.0:
		return
	var items_h: float = (%Items as Control).get_combined_minimum_size().y
	var card_h := minf(safe_h, _chrome() + items_h)
	var card_w := 340.0
	var k := GameplayHud.design_per_css(get_viewport())
	if k > 1.2:
		card_w = clampf(size.x - 32.0, 280.0, 560.0)
		_scale_menu_fonts(k)
	%Card.anchor_left = 0.5
	%Card.anchor_right = 0.5
	%Card.anchor_top = 0.5
	%Card.anchor_bottom = 0.5
	%Card.offset_left = -card_w * 0.5
	%Card.offset_right = card_w * 0.5
	%Card.offset_top = -card_h * 0.5
	%Card.offset_bottom = card_h * 0.5
	%Card.custom_minimum_size = Vector2(card_w, 0)
	_fit_pass += 1
	if _fit_pass == 1:
		_fit_queued = true
		call_deferred("_fit")


func _bar_insets() -> Vector2:
	if is_inside_tree():
		var gh := get_tree().root.find_child("GameplayHud", true, false)
		if gh != null and gh.has_method("bar_pad"):
			var pad = gh.bar_pad()
			if pad is Vector2 and pad.y > 0.0:
				return pad
	return Vector2(GameplayHud.HUD_TOP_PX, GameplayHud.HUD_BOTTOM_PX)


func _scale_menu_fonts(factor: float) -> void:
	_scale_menu_fonts_node(self, factor)


func _scale_menu_fonts_node(node: Node, factor: float) -> void:
	if node is Control:
		var c := node as Control
		if c.has_theme_font_size_override("font_size"):
			if not c.has_meta("_base_font"):
				c.set_meta("_base_font", c.get_theme_font_size("font_size"))
			var base := int(c.get_meta("_base_font"))
			if base > 0:
				var sized := maxi(base, int(round(float(base) * factor)))
				if factor > 1.05:
					sized = maxi(sized, GameplayHud.font_floor(get_viewport(), true))
				c.add_theme_font_size_override("font_size", sized)
		if node is BaseButton and factor > 1.05:
			var btn := node as BaseButton
			if not btn.has_meta("_base_min_y"):
				btn.set_meta("_base_min_y", btn.custom_minimum_size.y)
			btn.custom_minimum_size.y = maxf(float(btn.get_meta("_base_min_y")), float(GameplayHud.font_px(get_viewport(), 48.0)))
	for child in node.get_children():
		_scale_menu_fonts_node(child, factor)


func _chrome() -> float:
	var header_h: float = (%Header as Control).get_combined_minimum_size().y
	var sep := float((%Body as Control).get_theme_constant("separation"))
	var style: StyleBox = (%Card as Control).get_theme_stylebox("panel")
	var pad := 16.0
	if style != null:
		pad = style.get_margin(SIDE_TOP) + style.get_margin(SIDE_BOTTOM)
	return header_h + sep + pad

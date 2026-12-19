extends Control
## Breeder camp feeding minigame. Layout and copy follow client/index.html
## #breeder-minigame and the handlers in client/src/main.ts
## (startBreederMiniGame, useFood, setupInstantRescueButton, retreatBreederMiniGame).
## Food success is decided on the server. This panel only shows the foods and
## the instant-clear price the tick already computed.

signal food_pressed(food: String, pet_index: int)
signal serve_pressed(pet_index: int)
signal instant_pressed
signal retreat_pressed
signal warning_retreat_pressed
signal continue_pressed
signal arm_pressed
signal clear_meal_pressed

const _STRAY_ICON := {
	"dog": "res://client/strays/dog.png",
	"cat": "res://client/strays/cat.png",
	"bird": "res://client/strays/bird.png",
	"rabbit": "res://client/strays/rabbit.png",
}

static var _icon_cache: Dictionary = {}

var _mode := "hidden"
var _view: Dictionary = {}
var _money := 0
var _selected := -1
var _rev := -1
var _filling := false

var _card: PanelContainer
var _warning: PanelContainer
var _title: Label
var _timer: Label
var _tokens: Label
var _inst1: Label
var _inst2: Label
var _status: Label
var _instant: Button
var _continue: Button
var _retreat: Button
var _result: VBoxContainer
var _result_title: Label
var _result_body: Label
var _pets: HBoxContainer
var _ingredients: HBoxContainer
var _ingredient_label: Label
var _clear_meal: Button
var _foods: HFlowContainer
var _warn_text: Label
var _warn_stats: Label
var _food_buttons: Dictionary = {}
var _pet_buttons: Array = []


func _ready() -> void:
	_build()
	var vp := get_viewport()
	if vp != null and not vp.size_changed.is_connected(_fill_screen):
		vp.size_changed.connect(_fill_screen)
	_fill_screen()


func open_from_server(data: Dictionary, money: int) -> void:
	if _card == null:
		_build()
	_rev = -1
	_take_view(data)
	_money = money
	_selected = -1
	_status.text = ""
	var layer := get_parent()
	if layer is CanvasLayer:
		layer.visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = true
	_fill_screen()
	var min_rt := int(data.get("min_rt", 0))
	if money < min_rt:
		_mode = "warn"
		_card.visible = false
		_warning.visible = true
		_warn_text.text = "This %s requires more RT than you have to rescue all pets." % _camp_word(data)
		_warn_stats.text = "Required: %d+ RT | You have: %d RT" % [min_rt, money]
		return
	_begin_play()


func apply_live(view: Dictionary, money: int) -> void:
	if view.is_empty() or _mode != "play":
		return
	if not _take_view(view):
		return
	_money = money
	_drop_rescued_selection()
	_refresh_dynamic()


func apply_result(data: Dictionary) -> void:
	if data.has("money"):
		_money = int(data.money)
	if data.has("view") and data.view is Dictionary and _mode == "play" and _take_view(data.view):
		_drop_rescued_selection()
		_refresh_dynamic()
	var reason := str(data.get("reason", ""))
	if _status != null and reason != "" and not bool(data.get("cleared", false)):
		_status.text = reason
	elif _status != null and bool(data.get("fed_ok", false)) and not bool(data.get("cleared", false)):
		_status.text = ""
	if bool(data.get("cleared", false)) or bool(data.get("timed_out", false)):
		_show_result(data)


func is_playing() -> bool:
	return visible and _mode == "play"


func blocks_drive() -> bool:
	return visible and _mode != "hidden"


func close_minigame() -> void:
	_mode = "hidden"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var layer := get_parent()
	if layer is CanvasLayer:
		layer.visible = false


func press_instant() -> void:
	if _mode != "play" or _instant == null or not _instant.visible or _instant.disabled:
		return
	instant_pressed.emit()


func press_retreat() -> void:
	if not visible:
		return
	if _mode == "warn":
		close_minigame()
		warning_retreat_pressed.emit()
	elif _mode == "play":
		close_minigame()
		retreat_pressed.emit()


func press_continue() -> void:
	if _mode != "result":
		return
	close_minigame()
	continue_pressed.emit()


func instant_button_text() -> String:
	if _instant == null:
		return ""
	return _instant.text


func visible_food_ids() -> Array:
	var ids: Array = []
	for id in _food_buttons.keys():
		if _food_buttons[id] is Button and (_food_buttons[id] as Button).visible:
			ids.append(str(id))
	return ids


func _begin_play() -> void:
	_mode = "play"
	_warning.visible = false
	_card.visible = true
	_result.visible = false
	_continue.visible = false
	_foods.visible = true
	_retreat.visible = true
	_title.text = _title_text(_view)
	var need := int(_view.get("ingredient_count", 1))
	if need <= 1:
		_inst1.text = "1. Click a pet to select it"
		_inst2.text = "2. Click the matching food to rescue it!"
	else:
		_inst1.text = "1. Click %d ingredients to make a meal" % need
		_inst2.text = "2. Select a pet - if the meal matches, they're rescued!"
	_build_pets()
	_build_foods()
	_refresh_dynamic()
	arm_pressed.emit()


func _show_result(data: Dictionary) -> void:
	_mode = "result"
	_card.visible = true
	_warning.visible = false
	_foods.visible = false
	_ingredients.visible = false
	_instant.visible = false
	_retreat.visible = false
	_result.visible = true
	_continue.visible = true
	var rescued := int(data.get("rescued", _view.get("rescued", 0)))
	var total := int(data.get("total", _view.get("pet_count", 0)))
	if bool(data.get("cleared", false)):
		_result_title.text = "All Pets Rescued!"
		_result_title.add_theme_color_override("font_color", Color("7bed9f"))
	else:
		_result_title.text = "Time's Up! (%d/%d)" % [rescued, total]
		_result_title.add_theme_color_override("font_color", Color("ff6b6b"))
	_result_body.text = _reward_lines(data)


func _reward_lines(data: Dictionary) -> String:
	var lines: PackedStringArray = []
	var bonus := int(data.get("token_bonus", 0))
	if bonus > 0:
		lines.append("+%d RT" % bonus)
	for reward in data.get("rewards", []):
		var kind := str(reward.get("type", ""))
		var amount := int(reward.get("amount", 0))
		match kind:
			"penalty":
				lines.append("-%d Size (pets escaped!)" % amount)
			"size":
				lines.append("+%d Size" % amount)
			"speed":
				lines.append("Speed Boost!")
			"port":
				lines.append("+%d Port Charge" % amount)
			"shelter_port":
				lines.append("+%d Home Port" % amount)
			"adopt_speed":
				lines.append("+%d Adopt Speed Boost" % amount)
	if lines.is_empty():
		return "No Rewards"
	return "\n".join(lines)


func _refresh_dynamic() -> void:
	if _timer == null:
		return
	_timer.text = "%ds" % int(_view.get("time_left", 0))
	_tokens.text = "Your Tokens: %d RT" % _money
	var need := int(_view.get("ingredient_count", 1))
	var cost := int(_view.get("instant_cost", 0))
	var show_instant := bool(_view.get("instant_available", false))
	_instant.visible = show_instant and _mode == "play"
	_instant.text = "Instant Rescue [I] (%d RT)" % cost
	_instant.disabled = _money < cost
	_refresh_pets()
	_refresh_ingredients()
	var chosen: Array = _view.get("ingredients", [])
	for id in _food_buttons.keys():
		var btn: Button = _food_buttons[id]
		var food_cost := int(C_FOOD(id))
		if need <= 1:
			btn.disabled = _money < food_cost or _selected < 0
		else:
			btn.disabled = _money < food_cost or str(id) in chosen


func C_FOOD(id: String) -> int:
	for food in _view.get("foods", []):
		if str(food.get("id", "")) == id:
			return int(food.get("cost", 0))
	return 0


func _refresh_pets() -> void:
	var pets: Array = _view.get("pets", [])
	if _pet_buttons.size() != pets.size():
		_build_pets()
		return
	for i in pets.size():
		var btn: Button = _pet_buttons[i]
		var pet: Dictionary = pets[i]
		var rescued := bool(pet.get("rescued", false))
		var kind := str(pet.get("type", ""))
		_set_tile(btn, _icon(kind), kind, "")
		btn.disabled = rescued
		if rescued:
			btn.modulate = Color(0.55, 0.9, 0.65, 0.7)
		elif i == _selected:
			btn.modulate = Color("ffd93d")
		else:
			btn.modulate = Color.WHITE


func _refresh_ingredients() -> void:
	var need := int(_view.get("ingredient_count", 1))
	_ingredients.visible = need > 1 and _mode == "play"
	if need <= 1:
		return
	var foods: Array = _view.get("ingredients", [])
	var slots: PackedStringArray = []
	for i in need:
		if i < foods.size():
			slots.append(_food_icon(str(foods[i])))
		else:
			slots.append("?")
	_ingredient_label.text = "Building meal (%d/%d): %s" % [foods.size(), need, " ".join(slots)]
	_clear_meal.visible = foods.size() > 0


func _drop_rescued_selection() -> void:
	var pets: Array = _view.get("pets", [])
	if _selected < 0 or _selected >= pets.size() or bool(pets[_selected].get("rescued", false)):
		_selected = -1


func _build_pets() -> void:
	for child in _pets.get_children():
		_pets.remove_child(child)
		child.free()
	_pet_buttons.clear()
	var pets: Array = _view.get("pets", [])
	for i in pets.size():
		var pet: Dictionary = pets[i]
		var kind := str(pet.get("type", ""))
		var btn := _tile_button(Vector2(88, 96))
		_set_tile(btn, _icon(kind), kind, "")
		btn.pressed.connect(_on_pet.bind(i))
		_pets.add_child(btn)
		_pet_buttons.append(btn)
	_refresh_pets()


func _build_foods() -> void:
	for child in _foods.get_children():
		_foods.remove_child(child)
		child.free()
	_food_buttons.clear()
	for food in _view.get("foods", []):
		var id := str(food.get("id", ""))
		var btn := _tile_button(Vector2(104, 108))
		_set_tile(btn, _icon(id), str(food.get("name", id)), "%d RT" % int(food.get("cost", 0)))
		btn.pressed.connect(_on_food.bind(id))
		_foods.add_child(btn)
		_food_buttons[id] = btn


func _on_pet(index: int) -> void:
	var pets: Array = _view.get("pets", [])
	if index < 0 or index >= pets.size() or bool(pets[index].get("rescued", false)):
		return
	_selected = index
	_refresh_dynamic()
	var need := int(_view.get("ingredient_count", 1))
	var chosen: Array = _view.get("ingredients", [])
	if need > 1 and chosen.size() >= need:
		serve_pressed.emit(index)


func _on_food(id: String) -> void:
	if _mode != "play":
		return
	var need := int(_view.get("ingredient_count", 1))
	if need <= 1 and _selected < 0:
		return
	food_pressed.emit(id, _selected)


func _camp_word(data: Dictionary) -> String:
	if bool(data.get("is_mill", false)):
		return "pet mall" if int(data.get("mill_count", 1)) > 1 else "mill"
	return "breeder camp"


func _title_text(data: Dictionary) -> String:
	if bool(data.get("is_mill", false)):
		if int(data.get("mill_count", 1)) > 1:
			return "Stop the Pet Mall!"
		return "Stop the Mill!"
	return "Stop Level %d Breeders!" % int(data.get("level", 1))


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_C:
			press_continue()
			get_viewport().set_input_as_handled()
		KEY_R:
			press_retreat()
			get_viewport().set_input_as_handled()
		KEY_I:
			press_instant()
			get_viewport().set_input_as_handled()


func _take_view(view: Dictionary) -> bool:
	var rev := int(view.get("ui_rev", 0))
	if _rev >= 0 and rev < _rev:
		return false
	_rev = rev
	_view = view
	return true


func _fill_screen() -> void:
	if _filling or not is_inside_tree():
		return
	var vp := get_viewport()
	if vp == null:
		return
	var want := vp.get_visible_rect().size
	if want.x < 2.0 or want.y < 2.0:
		return
	if position == Vector2.ZERO and size.is_equal_approx(want):
		return
	_filling = true
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	position = Vector2.ZERO
	size = want
	_filling = false


func icons_valid() -> bool:
	if _pet_buttons.is_empty() or _food_buttons.is_empty():
		return false
	for btn in _pet_buttons:
		if _tile_texture(btn) == null:
			return false
	for id in _food_buttons:
		if _tile_texture(_food_buttons[id]) == null:
			return false
	return true


func _tile_button(min_size: Vector2) -> Button:
	var btn := Button.new()
	btn.focus_mode = Control.FOCUS_NONE
	btn.custom_minimum_size = min_size
	btn.clip_contents = true
	var box := VBoxContainer.new()
	box.name = "Tile"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 2)
	btn.add_child(box)
	var icon := TextureRect.new()
	icon.name = "Icon"
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.custom_minimum_size = Vector2(40, 40)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(icon)
	var caption := Label.new()
	caption.name = "Caption"
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(caption)
	var cost := Label.new()
	cost.name = "Cost"
	cost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cost.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cost.add_theme_color_override("font_color", Color("ffd93d"))
	box.add_child(cost)
	return btn


func _set_tile(btn: Button, texture: Texture2D, caption: String, cost: String) -> void:
	var icon := btn.get_node_or_null("Tile/Icon") as TextureRect
	if icon != null:
		icon.texture = texture
	var cap := btn.get_node_or_null("Tile/Caption") as Label
	if cap != null:
		cap.text = caption
	var price := btn.get_node_or_null("Tile/Cost") as Label
	if price != null:
		price.text = cost
		price.visible = cost != ""


func _tile_texture(btn: Button) -> Texture2D:
	var icon := btn.get_node_or_null("Tile/Icon") as TextureRect
	if icon == null:
		return null
	return icon.texture


static func _icon(kind: String) -> Texture2D:
	if _icon_cache.has(kind) and _icon_cache[kind] is Texture2D:
		return _icon_cache[kind]
	var tex: Texture2D = null
	if _STRAY_ICON.has(kind):
		var loaded = load(str(_STRAY_ICON[kind]))
		if loaded is Texture2D:
			tex = loaded
	if tex == null:
		tex = _paint_icon(kind)
	_icon_cache[kind] = tex
	return tex


static func _paint_icon(kind: String) -> Texture2D:
	var img := Image.create(48, 48, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	match kind:
		"apple":
			_fill_disc(img, 24, 28, 14, Color("e74c3c"))
			_fill_rect(img, 22, 8, 4, 8, Color("8B5A2B"))
			_fill_disc(img, 31, 12, 5, Color("27ae60"))
		"carrot":
			_fill_disc(img, 24, 32, 8, Color("e67e22"))
			_fill_rect(img, 18, 16, 12, 18, Color("e67e22"))
			_fill_disc(img, 24, 14, 7, Color("27ae60"))
		"chicken":
			_fill_disc(img, 20, 30, 12, Color("f5d6a8"))
			_fill_rect(img, 24, 14, 8, 16, Color("e8c99b"))
			_fill_disc(img, 32, 14, 5, Color("e74c3c"))
		"seeds":
			_fill_disc(img, 24, 26, 14, Color("f1c40f"))
			_fill_disc(img, 24, 26, 6, Color("6b3e26"))
		"water":
			_fill_disc(img, 24, 30, 12, Color("3498db"))
			_fill_disc(img, 24, 16, 5, Color("5dade2"))
		"bowl":
			_fill_disc(img, 24, 30, 14, Color("d5d8dc"))
			_fill_disc(img, 24, 28, 9, Color("f5cba7"))
		"horse":
			_fill_disc(img, 22, 30, 12, Color("c4a574"))
			_fill_rect(img, 28, 14, 10, 16, Color("c4a574"))
			_fill_disc(img, 36, 16, 7, Color("a07850"))
			_fill_rect(img, 14, 36, 4, 10, Color("8B5A2B"))
			_fill_rect(img, 28, 36, 4, 10, Color("8B5A2B"))
			_fill_rect(img, 30, 8, 3, 8, Color("6b4226"))
		_:
			_fill_disc(img, 24, 24, 14, Color("95a5a6"))
	return ImageTexture.create_from_image(img)


static func _fill_disc(img: Image, cx: int, cy: int, radius: int, color: Color) -> void:
	var limit := radius * radius
	for y in range(cy - radius, cy + radius + 1):
		for x in range(cx - radius, cx + radius + 1):
			if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
				continue
			var dx := x - cx
			var dy := y - cy
			if dx * dx + dy * dy <= limit:
				img.set_pixel(x, y, color)


static func _fill_rect(img: Image, x0: int, y0: int, w: int, h: int, color: Color) -> void:
	for y in range(y0, y0 + h):
		for x in range(x0, x0 + w):
			if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
				continue
			img.set_pixel(x, y, color)


func _food_icon(food: String) -> String:
	match food:
		"apple":
			return "Apple"
		"carrot":
			return "Carrot"
		"chicken":
			return "Chicken"
		"seeds":
			return "Seeds"
		"water":
			return "Water"
		"bowl":
			return "Bowl"
		_:
			return food


func _build() -> void:
	if _card != null:
		return
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0, 0, 0, 0.45)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	_card = PanelContainer.new()
	_card.custom_minimum_size = Vector2(520, 420)
	_card.add_theme_stylebox_override("panel", _card_box(Color("ff6b6b")))
	center.add_child(_card)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	_card.add_child(box)
	var header := HBoxContainer.new()
	box.add_child(header)
	_title = Label.new()
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.add_theme_font_size_override("font_size", 18)
	_title.add_theme_color_override("font_color", Color("ff6b6b"))
	header.add_child(_title)
	_timer = Label.new()
	_timer.add_theme_font_size_override("font_size", 16)
	_timer.add_theme_color_override("font_color", Color("ffd93d"))
	header.add_child(_timer)
	_retreat = Button.new()
	_retreat.text = "Retreat [R]"
	_retreat.pressed.connect(press_retreat)
	header.add_child(_retreat)
	_tokens = Label.new()
	_tokens.add_theme_color_override("font_color", Color("7bed9f"))
	box.add_child(_tokens)
	_inst1 = Label.new()
	_inst2 = Label.new()
	box.add_child(_inst1)
	box.add_child(_inst2)
	var actions := HBoxContainer.new()
	box.add_child(actions)
	_instant = Button.new()
	_instant.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_instant.add_theme_stylebox_override("normal", _button_box(Color("d97706"), Color("fbbf24")))
	_instant.pressed.connect(func() -> void: press_instant())
	actions.add_child(_instant)
	_continue = Button.new()
	_continue.text = "Continue [C]"
	_continue.visible = false
	_continue.pressed.connect(press_continue)
	actions.add_child(_continue)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_status)
	_result = VBoxContainer.new()
	_result.visible = false
	box.add_child(_result)
	_result_title = Label.new()
	_result_title.add_theme_font_size_override("font_size", 16)
	_result.add_child(_result_title)
	_result_body = Label.new()
	_result_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_result.add_child(_result_body)
	_pets = HBoxContainer.new()
	_pets.alignment = BoxContainer.ALIGNMENT_CENTER
	_pets.add_theme_constant_override("separation", 8)
	box.add_child(_pets)
	_ingredients = HBoxContainer.new()
	_ingredients.visible = false
	box.add_child(_ingredients)
	_ingredient_label = Label.new()
	_ingredient_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ingredients.add_child(_ingredient_label)
	_clear_meal = Button.new()
	_clear_meal.text = "Clear"
	_clear_meal.pressed.connect(func() -> void: clear_meal_pressed.emit())
	_ingredients.add_child(_clear_meal)
	_foods = HFlowContainer.new()
	_foods.alignment = FlowContainer.ALIGNMENT_CENTER
	_foods.add_theme_constant_override("h_separation", 8)
	_foods.add_theme_constant_override("v_separation", 8)
	box.add_child(_foods)
	var warn_center := CenterContainer.new()
	warn_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	warn_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(warn_center)
	_warning = PanelContainer.new()
	_warning.visible = false
	_warning.custom_minimum_size = Vector2(320, 180)
	_warning.add_theme_stylebox_override("panel", _card_box(Color("ff9f43")))
	warn_center.add_child(_warning)
	var warn_box := VBoxContainer.new()
	warn_box.add_theme_constant_override("separation", 8)
	_warning.add_child(warn_box)
	var warn_title := Label.new()
	warn_title.text = "Warning: Likely Defeat!"
	warn_title.add_theme_color_override("font_color", Color("ff9f43"))
	warn_box.add_child(warn_title)
	_warn_text = Label.new()
	_warn_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_warn_text.custom_minimum_size = Vector2(280, 48)
	warn_box.add_child(_warn_text)
	_warn_stats = Label.new()
	_warn_stats.add_theme_color_override("font_color", Color("ff6b6b"))
	warn_box.add_child(_warn_stats)
	var warn_actions := HBoxContainer.new()
	warn_actions.alignment = BoxContainer.ALIGNMENT_CENTER
	warn_box.add_child(warn_actions)
	var fight := Button.new()
	fight.text = "Fight Anyway"
	fight.pressed.connect(_begin_play)
	warn_actions.add_child(fight)
	var back := Button.new()
	back.text = "Retreat"
	back.pressed.connect(press_retreat)
	warn_actions.add_child(back)


func _card_box(border: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.2, 0.1, 0.1, 0.98)
	box.border_color = border
	box.set_border_width_all(3)
	box.set_corner_radius_all(16)
	box.content_margin_left = 18
	box.content_margin_right = 18
	box.content_margin_top = 16
	box.content_margin_bottom = 16
	return box


func _button_box(fill: Color, border: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(2)
	box.set_corner_radius_all(8)
	box.content_margin_left = 12
	box.content_margin_right = 12
	box.content_margin_top = 8
	box.content_margin_bottom = 8
	return box

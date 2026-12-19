extends Control
## Opening movie, PetMall bridge, level lead-ins, and the foundation card.
## Skip (button, tap, or Esc) ends the current scene. Lines follow SOLO_STORY.md.

const UiStyle = preload("res://ui/ui_style.gd")

signal finished
signal skip_pressed
signal leave_pressed

var skip_button: Button
var leave_button: Button
var title_label: Label
var clock_label: Label
var goal_label: Label
var status_label: Label
var line_box: VBoxContainer
var playing := false
var mode := ""
var beat := ""
var elapsed := 0.0
var beat_left := 0.0
var sign_name := "Our Foundation"
var line_sig := ""
var shirt_color := Color("3d8fd4")
var hair_color := Color("4a3020")
var frames: RefCounted

const STICKY_LINE := "Someday: our own foundation."


func _ready() -> void:
	name = "StoryPlayback"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	theme = UiStyle.theme()
	title_label = Label.new()
	title_label.clip_text = true
	title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	UiStyle.paint_title(title_label, UiStyle.MINT, 28)
	add_child(title_label)
	line_box = VBoxContainer.new()
	line_box.add_theme_constant_override("separation", 4)
	line_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(line_box)
	clock_label = Label.new()
	clock_label.position = Vector2(20, 18)
	clock_label.size = Vector2(420, 36)
	UiStyle.paint_title(clock_label, UiStyle.INK, 22)
	clock_label.visible = false
	add_child(clock_label)
	goal_label = Label.new()
	goal_label.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	goal_label.offset_top = -78
	goal_label.offset_bottom = -48
	goal_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	goal_label.add_theme_font_size_override("font_size", 16)
	goal_label.add_theme_color_override("font_color", UiStyle.INK)
	goal_label.visible = false
	add_child(goal_label)
	status_label = Label.new()
	status_label.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	status_label.offset_top = -48
	status_label.offset_bottom = -16
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.add_theme_font_size_override("font_size", 16)
	status_label.add_theme_color_override("font_color", UiStyle.INK)
	status_label.visible = false
	add_child(status_label)
	skip_button = Button.new()
	skip_button.name = "StorySkip"
	skip_button.text = "Skip"
	skip_button.focus_mode = Control.FOCUS_NONE
	skip_button.z_index = 30
	skip_button.mouse_filter = Control.MOUSE_FILTER_STOP
	_style_skip()
	skip_button.pressed.connect(skip)
	add_child(skip_button)
	leave_button = Button.new()
	leave_button.name = "StoryLeave"
	leave_button.text = "Back to the neighborhood"
	leave_button.anchor_left = 0.5
	leave_button.anchor_right = 0.5
	leave_button.anchor_top = 1.0
	leave_button.anchor_bottom = 1.0
	leave_button.offset_left = -180
	leave_button.offset_right = 180
	leave_button.offset_top = -84
	leave_button.offset_bottom = -28
	UiStyle.paint_primary(leave_button, 18)
	leave_button.visible = false
	leave_button.pressed.connect(func() -> void: leave_pressed.emit())
	add_child(leave_button)
	if is_inside_tree() and not get_viewport().size_changed.is_connected(_layout_chrome):
		get_viewport().size_changed.connect(_layout_chrome)
	_layout_chrome()


func play_intro() -> void:
	mode = "intro"
	playing = true
	elapsed = 0.0
	beat = ""
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	skip_button.visible = true
	leave_button.visible = false
	clock_label.visible = false
	goal_label.visible = false
	status_label.visible = false
	title_label.text = "Saturday morning"
	_set_lines([{"who": "You", "text": "Pip's couch is empty. He left for a good home."}])
	_layout_chrome()
	queue_redraw()


func skip() -> void:
	if mode == "intro":
		if not playing:
			return
		playing = false
		visible = false
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		mode = ""
		finished.emit()
		return
	if not visible:
		return
	if beat == "play" or beat == "closing" or beat == "":
		return
	skip_pressed.emit()


func blocks_drive() -> bool:
	if mode == "intro" and playing:
		return true
	if not visible:
		return false
	return beat != "play" and beat != ""


func show_chapter(snap: Dictionary) -> void:
	if mode == "intro":
		return
	var chapter := int(snap.get("solo_chapter", 1))
	var next := str(snap.get("solo_beat", ""))
	if chapter < 2 or next == "" or next == "done":
		visible = false
		playing = false
		beat = ""
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		return
	mode = "chapter"
	beat = next
	beat_left = float(snap.get("solo_beat_left", 0.0))
	sign_name = str(snap.get("solo_sign", "Our Foundation"))
	visible = true
	playing = beat != "play"
	var cover := beat == "bridge" or beat == "closing"
	mouse_filter = Control.MOUSE_FILTER_STOP if cover else Control.MOUSE_FILTER_IGNORE
	skip_button.visible = beat != "play" and beat != "closing"
	leave_button.visible = beat == "closing"
	clock_label.visible = beat == "play"
	goal_label.visible = beat == "play"
	status_label.visible = beat == "play"
	if beat == "bridge":
		title_label.text = "After the PetMall"
	elif beat == "closing":
		title_label.text = sign_name
	else:
		title_label.text = str(snap.get("solo_level_name", ""))
	if beat == "play":
		var secs := maxi(0, int(ceil(float(snap.get("solo_clock_sec", 0.0)))))
		clock_label.text = "%s  %d:%02d" % [str(snap.get("solo_clock_label", "")), secs / 60, secs % 60]
		goal_label.text = str(snap.get("solo_goal", ""))
		status_label.text = str(snap.get("solo_status", ""))
		_set_lines([])
	else:
		_set_lines(_lines_for(snap))
	_layout_chrome()
	queue_redraw()


func _lines_for(snap: Dictionary) -> Array:
	var all: Array = snap.get("solo_lines", [])
	if beat != "bridge":
		return all
	var elapsed_bridge := 24.0 - beat_left
	if elapsed_bridge < 8.0:
		return all.slice(0, 1)
	if elapsed_bridge < 16.0:
		return all.slice(1, 2)
	return all.slice(2, 4)


func _set_lines(items: Array) -> void:
	var sig := str(items)
	if sig == line_sig:
		return
	line_sig = sig
	var stale := line_box.get_children()
	for child in stale:
		line_box.remove_child(child)
		child.free()
	for item in items:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var who := Label.new()
		who.text = str(item.get("who", ""))
		who.set_meta("line_full", who.text)
		UiStyle.paint_title(who, UiStyle.MINT_DEEP, 16)
		who.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		who.autowrap_mode = TextServer.AUTOWRAP_OFF
		who.clip_text = false
		who.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		who.size_flags_horizontal = Control.SIZE_FILL
		line_box.add_child(who)
		var text := Label.new()
		text.text = str(item.get("text", ""))
		text.set_meta("line_full", text.text)
		text.autowrap_mode = TextServer.AUTOWRAP_OFF
		text.clip_text = false
		text.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		text.size_flags_horizontal = Control.SIZE_FILL
		text.add_theme_font_size_override("font_size", 20)
		text.add_theme_color_override("font_color", UiStyle.INK)
		line_box.add_child(text)


func _process(delta: float) -> void:
	if mode == "intro" and playing:
		elapsed += delta
		if elapsed >= 32.0:
			skip()
			return
		_set_lines([_intro_line()])
		title_label.text = _intro_title()
		queue_redraw()
	elif visible and (beat == "bridge" or beat == "closing"):
		queue_redraw()
	if visible:
		_layout_chrome()


func _place_dialogue(view: Vector2) -> void:
	# The label used to collapse to a 1px column and center a full-width line
	# on it, so the first letters drew past the left edge of the viewport.
	var margin := 20.0
	var box_w := minf(720.0, maxf(48.0, view.x - margin * 2.0))
	var box_x := maxf(0.0, (view.x - box_w) * 0.5)
	var inner := maxf(32.0, box_w - 24.0)
	var y := 0.0
	var gap := 4.0
	var count := line_box.get_child_count()
	var index := 0
	for child in line_box.get_children():
		if not (child is Label):
			index += 1
			continue
		var label := child as Label
		var full := str(label.get_meta("line_full", label.text))
		var font := label.get_theme_font("font")
		if font == null:
			font = UiStyle.regular()
		var sz := _fit_line_font(label, full, inner, font)
		var wrapped := _wrap_words(full, inner, font, sz)
		label.text = wrapped
		label.autowrap_mode = TextServer.AUTOWRAP_OFF
		var block := font.get_multiline_string_size(wrapped, HORIZONTAL_ALIGNMENT_CENTER, inner, sz)
		var h := maxf(block.y + 2.0, float(sz) + 4.0)
		label.custom_minimum_size = Vector2(box_w, h)
		label.size = Vector2(box_w, h)
		label.position = Vector2(0, y)
		y += h
		if index < count - 1:
			y += gap
		index += 1
	var box_h := maxf(y, 36.0)
	var box_y := view.y - box_h - 16.0
	if box_y < 8.0:
		box_y = 8.0
	line_box.custom_minimum_size = Vector2(box_w, box_h)
	line_box.position = Vector2(box_x, box_y)
	line_box.size = Vector2(box_w, box_h)


func _fit_line_font(label: Label, full: String, inner: float, font: Font) -> int:
	var sz := label.get_theme_font_size("font_size")
	if sz <= 0:
		sz = 20
	var guard := 0
	while sz > 13 and guard < 10:
		var widest := 0.0
		for word in full.split(" "):
			widest = maxf(widest, font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x)
		if widest <= inner:
			break
		sz -= 1
		guard += 1
	label.add_theme_font_size_override("font_size", sz)
	return sz


func _wrap_words(text: String, width: float, font: Font, sz: int) -> String:
	var words := text.split(" ")
	var lines: PackedStringArray = PackedStringArray()
	var current := ""
	for word in words:
		if word == "":
			continue
		var trial := word if current.is_empty() else current + " " + word
		var tw := font.get_string_size(trial, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
		if tw <= width or current.is_empty():
			current = trial
		else:
			lines.append(current)
			current = word
	if not current.is_empty():
		lines.append(current)
	return "\n".join(lines)


func _layout_chrome() -> void:
	# A right anchor baked while this control was still 0×0 parked Skip off
	# the left edge. Place it from the viewport every frame instead.
	var view := Vector2(1280, 720)
	if is_inside_tree():
		var vp := get_viewport_rect().size
		if vp.x >= 40.0 and vp.y >= 40.0:
			view = vp
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	position = Vector2.ZERO
	size = view
	var skip_w := 136.0
	var skip_h := 52.0
	var margin := 16.0
	skip_button.set_anchors_preset(Control.PRESET_TOP_LEFT)
	skip_button.position = Vector2(view.x - skip_w - margin, margin)
	skip_button.size = Vector2(skip_w, skip_h)
	skip_button.custom_minimum_size = Vector2(skip_w, skip_h)
	skip_button.z_index = 30
	title_label.set_anchors_preset(Control.PRESET_TOP_LEFT)
	title_label.position = Vector2(22, 14)
	title_label.size = Vector2(maxf(180.0, view.x - skip_w - margin * 3.0 - 22.0), 52)
	line_box.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_place_dialogue(view)
	clock_label.set_anchors_preset(Control.PRESET_TOP_LEFT)
	clock_label.position = Vector2(22, 72)
	clock_label.size = Vector2(480, 36)
	goal_label.set_anchors_preset(Control.PRESET_TOP_LEFT)
	goal_label.position = Vector2(20, view.y - 70)
	goal_label.size = Vector2(view.x - 40.0, 26)
	status_label.set_anchors_preset(Control.PRESET_TOP_LEFT)
	status_label.position = Vector2(20, view.y - 40)
	status_label.size = Vector2(view.x - 40.0, 26)
	leave_button.set_anchors_preset(Control.PRESET_TOP_LEFT)
	leave_button.position = Vector2(view.x * 0.5 - 190.0, view.y - 76.0)
	leave_button.size = Vector2(380, 52)


func _style_skip() -> void:
	UiStyle.paint_primary(skip_button, 22)
	for state in ["normal", "hover", "pressed"]:
		var box := skip_button.get_theme_stylebox(state)
		if box == null:
			continue
		var copy := box.duplicate()
		if copy is StyleBoxFlat:
			var flat := copy as StyleBoxFlat
			flat.bg_color = Color("7bed9f") if state == "normal" else flat.bg_color
			flat.border_color = Color("145232")
			flat.set_border_width_all(3)
			flat.shadow_color = Color(0, 0, 0, 0.4)
			flat.shadow_size = 6
			flat.shadow_offset = Vector2(0, 3)
			flat.content_margin_top = 10
			flat.content_margin_bottom = 10
		skip_button.add_theme_stylebox_override(state, copy)


func _intro_title() -> String:
	if elapsed < 6.0:
		return "The kitchen"
	if elapsed < 14.0:
		return "The choice"
	if elapsed < 24.0:
		return "The van"
	return "Roll out"


func _intro_line() -> Dictionary:
	if elapsed < 6.0:
		return {"who": "You", "text": "Pip's couch is empty. He left for a good home."}
	if elapsed < 14.0:
		return {"who": "You", "text": "Somebody else is still waiting. I can give them this hour."}
	if elapsed < 24.0:
		return {"who": "You", "text": "Strays first. Camps if they show up. One day that sticky note gets a real door."}
	return {"who": "You", "text": "Clock's in. Let's go."}


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	var key := false
	if event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_ESCAPE:
		key = true
	if not key:
		return
	if mode == "intro" or (beat != "play" and beat != "closing" and beat != ""):
		skip()
		get_viewport().set_input_as_handled()
	elif beat == "closing":
		leave_pressed.emit()
		get_viewport().set_input_as_handled()


func _painter():
	if frames == null:
		frames = preload("res://story/story_painter.gd").new(self)
	return frames


func _draw() -> void:
	var fade := 0.0
	if mode == "intro" and playing:
		_draw_intro()
		if elapsed >= 24.0:
			fade = clampf((elapsed - 24.0) / 8.0, 0.0, 1.0)
	elif beat == "bridge":
		_painter().bridge(_stage(), 24.0 - beat_left)
	elif beat == "closing":
		_painter().closing(_stage(), sign_name)
	if visible and beat != "play":
		_draw_caption_plate()
		_draw_title_plate()
	if fade > 0.0:
		draw_rect(Rect2(Vector2.ZERO, _stage()), Color(0.97, 0.96, 0.93, fade))


func _stage() -> Vector2:
	if size.x < 40.0 or size.y < 40.0:
		_layout_chrome()
	return size if size.x > 20.0 else Vector2(1280, 720)


func _draw_intro() -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var s := _stage()
	if elapsed < 14.0:
		_kitchen(s, elapsed >= 6.0)
	else:
		var roll := 0.0
		if elapsed >= 24.0:
			roll = (elapsed - 24.0) / 8.0
		_painter().van_shot(s, roll, elapsed)


func _kitchen(s: Vector2, checked: bool) -> void:
	var paint = _painter()
	paint.kitchen(s, checked, STICKY_LINE)
	var feet: Vector2 = paint.kitchen_feet(s)
	var figure := clampf(s.y / 720.0, 0.62, 1.45)
	shirt_color = Color("3d8fd4")
	hair_color = Color("4a3020")
	_paint_you(feet, 1.0, "keys" if checked else "mug", 1.05 * figure)


func _draw_title_plate() -> void:
	if title_label.text == "":
		return
	var font := UiStyle.bold()
	var w := font.get_string_size(title_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x
	var plate := Rect2(14, 10, w + 36.0, 50)
	if skip_button != null and plate.end.x > skip_button.position.x - 12.0:
		plate.size.x = maxf(48.0, skip_button.position.x - 26.0)
	_fill_round(plate, 14, Color(0.08, 0.1, 0.16, 0.82))


func _draw_caption_plate() -> void:
	if line_box.get_child_count() == 0:
		return
	var r := line_box.get_rect().grow(12.0)
	_fill_round(Rect2(r.position + Vector2(0, 4), r.size), 16, Color(0, 0, 0, 0.1))
	_fill_round(r, 16, Color("fffaf2"))
	_fill_round(Rect2(r.position.x + 6, r.position.y + 8, 7, r.size.y - 16), 3, Color("7bed9f"))


func _paint_you(feet: Vector2, face: float, pose: String, figure: float = 1.0) -> void:
	var tilt := -0.12 if pose == "lean" else 0.0
	draw_set_transform(feet, tilt, Vector2(face * figure, figure))
	var hair := hair_color
	var shirt := shirt_color
	var pants := Color("2c3a5e")
	_paint_figure(_you_joints(pose), pose, hair, shirt, pants)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _you_joints(pose: String) -> Dictionary:
	# Standing height is seven heads. Limbs are segments between these joints:
	# crown, head, chin, neck, shoulder_l, shoulder_r, elbow_l, elbow_r,
	# wrist_l, wrist_r, hand_l, hand_r, chest, waist, hips, hip_l, hip_r,
	# knee_l, knee_r, ankle_l, ankle_r, foot_l, foot_r.
	var head_h := 32.0
	var height := head_h * 7.0
	var upper := 44.0
	var fore := 40.0
	var thigh := 50.0
	var shin := 46.0
	var crown := Vector2(0, -height)
	var head := Vector2(0, -height + head_h * 0.5)
	var chin := Vector2(0, -height + head_h)
	var shoulder_y := chin.y + 14.0
	var neck := Vector2(0, shoulder_y)
	var shoulder_r := Vector2(-26, shoulder_y)
	var shoulder_l := Vector2(26, shoulder_y)
	var chest := Vector2(0, shoulder_y + 24.0)
	var waist := Vector2(0, chest.y + 24.0)
	var hips := Vector2(0, waist.y + 24.0)
	var hip_r := Vector2(-12, hips.y)
	var hip_l := Vector2(12, hips.y)
	var knee_r := _chain(hip_r, hip_r + Vector2(-1, thigh), thigh)
	var knee_l := _chain(hip_l, hip_l + Vector2(1, thigh), thigh)
	var ankle_r := _chain(knee_r, knee_r + Vector2(0, shin), shin)
	var ankle_l := _chain(knee_l, knee_l + Vector2(0, shin), shin)
	var elbow_r := _chain(shoulder_r, shoulder_r + Vector2(-8, 40), upper)
	var wrist_r := _chain(elbow_r, elbow_r + Vector2(-14, 30), fore)
	var elbow_l := _chain(shoulder_l, shoulder_l + Vector2(18, 36), upper)
	var wrist_l := _chain(elbow_l, elbow_l + Vector2(40, 8), fore)
	if pose == "mug":
		elbow_l = _chain(shoulder_l, shoulder_l + Vector2(22, 36), upper)
		wrist_l = _chain(elbow_l, Vector2(8, -148), fore)
	elif pose == "wave":
		elbow_l = _chain(shoulder_l, shoulder_l + Vector2(28, -32), upper)
		wrist_l = _chain(elbow_l, elbow_l + Vector2(18, -16), fore)
	elif pose == "lean":
		elbow_l = _chain(shoulder_l, shoulder_l + Vector2(40, 6), upper)
		wrist_l = _chain(elbow_l, elbow_l + Vector2(36, 14), fore)
	elif pose == "climb":
		knee_l = _chain(hip_l, hip_l + Vector2(36, -6), thigh)
		ankle_l = _chain(knee_l, knee_l + Vector2(6, 36), shin)
		elbow_l = _chain(shoulder_l, shoulder_l + Vector2(22, -36), upper)
		wrist_l = _chain(elbow_l, elbow_l + Vector2(12, -30), fore)
		elbow_r = _chain(shoulder_r, shoulder_r + Vector2(-22, 16), upper)
		wrist_r = _chain(elbow_r, elbow_r + Vector2(-16, 32), fore)
	var hand_l := _chain(wrist_l, wrist_l + (wrist_l - elbow_l), 8.0)
	var hand_r := _chain(wrist_r, wrist_r + (wrist_r - elbow_r), 8.0)
	return {
		"crown": crown,
		"head": head,
		"chin": chin,
		"neck": neck,
		"shoulder_l": shoulder_l,
		"shoulder_r": shoulder_r,
		"elbow_l": elbow_l,
		"elbow_r": elbow_r,
		"wrist_l": wrist_l,
		"wrist_r": wrist_r,
		"hand_l": hand_l,
		"hand_r": hand_r,
		"chest": chest,
		"waist": waist,
		"hips": hips,
		"hip_l": hip_l,
		"hip_r": hip_r,
		"knee_l": knee_l,
		"knee_r": knee_r,
		"ankle_l": ankle_l,
		"ankle_r": ankle_r,
		"foot_l": _foot_joint(ankle_l, knee_l, -1.0),
		"foot_r": _foot_joint(ankle_r, knee_r, 1.0),
	}


func _chain(origin: Vector2, aim: Vector2, length: float) -> Vector2:
	var delta := aim - origin
	if delta.length_squared() < 0.0001:
		delta = Vector2(0, 1)
	return origin + delta.normalized() * length


func _foot_joint(ankle: Vector2, knee: Vector2, toe: float) -> Vector2:
	var down := ankle - knee
	if down.length_squared() < 0.0001:
		down = Vector2(0, 1)
	down = down.normalized()
	var side := Vector2(-down.y, down.x)
	return ankle + down * 10.0 + side * toe * 14.0


func _paint_figure(j: Dictionary, pose: String, hair: Color, shirt: Color, pants: Color) -> void:
	var skin := Color("f1c7a3")
	var skin_shade := Color("e0a888")
	var skin_lit := Color("ffe4c8")
	var shirt_lit := shirt.lerp(Color.WHITE, 0.38)
	var shirt_shade := shirt.darkened(0.22)
	var pants_lit := Color("3d4e78")
	var pants_shade := pants.darkened(0.12)
	var shoulder_l: Vector2 = j.shoulder_l
	var shoulder_r: Vector2 = j.shoulder_r
	var chest: Vector2 = j.chest
	var waist: Vector2 = j.waist
	var hips: Vector2 = j.hips
	var hip_l: Vector2 = j.hip_l
	var hip_r: Vector2 = j.hip_r
	var chin: Vector2 = j.chin
	var neck: Vector2 = j.neck
	_ellipse(Vector2(0, 5), 36, 8, Color(0, 0, 0, 0.18))
	var grip := "open"
	if pose == "keys":
		grip = "keys"
	elif pose == "mug":
		grip = "mug"
	# Sleeves first so the shirt covers the shoulder root and the arm grows out of it.
	_paint_sleeve(shoulder_r, j.elbow_r, shirt, shirt_shade)
	_paint_sleeve(shoulder_l, j.elbow_l, shirt, shirt_shade)
	draw_colored_polygon(PackedVector2Array([
		hip_r + Vector2(-8, -8),
		hip_l + Vector2(8, -8),
		hip_l + Vector2(5, 7),
		hip_r + Vector2(-5, 7),
	]), pants)
	_limb(hip_r, j.knee_r, 8.6, 6.2, pants_shade)
	_limb(hip_l, j.knee_l, 8.6, 6.2, pants)
	_limb(j.knee_r, j.ankle_r, 6.0, 4.4, pants_shade)
	_limb(j.knee_l, j.ankle_l, 6.0, 4.4, pants)
	draw_circle(j.knee_r, 6.2, pants)
	draw_circle(j.knee_l, 6.2, pants_lit)
	_shoe(j.ankle_r, j.foot_r)
	_shoe(j.ankle_l, j.foot_l)
	_capsule(chin, neck + Vector2(0, -4), 7.4, skin_shade)
	_capsule(chin, neck + Vector2(0, -4), 6.0, skin)
	draw_colored_polygon(PackedVector2Array([
		shoulder_r,
		shoulder_r + Vector2(12, -6),
		neck + Vector2(-8, -8),
		neck + Vector2(8, -8),
		shoulder_l + Vector2(-12, -6),
		shoulder_l,
		chest + Vector2(22, 4),
		waist + Vector2(15, 0),
		hips + Vector2(18, 12),
		hips + Vector2(-18, 12),
		waist + Vector2(-15, 0),
		chest + Vector2(-22, 4),
	]), shirt)
	draw_colored_polygon(PackedVector2Array([
		shoulder_r + Vector2(8, -2),
		chest + Vector2(-4, 2),
		waist + Vector2(-3, 0),
		waist + Vector2(-13, 0),
		chest + Vector2(-16, 4),
	]), shirt_lit)
	draw_colored_polygon(PackedVector2Array([
		shoulder_l + Vector2(-6, 0),
		chest + Vector2(16, 6),
		waist + Vector2(12, 2),
		waist + Vector2(3, 2),
		chest + Vector2(5, 2),
	]), shirt_shade)
	draw_line(waist + Vector2(-13, 0), waist + Vector2(13, 0), shirt_shade, 2.4)
	draw_colored_polygon(PackedVector2Array([
		neck + Vector2(-6, -6),
		neck + Vector2(6, -6),
		neck + Vector2(0, 8),
	]), skin)
	_paint_head(j.head + Vector2(0, 2), hair, skin, skin_shade, skin_lit)
	_paint_forearm(j.elbow_r, j.wrist_r, j.hand_r, "open", skin, skin_shade)
	_paint_forearm(j.elbow_l, j.wrist_l, j.hand_l, grip, skin, skin_shade)


func _paint_head(head: Vector2, hair: Color, skin: Color, skin_shade: Color, skin_lit: Color) -> void:
	var hair_lit := hair.lerp(Color("c4a574"), 0.45)
	_ellipse(head + Vector2(-14, 3), 4.4, 6.4, skin_shade)
	_ellipse(head + Vector2(-13, 3.2), 2.5, 4.4, skin)
	_ellipse(head + Vector2(0.5, 0.8), 13.4, 16.2, skin_shade)
	_ellipse(head, 12.8, 15.6, skin)
	_ellipse(head + Vector2(-3.5, -5), 6.5, 5.0, skin_lit)
	_ellipse(head + Vector2(-1, -8), 14.0, 9.2, hair)
	draw_colored_polygon(PackedVector2Array([
		head + Vector2(-12, -2),
		head + Vector2(-16, 6),
		head + Vector2(-5, 0),
	]), hair)
	draw_colored_polygon(PackedVector2Array([
		head + Vector2(-7, -16),
		head + Vector2(12, -12),
		head + Vector2(8, -2),
		head + Vector2(-1, -4),
	]), hair)
	_ellipse(head + Vector2(-4, -13), 4.6, 2.2, hair_lit)
	draw_line(head + Vector2(-9.5, -4.5), head + Vector2(-2, -5.6), hair, 1.7)
	draw_line(head + Vector2(2, -5.2), head + Vector2(9, -4.2), hair, 1.6)
	_eye(head + Vector2(-5.2, 1.2), 0.7)
	_eye(head + Vector2(5.4, 1.4), 0.64)
	draw_line(head + Vector2(6.5, 4.5), head + Vector2(10, 8), skin_shade, 1.6)
	draw_line(head + Vector2(10, 8), head + Vector2(6, 8.6), skin_shade, 1.6)
	_ellipse(head + Vector2(-6.5, 8), 3.3, 2.1, Color(0.9, 0.45, 0.42, 0.4))
	draw_arc(head + Vector2(1, 8), 5.4, 0.2, PI - 0.4, 8, Color("c45c4a"), 1.7)


func _paint_sleeve(shoulder: Vector2, elbow: Vector2, shirt: Color, shirt_shade: Color) -> void:
	_limb(shoulder, elbow, 8.6, 6.4, shirt)
	draw_circle(elbow, 6.6, shirt_shade)


func _paint_forearm(elbow: Vector2, wrist: Vector2, hand: Vector2, grip: String, skin: Color, skin_shade: Color) -> void:
	_limb(elbow, wrist, 5.3, 4.2, skin)
	draw_circle(wrist, 4.4, skin_shade)
	_paint_hand(wrist, hand, grip, skin, skin_shade)


func _paint_hand(wrist: Vector2, hand: Vector2, grip: String, skin: Color, skin_shade: Color) -> void:
	var along := hand - wrist
	if along.length_squared() < 0.01:
		along = Vector2(0, 1)
	along = along.normalized()
	var side := Vector2(-along.y, along.x)
	var palm: Vector2 = hand
	_ellipse(palm, 7.4, 5.8, skin_shade, along.angle())
	_ellipse(palm - side * 0.4, 6.5, 4.9, skin, along.angle())
	if grip == "mug":
		_held_mug(palm)
	elif grip == "keys":
		_held_keys(palm, along, side, skin)
	var curled := grip == "mug" or grip == "keys"
	var knuckles := palm + along * (3.6 if curled else 4.6)
	for i in 4:
		var spread := (float(i) - 1.5) * (4.0 if curled else 4.2)
		var fdir := along
		if not curled:
			fdir = (along + side * (float(i) - 1.5) * 0.2).normalized()
		var length := 7.4 if curled else 8.6
		var root := knuckles + side * spread
		var tip := root + fdir * length
		_limb(root, tip, 1.55, 1.25, skin)
		_ellipse(tip, 1.45, 1.15, skin.lerp(Color.WHITE, 0.18), fdir.angle())
	var thumb_root := palm + side * 5.0 - along * 1.0
	var thumb_dir := (side * 0.82 + along * (0.35 if curled else 0.15)).normalized()
	var thumb_tip := thumb_root + thumb_dir * 7.4
	_limb(thumb_root, thumb_tip, 2.15, 1.7, skin)
	_ellipse(thumb_tip, 1.9, 1.5, skin.lerp(Color.WHITE, 0.15), thumb_dir.angle())


func _held_keys(palm: Vector2, along: Vector2, side: Vector2, skin: Color) -> void:
	var gold := Color("e0b56a")
	var ring := palm + along * 0.2
	draw_circle(ring, 5.6, gold)
	draw_circle(ring, 2.5, skin)
	draw_circle(ring + Vector2(-0.8, -0.8), 0.85, Color("ffe9a8"))
	var shaft_end := ring + along * 16.0
	_limb(ring + along * 2.4, shaft_end, 1.45, 1.15, gold)
	_limb(shaft_end - along * 1.4, shaft_end - along * 1.4 + side * 4.2, 1.25, 1.05, gold)
	_limb(shaft_end - along * 4.6, shaft_end - along * 4.6 - side * 3.2, 1.15, 1.0, gold)


func _eye(at: Vector2, sc: float) -> void:
	_ellipse(at, 5.4 * sc, 6.2 * sc, Color.WHITE)
	_ellipse(at + Vector2(0.8, 0.5) * sc, 2.6 * sc, 3.1 * sc, Color("2a211c"))
	_ellipse(at + Vector2(-1.2, -1.5) * sc, 1.3 * sc, 1.3 * sc, Color.WHITE)


func _shoe(ankle: Vector2, foot: Vector2) -> void:
	var delta := foot - ankle
	if delta.length_squared() < 0.01:
		delta = Vector2(0, 1)
	var dir := delta.normalized()
	var side := Vector2(-dir.y, dir.x)
	var heel := ankle + dir * 3.0
	_ellipse(foot + dir * 1.0, 8.0, 3.6, Color(0, 0, 0, 0.16), dir.angle())
	_limb(heel, foot + dir * 2.0, 5.6, 4.8, Color("2a3144"))
	_limb(heel + dir * 2.0 - side * 0.4, foot + dir * 2.0, 2.3, 2.7, Color.WHITE)
	draw_circle(foot + dir * 1.4, 3.6, Color("7bed9f"))
	draw_circle(foot + dir * 0.6 + side * 1.2, 1.3, Color("e7fff2"))


func _held_mug(at: Vector2) -> void:
	_ellipse(at + Vector2(1, 9), 9, 3.2, Color(0, 0, 0, 0.12))
	_fill_round(Rect2(at.x - 8, at.y - 10, 16, 20), 4, Color.WHITE)
	_fill_round(Rect2(at.x - 8, at.y - 10, 5, 20), 2, Color("e4e4e4"))
	_ellipse(at + Vector2(0, -9), 7.2, 2.8, Color("6fbf84"))
	draw_arc(at + Vector2(11, 0), 5.6, -0.8, 1.7, 8, Color("c8c8c8"), 2.2)


func _limb(a: Vector2, b: Vector2, ra: float, rb: float, color: Color) -> void:
	if ra < 0.2 and rb < 0.2:
		return
	var delta := b - a
	var n := Vector2(0, -1)
	if delta.length_squared() > 0.0001:
		n = delta.orthogonal().normalized()
	draw_colored_polygon(PackedVector2Array([
		a + n * ra,
		b + n * rb,
		b - n * rb,
		a - n * ra,
	]), color)
	if ra >= 0.4:
		draw_circle(a, ra, color)
	if rb >= 0.4:
		draw_circle(b, rb, color)


func _capsule(a: Vector2, b: Vector2, radius: float, color: Color) -> void:
	var dir := b - a
	var side := Vector2.UP * radius
	if dir.length() > 0.01:
		side = dir.orthogonal().normalized() * radius
	draw_colored_polygon(PackedVector2Array([a + side, b + side, b - side, a - side]), color)
	draw_circle(a, radius, color)
	draw_circle(b, radius, color)


func _ellipse(center: Vector2, rx: float, ry: float, color: Color, rot: float = 0.0) -> void:
	if rx < 0.4 or ry < 0.4 or color.a <= 0.001:
		return
	var pts := PackedVector2Array()
	for i in 16:
		var ang := TAU * float(i) / 16.0
		var p := Vector2(cos(ang) * rx, sin(ang) * ry)
		if absf(rot) > 0.0001:
			p = p.rotated(rot)
		pts.append(center + p)
	draw_colored_polygon(pts, color)


func _fill_round(rect: Rect2, radius: float, color: Color) -> void:
	var pts := _round_pts(rect, radius)
	if pts.size() >= 3:
		draw_colored_polygon(pts, color)


func _round_pts(rect: Rect2, radius: float) -> PackedVector2Array:
	var r := minf(radius, minf(absf(rect.size.x), absf(rect.size.y)) * 0.5)
	var pts := PackedVector2Array()
	if r < 0.5:
		pts.append(rect.position)
		pts.append(Vector2(rect.end.x, rect.position.y))
		pts.append(rect.end)
		pts.append(Vector2(rect.position.x, rect.end.y))
		return pts
	var centers := [
		rect.position + Vector2(r, r),
		Vector2(rect.end.x - r, rect.position.y + r),
		rect.end - Vector2(r, r),
		Vector2(rect.position.x + r, rect.end.y - r),
	]
	var start := [PI, PI * 1.5, 0.0, PI * 0.5]
	for i in 4:
		for step in 5:
			var ang := float(start[i]) + (PI * 0.5) * float(step) / 4.0
			pts.append(centers[i] + Vector2(cos(ang), sin(ang)) * r)
	return pts



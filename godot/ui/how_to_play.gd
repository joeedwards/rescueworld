extends PanelContainer
## Landing "How To Play" block. Wording is the live HTML, including lines the tick does not implement.

const UiStyle = preload("res://ui/ui_style.gd")
const PowerMark = preload("res://ui/powerup_mark.gd")

const COPY := """Drive your [color=#7bed9f][b]van[/b][/color] to rescue strays. Bring them to the [color=#7bed9f][b]Adoption Center[/b][/color] (green zone) to adopt out, earn [color=#7bed9f][b]5 RT each[/b][/color]. Rescue all the strays to win.

Clearing the map (camps, mills, and outdoor strays) starts [color=#7bed9f][b]Boss Mode[/b][/color] at PetMall.

Drive out [color=#7bed9f][b]Breeders[/b][/color] by better feeding their pets. [color=#7bed9f][b]Don't let the breeders setup a Mill and release wandering strays[/b][/color]! If breeders reach 2,000 strays the match is over.

Build a [color=#7bed9f][b]shelter[/b][/color] (250 RT), then buy an [color=#7bed9f][b]Adoption Center[/b][/color] (250 RT) to adopt at your shelter for only 2RT each. Add [color=#7bed9f][b]Advertising and Gravity[/b][/color] (200 and 300 RT) to pull strays.

Press [b]E[/b] for build menu.

[color=#7bed9f][b]Controls[/b][/color]
[b]W[/b]  [b]A[/b]  [b]S[/b]  [b]D[/b]  Move     [b]E[/b]  Build"""


func _ready() -> void:
	add_theme_stylebox_override("panel", UiStyle.flat_box())
	UiStyle.paint_title(%Title, UiStyle.MINT, 16)
	for caption in [$Body/ArtRow/AdoptCol/Caption, $Body/ArtRow/MillCol/Caption]:
		var label := caption as Label
		label.add_theme_font_size_override("font_size", 11)
		label.add_theme_color_override("font_color", Color(1, 1, 1, 0.75))
	%Copy.bbcode_enabled = true
	%Copy.fit_content = true
	%Copy.scroll_active = false
	%Copy.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	%Copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	%Copy.text = COPY
	_add_powerups()


func _add_powerups() -> void:
	var title := Label.new()
	title.name = "PowerTitle"
	title.text = "Power-ups"
	UiStyle.paint_title(title, UiStyle.MINT, 15)
	$Body.add_child(title)
	var row := HFlowContainer.new()
	row.name = "PowerRow"
	row.add_theme_constant_override("h_separation", 16)
	row.add_theme_constant_override("v_separation", 6)
	$Body.add_child(row)
	row.add_child(_power_item("growth", "plus", "+Size", "SizeMark"))
	row.add_child(_power_item("speed", "chevrons", "Speed", "SpeedMark"))
	row.add_child(_power_item("port", "arrow", "Port", "PortMark"))


func _power_item(kind: String, shape: String, caption: String, mark_name: String) -> HBoxContainer:
	var item := HBoxContainer.new()
	item.add_theme_constant_override("separation", 6)
	item.alignment = BoxContainer.ALIGNMENT_CENTER
	var mark: Control = PowerMark.new()
	mark.set("kind", kind)
	mark.set("shape", shape)
	mark.name = mark_name
	item.add_child(mark)
	var label := Label.new()
	label.name = mark_name + "Label"
	label.text = caption
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_color_override("font_color", Color.WHITE)
	item.add_child(label)
	return item

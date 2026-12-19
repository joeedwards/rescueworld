extends PanelContainer
## Equipment chest from the original landing: icon row, then the four boost icons.

const UiStyle = preload("res://ui/ui_style.gd")


func _ready() -> void:
	add_theme_stylebox_override("panel", UiStyle.inset_box())
	var title := $Body/Title as Label
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiStyle.paint_title(title, UiStyle.GOLD, 14)
	_value($Body/TokenRow/Value)
	for item in ["Port", "Speed", "Size", "Rocket"]:
		var value := $Body/BoostRow.get_node(item).get_node("Value") as Label
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_value(value)
	var note := $Body/Muted as Label
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiStyle.paint_muted(note)
	note.add_theme_font_size_override("font_size", 11)


func _value(label: Label) -> void:
	label.add_theme_font_override("font", UiStyle.bold())
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_color_override("font_color", UiStyle.MINT)

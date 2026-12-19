extends PanelContainer
## Visible lobby panel whose buttons do nothing. Names and prices are the live ones.

const UiStyle = preload("res://ui/ui_style.gd")


func _ready() -> void:
	add_theme_stylebox_override("panel", UiStyle.panel_box())
	var sort := find_child("SortBy", true, false)
	if sort is OptionButton:
		sort.clear()
		for item in ["Score", "Wins", "Losses", "Games played"]:
			sort.add_item(item)
	_visit(self)


func _visit(node: Node) -> void:
	if node is Label:
		var label := node as Label
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if label.name == "Title":
			UiStyle.paint_title(label, UiStyle.MINT, 18)
		elif label.name == "Gold":
			label.add_theme_color_override("font_color", UiStyle.GOLD)
			label.add_theme_font_override("font", UiStyle.bold())
		elif label.name == "Muted":
			UiStyle.paint_muted(label)
	elif node is BaseButton:
		var button := node as BaseButton
		button.disabled = true
		button.focus_mode = Control.FOCUS_NONE
	for child in node.get_children():
		_visit(child)

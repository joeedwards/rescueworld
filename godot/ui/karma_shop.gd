extends PanelContainer
## Compact karma row and Van Lure item from the original landing shop.

const UiStyle = preload("res://ui/ui_style.gd")


func _ready() -> void:
	var gold := Color(251.0 / 255.0, 191.0 / 255.0, 36.0 / 255.0, 1.0)
	add_theme_stylebox_override("panel", UiStyle.inset_box(
		Color(251.0 / 255.0, 191.0 / 255.0, 36.0 / 255.0, 0.12),
		Color(251.0 / 255.0, 191.0 / 255.0, 36.0 / 255.0, 0.35)
	))
	var karma := $Body/KarmaRow/KarmaText as Label
	karma.add_theme_color_override("font_color", Color(1, 1, 1, 0.8))
	karma.add_theme_font_size_override("font_size", 14)
	var value := $Body/KarmaRow/KarmaValue as Label
	UiStyle.paint_title(value, gold, 18)
	var suffix := $Body/KarmaRow/Suffix as Label
	suffix.add_theme_color_override("font_color", Color(1, 1, 1, 0.6))
	suffix.add_theme_font_size_override("font_size", 12)
	var name := $Body/Item/Info/Name as Label
	name.add_theme_font_override("font", UiStyle.bold())
	name.add_theme_font_size_override("font_size", 13)
	name.add_theme_color_override("font_color", Color(0.88, 0.88, 0.88))
	var desc := $Body/Item/Info/Desc as Label
	UiStyle.paint_muted(desc)
	desc.add_theme_font_size_override("font_size", 11)
	var buy := $Body/Item/BuyVanLure as Button
	buy.disabled = true
	buy.focus_mode = Control.FOCUS_NONE
	UiStyle.paint_locked(buy, gold, gold.darkened(0.15), Color("1a1a2e"))

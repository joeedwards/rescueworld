extends PanelContainer
## In-match How To Play card from #how-to-play. The live page ships it hidden.

const UiStyle = preload("res://ui/ui_style.gd")

const COPY := """Drive your [color=#2d8a4e][b]van[/b][/color] to rescue strays. Bring them to the central [color=#2d8a4e][b]Adoption Center[/b][/color] or build your own shelter!

Press [b]E[/b] for Build Menu: shelter (250 RT), adoption center (250 RT), gravity (300 RT), and more!

Deliver pets to your shelter, and if it has an adoption center, it will adopt them automatically.

Rescue strays → adopt for [color=#2d8a4e][b]RT[/b][/color] → build a [color=#2d8a4e][b]shelter[/b][/color] to shut breeder camps before they become mills. Clear the map (camps, mills, outdoor strays) to start [color=#2d8a4e][b]Boss Mode[/b][/color] at PetMall. Lose if outdoor strays reach [color=#2d8a4e][b]2000[/b][/color].

[b]Controls[/b]
Movement: [b]W[/b] [b]A[/b] [b]S[/b] [b]D[/b] or tap/click
Build Menu: [b]E[/b]
[color=#2d8a4e][b]Green orbs[/b][/color] = +size    [color=#2d8a4e][b]Blue orbs[/b][/color] = speed boost    [color=#2d8a4e][b]Purple orbs[/b][/color] = port charge"""


func _ready() -> void:
	add_theme_stylebox_override("panel", UiStyle.panel_box(UiStyle.CREAM, Color("444444")))
	var header := get_node("Margin/Body/Header") as PanelContainer
	var header_box: StyleBoxFlat = UiStyle.panel_box(UiStyle.MINT, Color("444444"))
	header_box.set_corner_radius_all(8)
	header_box.shadow_size = 0
	header.add_theme_stylebox_override("panel", header_box)
	UiStyle.paint_title(%Title, UiStyle.INK, 16)
	%Close.flat = true
	%Close.add_theme_color_override("font_color", UiStyle.INK)
	%Close.add_theme_color_override("font_hover_color", UiStyle.INK)
	%Close.add_theme_font_override("font", UiStyle.bold())
	%Copy.bbcode_enabled = true
	%Copy.fit_content = true
	%Copy.scroll_active = false
	%Copy.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	%Copy.add_theme_color_override("default_color", UiStyle.CARD_INK)
	%Copy.text = COPY
	%Close.pressed.connect(hide)

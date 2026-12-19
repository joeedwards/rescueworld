extends Control
## Flat pickup badge for the lobby. Same plus, chevrons, and port arrow as
## WorldView._draw_pickup_icon, drawn large enough to read on the navy card.

@export var kind := "growth"
@export var shape := "plus"

const _LOOK := {
	"growth": [Color("7bed9f"), Color("2d5a38")],
	"speed": [Color("70a3ff"), Color("2d4a6e")],
	"port": [Color("c77dff"), Color("6a3d7a")],
}


func _ready() -> void:
	custom_minimum_size = Vector2(26, 26)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_to_group("powerup_mark")
	queue_redraw()


func glyph_points() -> PackedInt32Array:
	# Drawn geometry. There is no font glyph, so no code point to go missing.
	return PackedInt32Array()


func _draw() -> void:
	var extent := minf(size.x, size.y)
	if extent < 2.0:
		extent = custom_minimum_size.x
	var c := size * 0.5
	if size.x < 2.0 or size.y < 2.0:
		c = Vector2(extent, extent) * 0.5
	var radius := extent * 0.48
	var look: Array = _LOOK.get(kind, _LOOK["growth"])
	draw_circle(c, radius, look[0])
	draw_arc(c, maxf(1.0, radius - 0.8), 0.0, TAU, 28, look[1], maxf(1.6, extent * 0.07))
	var ink := Color("1a241c")
	var weight := maxf(2.3, extent * 0.13)
	# The world glyph sits in a large orb with a caption under it. Here the
	# caption is beside the badge, so the shape fills the disc.
	var u := radius * 0.62
	if shape == "chevrons" or kind == "speed":
		_draw_chevrons(c, u, weight, ink)
	elif shape == "arrow" or kind == "port":
		_draw_arrow(c, u, weight, ink)
	else:
		_draw_plus(c, u, weight, ink)


func _draw_plus(c: Vector2, u: float, weight: float, ink: Color) -> void:
	draw_line(c + Vector2(-u, 0), c + Vector2(u, 0), ink, weight)
	draw_line(c + Vector2(0, -u), c + Vector2(0, u), ink, weight)


func _draw_chevrons(c: Vector2, u: float, weight: float, ink: Color) -> void:
	# Three ">" marks. WorldView speed glyph, spread across the disc.
	var step := u * 0.92
	var reach := u * 0.46
	var rise := u * 0.9
	var stroke := weight * 0.86
	for i in 3:
		var x := -step + float(i) * step
		draw_line(c + Vector2(x, -rise), c + Vector2(x + reach, 0), ink, stroke)
		draw_line(c + Vector2(x + reach, 0), c + Vector2(x, rise), ink, stroke)


func _draw_arrow(c: Vector2, _u: float, weight: float, ink: Color) -> void:
	# WorldView port glyph: an open arc and a two-stroke head at the gap.
	# The head sits on the end of the stroke and points along it, so the
	# arrow still reads when the badge is only a line of lobby text tall.
	var radius := minf(size.x, size.y) * 0.46
	if radius < 2.0:
		radius = 12.0
	var arc_r := radius * 0.62
	var stroke := maxf(2.1, weight * 0.9)
	var end_angle := TAU - 0.85
	draw_arc(c, arc_r, 0.15, end_angle, 22, ink, stroke)
	var end := Vector2(cos(end_angle), sin(end_angle)) * arc_r
	var tangent := Vector2(-sin(end_angle), cos(end_angle))
	var tip := end + tangent * arc_r * 0.28
	var back := tangent * arc_r * 0.58
	var side := Vector2(-tangent.y, tangent.x) * arc_r * 0.4
	draw_line(c + tip, c + tip - back + side, ink, stroke)
	draw_line(c + tip, c + tip - back - side, ink, stroke)

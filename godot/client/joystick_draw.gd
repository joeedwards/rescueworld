extends Node2D
## Drawn stick only. Keyboard movement is ClientInputDriver (WASD and arrows).
## match_session.gd reads a real left-half touch and uses it only while no
## movement key is held. A mouse click does not draw this stick.

var origin := Vector2.ZERO
var knob := Vector2.ZERO
var show_joy := false


func _process(_delta: float) -> void:
	if show_joy:
		queue_redraw()


func _draw() -> void:
	if not show_joy:
		return
	draw_circle(origin, GameConstants.JOYSTICK_RADIUS, Color(1, 1, 1, 0.18))
	draw_arc(origin, GameConstants.JOYSTICK_RADIUS, 0, TAU, 32, Color(1, 1, 1, 0.45), 2.0)
	draw_circle(knob, 16.0, Color(1, 1, 1, 0.75))

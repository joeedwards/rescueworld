extends Node2D
const UiStyle = preload("res://ui/ui_style.gd")
## Map labels for the solo chapters: the fair tent, striped vans, docks, and the ribbon.
## Breeder camps keep the existing tent drawing. This only adds the chapter pieces.

var markers: Array = []


func apply_map(map: Dictionary) -> void:
	var next: Array = []
	if not map.is_empty():
		var kind := str(map.get("kind", ""))
		if kind == "park":
			next.append({"kind": "tent", "x": map.get("tent_x", 0.0), "y": map.get("tent_y", 0.0), "r": map.get("tent_r", 160.0), "label": "ADOPTION FAIR"})
		elif kind == "outlet":
			next.append({"kind": "pad", "x": map.get("pad_x", 0.0), "y": map.get("pad_y", 0.0), "r": map.get("pad_r", 120.0), "label": "LOT OPTION"})
			next.append({"kind": "truck", "x": map.get("truck_x", 0.0), "y": map.get("truck_y", 0.0), "r": 28.0, "label": ""})
		elif kind == "ribbon":
			next.append({"kind": "ribbon", "x": map.get("ribbon_x1", 0.0), "y": map.get("ribbon_y", 0.0), "r": float(map.get("ribbon_x2", 0.0)) - float(map.get("ribbon_x1", 0.0)), "label": "RIBBON"})
			next.append({"kind": "sign", "x": map.get("found_x", 0.0), "y": float(map.get("found_y", 0.0)) - 80.0, "r": 24.0, "label": str(map.get("sign", ""))})
			next.append({"kind": "float", "x": map.get("float_x", 0.0), "y": map.get("float_y", 0.0), "r": 30.0, "label": ""})
			if not bool(map.get("booth_packed", false)):
				next.append({"kind": "tent", "x": map.get("booth_x", 0.0), "y": map.get("booth_y", 0.0), "r": 70.0, "label": "BOOTH"})
		for van in map.get("vans", []):
			if typeof(van) == TYPE_DICTIONARY and not bool(van.get("down", false)):
				next.append({"kind": "van", "x": van.get("x", 0.0), "y": van.get("y", 0.0), "r": 36.0, "label": ""})
		for dock in map.get("docks", []):
			if typeof(dock) != TYPE_DICTIONARY:
				continue
			next.append({"kind": "dock", "x": dock.get("x", 0.0), "y": dock.get("y", 0.0), "r": 40.0, "label": str(dock.get("name", ""))})
			next.append({"kind": "pen", "x": dock.get("pen_x", dock.get("x", 0.0)), "y": dock.get("pen_y", dock.get("y", 0.0)), "r": dock.get("pen_r", 140.0), "label": ""})
		for pet in map.get("pets", []):
			if typeof(pet) == TYPE_DICTIONARY and not bool(pet.get("delivered", false)):
				next.append({"kind": "pet", "x": pet.get("x", 0.0), "y": pet.get("y", 0.0), "r": 10.0, "label": ""})
	apply(next)


func apply(next: Array) -> void:
	markers = next
	queue_redraw()


func _draw() -> void:
	var font := UiStyle.bold()
	for mark in markers:
		if typeof(mark) != TYPE_DICTIONARY:
			continue
		var at := Vector2(float(mark.get("x", 0.0)), float(mark.get("y", 0.0)))
		var kind := str(mark.get("kind", ""))
		var radius := float(mark.get("r", 40.0))
		match kind:
			"tent":
				draw_circle(at, radius, Color(0.48, 0.93, 0.62, 0.28))
				draw_colored_polygon(PackedVector2Array([
					at + Vector2(-70, 36), at + Vector2(0, -50), at + Vector2(70, 36)
				]), Color("7bed9f"))
				draw_colored_polygon(PackedVector2Array([
					at + Vector2(-18, 36), at + Vector2(0, 8), at + Vector2(18, 36)
				]), Color("1a1a2e"))
			"van":
				draw_rect(Rect2(at + Vector2(-36, -16), Vector2(72, 32)), Color("f7f4ea"))
				draw_rect(Rect2(at + Vector2(-36, -6), Vector2(72, 8)), Color("7bed9f"))
				draw_circle(at + Vector2(0, -20), 6, Color("ffd93d"))
			"pad":
				draw_rect(Rect2(at + Vector2(-radius, -radius * 0.55), Vector2(radius * 2.0, radius * 1.1)), Color(0.48, 0.93, 0.62, 0.45))
			"dock":
				draw_rect(Rect2(at + Vector2(-80, -28), Vector2(160, 56)), Color("ffd93d"))
				draw_rect(Rect2(at + Vector2(-70, -8), Vector2(140, 28)), Color("f7f4ea"))
			"pen":
				draw_arc(at, radius, 0, TAU, 32, Color("7bed9f"), 4.0)
			"truck":
				draw_rect(Rect2(at + Vector2(-40, -18), Vector2(80, 36)), Color("e74c3c"))
			"ribbon":
				draw_line(at, at + Vector2(radius, 0), Color("ff6b9a"), 6.0)
			"float":
				draw_rect(Rect2(at + Vector2(-48, -20), Vector2(96, 40)), Color("ffd93d"))
			"pet":
				draw_circle(at, 10.0, Color("d4a574"))
			"sign":
				draw_rect(Rect2(at + Vector2(-70, -36), Vector2(140, 28)), Color("1a1a2e"))
		var label := str(mark.get("label", ""))
		if label != "" and font != null:
			draw_string(font, at + Vector2(-70, -radius - 8.0), label, HORIZONTAL_ALIGNMENT_LEFT, 160, 16, Color.WHITE)

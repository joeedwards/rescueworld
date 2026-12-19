extends RefCounted
## Draws a solo story map in world space. Called from WorldView._draw.


static func paint(canvas: Node2D, snap: Dictionary) -> void:
	var story: Dictionary = snap.get("solo_map", {})
	if story.is_empty():
		return
	var kind := str(story.get("kind", ""))
	var min_x := float(story.get("min_x", 0.0))
	var min_y := float(story.get("min_y", 0.0))
	var max_x := float(story.get("max_x", min_x + 100.0))
	var max_y := float(story.get("max_y", min_y + 100.0))
	var sky := Color("9ad7f5")
	var grass := Color("7dce6a")
	if kind == "outlet":
		grass = Color("f2d7a2")
		sky = Color("c9e7ff")
	elif kind == "ribbon":
		grass = Color("8ed67a")
		sky = Color("b7e6ff")
	canvas.draw_rect(Rect2(0, 0, 4800, 4800), sky)
	canvas.draw_rect(Rect2(min_x, min_y, max_x - min_x, max_y - min_y), grass)
	if kind == "park":
		_park(canvas, story)
	elif kind == "outlet":
		_outlet(canvas, story)
	else:
		_ribbon(canvas, story)
	for pet in story.get("pets", []):
		if typeof(pet) != TYPE_DICTIONARY:
			continue
		if bool(pet.get("delivered", false)):
			continue
		_pet(canvas, pet)
	var players: Array = snap.get("players", [])
	var ordered: Array = players.duplicate()
	ordered.sort_custom(func(a, b): return float(a.get("size", 0)) < float(b.get("size", 0)))
	for p in ordered:
		if typeof(p) == TYPE_DICTIONARY and canvas.has_method("_draw_van"):
			canvas._draw_van(p)


static func _park(canvas: Node2D, story: Dictionary) -> void:
	var path := Color("e7d7a1")
	canvas.draw_circle(Vector2(float(story.tent_x), 1180), 520, path)
	var tent := Vector2(float(story.tent_x), float(story.tent_y))
	canvas.draw_colored_polygon(PackedVector2Array([
		tent + Vector2(-150, 70), tent + Vector2(0, -90), tent + Vector2(150, 70),
	]), Color("7bed9f"))
	canvas.draw_line(tent + Vector2(0, -90), tent + Vector2(0, 70), Color("1a1a2e"), 4)
	var flag := "ADOPTION FAIR" if not bool(story.get("flag", false)) else "ALL BOOKED"
	canvas._draw_centered(flag, tent + Vector2(0, -110), 22, Color("1a1a2e"))
	for i in 8:
		var bob := sin(float(Time.get_ticks_msec()) * 0.004 + float(i)) * 10.0
		canvas.draw_circle(tent + Vector2(-220 + i * 60, -150 + bob), 14, Color("ff8fab") if i % 2 == 0 else Color("ffd93d"))
	var shed := Vector2(float(story.shelter_x), float(story.shelter_y))
	canvas.draw_rect(Rect2(shed.x - 70, shed.y - 40, 140, 80), Color("f7f4ea"))
	canvas.draw_colored_polygon(PackedVector2Array([
		shed + Vector2(-86, -40), shed + Vector2(0, -90), shed + Vector2(86, -40),
	]), Color("e07a5f"))
	canvas._draw_centered(str(story.get("sign", "Our Foundation")), shed + Vector2(0, -8), 16, Color("1a1a2e"))
	for van in story.get("vans", []):
		if typeof(van) != TYPE_DICTIONARY:
			continue
		_striped_van(canvas, Vector2(float(van.x), float(van.y)), bool(van.get("down", false)))


static func _outlet(canvas: Node2D, story: Dictionary) -> void:
	canvas.draw_rect(Rect2(float(story.min_x), float(story.min_y), float(story.max_x) - float(story.min_x), 220), Color("f7f4ea"))
	canvas._draw_centered("PETMALL OUTLET", Vector2((float(story.min_x) + float(story.max_x)) * 0.5, float(story.min_y) + 70), 28, Color("1a1a2e"))
	var pad := Vector2(float(story.pad_x), float(story.pad_y))
	canvas.draw_circle(pad, float(story.pad_r), Color("7bed9f"))
	canvas._draw_centered("LOT OPTION", pad + Vector2(0, 6), 16, Color("1a1a2e"))
	for dock in story.get("docks", []):
		if typeof(dock) != TYPE_DICTIONARY:
			continue
		var at := Vector2(float(dock.x), float(dock.y))
		canvas.draw_rect(Rect2(at.x - 90, at.y - 36, 180, 72), Color("ffd93d"))
		canvas._draw_centered(str(dock.get("name", "Dock")), at + Vector2(0, -4), 16, Color("1a1a2e"))
		var pen := Vector2(float(dock.pen_x), float(dock.pen_y))
		var pen_col := Color("7bed9f") if bool(dock.get("empty", false)) else Color("c8f5d4")
		canvas.draw_circle(pen, float(dock.pen_r), pen_col)
		canvas._draw_centered("EMPTY" if bool(dock.get("empty", false)) else "PEN", pen + Vector2(0, 4), 16, Color("1a1a2e"))
	for carrier in story.get("carriers", []):
		if typeof(carrier) != TYPE_DICTIONARY:
			continue
		var c := Vector2(float(carrier.x), float(carrier.y) + 48)
		var open := bool(carrier.get("open", false))
		canvas.draw_rect(Rect2(c.x - 16, c.y - 12, 32, 24), Color("ffffff") if open else Color("5dade2"))
	var truck := Vector2(float(story.truck_x), float(story.truck_y))
	canvas.draw_rect(Rect2(truck.x - 46, truck.y - 22, 92, 44), Color("ff8fab"))
	canvas._draw_centered("RESTOCK", truck + Vector2(0, 4), 12, Color("1a1a2e"))
	var crate := Vector2(float(story.max_x) - 160.0, float(story.min_y) + 280.0)
	canvas.draw_rect(Rect2(crate.x - 28, crate.y - 16, 56, 32), Color("e0b56a"))
	canvas.draw_circle(crate + Vector2(0, -28), 14, Color("ffe0b0"))
	canvas._draw_centered("Tycoon", crate + Vector2(0, -52), 14, Color("1a1a2e"))


static func _ribbon(canvas: Node2D, story: Dictionary) -> void:
	var found := Vector2(float(story.found_x), float(story.found_y))
	var lit := bool(story.get("flag", false))
	canvas.draw_rect(Rect2(found.x - 90, found.y - 50, 180, 110), Color("f7f4ea"))
	canvas.draw_colored_polygon(PackedVector2Array([
		found + Vector2(-110, -50), found + Vector2(0, -120), found + Vector2(110, -50),
	]), Color("e07a5f"))
	var sign := str(story.get("sign", "Our Foundation"))
	canvas._draw_centered(sign, found + Vector2(0, -16), 18, Color("ffd93d") if lit else Color("8d8d8d"))
	if lit:
		canvas.draw_circle(found + Vector2(46, -36), 8, Color("ffd93d"))
	var door := Vector2(float(story.door_x), float(story.door_y))
	canvas.draw_circle(door, float(story.door_r), Color(0.49, 0.93, 0.62, 0.35))
	canvas._draw_centered("DOORS", door + Vector2(0, 4), 16, Color("1a1a2e"))
	var y := float(story.ribbon_y)
	canvas.draw_line(Vector2(float(story.ribbon_x1), y), Vector2(float(story.ribbon_x2), y), Color("ff5d8f"), 8)
	canvas._draw_centered("RIBBON", Vector2((float(story.ribbon_x1) + float(story.ribbon_x2)) * 0.5, y - 18), 14, Color("1a1a2e"))
	var float_at := Vector2(float(story.float_x), float(story.float_y))
	canvas.draw_rect(Rect2(float_at.x - 70, float_at.y - 24, 140, 48), Color("c9a0ff"))
	canvas._draw_centered("PARADE", float_at + Vector2(0, 4), 14, Color("1a1a2e"))
	var booth := Vector2(float(story.booth_x), float(story.booth_y))
	if bool(story.get("booth_packed", false)):
		canvas.draw_rect(Rect2(booth.x - 16, booth.y - 12, 32, 24), Color("c9a06a"))
		canvas._draw_centered("packed", booth + Vector2(0, -24), 14, Color("1a1a2e"))
	else:
		canvas.draw_rect(Rect2(booth.x - 28, booth.y - 20, 56, 40), Color("ffffff"))
		canvas.draw_rect(Rect2(booth.x - 22, booth.y - 8, 18, 10), Color("ff5d8f"))
		canvas.draw_rect(Rect2(booth.x + 4, booth.y - 8, 18, 10), Color("ffd93d"))
		canvas._draw_centered("booth", booth + Vector2(0, -32), 14, Color("1a1a2e"))
	for i in 8:
		var fx := found.x - 280.0 + float(i) * 36.0
		var fy := float(story.ribbon_y) + 80.0
		canvas.draw_circle(Vector2(fx, fy), 12, Color("ffe0b0"))
		canvas.draw_rect(Rect2(fx - 10, fy + 10, 20, 22), Color("7bed9f") if i % 2 == 0 else Color("9ad7f5"))


static func _striped_van(canvas: Node2D, at: Vector2, down: bool) -> void:
	var body := Color("d9d9d9") if down else Color("fff7ea")
	canvas.draw_rect(Rect2(at.x - 36, at.y - 18, 72, 36), body)
	if not down:
		canvas.draw_rect(Rect2(at.x - 28, at.y - 12, 10, 24), Color("ff5d8f"))
		canvas.draw_rect(Rect2(at.x - 8, at.y - 12, 10, 24), Color("ffd93d"))
		canvas.draw_rect(Rect2(at.x + 12, at.y - 12, 10, 24), Color("7bed9f"))
		canvas.draw_circle(at + Vector2(0, -24), 6, Color("1a1a2e"))
	else:
		canvas._draw_centered("stopped", at + Vector2(0, 4), 12, Color("1a1a2e"))


static func _pet(canvas: Node2D, pet: Dictionary) -> void:
	var bob := sin(float(Time.get_ticks_msec()) * 0.01 + float(pet.get("x", 0.0)) * 0.01) * 4.0
	var at := Vector2(float(pet.get("x", 0.0)), float(pet.get("y", 0.0)) + bob)
	var colors := [Color("d4a574"), Color("a0785a"), Color("7ec8e3"), Color("d4b896"), Color("ffd700")]
	var col: Color = colors[posmod(int(pet.get("pet_type", 0)), colors.size())]
	canvas.draw_circle(at, 12, col)
	canvas.draw_circle(at + Vector2(-5, -8), 4, col)
	canvas.draw_circle(at + Vector2(6, -6), 3, col.darkened(0.1))

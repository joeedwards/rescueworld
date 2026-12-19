extends RefCounted
## Illustrated beats for the solo story. Same shaded language as the in-match van.

const UiStyle = preload("res://ui/ui_style.gd")

var host

func _init(canvas) -> void:
	host = canvas


func unit(s: Vector2) -> float:
	return clampf(s.y / 720.0, 0.55, 1.75)


func stand(s: Vector2) -> float:
	return minf(s.y * 0.735, s.y - 150.0)


func kitchen_feet(s: Vector2) -> Vector2:
	return Vector2(s.x * 0.455, stand(s))


func clock() -> float:
	return float(Time.get_ticks_msec()) * 0.001


func kitchen(s: Vector2, checked: bool, sticky: String) -> void:
	var k := unit(s)
	var floor_y := s.y * 0.50
	var feet := kitchen_feet(s)
	gradient(Rect2(0, 0, s.x, floor_y + 8.0), Color("fbf7f0"), Color("efe2d0"), 9)
	gradient(Rect2(0, 0, s.x, 64.0 * k), Color("d7e6f0"), Color("f7f1e6"), 6)
	host.draw_colored_polygon(PackedVector2Array([
		Vector2(0, 18.0 * k),
		Vector2(86.0 * k, 52.0 * k),
		Vector2(86.0 * k, floor_y + 16.0 * k),
		Vector2(0, floor_y + 78.0 * k),
	]), Color("e6d9c6"))
	floor_boards(s, floor_y)
	host.draw_rect(Rect2(0, floor_y - 11.0 * k, s.x, 11.0 * k), Color("e3d0ae"))
	host.draw_rect(Rect2(0, floor_y - 11.0 * k, s.x, 3.0 * k), Color("f8f3ea"))
	var win := Rect2(s.x * 0.05, 78.0 * k, 236.0 * k, 172.0 * k)
	host.draw_colored_polygon(PackedVector2Array([
		win.position + Vector2(36.0 * k, win.size.y),
		win.position + Vector2(win.size.x - 28.0 * k, win.size.y),
		feet + Vector2(24.0 * k, 16.0 * k),
		feet + Vector2(-150.0 * k, 8.0 * k),
	]), Color(1, 0.94, 0.75, 0.14))
	window_bay(win)
	couch(Vector2(16.0 * k, floor_y + 6.0 * k), k)
	calendar(Vector2(s.x * 0.255, 64.0 * k), checked, k)
	fridge(Vector2(s.x * 0.595, 52.0 * k), floor_y, sticky, k)
	apartment_door(Vector2(minf(s.x * 0.855, s.x - 130.0 * k), floor_y), k)
	key_hook(feet + Vector2(92.0 * k, -108.0 * k), checked, k)
	rug(feet, k)
	side_table(feet + Vector2(-86.0 * k, -4.0 * k), checked, k)
	host.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func van_shot(s: Vector2, fade: float, elapsed: float) -> void:
	var k := unit(s)
	var horizon := s.y * 0.42
	var ground_y := stand(s)
	gradient(Rect2(0, 0, s.x, horizon + 30.0), Color("7eb6e4"), Color("d4eefb"), 10)
	host.draw_circle(Vector2(s.x * 0.8, s.y * 0.12), 54.0 * k, Color(1, 0.95, 0.7, 0.35))
	host.draw_circle(Vector2(s.x * 0.8, s.y * 0.12), 28.0 * k, Color("ffe9a0"))
	cloud(Vector2(s.x * 0.18, s.y * 0.14), 1.0 * k)
	cloud(Vector2(s.x * 0.42, s.y * 0.1), 0.72 * k)
	cloud(Vector2(s.x * 0.62, s.y * 0.18), 0.55 * k)
	ellipse(Vector2(s.x * 0.18, horizon), s.x * 0.2, 34.0 * k, Color("6eaf5c"))
	ellipse(Vector2(s.x * 0.5, horizon + 8.0), s.x * 0.28, 26.0 * k, Color("7fbf6a"))
	ellipse(Vector2(s.x * 0.84, horizon + 2.0), s.x * 0.22, 38.0 * k, Color("8fca74"))
	host.draw_rect(Rect2(0, horizon, s.x, s.y), Color("8ecf78"))
	for i in 5:
		var t := float(i)
		house(Vector2(s.x * (0.02 + t * 0.15), horizon - 8.0 * k), (78.0 - t * 4.0) * k, Color("f6e6cf"), Color("d4654a"))
	road(s, horizon, ground_y)
	house(Vector2(s.x * 0.7, horizon + 18.0 * k), 128.0 * k, Color("fff7ea"), Color("c4543a"))
	house(Vector2(s.x * 0.86, horizon + 36.0 * k), 156.0 * k, Color("f3dcc0"), Color("6a8fbf"))
	tree(Vector2(s.x * 0.64, horizon + 8.0 * k), k * 1.1)
	tree(Vector2(s.x * 0.08, horizon + 20.0 * k), k * 1.35)
	ellipse_ring(Vector2(s.x * 0.62, horizon + 78.0 * k), 54.0 * k, 18.0 * k, Color("1d6b40"), 4.0)
	ellipse(Vector2(s.x * 0.62, horizon + 78.0 * k), 54.0 * k, 18.0 * k, Color(0.48, 0.93, 0.62, 0.28))
	var kinds := ["pup", "cat", "rabbit", "pup"]
	for i in kinds.size():
		var bob := sin(clock() * 6.0 + float(i) * 1.2) * 6.0
		var at := Vector2(s.x * 0.5 + float(i) * 46.0 * k + fade * 30.0, horizon + 96.0 * k + bob)
		shadow(at + Vector2(0, 16.0 * k), 16.0 * k, 5.0 * k)
		host.draw_set_transform(at, 0.0, Vector2(k * 0.85, k * 0.85))
		if kinds[i] == "cat":
			kitten()
		elif kinds[i] == "rabbit":
			bunny()
		else:
			pup(false)
		host.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var roll := fade * s.x * 0.16
	var van_at := Vector2(s.x * 0.34 + roll, ground_y)
	var climbing := fade <= 0.0 and elapsed < 19.0
	rescue_van(van_at, 1.12 * k, fade > 0.05, true, not climbing)
	if climbing:
		host.shirt_color = Color("3d8fd4")
		host.hair_color = Color("4a3020")
		host._paint_you(van_at + Vector2(118.0 * k, -2.0), 1.0, "climb", 0.78 * k)
	host.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func bridge(s: Vector2, t: float) -> void:
	var k := unit(s)
	var horizon := s.y * 0.46
	gradient(Rect2(0, 0, s.x, horizon), Color("8ec4ea"), Color("e4f3fb"), 8)
	host.draw_rect(Rect2(0, horizon - 10.0, s.x, s.y), Color("d5e4c4"))
	floor_lot(s, horizon)
	mall(s, horizon, k)
	if t < 8.0:
		for i in 9:
			var drift := sin(clock() * 1.6 + float(i)) * 10.0
			var tag_at := Vector2(s.x * (0.12 + float(i) * 0.08), s.y * 0.22 + float(i % 3) * 16.0 * k + drift)
			host.draw_set_transform(tag_at, -0.4 + float(i) * 0.15, Vector2.ONE)
			fill(Rect2(-14, -9, 28, 16), 2, Color("ffd93d"))
			host.draw_rect(Rect2(-10, -2, 16, 2), Color("1a1a2e"))
			host.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		var parade := ["pony", "cat", "pup", "bird", "rabbit"]
		for i in parade.size():
			var bob := absf(sin(clock() * 5.0 + float(i))) * 10.0
			var at := Vector2(s.x * 0.16 + float(i) * 78.0 * k, horizon + 78.0 * k - bob)
			shadow(at + Vector2(0, 18.0), 18.0 * k, 6.0 * k)
			host.draw_set_transform(at, 0.0, Vector2(k, k))
			animal(parade[i])
			host.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		shelter(Vector2(s.x * 0.8, horizon + 70.0 * k), false, k)
		nell(Vector2(s.x * 0.66, horizon + 78.0 * k), false, k)
	elif t < 16.0:
		var van_at := Vector2(s.x * 0.32, stand(s))
		rescue_van(van_at, 1.05 * k, false, true, false)
		host.shirt_color = Color("3d8fd4")
		host.hair_color = Color("4a3020")
		host._paint_you(van_at + Vector2(150.0 * k, 0), -1.0, "lean", 0.82 * k)
		shelter(Vector2(s.x * 0.78, horizon + 64.0 * k), true, k)
		for i in 3:
			var at := Vector2(s.x * 0.7 + float(i) * 36.0 * k, horizon + 88.0 * k)
			host.draw_set_transform(at, 0.0, Vector2(k * 0.55, k * 0.55))
			if i == 1:
				kitten()
			else:
				pup(false)
			host.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		var flyer := Rect2(s.x * 0.28, s.y * 0.28, 280.0 * k, 150.0 * k)
		fill(flyer.grow(6), 10, Color(0, 0, 0, 0.12))
		fill(flyer, 8, Color.WHITE)
		host.draw_rect(Rect2(flyer.position.x, flyer.position.y, flyer.size.x, 8), Color("e23d3d"))
		ink("PETMALL OUTLET", Rect2(flyer.position.x + 12, flyer.position.y + 28, flyer.size.x - 24, 46), 22)
		ink("ONE DAY ONLY", Rect2(flyer.position.x + 12, flyer.position.y + 78, flyer.size.x - 24, 40), 18, Color("1d6b40"))
		nell(Vector2(flyer.end.x + 70.0 * k, stand(s)), true, k)
		var park := Vector2(s.x * 0.86, s.y * 0.22)
		host.draw_line(Vector2(flyer.end.x + 36.0 * k, s.y * 0.42), park + Vector2(-10, 40), Color("1d6b40"), 3)
		balloon(park, Color("ff8fab"), 18.0 * k)
		balloon(park + Vector2(28.0 * k, -16.0 * k), Color("7bed9f"), 14.0 * k)
		balloon(park + Vector2(-22.0 * k, 8.0 * k), Color("70a3ff"), 12.0 * k)
		tree(park + Vector2(10, 90.0 * k), k * 0.7)
	host.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func closing(s: Vector2, sign_name: String) -> void:
	var k := unit(s)
	var ground_y := stand(s)
	gradient(Rect2(0, 0, s.x, ground_y), Color("b7e4f8"), Color("eaf6ea"), 8)
	host.draw_circle(Vector2(s.x * 0.14, s.y * 0.14), 30.0 * k, Color("ffe9a0"))
	host.draw_rect(Rect2(0, ground_y - 20.0 * k, s.x, s.y), Color("8ed67a"))
	for i in 14:
		var px := s.x * (0.04 + float(i) * 0.07)
		var py := s.y * (0.08 + float(i % 4) * 0.05) + sin(clock() * 2.0 + float(i)) * 6.0
		fill(Rect2(px, py, 8, 12), 2, Color("ffd93d") if i % 2 == 0 else Color("ff8fab"))
	var house_w := minf(420.0, s.x * 0.36)
	var house_at := Vector2(s.x * 0.32, ground_y - 210.0 * k)
	foundation(Rect2(house_at, Vector2(house_w, 210.0 * k)), sign_name, k)
	host.draw_line(Vector2(house_at.x - 20.0, ground_y - 8.0), Vector2(house_at.x + house_w + 30.0, ground_y - 8.0), Color("ff5d8f"), 8)
	var shirts := [Color("e07a5f"), Color("7eb6ea"), Color("f2c14e")]
	var hairs := [Color("4a3020"), Color("2c2416"), Color("8a5a32")]
	for i in 3:
		host.shirt_color = shirts[i]
		host.hair_color = hairs[i]
		var face := 1.0 if i != 1 else -1.0
		host._paint_you(Vector2(s.x * 0.08 + float(i) * 90.0 * k, ground_y), face, "wave", 0.64 * k)
	host.shirt_color = Color("3d8fd4")
	host.hair_color = Color("4a3020")
	rescue_van(Vector2(s.x * 0.82, ground_y), 0.72 * k, false, false, false)
	host.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func floor_boards(s: Vector2, top: float) -> void:
	host.draw_rect(Rect2(0, top, s.x, s.y - top), Color("d7b48a"))
	var vp := Vector2(s.x * 0.48, top - s.y * 0.12)
	for i in 16:
		var x := s.x * float(i) / 15.0
		host.draw_line(Vector2(x, s.y + 4.0), vp, Color("c4a06e"), 1.4)
	for i in 7:
		var t := float(i) / 6.0
		var y := lerpf(top, s.y, t * t)
		host.draw_line(Vector2(0, y), Vector2(s.x, y), Color(0.62, 0.45, 0.28, 0.35), 1.5)


func floor_lot(s: Vector2, horizon: float) -> void:
	var vp := Vector2(s.x * 0.5, horizon)
	for i in 8:
		var x := s.x * float(i) / 7.0
		host.draw_line(Vector2(x, s.y), vp, Color(1, 1, 1, 0.28), 2.0)


func window_bay(frame: Rect2) -> void:
	fill(frame.grow(12), 8, Color("f7f3ea"))
	fill(frame.grow(5), 4, Color("8d6b4a"))
	var sky := Rect2(frame.position + Vector2(6, 6), frame.size - Vector2(12, 12))
	gradient(sky, Color("8ec8ee"), Color("d7f0c8"), 6)
	host.draw_circle(sky.position + Vector2(sky.size.x * 0.72, 28), 16, Color("ffe9a0"))
	ellipse(sky.position + Vector2(sky.size.x * 0.3, sky.size.y * 0.78), sky.size.x * 0.28, 16, Color("6eaf5c"))
	ellipse(sky.position + Vector2(sky.size.x * 0.55, sky.size.y * 0.7), 22, 18, Color("2f7d46"))
	host.draw_rect(Rect2(sky.position.x, sky.position.y + sky.size.y * 0.72, sky.size.x, sky.size.y * 0.28), Color("8ecf78"))
	host.draw_line(Vector2(frame.position.x + frame.size.x * 0.5, frame.position.y + 6), Vector2(frame.position.x + frame.size.x * 0.5, frame.end.y - 6), Color("f7f3ea"), 5)
	host.draw_line(Vector2(frame.position.x + 6, frame.position.y + frame.size.y * 0.5), Vector2(frame.end.x - 6, frame.position.y + frame.size.y * 0.5), Color("f7f3ea"), 5)
	# curtains
	fill(Rect2(frame.position + Vector2(-2, 4), Vector2(22, frame.size.y - 8)), 4, Color("f2c14e"))
	fill(Rect2(Vector2(frame.end.x - 20, frame.position.y + 4), Vector2(22, frame.size.y - 8)), 4, Color("e0a84a"))
	# sill and plant
	fill(Rect2(frame.position.x - 8, frame.end.y - 8, frame.size.x + 16, 12), 3, Color("f7f3ea"))
	var pot := frame.position + Vector2(frame.size.x * 0.5, frame.end.y - 2)
	fill(Rect2(pot.x - 10, pot.y - 12, 20, 14), 3, Color("e07a5f"))
	ellipse(pot + Vector2(0, -16), 12, 8, Color("2f7d46"))


func couch(at: Vector2, k: float) -> void:
	var w := 250.0 * k
	var h := 118.0 * k
	shadow(at + Vector2(w * 0.5, h), w * 0.42, 10.0 * k)
	fill(Rect2(at.x + 8.0 * k, at.y + h - 16.0 * k, 12.0 * k, 18.0 * k), 2, Color("6b4630"))
	fill(Rect2(at.x + w - 22.0 * k, at.y + h - 16.0 * k, 12.0 * k, 18.0 * k), 2, Color("6b4630"))
	fill(Rect2(at, Vector2(w, h * 0.72)), 16.0 * k, Color("c96b4a"))
	fill(Rect2(at.x + 10.0 * k, at.y + 8.0 * k, w - 20.0 * k, h * 0.42), 12.0 * k, Color("f4d7c4"))
	# empty cushion dent
	ellipse(at + Vector2(w * 0.62, h * 0.38), 36.0 * k, 14.0 * k, Color("e7b89a"))
	fill(Rect2(at.x + w * 0.55, at.y + h * 0.48, w * 0.32, h * 0.22), 8.0 * k, Color("f7e6d8"))
	# toy ball, Pip's, left on the floor
	ellipse(at + Vector2(w + 16.0 * k, h + 6.0 * k), 9.0 * k, 9.0 * k, Color("70a3ff"))
	ellipse(at + Vector2(w + 13.0 * k, h + 3.0 * k), 3.0 * k, 3.0 * k, Color(1, 1, 1, 0.7))


func calendar(at: Vector2, checked: bool, k: float) -> void:
	var board := Rect2(at, Vector2(250.0, 188.0) * k)
	var shade := board
	shade.position += Vector2(6, 7) * k
	fill(shade, 12.0 * k, Color(0, 0, 0, 0.12))
	fill(board, 12.0 * k, Color.WHITE)
	fill(Rect2(board.position, Vector2(board.size.x, 32.0 * k)), 10.0 * k, Color("7bed9f"))
	host.draw_rect(Rect2(board.position.x, board.position.y + 16.0 * k, board.size.x, 18.0 * k), Color("7bed9f"))
	ink("This week", Rect2(board.position.x, board.position.y + 2.0 * k, board.size.x, 28.0 * k), int(16.0 * k), Color("145232"))
	var letters := ["S", "M", "T", "W", "T", "F", "S"]
	var origin := board.position + Vector2(12.0 * k, 40.0 * k)
	var cell := Vector2(30.0, 46.0) * k
	var gap := 4.0 * k
	for i in 7:
		var spot := origin + Vector2(float(i) * (cell.x + gap), 0)
		ink(letters[i], Rect2(spot, Vector2(cell.x, 16.0 * k)), int(11.0 * k), Color("8a7058"))
	for i in 14:
		var col := i % 7
		var row := int(i / 7.0)
		var spot := origin + Vector2(float(col) * (cell.x + gap), 18.0 * k + float(row) * (cell.y + gap))
		var box := Rect2(spot, cell)
		var open := i == 5
		var weekend := col == 0 or col == 6
		var work := not weekend and not open
		if open:
			fill(box, 4.0 * k, Color("7bed9f") if checked else Color("fff3bf"))
		else:
			fill(box, 4.0 * k, Color("f7f4ea"))
		ink(str(8 + i), Rect2(spot.x, spot.y, cell.x, 16.0 * k), int(11.0 * k), Color("1a1a2e"))
		if open and checked:
			host.draw_line(spot + Vector2(8, 26) * k, spot + Vector2(14, 34) * k, Color("145232"), 3.0)
			host.draw_line(spot + Vector2(14, 34) * k, spot + Vector2(26, 16) * k, Color("145232"), 3.0)
		elif open:
			mini_van(spot + Vector2(4, 18) * k, 22.0 * k)
		elif work:
			var chip := Rect2(spot.x + 4.0 * k, spot.y + cell.y - 14.0 * k, cell.x - 8.0 * k, 8.0 * k)
			fill(chip, 3.0 * k, Color("5c6d88"))
			host.draw_circle(chip.position + Vector2(4.0 * k, 4.0 * k), 2.0 * k, Color("7bed9f"))


func fridge(at: Vector2, floor_y: float, sticky: String, k: float) -> void:
	var w := 230.0 * k
	var h := maxf(250.0 * k, floor_y - at.y - 8.0)
	var body := Rect2(at, Vector2(w, h))
	# side panel, so the box has depth
	host.draw_colored_polygon(PackedVector2Array([
		Vector2(body.end.x, body.position.y + 10.0 * k),
		Vector2(body.end.x + 28.0 * k, body.position.y + 28.0 * k),
		Vector2(body.end.x + 28.0 * k, body.end.y - 6.0 * k),
		Vector2(body.end.x, body.end.y - 16.0 * k),
	]), Color("b7e4d4"))
	fill(body, 16.0 * k, Color("e7fff4"))
	fill(Rect2(body.position, Vector2(w, 22.0 * k)), 12.0 * k, Color(1, 1, 1, 0.45))
	host.draw_line(Vector2(body.position.x + 14.0 * k, body.position.y + h * 0.34), Vector2(body.end.x - 16.0 * k, body.position.y + h * 0.34), Color("b7e0d0"), 3)
	capsule(body.position + Vector2(w - 16.0 * k, 46.0 * k), body.position + Vector2(w - 16.0 * k, 92.0 * k), 4.0 * k, Color("d5efe4"))
	capsule(body.position + Vector2(w - 18.0 * k, 48.0 * k), body.position + Vector2(w - 18.0 * k, 90.0 * k), 2.0 * k, Color(1, 1, 1, 0.65))
	fill(Rect2(body.position.x + 18.0 * k, body.end.y - 8.0 * k, 28.0 * k, 8.0 * k), 2, Color("c9b89a"))
	fill(Rect2(body.end.x - 48.0 * k, body.end.y - 8.0 * k, 28.0 * k, 8.0 * k), 2, Color("c9b89a"))
	var photo := Rect2(body.position + Vector2(22.0 * k, 16.0 * k), Vector2(168.0, 112.0) * k)
	pip_photo(photo)
	var flutter := sin(clock() * 3.0) * 0.2
	paper_star(photo.end + Vector2(-10.0 * k, -photo.size.y + 8.0 * k), 16.0 * k, flutter, Color("ffd93d"))
	sticky_note(body.position + Vector2(8.0 * k, photo.size.y + 28.0 * k), sticky, k)


func pip_photo(frame: Rect2) -> void:
	var drop := frame
	drop.position += Vector2(4, 5)
	fill(drop, 6, Color(0, 0, 0, 0.16))
	fill(frame.grow(5), 6, Color.WHITE)
	fill(frame, 3, Color("f6e2c4"))
	host.draw_rect(Rect2(frame.position.x, frame.end.y - frame.size.y * 0.28, frame.size.x, frame.size.y * 0.28), Color("cfe6a8"))
	var c := frame.position + Vector2(frame.size.x * 0.46, frame.size.y * 0.58)
	var sc := minf(frame.size.x, frame.size.y) / 86.0
	host.draw_set_transform(c, 0.0, Vector2(sc, sc))
	pup(true)
	host.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func sticky_note(at: Vector2, text: String, k: float) -> void:
	var note := Vector2(250, 62) * k
	host.draw_set_transform(at + note * 0.5, -0.06, Vector2.ONE)
	fill(Rect2(-note * 0.5 + Vector2(3, 4), note), 5, Color(0, 0, 0, 0.12))
	fill(Rect2(-note * 0.5, note), 5, Color("ffe56b"))
	fill(Rect2(-16.0 * k, -note.y * 0.5 - 4.0 * k, 36.0 * k, 12.0 * k), 2, Color(1, 1, 1, 0.55))
	ink(text, Rect2(-note.x * 0.5 + 8, -18.0 * k, note.x - 16, 36.0 * k), int(15.0 * k))
	host.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func apartment_door(feet: Vector2, k: float) -> void:
	var frame := Rect2(feet.x, feet.y - 168.0 * k, 78.0 * k, 168.0 * k)
	fill(frame.grow(6.0 * k), 6, Color("c4a574"))
	fill(frame, 4, Color("f4e6cf"))
	fill(Rect2(frame.position + Vector2(8, 14) * k, Vector2(62, 36) * k), 3, Color("bfe6fb"))
	host.draw_line(frame.position + Vector2(39, 14) * k, frame.position + Vector2(39, 50) * k, Color("f4e6cf"), 3)
	fill(Rect2(frame.position + Vector2(8, 58) * k, Vector2(62, 96) * k), 3, Color("e7d3b0"))
	host.draw_circle(frame.position + Vector2(58, 96) * k, 4.0 * k, Color("e0b56a"))
	ellipse(frame.position + Vector2(56, 94) * k, 1.4 * k, 1.4 * k, Color(1, 1, 1, 0.8))
	lunch_bag(frame.end + Vector2(12.0 * k, -40.0 * k), k)


func lunch_bag(at: Vector2, k: float) -> void:
	fill(Rect2(at, Vector2(36, 40) * k), 5, Color("e0a030"))
	fill(Rect2(at + Vector2(4, 6) * k, Vector2(28, 28) * k), 4, Color("f2c14e"))
	host.draw_line(at + Vector2(8, 0) * k, at + Vector2(8, -10) * k, Color("8d5a32"), 2)
	host.draw_line(at + Vector2(28, 0) * k, at + Vector2(28, -10) * k, Color("8d5a32"), 2)
	host.draw_line(at + Vector2(8, -10) * k, at + Vector2(28, -10) * k, Color("8d5a32"), 2)


func key_hook(at: Vector2, taken: bool, k: float) -> void:
	host.draw_line(at, at + Vector2(0, 12.0 * k), Color("8a7058"), 3)
	host.draw_line(at + Vector2(-6, 8) * k, at + Vector2(8, 8) * k, Color("8a7058"), 3)
	if taken:
		return
	host.draw_circle(at + Vector2(0, 18.0 * k), 5.0 * k, Color("e0b56a"))
	host.draw_circle(at + Vector2(8, 22) * k, 3.4 * k, Color("e0b56a"))
	host.draw_line(at + Vector2(-2, 16) * k, at + Vector2(10, 24) * k, Color("a87840"), 2)


func rug(feet: Vector2, k: float) -> void:
	host.draw_colored_polygon(PackedVector2Array([
		feet + Vector2(-120, -18) * k,
		feet + Vector2(130, -24) * k,
		feet + Vector2(168, 78) * k,
		feet + Vector2(-160, 70) * k,
	]), Color("e7b7a2"))
	host.draw_colored_polygon(PackedVector2Array([
		feet + Vector2(-100, -6) * k,
		feet + Vector2(110, -10) * k,
		feet + Vector2(142, 62) * k,
		feet + Vector2(-132, 56) * k,
	]), Color("f6e4d4"))
	host.draw_colored_polygon(PackedVector2Array([
		feet + Vector2(-88, 6) * k,
		feet + Vector2(96, 2) * k,
		feet + Vector2(120, 48) * k,
		feet + Vector2(-112, 44) * k,
	]), Color(0.48, 0.85, 0.62, 0.35))


func side_table(at: Vector2, mug_down: bool, k: float) -> void:
	fill(Rect2(at.x, at.y - 28.0 * k, 16.0 * k, 28.0 * k), 2, Color("a87840"))
	fill(Rect2(at.x + 36.0 * k, at.y - 28.0 * k, 16.0 * k, 28.0 * k), 2, Color("a87840"))
	fill(Rect2(at.x - 6.0 * k, at.y - 36.0 * k, 64.0 * k, 12.0 * k), 3, Color("c49a6c"))
	fill(Rect2(at.x - 4.0 * k, at.y - 40.0 * k, 60.0 * k, 6.0 * k), 2, Color("e7c8a0"))
	if mug_down:
		mug(at + Vector2(26.0 * k, -40.0 * k), k)


func mug(at: Vector2, k: float) -> void:
	ellipse(at + Vector2(0, 4.0 * k), 12.0 * k, 4.0 * k, Color(0, 0, 0, 0.12))
	fill(Rect2(at.x - 11.0 * k, at.y - 22.0 * k, 22.0 * k, 22.0 * k), 4, Color("f7f7f7"))
	fill(Rect2(at.x - 11.0 * k, at.y - 22.0 * k, 6.0 * k, 22.0 * k), 3, Color("e6e6e6"))
	ellipse(at + Vector2(0, -20.0 * k), 11.0 * k, 4.0 * k, Color("6fbf84"))
	host.draw_arc(at + Vector2(14.0 * k, -12.0 * k), 6.0 * k, -PI * 0.4, PI * 0.55, 8, Color("d0d0d0"), 2)


func road(s: Vector2, horizon: float, ground_y: float) -> void:
	var vp := Vector2(s.x * 0.58, horizon - 10.0)
	host.draw_colored_polygon(PackedVector2Array([
		vp + Vector2(-26, 8),
		vp + Vector2(34, 8),
		Vector2(s.x * 0.95, s.y),
		Vector2(s.x * 0.18, s.y),
	]), Color("d5cfc3"))
	host.draw_colored_polygon(PackedVector2Array([
		vp + Vector2(-8, 10),
		vp + Vector2(14, 10),
		Vector2(s.x * 0.72, s.y),
		Vector2(s.x * 0.4, s.y),
	]), Color("c8c2b4"))
	for i in 6:
		var t := float(i) / 5.0
		var y := lerpf(horizon + 20.0, ground_y + 40.0, t * t)
		var half := lerpf(6.0, 22.0, t)
		var x := lerpf(vp.x, s.x * 0.55, t)
		fill(Rect2(x - half * 0.35, y, half, 4.0 + t * 4.0), 1, Color(1, 1, 1, 0.85))


func house(at: Vector2, w: float, wall: Color, roof: Color) -> void:
	if w < 8.0:
		return
	var h := w * 0.7
	shadow(at + Vector2(w * 0.55, h * 0.92), w * 0.4, 6)
	host.draw_colored_polygon(PackedVector2Array([
		at + Vector2(w, h * 0.22),
		at + Vector2(w + w * 0.22, h * 0.38),
		at + Vector2(w + w * 0.22, h * 0.92),
		at + Vector2(w, h * 0.78),
	]), wall.darkened(0.16))
	fill(Rect2(at, Vector2(w, h * 0.72)), 3, wall)
	host.draw_colored_polygon(PackedVector2Array([
		at + Vector2(-w * 0.06, h * 0.24),
		at + Vector2(w * 0.5, -h * 0.22),
		at + Vector2(w * 1.08, h * 0.24),
	]), roof)
	host.draw_colored_polygon(PackedVector2Array([
		at + Vector2(w * 0.5, -h * 0.22),
		at + Vector2(w * 1.08, h * 0.24),
		at + Vector2(w * 0.62, h * 0.24),
	]), roof.darkened(0.18))
	fill(Rect2(at + Vector2(w * 0.38, h * 0.4), Vector2(w * 0.22, h * 0.32)), 2, Color("6b4630"))
	pane(Rect2(at + Vector2(w * 0.1, h * 0.32), Vector2(w * 0.2, h * 0.18)))
	pane(Rect2(at + Vector2(w * 0.66, h * 0.32), Vector2(w * 0.2, h * 0.18)))


func pane(rect: Rect2) -> void:
	fill(rect, 2, Color("b7dff3"))
	host.draw_rect(Rect2(rect.position, Vector2(rect.size.x, rect.size.y * 0.35)), Color(1, 1, 1, 0.4))


func tree(at: Vector2, k: float) -> void:
	capsule(at, at + Vector2(0, -28.0 * k), 5.0 * k, Color("6b4630"))
	ellipse(at + Vector2(0, -48.0 * k), 26.0 * k, 22.0 * k, Color("246b38"))
	ellipse(at + Vector2(-10.0 * k, -58.0 * k), 18.0 * k, 16.0 * k, Color("3e9a56"))
	ellipse(at + Vector2(8.0 * k, -40.0 * k), 14.0 * k, 12.0 * k, Color("2f7d46"))


func cloud(at: Vector2, k: float) -> void:
	ellipse(at + Vector2(0, 4.0 * k), 34.0 * k, 14.0 * k, Color("d5e4ee"))
	ellipse(at, 36.0 * k, 16.0 * k, Color.WHITE)
	ellipse(at + Vector2(-18.0 * k, 2.0 * k), 18.0 * k, 12.0 * k, Color.WHITE)
	ellipse(at + Vector2(16.0 * k, -2.0 * k), 20.0 * k, 13.0 * k, Color.WHITE)


func mall(s: Vector2, horizon: float, k: float) -> void:
	var w := minf(s.x * 0.42, 520.0)
	var h := 150.0 * k
	var at := Vector2(s.x * 0.06, horizon - h + 20.0 * k)
	host.draw_colored_polygon(PackedVector2Array([
		Vector2(at.x + w, at.y + 16.0 * k),
		Vector2(at.x + w + 40.0 * k, at.y + 36.0 * k),
		Vector2(at.x + w + 40.0 * k, at.y + h),
		Vector2(at.x + w, at.y + h - 12.0 * k),
	]), Color("c9c3ba"))
	fill(Rect2(at, Vector2(w, h)), 6, Color("f4f0ea"))
	fill(Rect2(at.x + 16.0 * k, at.y + 28.0 * k, w * 0.28, h * 0.62), 4, Color("9fd0e4"))
	fill(Rect2(at.x + w * 0.36, at.y + h * 0.42, w * 0.16, h * 0.58), 3, Color("243044"))
	fill(Rect2(at.x + w * 0.56, at.y + 28.0 * k, w * 0.36, h * 0.5), 4, Color("b7dff3"))
	var sign := Rect2(at.x + 18.0 * k, at.y - 36.0 * k, w * 0.62, 40.0 * k)
	fill(sign, 6, Color("1a1a2e"))
	ink("PETMALL", Rect2(sign.position.x + 8, sign.position.y + 4, sign.size.x - 16, sign.size.y - 6), int(26.0 * k), Color("9a9aa6"))


func shelter(feet: Vector2, bright: bool, k: float) -> void:
	var w := 170.0 * k
	var h := 120.0 * k
	var at := feet - Vector2(w * 0.5, h)
	shadow(feet, w * 0.4, 8.0 * k)
	host.draw_colored_polygon(PackedVector2Array([
		at + Vector2(w, 10),
		at + Vector2(w + 28.0 * k, 24.0 * k),
		at + Vector2(w + 28.0 * k, h),
		at + Vector2(w, h - 8),
	]), Color("e7d3b0"))
	fill(Rect2(at, Vector2(w, h)), 6, Color("fffaf2"))
	host.draw_colored_polygon(PackedVector2Array([
		at + Vector2(-12, 8),
		at + Vector2(w * 0.5, -46.0 * k),
		at + Vector2(w + 14, 8),
	]), Color("e07a5f"))
	fill(Rect2(at.x + w * 0.38, at.y + h * 0.42, w * 0.24, h * 0.58), 3, Color("7bed9f") if bright else Color("c9b89a"))
	var sign := Rect2(at.x + 16.0 * k, at.y + 14.0 * k, w * 0.62, 22.0 * k)
	host.draw_set_transform(sign.get_center(), -0.08, Vector2.ONE)
	fill(Rect2(-sign.size.x * 0.5, -sign.size.y * 0.5, sign.size.x, sign.size.y), 3, Color("fff3bf"))
	host.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# yard
	host.draw_line(feet + Vector2(-w * 0.2, 8), feet + Vector2(w * 0.7, 8), Color("8d6b4a"), 3)


func foundation(box: Rect2, sign_name: String, _k: float) -> void:
	shadow(box.position + Vector2(box.size.x * 0.5, box.size.y + 8), box.size.x * 0.4, 10)
	host.draw_colored_polygon(PackedVector2Array([
		Vector2(box.end.x, box.position.y + 18),
		Vector2(box.end.x + 48, box.position.y + 40),
		Vector2(box.end.x + 48, box.end.y),
		Vector2(box.end.x, box.end.y - 10),
	]), Color("e7dcc8"))
	fill(box, 6, Color("fffaf2"))
	host.draw_colored_polygon(PackedVector2Array([
		box.position + Vector2(-18, 10),
		box.position + Vector2(box.size.x * 0.5, -64),
		box.position + Vector2(box.size.x + 18, 10),
	]), Color("e07a5f"))
	var door := Rect2(box.position + Vector2(36, box.size.y * 0.38), Vector2(54, box.size.y * 0.62))
	fill(door, 3, Color(0.16, 0.11, 0.08))
	host.draw_set_transform(door.position, -0.5, Vector2.ONE)
	fill(Rect2(-50, 0, 50, door.size.y), 4, Color("f3e6cf"))
	host.draw_circle(Vector2(-12, door.size.y * 0.55), 3, Color("e0b56a"))
	paper_star(Vector2(-24, 18), 12, 0.2, Color("ffd93d"))
	host.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var plaque := Rect2(box.position + Vector2(box.size.x * 0.42, 28), Vector2(minf(180, box.size.x * 0.48), 40))
	fill(plaque, 6, Color("1a1a2e"))
	ink(sign_name, Rect2(plaque.position.x + 6, plaque.position.y + 4, plaque.size.x - 12, plaque.size.y - 8), 18, Color("f7f4ea"))
	# a lit window so the sign is not the only life
	pane(Rect2(box.position + Vector2(box.size.x * 0.62, box.size.y * 0.42), Vector2(46, 36)))


func rescue_van(at: Vector2, sc: float, flutter: bool, visor_star: bool, show_driver: bool) -> void:
	var mint := Color("7bed9f")
	host.draw_set_transform(at, 0.0, Vector2(sc, sc))
	ellipse(Vector2(6, 8), 128, 16, Color(0, 0, 0, 0.2))
	var body := Rect2(-158, -156, 316, 118)
	var pts := round_pts(body, 16)
	host.draw_colored_polygon(pts, mint)
	var top := Rect2(body.position, Vector2(body.size.x, 32))
	host.draw_colored_polygon(round_pts(top, 14), Color(1, 1, 1, 0.28))
	var bot := Rect2(body.position.x, body.end.y - 28, body.size.x, 28)
	host.draw_colored_polygon(round_pts(bot, 10), Color(0, 0, 0, 0.16))
	var cabin := Rect2(78, -156, 80, 118)
	host.draw_colored_polygon(round_pts(cabin, 14), Color(0, 0, 0, 0.14))
	var window := Rect2(92, -146, 54, 40)
	fill(window.grow(2.2), 5, Color(0.05, 0.08, 0.1))
	fill(window, 4, Color("c5e6f6"))
	host.draw_rect(Rect2(window.position + Vector2(3, 3), Vector2(window.size.x - 6, 12)), Color(1, 1, 1, 0.38))
	# side glass
	var side := Rect2(-20, -140, 70, 32)
	fill(side, 4, Color("b7dff3"))
	host.draw_rect(Rect2(side.position + Vector2(3, 3), Vector2(24, 8)), Color(1, 1, 1, 0.35))
	# rear opening: jamb, back wall, floor, swung leaves
	var mouth := Rect2(-150, -142, 30, 92)
	fill(mouth, 6, Color(0.17, 0.12, 0.09, 1))
	var back := Rect2(-138, -134, 16, 76)
	fill(back, 3, Color(0.05, 0.035, 0.028, 1))
	fill(Rect2(back.position.x, back.end.y - 16, back.size.x, 14), 2, Color(0.14, 0.1, 0.07, 1))
	fill(Rect2(-136, -78, 12, 8), 2, Color("5dade2"))
	door_leaf(Vector2(-148, -140), PI * 0.5 + 1.7, 42, 11, mint)
	door_leaf(Vector2(-148, -52), -(PI * 0.5 + 1.55), 40, 11, mint)
	if visor_star:
		var spin := sin(clock() * (8.0 if flutter else 2.0))
		paper_star(Vector2(104, -140), 8, spin * 0.4, Color("ffd93d"))
	if show_driver:
		bust(Vector2(116, -128))
	var spin_w := clock() * (7.0 if flutter else 0.6)
	wheel(Vector2(-78, -22), spin_w)
	wheel(Vector2(96, -22), spin_w)
	ellipse(Vector2(150, -78), 7, 5, Color("fff6c8"))
	host.draw_rect(Rect2(-130, -86, 200, 8), Color(1, 1, 1, 0.55))
	paw(Vector2(-48, -70), Color.WHITE)
	if not pts.is_empty():
		var closed := pts.duplicate()
		closed.append(pts[0])
		host.draw_polyline(closed, Color(0, 0, 0, 0.28), 4.0, true)
		host.draw_polyline(closed, Color(1, 1, 1, 0.88), 2.2, true)
	host.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func door_leaf(hinge: Vector2, angle: float, length: float, thick: float, paint: Color) -> void:
	var edge := paint.darkened(0.28)
	var face := paint.lerp(Color.WHITE, 0.25)
	host.draw_colored_polygon(panel(hinge, angle, length, thick), edge)
	var n := Vector2(-sin(angle), cos(angle))
	host.draw_colored_polygon(panel(hinge + n * thick * 0.18, angle, length * 0.86, thick * 0.48), face)
	host.draw_circle(hinge, thick * 0.24, edge)


func panel(hinge: Vector2, angle: float, length: float, thick: float) -> PackedVector2Array:
	var local := round_pts(Rect2(0, -thick * 0.5, length, thick), minf(thick * 0.4, 6.0))
	var c := cos(angle)
	var s := sin(angle)
	var pts := PackedVector2Array()
	for p in local:
		pts.append(hinge + Vector2(p.x * c - p.y * s, p.x * s + p.y * c))
	return pts


func wheel(at: Vector2, spin: float) -> void:
	host.draw_circle(at, 18, Color("2b2b2b"))
	host.draw_arc(at, 14, PI * 1.05, PI * 1.9, 8, Color(1, 1, 1, 0.4), 2)
	for i in 4:
		var a := spin + float(i) * TAU / 4.0
		host.draw_line(at, at + Vector2(cos(a), sin(a)) * 12.0, Color("b0b0b0"), 2.4)
	host.draw_circle(at, 7, Color("5c5c5c"))
	host.draw_circle(at + Vector2(-2, -2), 3, Color("d8d8d8"))


func mini_van(at: Vector2, w: float) -> void:
	var body := Rect2(at, Vector2(w, w * 0.48))
	fill(body, 3, Color("7bed9f"))
	fill(Rect2(at, Vector2(w, w * 0.16)), 2, Color(1, 1, 1, 0.35))
	fill(Rect2(at + Vector2(w * 0.62, w * 0.08), Vector2(w * 0.28, w * 0.2)), 2, Color("bfe6fb"))
	host.draw_circle(at + Vector2(w * 0.28, w * 0.5), w * 0.1, Color("2b2b2b"))
	host.draw_circle(at + Vector2(w * 0.72, w * 0.5), w * 0.1, Color("2b2b2b"))


func paw(at: Vector2, color: Color) -> void:
	host.draw_circle(at, 5, color)
	host.draw_circle(at + Vector2(-6, -5), 2.4, color)
	host.draw_circle(at + Vector2(0, -7), 2.4, color)
	host.draw_circle(at + Vector2(6, -5), 2.4, color)


func bust(at: Vector2) -> void:
	var skin := Color("f1c7a3")
	var hair := Color("4a3020")
	ellipse(at + Vector2(0, 10), 14, 10, Color("2b6eab"))
	ellipse(at + Vector2(-2, 8), 8, 6, Color("7eb6ea"))
	ellipse(at + Vector2(1, 1), 11, 12, skin.darkened(0.08))
	ellipse(at, 10, 11, skin)
	ellipse(at + Vector2(-3, -4), 5, 4, skin.lerp(Color.WHITE, 0.35))
	host.draw_colored_polygon(PackedVector2Array([
		at + Vector2(-10, -2), at + Vector2(-12, -12), at + Vector2(-2, -8),
		at + Vector2(2, -14), at + Vector2(10, -8), at + Vector2(9, 0),
	]), hair)
	host.draw_circle(at + Vector2(3, -1), 1.5, Color("1c1814"))
	host.draw_circle(at + Vector2(2.5, -1.6), 0.5, Color.WHITE)
	host.draw_arc(at + Vector2(2, 4), 3.2, 0.2, PI - 0.2, 6, Color("c45c4a"), 1.2)


func animal(kind: String) -> void:
	if kind == "cat":
		kitten()
	elif kind == "rabbit":
		bunny()
	elif kind == "pony":
		pony()
	elif kind == "bird":
		bird()
	else:
		pup(false)


func pup(tongue: bool) -> void:
	var fur := Color("e0b56a")
	var shade := Color("c4894e")
	var dark := Color("8d5a32")
	var lit := Color("f3d7a4")
	var ink := Color("1c1814")
	ellipse(Vector2(2, 24), 30, 7, Color(0, 0, 0, 0.16))
	var wag := sin(clock() * 6.0) * 6.0
	host.draw_colored_polygon(PackedVector2Array([
		Vector2(-22, 4), Vector2(-38, -6 + wag), Vector2(-32, -14 + wag * 0.4), Vector2(-16, -2),
	]), shade)
	ellipse(Vector2(-16, 8), 16, 12, dark)
	ellipse(Vector2(-14, 6), 14, 10, fur)
	ellipse(Vector2(2, 2), 24, 15, shade)
	ellipse(Vector2(1, 0), 22, 13, fur)
	ellipse(Vector2(6, 5), 12, 7, lit)
	host.draw_colored_polygon(PackedVector2Array([Vector2(-6, -8), Vector2(-2, -18), Vector2(2, -7)]), lit)
	host.draw_colored_polygon(PackedVector2Array([Vector2(0, -9), Vector2(6, -17), Vector2(8, -6)]), fur)
	ellipse(Vector2(-18, 16), 7, 4, dark)
	capsule(Vector2(8, 8), Vector2(6, 20), 3.6, fur)
	capsule(Vector2(16, 8), Vector2(18, 20), 3.6, shade)
	ellipse(Vector2(6, 20), 5, 3, dark)
	ellipse(Vector2(18, 20), 5, 3, dark)
	ellipse(Vector2(14, 2), 9, 8, lit)
	ellipse(Vector2(24, -8), 15, 14, shade)
	ellipse(Vector2(23, -10), 14, 13, fur)
	# Floppy ear on the cheek. Smaller than the skull (rx 14, ry 13) and above
	# the chest, so it does not sit on the shoulder as a ring.
	ellipse(Vector2(10, -13), 4.4, 7.4, dark)
	ellipse(Vector2(10.4, -12.2), 2.0, 4.0, Color("e7a0a8"))
	# the other ear stays up
	host.draw_colored_polygon(PackedVector2Array([
		Vector2(18, -20), Vector2(14, -32), Vector2(24, -18),
	]), shade)
	ellipse(Vector2(26, -18), 6, 3, lit)
	ellipse(Vector2(28, -10), 3.4, 3.8, Color.WHITE)
	host.draw_circle(Vector2(29.2, -9.4), 1.9, ink)
	host.draw_circle(Vector2(28.4, -10.2), 0.7, Color.WHITE)
	ellipse(Vector2(34, -4), 8, 5.5, lit)
	ellipse(Vector2(40, -4), 3.3, 2.5, ink)
	host.draw_circle(Vector2(39, -5), 0.8, Color(1, 1, 1, 0.75))
	if tongue:
		fill(Rect2(36, -1, 8, 7), 3, Color("e07a8a"))
		host.draw_line(Vector2(39.5, 0), Vector2(39.5, 5), Color("c45c6a"), 1.0)
	host.draw_arc(Vector2(34, -5), 5.0, 0.25, 1.3, 6, dark, 1.2)


func kitten() -> void:
	var fur := Color("d0894a")
	var shade := Color("a86830")
	ellipse(Vector2(0, 16), 16, 4, Color(0, 0, 0, 0.15))
	var tail := sin(clock() * 4.0) * 4.0
	host.draw_line(Vector2(-12, 0), Vector2(-22, -8 + tail), shade, 3)
	host.draw_line(Vector2(-22, -8 + tail), Vector2(-16, -16 + tail), shade, 2.4)
	capsule(Vector2(-4, 4), Vector2(-6, 14), 2.2, shade)
	capsule(Vector2(6, 4), Vector2(8, 14), 2.2, shade)
	ellipse(Vector2(0, 2), 16, 10, shade)
	ellipse(Vector2(0, 0), 15, 9, fur)
	ellipse(Vector2(2, 3), 8, 4, fur.lerp(Color.WHITE, 0.3))
	ellipse(Vector2(12, -4), 8, 7, fur)
	host.draw_colored_polygon(PackedVector2Array([Vector2(8, -8), Vector2(7, -18), Vector2(12, -8)]), fur)
	host.draw_colored_polygon(PackedVector2Array([Vector2(12, -8), Vector2(16, -18), Vector2(16, -6)]), fur)
	host.draw_circle(Vector2(14, -5), 1.3, Color("1c1814"))
	host.draw_circle(Vector2(13.6, -5.4), 0.45, Color.WHITE)
	ellipse(Vector2(18, -2), 3, 2, Color("f2c2b0"))
	host.draw_circle(Vector2(20, -2), 1.1, Color("3a2a22"))


func bunny() -> void:
	var fur := Color("f3d7b8")
	var inner := Color("f4b8c4")
	ellipse(Vector2(0, 14), 14, 4, Color(0, 0, 0, 0.14))
	ellipse(Vector2(-4, 10), 8, 4, Color("e7c4a4"))
	ellipse(Vector2(6, 10), 7, 3.5, Color("e7c4a4"))
	ellipse(Vector2(0, 2), 12, 9, fur)
	ellipse(Vector2(8, -4), 7, 6, fur)
	host.draw_colored_polygon(PackedVector2Array([Vector2(5, -8), Vector2(2, -26), Vector2(9, -8)]), fur)
	host.draw_colored_polygon(PackedVector2Array([Vector2(6, -10), Vector2(4, -22), Vector2(8, -9)]), inner)
	host.draw_colored_polygon(PackedVector2Array([Vector2(9, -8), Vector2(12, -26), Vector2(14, -7)]), fur)
	host.draw_circle(Vector2(10, -5), 1.2, Color("3a2a22"))
	host.draw_circle(Vector2(9.6, -5.4), 0.4, Color.WHITE)
	host.draw_circle(Vector2(13, -2), 1.3, Color("e07a8a"))


func pony() -> void:
	var coat := Color("c4845a")
	var dark := Color("8d5a3c")
	var mane := Color("f3e2c2")
	ellipse(Vector2(4, 16), 20, 5, Color(0, 0, 0, 0.15))
	capsule(Vector2(-8, 4), Vector2(-8, 16), 2.4, dark)
	capsule(Vector2(-1, 4), Vector2(-1, 16), 2.4, dark)
	capsule(Vector2(8, 4), Vector2(8, 16), 2.4, dark)
	capsule(Vector2(14, 4), Vector2(14, 16), 2.4, dark)
	ellipse(Vector2(2, 0), 20, 11, dark)
	ellipse(Vector2(1, -2), 18, 9, coat)
	host.draw_colored_polygon(PackedVector2Array([
		Vector2(10, -4), Vector2(18, -22), Vector2(26, -16), Vector2(16, 2),
	]), coat)
	ellipse(Vector2(26, -22), 8, 6, coat)
	ellipse(Vector2(32, -20), 5, 3.4, coat.lerp(Color.WHITE, 0.25))
	host.draw_circle(Vector2(36, -20), 1.7, Color("3a2a22"))
	host.draw_colored_polygon(PackedVector2Array([
		Vector2(16, -24), Vector2(12, -8), Vector2(18, -6), Vector2(22, -22),
	]), mane)
	host.draw_colored_polygon(PackedVector2Array([
		Vector2(22, -28), Vector2(24, -36), Vector2(27, -26),
	]), coat)
	host.draw_circle(Vector2(28, -24), 1.3, Color("1c1814"))
	host.draw_circle(Vector2(27.5, -24.5), 0.45, Color.WHITE)
	host.draw_line(Vector2(-16, -2), Vector2(-26, 10), mane, 3.5)


func bird() -> void:
	var body := Color("7ec8e3")
	var wing := Color("3d86a8")
	ellipse(Vector2(0, 12), 12, 3, Color(0, 0, 0, 0.14))
	var flap := sin(clock() * 8.0) * 0.6
	host.draw_colored_polygon(PackedVector2Array([
		Vector2(-2, -2), Vector2(-16, -8 + flap * 6.0), Vector2(-14, 2), Vector2(-2, 2),
	]), wing)
	ellipse(Vector2(2, 0), 12, 8, body)
	ellipse(Vector2(4, 2), 6, 4, Color("e7f6fb"))
	ellipse(Vector2(12, -4), 6, 5, body)
	host.draw_colored_polygon(PackedVector2Array([
		Vector2(16, -4), Vector2(24, -2), Vector2(16, -1),
	]), Color("e0a040"))
	host.draw_circle(Vector2(14, -6), 1.3, Color("1c2430"))
	host.draw_circle(Vector2(13.6, -6.4), 0.4, Color.WHITE)
	host.draw_line(Vector2(2, 6), Vector2(1, 12), Color("c47a3a"), 1.6)
	host.draw_line(Vector2(6, 6), Vector2(7, 12), Color("c47a3a"), 1.6)


func nell(at: Vector2, point: bool, k: float) -> void:
	host.draw_set_transform(at, 0.0, Vector2(k * 1.35, k * 1.35))
	var body := Color("7ec8e3")
	ellipse(Vector2(0, 8), 16, 5, Color(0, 0, 0, 0.16))
	capsule(Vector2(-6, 4), Vector2(-8, 16), 2.4, Color("e0b56a"))
	capsule(Vector2(6, 4), Vector2(8, 16), 2.4, Color("e0b56a"))
	ellipse(Vector2(0, -2), 16, 13, Color("4a90b0"))
	ellipse(Vector2(0, -6), 15, 12, body)
	ellipse(Vector2(1, 0), 8, 6, Color("e7f6fb"))
	# mint vest
	host.draw_colored_polygon(PackedVector2Array([
		Vector2(-12, -8), Vector2(12, -8), Vector2(10, 8), Vector2(-10, 8),
	]), Color("7bed9f"))
	host.draw_colored_polygon(PackedVector2Array([
		Vector2(-6, -8), Vector2(0, 2), Vector2(6, -8),
	]), body)
	host.draw_circle(Vector2(-4, -1), 1.2, Color("145232"))
	host.draw_circle(Vector2(4, 1), 1.2, Color("145232"))
	ellipse(Vector2(2, -24), 11, 10, body)
	host.draw_colored_polygon(PackedVector2Array([
		Vector2(8, -24), Vector2(20, -21), Vector2(8, -18),
	]), Color("e0a040"))
	host.draw_circle(Vector2(5, -26), 1.6, Color("1c2430"))
	host.draw_circle(Vector2(4.5, -26.6), 0.5, Color.WHITE)
	if point:
		host.draw_colored_polygon(PackedVector2Array([
			Vector2(6, -10), Vector2(28, -28), Vector2(24, -18), Vector2(8, -4),
		]), Color("b7e4f4"))
	else:
		host.draw_colored_polygon(PackedVector2Array([
			Vector2(-8, -8), Vector2(-22, -2), Vector2(-8, 2),
		]), Color("b7e4f4"))
	host.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func balloon(at: Vector2, color: Color, r: float) -> void:
	ellipse(at + Vector2(2, 3), r, r * 1.15, color.darkened(0.15))
	ellipse(at, r, r * 1.15, color)
	ellipse(at + Vector2(-r * 0.3, -r * 0.35), r * 0.28, r * 0.2, Color(1, 1, 1, 0.45))
	host.draw_line(at + Vector2(0, r), at + Vector2(0, r + 28), Color("1a1a2e"), 1.4)


func paper_star(at: Vector2, radius: float, rot: float, color: Color) -> void:
	host.draw_colored_polygon(star_pts(at, radius, radius * 0.42, rot), color.darkened(0.12))
	host.draw_colored_polygon(star_pts(at + Vector2(-1, -1), radius * 0.85, radius * 0.34, rot), color)


func star_pts(center: Vector2, outer: float, inner: float, rot: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 10:
		var reach := outer if i % 2 == 0 else inner
		var ang := rot - PI * 0.5 + float(i) * TAU / 10.0
		pts.append(center + Vector2(cos(ang), sin(ang)) * reach)
	return pts


func shadow(at: Vector2, rx: float, ry: float) -> void:
	ellipse(at, rx, ry, Color(0, 0, 0, 0.16))


func gradient(rect: Rect2, top: Color, bottom: Color, steps: int) -> void:
	if rect.size.y < 1.0 or steps < 1:
		return
	var h := rect.size.y / float(steps)
	for i in steps:
		var t := float(i) / float(maxi(steps - 1, 1))
		host.draw_rect(Rect2(rect.position.x, rect.position.y + h * float(i), rect.size.x, h + 1.2), top.lerp(bottom, t))


func ellipse(center: Vector2, rx: float, ry: float, color: Color, rot: float = 0.0) -> void:
	if rx < 0.4 or ry < 0.4 or color.a <= 0.001:
		return
	var pts := PackedVector2Array()
	var segs := 16
	for i in segs:
		var ang := TAU * float(i) / float(segs)
		var p := Vector2(cos(ang) * rx, sin(ang) * ry)
		if absf(rot) > 0.0001:
			p = p.rotated(rot)
		pts.append(center + p)
	host.draw_colored_polygon(pts, color)


func ellipse_ring(center: Vector2, rx: float, ry: float, color: Color, width: float) -> void:
	var pts := PackedVector2Array()
	for i in 28:
		var ang := TAU * float(i) / 28.0
		pts.append(center + Vector2(cos(ang) * rx, sin(ang) * ry))
	pts.append(pts[0])
	host.draw_polyline(pts, color, width, true)


func capsule(a: Vector2, b: Vector2, radius: float, color: Color) -> void:
	var dir := b - a
	var side := Vector2.UP * radius
	if dir.length() > 0.01:
		side = dir.orthogonal().normalized() * radius
	host.draw_colored_polygon(PackedVector2Array([a + side, b + side, b - side, a - side]), color)
	host.draw_circle(a, radius, color)
	host.draw_circle(b, radius, color)


func fill(rect: Rect2, radius: float, color: Color) -> void:
	var pts := round_pts(rect, radius)
	if pts.size() >= 3:
		host.draw_colored_polygon(pts, color)


func round_pts(rect: Rect2, radius: float) -> PackedVector2Array:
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


func ink(text: String, rect: Rect2, font_size: int, color: Color = Color("1a1a2e")) -> void:
	var font := UiStyle.bold()
	var shown := text
	var sz := maxi(font_size, 8)
	var width := font.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
	while width > rect.size.x and sz > 10:
		sz -= 1
		width = font.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
	var at := Vector2(rect.position.x + (rect.size.x - width) * 0.5, rect.position.y + rect.size.y * 0.72)
	host.draw_string(font, at, shown, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, color)

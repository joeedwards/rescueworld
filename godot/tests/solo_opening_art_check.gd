extends SceneTree
## The opening no longer draws a rectangle labeled VAN or a two-shape person.
## Skip, the 32-second handoff, and the three level names stay.
## Run: godot --headless --path godot --script res://tests/solo_opening_art_check.gd

func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var failed := false
	var src := FileAccess.get_file_as_string("res://story/story_playback.gd")
	if src.is_empty():
		push_error("could not read story_playback.gd")
		quit(1)
		return
	if src.find("\"VAN\"") != -1 or src.find("_ink(\"VAN\"") != -1:
		push_error("opening still draws a rectangle labeled VAN")
		failed = true
	var kitchen := _fn(src, "_kitchen")
	if kitchen.find("_paint_you") == -1:
		push_error("kitchen does not draw the person")
		failed = true
	if kitchen.find("draw_circle") != -1 and kitchen.find("draw_rect") != -1 and kitchen.find("_paint_you") == -1:
		push_error("kitchen person is still a circle on a rectangle")
		failed = true
	var person_at := src.find("func _paint_you")
	var person_end := src.find("func _capsule")
	var person := src.substr(person_at, person_end - person_at)
	if person.find("_capsule") == -1 or person.find("hair") == -1 or person.find("2c3a5e") == -1:
		push_error("person is still a two-shape figure")
		failed = true
	if person.find("shoulder_l") == -1 or person.find("hip_l") == -1 or person.find("elbow_l") == -1:
		push_error("person is not built from connected joints")
		failed = true
	if src.find("Someday: our own foundation.") == -1:
		push_error("sticky note line is missing")
		failed = true
	if src.find("elapsed >= 32.0") == -1:
		push_error("intro no longer ends at 32 seconds")
		failed = true
	if src.find("skip_button.text = \"Skip\"") == -1:
		push_error("Skip button was removed")
		failed = true
	var levels := FileAccess.get_file_as_string("res://story/solo_chapter_flow.gd")
	for name in ["Saturday on the Parkway", "The One-Day Outlet", "Ribbon Day"]:
		if levels.find(name) == -1:
			push_error("level name missing: %s" % name)
			failed = true
	var play = load("res://story/story_playback.gd").new()
	root.add_child(play)
	play.play_intro()
	play.elapsed = 8.0
	play._process(0.0)
	if play.title_label.text != "The choice":
		push_error("choice title is %s" % play.title_label.text)
		failed = true
	if play.skip_button == null or play.skip_button.text != "Skip":
		push_error("Skip is not on the opening")
		failed = true
	play._layout_chrome()
	var skip_rect: Rect2 = play.skip_button.get_global_rect()
	var view: Rect2 = play.get_viewport().get_visible_rect()
	var host: Rect2 = play.get_global_rect()
	print("SKIP_RECT %s view %s host %s" % [skip_rect, view, host])
	if play.skip_button.text != "Skip":
		push_error("Skip text is %s" % play.skip_button.text)
		failed = true
	if skip_rect.size.y < 44.0:
		push_error("Skip is shorter than 44px")
		failed = true
	if not view.encloses(skip_rect) and not host.encloses(skip_rect):
		push_error("Skip rect is outside the viewport")
		failed = true
	if skip_rect.position.x < view.position.x - 1.0 or skip_rect.end.x > view.end.x + 1.0:
		push_error("Skip is off the side of the viewport")
		failed = true
	if skip_rect.position.y < view.position.y - 1.0 or skip_rect.end.y > view.end.y + 1.0:
		push_error("Skip is off the top or bottom of the viewport")
		failed = true
	if not _walk_labels(play):
		failed = true
	if person.find("_eye") == -1 or person.find("_shoe") == -1 or person.find("shirt") == -1:
		push_error("opening figure is still a two-primitive person")
		failed = true
	if not _joints_connect(play):
		failed = true
	if not _dialogue_inside():
		failed = true
	var font: Font = play.title_label.get_theme_font("font")
	var title_w: float = font.get_string_size("The choice", HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x
	if title_w > 1000.0:
		push_error("choice title is unreasonably wide")
		failed = true
	print("OPENING_TITLE %s width=%.0f" % [play.title_label.text, title_w])
	if failed:
		push_error("SOLO_OPENING_ART_FAIL")
		quit(1)
		return
	print("SOLO_OPENING_ART_OK")
	quit(0)


func _joints_connect(play) -> bool:
	var ok := true
	var names := [
		"crown", "head", "chin", "neck",
		"shoulder_l", "shoulder_r", "elbow_l", "elbow_r", "wrist_l", "wrist_r", "hand_l", "hand_r",
		"chest", "waist", "hips", "hip_l", "hip_r",
		"knee_l", "knee_r", "ankle_l", "ankle_r", "foot_l", "foot_r",
	]
	for pose in ["mug", "keys", "climb", "lean", "wave"]:
		var j: Dictionary = play._you_joints(pose)
		for name in names:
			if not j.has(name):
				push_error("%s skeleton is missing %s" % [pose, name])
				ok = false
		if not ok:
			return false
		var upper_l: float = (j.shoulder_l as Vector2).distance_to(j.elbow_l)
		var upper_r: float = (j.shoulder_r as Vector2).distance_to(j.elbow_r)
		var fore_l: float = (j.elbow_l as Vector2).distance_to(j.wrist_l)
		var fore_r: float = (j.elbow_r as Vector2).distance_to(j.wrist_r)
		var thigh_l: float = (j.hip_l as Vector2).distance_to(j.knee_l)
		var thigh_r: float = (j.hip_r as Vector2).distance_to(j.knee_r)
		var shin_l: float = (j.knee_l as Vector2).distance_to(j.ankle_l)
		var shin_r: float = (j.knee_r as Vector2).distance_to(j.ankle_r)
		if absf(upper_l - upper_r) > 0.05 or absf(fore_l - fore_r) > 0.05:
			push_error("%s arms differ: upper %.2f/%.2f fore %.2f/%.2f" % [pose, upper_l, upper_r, fore_l, fore_r])
			ok = false
		if absf(thigh_l - thigh_r) > 0.05 or absf(shin_l - shin_r) > 0.05:
			push_error("%s legs differ: thigh %.2f/%.2f shin %.2f/%.2f" % [pose, thigh_l, thigh_r, shin_l, shin_r])
			ok = false
		var hand_l: float = (j.wrist_l as Vector2).distance_to(j.hand_l)
		var hand_r: float = (j.wrist_r as Vector2).distance_to(j.hand_r)
		if hand_l < 4.0 or hand_l > 14.0 or absf(hand_l - hand_r) > 0.05:
			push_error("%s hands are not seated on the wrists" % pose)
			ok = false
		var standing: float = 0.0 - (j.crown as Vector2).y
		var head_h: float = (j.chin as Vector2).y - (j.crown as Vector2).y
		if absf(head_h / standing - 1.0 / 7.0) > 0.02:
			push_error("%s head is %.3f of height, want about 1/7" % [pose, head_h / standing])
			ok = false
		if pose == "keys":
			var foot_l: float = (j.foot_l as Vector2).y
			var foot_r: float = (j.foot_r as Vector2).y
			if absf(foot_l) > 0.2 or absf(foot_r) > 0.2:
				push_error("standing feet are off the ground %.2f %.2f" % [foot_l, foot_r])
				ok = false
			print("JOINTS upper=%.1f fore=%.1f thigh=%.1f shin=%.1f head=%.1f/%.1f" % [upper_l, fore_l, thigh_l, shin_l, head_h, standing])
	return ok


func _dialogue_inside() -> bool:
	var ok := true
	for view_size in [Vector2i(954, 1024), Vector2i(420, 800), Vector2i(1280, 720)]:
		var sub := SubViewport.new()
		sub.size = view_size
		sub.render_target_update_mode = SubViewport.UPDATE_DISABLED
		root.add_child(sub)
		var play = load("res://story/story_playback.gd").new()
		sub.add_child(play)
		play.play_intro()
		for elapsed in [8.0, 16.0]:
			play.elapsed = elapsed
			play._process(0.0)
			var view: Rect2 = play.get_viewport().get_visible_rect()
			var speaker := ""
			var line: Label = null
			for child in play.line_box.get_children():
				if not (child is Label):
					continue
				var label := child as Label
				var full := str(label.get_meta("line_full", label.text))
				if full == "You":
					speaker = full
					continue
				line = label
			if speaker != "You":
				push_error("speaker label is missing at %s" % view_size)
				ok = false
				continue
			if line == null:
				push_error("dialogue label is missing at %s" % view_size)
				ok = false
				continue
			var rect: Rect2 = line.get_global_rect()
			print("DIALOGUE %s left=%.1f view=%s text=%s" % [view_size, rect.position.x, view, line.text.replace("\n", " | ")])
			if rect.position.x < view.position.x - 0.5:
				push_error("dialogue left edge %.1f is outside the viewport %s" % [rect.position.x, view])
				ok = false
			if rect.end.x > view.end.x + 0.5:
				push_error("dialogue right edge %.1f is outside the viewport %s" % [rect.end.x, view])
				ok = false
			var font: Font = line.get_theme_font("font")
			var sz: int = line.get_theme_font_size("font_size")
			for row in line.text.split("\n"):
				var row_w: float = font.get_string_size(row, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
				if row_w > rect.size.x + 1.0:
					push_error("dialogue row is wider than its label (%.1f > %.1f) '%s'" % [row_w, rect.size.x, row])
					ok = false
		sub.queue_free()
	return ok


func _walk_labels(node: Node) -> bool:
	var ok := true
	if node is Label or node is Button:
		var text := ""
		if node is Label:
			text = (node as Label).text
		else:
			text = (node as Button).text
		if text == "VAN":
			push_error("opening has a label whose text is VAN")
			ok = false
	for child in node.get_children():
		if not _walk_labels(child):
			ok = false
	return ok


func _fn(src: String, name: String) -> String:
	var start := src.find("func %s" % name)
	if start < 0:
		return ""
	var next := src.find("\nfunc ", start + 8)
	if next < 0:
		return src.substr(start)
	return src.substr(start, next - start)


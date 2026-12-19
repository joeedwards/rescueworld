extends SceneTree
## Headless check: stray types are animal ids, motion is not snapshot-snapped,
## and exit-to-lobby plus the audio mute methods exist.

func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var failed := false
	var view: Node = load("res://client/world_view.gd").new()
	var animals := ["cat", "dog", "bird", "rabbit", "special"]
	for i in animals.size():
		var got: String = view.stray_visual_id(i)
		print("STRAY_VISUAL %d %s" % [i, got])
		if got != animals[i]:
			push_error("stray %d rendered as %s" % [i, got])
			failed = true
	var src := FileAccess.get_file_as_string("res://client/world_view.gd")
	var start := src.find("func _draw_stray")
	var end := src.find("\nfunc ", start + 10)
	var body := src.substr(start, end - start)
	if body.find("stray_visual_id") == -1 or body.find("draw_circle") != -1:
		push_error("stray draw is not an animal sprite")
		failed = true
	var samples: Array = [Vector3(1000, 0, 0), Vector3(1040, 40, 0)]
	var mid: Vector2 = view.body_position_at(samples, 1120)
	print("INTERP_MID %.2f" % mid.x)
	if absf(mid.x - 20.0) > 0.01:
		push_error("interpolation snapped instead of blending, x=%s" % mid.x)
		failed = true
	var van := {"van_speed": false, "speed_boost_until": 0}
	var a: Vector2 = view.predict_local_step(Vector2(100, 100), GameConstants.INPUT_RIGHT, 1.0 / 60.0, van, "summer", 0)
	var b: Vector2 = view.predict_local_step(a, GameConstants.INPUT_RIGHT, 1.0 / 60.0, van, "summer", 0)
	print("PREDICT_STEP %.3f %.3f" % [a.x, b.x])
	if not (b.x > a.x and a.x > 100.0):
		push_error("local van did not move between frames")
		failed = true
	root.add_child(view)
	var loaded := 0
	for tex in view._stray_tex:
		if tex != null:
			loaded += 1
	print("STRAY_TEX_LOADED %d" % loaded)
	if loaded != 5:
		push_error("stray sprites did not load (%d)" % loaded)
		failed = true
	view.queue_free()

	var session: Node = load("res://match_session.gd").new()
	if not session.has_method("exit_to_lobby"):
		push_error("exit_to_lobby missing")
		failed = true
	else:
		print("EXIT_TO_LOBBY yes")
	var session_src := FileAccess.get_file_as_string("res://match_session.gd")
	var exit_at := session_src.find("func exit_to_lobby")
	var exit_end := session_src.find("\nfunc ", exit_at + 10)
	var exit_body := session_src.substr(exit_at, exit_end - exit_at)
	if exit_body.find("get_tree().quit") != -1 or exit_body.find("pm2") != -1:
		push_error("exit_to_lobby stops the server")
		failed = true
	session.free()

	var audio: Node = load("res://audio/audio_manager.gd").new()
	root.add_child(audio)
	if not audio.has_method("set_music_muted") or not audio.has_method("set_sfx_muted"):
		push_error("mute methods missing")
		failed = true
	audio.set_music_muted(true)
	audio.set_sfx_muted(true)
	if not audio.is_music_muted() or not audio.is_sfx_muted():
		push_error("mute methods did not stick")
		failed = true
	else:
		print("MUTE yes")
	var hud: Node = load("res://client/gameplay_hud.gd").new()
	root.add_child(hud)
	if not hud.has_method("apply_music_mute") or not hud.has_method("apply_sfx_mute") or not hud.has_signal("exit_to_lobby"):
		push_error("hud mute or exit signal missing")
		failed = true
	audio.set_music_muted(false)
	audio.set_sfx_muted(false)
	hud.bind_audio(audio)
	hud.apply_music_mute(true)
	hud.apply_sfx_mute(true)
	if not audio.is_music_muted() or not audio.is_sfx_muted():
		push_error("hud mute did not reach audio")
		failed = true
	hud.queue_free()
	var hud_src := FileAccess.get_file_as_string("res://client/gameplay_hud.gd")
	if hud_src.find("set_music_muted") == -1 or hud_src.find("set_sfx_muted") == -1 or hud_src.find("exit_to_lobby") == -1:
		push_error("hud does not wire mute or exit")
		failed = true
	audio.queue_free()
	if failed:
		quit(1)
		return
	print("MATCH_VIEW_CHECK ok")
	quit(0)

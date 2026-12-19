extends SceneTree
## Headless proof for the live audio bugs.
## Button cues are not full-scale noise, a 30 FPS engine fill is a tone,
## and mute off then on leaves music and the van loop playing.
## Run: godot --headless --path godot --script res://tests/audio_loop_check.gd


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var failed := false
	var sfx: Node = load("res://audio/sfx_player.gd").new()
	var click: AudioStreamWAV = sfx._steady_wav(880.0, 0.05, "sine", 0.2)
	var click_pcm := _pcm(click)
	var click_noise := _full_scale_noise(click_pcm)
	print("BUTTON_CUE frames=%d zcr=%.4f corr=%.3f peak=%.3f noise=%s" % [
		click_pcm.size(), _zcr(click_pcm), _corr_hz(click_pcm, 880.0, 22050.0), _peak(click_pcm), click_noise,
	])
	if click_pcm.is_empty() or click_noise or _corr_hz(click_pcm, 880.0, 22050.0) < 0.9:
		push_error("button-length tone is a noise buffer")
		failed = true
	var hud := FileAccess.get_file_as_string("res://client/gameplay_hud.gd")
	if hud.find("play_pickup") != -1 or hud.find("play_port") != -1 or hud.find("_tone(") != -1:
		push_error("options buttons schedule an sfx buffer")
		failed = true
	else:
		print("BUTTON_CUE ui=silent")

	var audio: Node = load("res://audio/audio_manager.gd").new()
	root.add_child(audio)
	var engine: Node = audio.engine
	var gap: PackedFloat32Array = engine.fill_frame_gap(1.0 / 30.0)
	var gap_noise := _full_scale_noise(gap)
	print("ENGINE_GAP frames=%d zcr=%.4f peak=%.3f noise=%s" % [gap.size(), _zcr(gap), _peak(gap), gap_noise])
	if gap.size() < 700 or gap_noise:
		push_error("30 FPS engine fill is not a tone span")
		failed = true
	engine.kind = "camaro"
	engine.render_mode = "normal"
	engine._reset_phases()
	var first: PackedFloat32Array = engine.render_span(1.0 / 30.0)
	var second: PackedFloat32Array = engine.render_span(1.0 / 30.0)
	var jump := absf(first[first.size() - 1] - second[0])
	# 28 Hz is the camaro fundamental. One cycle is longer than a single 30 FPS
	# gap, so the correlation window is three gaps filled by the same oscillator.
	engine._reset_phases()
	var held: PackedFloat32Array = engine.render_span(0.1)
	var period := int(round(22050.0 / 28.0))
	var tone_corr := _corr_period(held, period)
	var noise := PackedFloat32Array()
	noise.resize(held.size())
	for i in noise.size():
		noise[i] = 1.0 if (i % 2) == 0 else -1.0
	var tone_smooth := _smoothness(held)
	var noise_smooth := _smoothness(noise)
	print("ENGINE_LOOP jump=%.4f tone_corr=%.3f tone_smooth=%.3f noise_smooth=%.3f" % [jump, tone_corr, tone_smooth, noise_smooth])
	if jump > 0.35 or tone_corr < 0.7 or tone_smooth > 0.2 or noise_smooth < 1.0:
		push_error("engine fill across a 30 FPS gap is not a periodic tone")
		failed = true
	var baked: PackedFloat32Array = engine.preview_loop(0.05, 0.1)
	var bake_corr := _corr_period(baked, period)
	if _full_scale_noise(baked) or bake_corr < 0.7:
		push_error("baked engine loop slice is noise corr=%s" % bake_corr)
		failed = true
	else:
		print("ENGINE_BAKE frames=%d corr=%.3f noise=%s" % [baked.size(), bake_corr, _full_scale_noise(baked)])
	var eng_src := FileAccess.get_file_as_string("res://audio/engine_loop.gd")
	if eng_src.find("AudioStreamGenerator") != -1:
		push_error("engine still fills a generator from _process")
		failed = true

	audio.play_music()
	audio.play_pickup()
	var pickup_on := _playing_cue(audio.sfx)
	audio.play_adopt()
	var adopt_on := _playing_cue(audio.sfx)
	audio.start_engine_loop()
	var engine_stream: bool = engine.player.playing and engine.player.stream != null and engine.player.stream.get_length() > 0.5
	print("CUES pickup=%s adopt=%s engine=%s stream=%s" % [pickup_on, adopt_on, engine.player.playing, engine_stream])
	if not pickup_on or not adopt_on or not engine_stream:
		push_error("play_pickup, play_adopt, or the engine did not start a playing stream")
		failed = true
	if not audio.music.is_playback_active():
		push_error("music did not start")
		failed = true
	var music_src := FileAccess.get_file_as_string("res://audio/music_player.gd")
	var html_music := music_src.find("new Audio('music.mp3')") != -1 and music_src.find("window.__adoptarMusic") != -1 and music_src.find("__adoptarApplyMusic") != -1
	var mgr_src := FileAccess.get_file_as_string("res://audio/audio_manager.gd")
	var sfx_src := FileAccess.get_file_as_string("res://audio/sfx_player.gd")
	var web_skips_buses := mgr_src.find("if not OS.has_feature(\"web\"):") != -1 and mgr_src.find("_ensure_bus(SFX_BUS)") != -1
	var effects_on_master := sfx_src.find("\"Master\" if OS.has_feature(\"web\")") != -1 and eng_src.find("\"Master\" if OS.has_feature(\"web\")") != -1
	var broken := _sample_graph_reaches_speakers(true)
	var intact := _sample_graph_reaches_speakers(false)
	print("WEB_PATH html_music=%s effects_on_master=%s skip_add_bus=%s broken_speakers=%s intact_speakers=%s" % [html_music, effects_on_master, web_skips_buses, broken, intact])
	if not html_music:
		push_error("music player no longer points at the HTML music element")
		failed = true
	if not web_skips_buses or not effects_on_master or broken or not intact:
		push_error("web effects still depend on the disconnected sample-bus graph")
		failed = true
	audio.set_sfx_muted(true)
	for _i in 4:
		await process_frame
	if engine.player.playing or engine.mode != "off":
		push_error("sfx mute left the engine running")
		failed = true
	if not audio.music.is_playback_active():
		push_error("sfx mute stopped music")
		failed = true
	audio.set_sfx_muted(false)
	for _i in 2:
		await process_frame
	var music_back: bool = audio.music.is_playback_active()
	var engine_back: bool = engine.player.playing and engine.mode == "normal"
	print("UNMUTE_SFX music=%s engine=%s mode=%s" % [music_back, engine.player.playing, engine.mode])
	if not music_back or not engine_back:
		push_error("sfx unmute did not restore music and the engine")
		failed = true
	audio.set_music_muted(true)
	audio.set_music_muted(false)
	if not audio.music.is_playback_active():
		push_error("music unmute left playback stopped")
		failed = true
	else:
		print("UNMUTE_MUSIC active=true")
	if music_src.find("__adoptarApplyMusic") == -1 or music_src.find(".play()") == -1:
		push_error("html unmute does not call play")
		failed = true
	if failed:
		quit(1)
		return
	print("AUDIO_LOOP_CHECK ok")
	quit(0)


func _playing_cue(sfx: Node) -> bool:
	for voice in sfx._voices:
		if voice.playing and voice.stream != null and voice.stream.get_length() > 0.01:
			return true
	return false


func _sample_graph_reaches_speakers(add_extra_buses: bool) -> bool:
	# Mirrors Godot 4.7 web Bus.addAt(-1): a new bus is pushed, then moved
	# with splice(index - 1). setSend disconnects the current output first.
	var buses: Array[String] = ["Master"]
	var send: Array[String] = ["destination"]
	if add_extra_buses:
		for bus_name in ["Music", "SFX"]:
			buses.append(bus_name)
			send.append(buses[0])
			var from := buses.size() - 1
			var moved := buses[from]
			var moved_send := send[from]
			buses.remove_at(from)
			send.remove_at(from)
			var at := buses.size() + (-1) - 1
			if at < 0:
				at = 0
			buses.insert(at, moved)
			send.insert(at, moved_send)
			var godot_index := buses.size() - 1
			send[godot_index] = buses[0]
	return send[buses.find("Master")] == "destination"


func _pcm(wav: AudioStreamWAV) -> PackedFloat32Array:
	var data := wav.data
	var count := int(data.size() / 2)
	var out := PackedFloat32Array()
	out.resize(count)
	for i in count:
		out[i] = float(data.decode_s16(i * 2)) / 32767.0
	return out


func _peak(pcm: PackedFloat32Array) -> float:
	var peak := 0.0
	for s in pcm:
		peak = maxf(peak, absf(s))
	return peak


func _zcr(pcm: PackedFloat32Array) -> float:
	if pcm.size() < 2:
		return 0.0
	var crossings := 0
	for i in range(1, pcm.size()):
		if pcm[i - 1] * pcm[i] < 0.0:
			crossings += 1
	return float(crossings) / float(pcm.size())


func _smoothness(pcm: PackedFloat32Array) -> float:
	if pcm.size() < 2:
		return 0.0
	var diff_sq := 0.0
	var sig_sq := 0.0
	for i in pcm.size():
		sig_sq += pcm[i] * pcm[i]
		if i > 0:
			var d := pcm[i] - pcm[i - 1]
			diff_sq += d * d
	var rms := sqrt(sig_sq / float(pcm.size()))
	if rms <= 0.000001:
		return 0.0
	return sqrt(diff_sq / float(pcm.size() - 1)) / rms


func _corr_hz(pcm: PackedFloat32Array, hz: float, rate: float) -> float:
	return _corr_period(pcm, int(round(rate / hz)))


func _corr_period(pcm: PackedFloat32Array, period: int) -> float:
	var n := pcm.size() - period
	if period < 2 or n < 16:
		return 0.0
	var dot := 0.0
	var a := 0.0
	var b := 0.0
	for i in n:
		var x := pcm[i]
		var y := pcm[i + period]
		dot += x * y
		a += x * x
		b += y * y
	if a <= 0.000001 or b <= 0.000001:
		return 0.0
	return dot / sqrt(a * b)


func _full_scale_noise(pcm: PackedFloat32Array) -> bool:
	if pcm.size() < 32:
		return false
	var extreme := 0
	for s in pcm:
		if absf(s) > 0.95:
			extreme += 1
	return _zcr(pcm) > 0.3 and float(extreme) / float(pcm.size()) > 0.2

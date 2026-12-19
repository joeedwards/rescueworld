extends Node
## Van loops for camaro, beetle, and ev, plus the turbo-diesel boost layer.
## Loops are baked WAVs. A generator filled from _process cannot be a web
## sample, and the no-threads export mixes streams on the frame clock. At
## 30 FPS that clock misses the audio callback and the worklet plays static.

const RATE := 22050.0
const SFX_BUS := "SFX"
const LOOP_SECONDS := 1.0

var player: AudioStreamPlayer
var kind := "camaro"
var mode := "off"
var render_mode := "off"
var muted := false
var throttle := 0.0
var phase_a := 0.0
var phase_b := 0.0
var phase_c := 0.0
var lfo_phase := 0.0
var lfo2_phase := 0.0
var noise := 0.0
var _held_mode := "off"
var _ready_player := false
var _wavs: Dictionary = {}


func setup() -> void:
	if _ready_player:
		return
	_ready_player = true
	player = AudioStreamPlayer.new()
	# Master is the only sample bus that stays connected to the speakers.
	player.bus = "Master" if OS.has_feature("web") else SFX_BUS
	# A looping WAV can be a sample. A generator cannot, and the frame mixer statics.
	if OS.has_feature("web"):
		player.playback_type = AudioServer.PLAYBACK_TYPE_SAMPLE
	add_child(player)


func set_kind(next: String) -> void:
	setup()
	kind = next
	if kind == "off":
		_held_mode = "off"
		stop_engine_loop()
		return
	if mode != "off" and not muted:
		_play_key("boost" if mode == "boost" else kind)


func set_muted(on: bool) -> void:
	setup()
	if on:
		if not muted and mode != "off":
			_held_mode = mode
		muted = true
		mode = "off"
		render_mode = "off"
		_stop_player()
		return
	muted = false
	var restore := _held_mode
	if restore == "boost":
		start_boost_engine_loop()
	elif restore == "normal":
		start_engine_loop()


func start_engine_loop() -> void:
	setup()
	if kind == "off":
		return
	if muted:
		_held_mode = "normal"
		return
	if mode == "normal" and player.playing:
		return
	mode = "normal"
	render_mode = "normal"
	_held_mode = "normal"
	_play_key(kind)


func stop_engine_loop() -> void:
	setup()
	_held_mode = "off"
	mode = "off"
	render_mode = "off"
	throttle = 0.0
	_stop_player()


func start_boost_engine_loop() -> void:
	setup()
	if kind == "off":
		return
	if muted:
		_held_mode = "boost"
		return
	if mode == "boost" and player.playing:
		return
	mode = "boost"
	render_mode = "boost"
	_held_mode = "boost"
	_play_key("boost")


func stop_boost_engine_loop() -> void:
	setup()
	if mode != "boost":
		return
	mode = "off"
	if muted or kind == "off":
		_held_mode = "off"
		render_mode = "off"
		_stop_player()
		return
	start_engine_loop()


func update_engine_state(is_moving: bool, is_boosted: bool) -> void:
	if not is_moving:
		if mode != "off":
			stop_engine_loop()
		return
	if is_boosted:
		if mode != "boost":
			start_boost_engine_loop()
	elif mode != "normal":
		start_engine_loop()


func update_engine_throttle(value: float) -> void:
	throttle = clampf(value, 0.0, 1.0)
	if player != null and kind == "beetle" and mode == "normal" and player.playing:
		player.pitch_scale = _beetle_pitch(throttle)


func fill_frame_gap(frame_seconds: float) -> PackedFloat32Array:
	# One shot of the camaro oscillator covering a frame gap. Playback reads a
	# baked buffer, so this span does not depend on _process running again.
	var saved_kind := kind
	var saved_mode := render_mode
	var saved_throttle := throttle
	var saved_a := phase_a
	var saved_b := phase_b
	var saved_c := phase_c
	var saved_lfo := lfo_phase
	var saved_lfo2 := lfo2_phase
	var saved_noise := noise
	kind = "camaro"
	render_mode = "normal"
	throttle = 0.0
	_reset_phases()
	var span := render_span(frame_seconds)
	kind = saved_kind
	render_mode = saved_mode
	throttle = saved_throttle
	phase_a = saved_a
	phase_b = saved_b
	phase_c = saved_c
	lfo_phase = saved_lfo
	lfo2_phase = saved_lfo2
	noise = saved_noise
	return span


func render_span(seconds: float) -> PackedFloat32Array:
	var count := maxi(1, int(RATE * maxf(seconds, 0.0)))
	var out := PackedFloat32Array()
	out.resize(count)
	for i in count:
		out[i] = _sample()
	return out


func preview_loop(start_sec: float, seconds: float) -> PackedFloat32Array:
	var wav := _wav("camaro")
	var data := wav.data
	var total := int(data.size() / 2)
	var i0 := clampi(int(start_sec * RATE), 0, maxi(0, total - 1))
	var count := mini(maxi(1, int(seconds * RATE)), total - i0)
	var out := PackedFloat32Array()
	out.resize(count)
	for i in count:
		out[i] = float(data.decode_s16((i0 + i) * 2)) / 32767.0
	return out


func _play_key(key: String) -> void:
	player.stream = _wav(key)
	player.pitch_scale = _beetle_pitch(throttle) if key == "beetle" else 1.0
	player.volume_db = 0.0
	player.play()


func _stop_player() -> void:
	if player != null and player.playing:
		player.stop()


func _wav(key: String) -> AudioStreamWAV:
	if _wavs.has(key):
		return _wavs[key]
	var wav := _bake(key)
	_wavs[key] = wav
	if OS.has_feature("web"):
		AudioServer.register_stream_as_sample(wav)
	return wav


func _bake(key: String) -> AudioStreamWAV:
	var saved_kind := kind
	var saved_mode := render_mode
	var saved_throttle := throttle
	var saved_a := phase_a
	var saved_b := phase_b
	var saved_c := phase_c
	var saved_lfo := lfo_phase
	var saved_lfo2 := lfo2_phase
	var saved_noise := noise
	_reset_phases()
	if key == "boost":
		render_mode = "boost"
		kind = "camaro"
	else:
		render_mode = "normal"
		kind = key
		if key == "beetle":
			throttle = 0.0
	var pcm := render_span(LOOP_SECONDS)
	_crossfade(pcm)
	kind = saved_kind
	render_mode = saved_mode
	throttle = saved_throttle
	phase_a = saved_a
	phase_b = saved_b
	phase_c = saved_c
	lfo_phase = saved_lfo
	lfo2_phase = saved_lfo2
	noise = saved_noise
	return _wav_from_pcm(pcm)


func _crossfade(pcm: PackedFloat32Array) -> void:
	var fade := mini(256, int(pcm.size() / 8))
	if fade < 2:
		return
	for i in fade:
		var w := float(i) / float(fade)
		var tail := pcm[pcm.size() - fade + i]
		pcm[i] = lerpf(tail, pcm[i], w)


func _wav_from_pcm(pcm: PackedFloat32Array) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(pcm.size() * 2)
	for i in pcm.size():
		var sample := int(clampf(pcm[i], -1.0, 1.0) * 28000.0)
		data.encode_s16(i * 2, sample)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = int(RATE)
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = maxi(1, pcm.size() - 1)
	wav.data = data
	return wav


func _reset_phases() -> void:
	phase_a = 0.0
	phase_b = 0.0
	phase_c = 0.0
	lfo_phase = 0.0
	lfo2_phase = 0.0
	noise = 0.0


func _beetle_pitch(value: float) -> float:
	var base := _beetle_hz(0.0)
	var now := _beetle_hz(value)
	if base <= 1.0:
		return 1.0
	return clampf(now / base, 0.5, 3.0)


func _beetle_hz(value: float) -> float:
	var rpm := _map_range(value, 0.0, 1.0, 1200.0, 3800.0)
	return _map_range(rpm, 900.0, 4200.0, 70.0, 190.0)


func _sample() -> float:
	if render_mode == "boost":
		return _boost()
	if kind == "beetle":
		return _beetle()
	if kind == "ev":
		return _ev()
	return _camaro()


func _camaro() -> float:
	phase_a = _advance(phase_a, 28.0)
	phase_b = _advance(phase_b, 55.0)
	phase_c = _advance(phase_c, 82.0)
	lfo_phase = _advance(lfo_phase, 3.5)
	lfo2_phase = _advance(lfo2_phase, 1.2)
	var burble := 0.75 + 0.25 * sin(TAU * lfo_phase) + 0.1 * sin(TAU * lfo2_phase)
	noise = lerpf(noise, randf_range(-1.0, 1.0), 0.05)
	var body := sin(TAU * phase_a) * 0.45 + sin(TAU * phase_b) * 0.32 + sin(TAU * phase_c) * 0.16
	return (body * burble + noise * 0.08) * 0.45


func _beetle() -> float:
	var rpm := _map_range(throttle, 0.0, 1.0, 1200.0, 3800.0)
	var base_hz := _map_range(rpm, 900.0, 4200.0, 70.0, 190.0)
	var detune := _map_range(rpm, 900.0, 4200.0, 2.0, 7.0)
	var firing := (rpm / 60.0) * 2.0
	lfo2_phase = _advance(lfo2_phase, 2.2)
	var wobble := sin(TAU * lfo2_phase) * 3.0
	phase_a = _advance(phase_a, base_hz + wobble)
	phase_b = _advance(phase_b, base_hz + detune + wobble)
	lfo_phase = _advance(lfo_phase, firing)
	var saw := phase_a * 2.0 - 1.0
	var square := 1.0 if phase_b < 0.5 else -1.0
	var pulse := 0.62 + (0.38 if lfo_phase < 0.22 else 0.0)
	noise = lerpf(noise, randf_range(-1.0, 1.0), 0.3)
	return (saw * 0.34 + square * 0.18) * pulse * 0.32 + noise * 0.04


func _ev() -> float:
	phase_a = _advance(phase_a, 420.0)
	phase_b = _advance(phase_b, 424.0)
	lfo_phase = _advance(lfo_phase, 0.5)
	var wobble := 1.0 + 0.04 * sin(TAU * lfo_phase)
	return (sin(TAU * phase_a) * 0.5 + sin(TAU * phase_b) * 0.4) * wobble * 0.16


func _boost() -> float:
	phase_a = _advance(phase_a, 32.0)
	phase_b = _advance(phase_b, 380.0)
	phase_c = _advance(phase_c, 520.0)
	lfo_phase = _advance(lfo_phase, 12.0)
	lfo2_phase = _advance(lfo2_phase, 18.0)
	var flutter := 0.85 + 0.15 * (1.0 if lfo2_phase < 0.5 else -1.0)
	var clatter := 0.75 + 0.25 * sin(TAU * lfo_phase)
	noise = lerpf(noise, randf_range(-1.0, 1.0), 0.12)
	var rumble := sin(TAU * phase_a) * clatter
	var whine := sin(TAU * phase_b) * 0.25 + sin(TAU * phase_c) * 0.15
	return (rumble * 0.55 + whine + noise * 0.1) * flutter * 0.45


func _advance(phase: float, freq: float) -> float:
	return fmod(phase + freq / RATE, 1.0)


func _map_range(x: float, in_lo: float, in_hi: float, out_lo: float, out_hi: float) -> float:
	var u := clampf((x - in_lo) / (in_hi - in_lo), 0.0, 1.0)
	return out_lo + (out_hi - out_lo) * u

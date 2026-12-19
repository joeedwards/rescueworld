extends Node
## One-shot cues from client/src/audio.ts. Pitches and timing match; waveforms are short tones.

const SFX_BUS := "SFX"
const RATE := 22050
const VOICES := 8

const PET_CAT := 0
const PET_DOG := 1
const PET_BIRD := 2
const PET_RABBIT := 3
const PET_SPECIAL := 4

var _voices: Array[AudioStreamPlayer] = []
var _next_voice := 0
var _muted := false
var _queue: Array[Dictionary] = []
var _time := 0.0
var _cache: Dictionary = {}
var _ready_voices := false


func setup() -> void:
	if _ready_voices:
		return
	_ready_voices = true
	for _i in VOICES:
		var voice := AudioStreamPlayer.new()
		# Master is the only sample bus that stays connected to the speakers.
		voice.bus = "Master" if OS.has_feature("web") else SFX_BUS
		# Runtime WAVs are real samples. On the web that skips the frame-tied mixer.
		if OS.has_feature("web"):
			voice.playback_type = AudioServer.PLAYBACK_TYPE_SAMPLE
		add_child(voice)
		_voices.append(voice)


func set_muted(on: bool) -> void:
	setup()
	_muted = on
	var idx := AudioServer.get_bus_index(SFX_BUS)
	if idx >= 0:
		AudioServer.set_bus_mute(idx, on)
	for voice in _voices:
		voice.volume_db = -80.0 if on else 0.0
		if on:
			voice.stop()
	if on:
		_queue.clear()


func is_muted() -> bool:
	return _muted


func play_pickup() -> void:
	play_pickup_growth()


func play_adopt() -> void:
	play_adoption_by_type(PET_CAT)


func play_pickup_growth() -> void:
	_tone(523.0, 0.12, "sine", 0.25)
	_tone(659.0, 0.10, "sine", 0.20, 0.08)


func play_pickup_speed() -> void:
	_exp(150.0, 60.0, 0.12, 0.18, "sawtooth", 0.28)
	_tone(100.0, 0.08, "square", 0.20)
	_exp(200.0, 400.0, 0.10, 0.12, "triangle", 0.18, 0.04)
	_tone(50.0, 0.15, "sine", 0.22)


func play_pickup_boost() -> void:
	_tone(440.0, 0.06, "square", 0.15)
	_tone(554.0, 0.06, "square", 0.12, 0.04)
	_tone(659.0, 0.08, "triangle", 0.18, 0.08)


func play_adoption_cat() -> void:
	_tone(880.0, 0.06, "sine", 0.18)
	_tone(988.0, 0.06, "sine", 0.16, 0.05)
	_tone(1047.0, 0.06, "sine", 0.14, 0.10)
	_tone(1175.0, 0.08, "sine", 0.16, 0.15)
	_tone(220.0, 0.15, "triangle", 0.08, 0.06)


func play_adoption_dog() -> void:
	_tone(587.0, 0.06, "square", 0.15)
	_tone(440.0, 0.04, "square", 0.10, 0.03)
	_tone(659.0, 0.06, "square", 0.14, 0.12)
	_tone(523.0, 0.04, "square", 0.09, 0.15)
	_tone(784.0, 0.10, "sine", 0.12, 0.20)


func play_adoption_bird() -> void:
	_tone(1319.0, 0.04, "sine", 0.18)
	_tone(1568.0, 0.05, "sine", 0.16, 0.04)
	_tone(1760.0, 0.04, "sine", 0.14, 0.08)
	_tone(1568.0, 0.03, "sine", 0.12, 0.12)
	_tone(2093.0, 0.08, "sine", 0.15, 0.16)
	_tone(1760.0, 0.03, "triangle", 0.08, 0.20)
	_tone(2093.0, 0.03, "triangle", 0.08, 0.23)


func play_adoption_rabbit() -> void:
	_tone(262.0, 0.08, "sine", 0.15)
	_tone(330.0, 0.07, "sine", 0.14, 0.09)
	_tone(392.0, 0.07, "sine", 0.13, 0.17)
	_tone(1175.0, 0.05, "triangle", 0.10, 0.24)
	_tone(1319.0, 0.06, "triangle", 0.12, 0.28)


func play_adoption_horse() -> void:
	var points := PackedVector2Array([
		Vector2(0.0, 220.0),
		Vector2(0.15, 440.0),
		Vector2(0.25, 350.0),
		Vector2(0.30, 350.0),
	])
	_points(points, 0.30, "sawtooth", 0.15)
	_tone(165.0, 0.20, "sine", 0.12)
	_tone(110.0, 0.08, "sine", 0.12, 0.25)


func play_adoption_special() -> void:
	_tone(523.0, 0.08, "sine", 0.20)
	_tone(659.0, 0.08, "sine", 0.18, 0.06)
	_tone(784.0, 0.08, "sine", 0.18, 0.12)
	_tone(1047.0, 0.12, "sine", 0.22, 0.18)
	_tone(2093.0, 0.06, "sine", 0.08, 0.22)
	_tone(2637.0, 0.06, "sine", 0.06, 0.26)
	_tone(131.0, 0.15, "triangle", 0.10, 0.10)


func play_adoption_by_type(pet_type: int) -> void:
	match pet_type:
		PET_CAT:
			play_adoption_cat()
		PET_DOG:
			play_adoption_dog()
		PET_BIRD:
			play_adoption_bird()
		PET_RABBIT:
			play_adoption_rabbit()
		PET_SPECIAL:
			play_adoption_special()
		_:
			play_adoption_cat()


func play_adoption_sounds(pet_types: Array) -> void:
	if pet_types.is_empty() or _muted:
		return
	setup()
	var limit := mini(pet_types.size(), 4)
	for i in limit:
		var pet := int(pet_types[i])
		if i == 0:
			play_adoption_by_type(pet)
		else:
			_at(float(i) * 0.3, {"kind": "adopt", "pet": pet})


func play_drop_off() -> void:
	_tone(65.0, 0.15, "sawtooth", 0.30)
	_tone(40.0, 0.20, "sine", 0.20)
	_tone(330.0, 0.12, "triangle", 0.18, 0.08)
	_tone(415.0, 0.12, "triangle", 0.15, 0.12)
	_tone(523.0, 0.14, "triangle", 0.18, 0.16)
	_tone(880.0, 0.10, "sine", 0.08, 0.20)


func play_stray_collected() -> void:
	_tone(80.0, 0.12, "sawtooth", 0.25)
	_tone(220.0, 0.10, "sine", 0.18, 0.02)
	_tone(660.0, 0.08, "triangle", 0.10, 0.04)


func play_match_end() -> void:
	_tone(523.0, 0.15, "sine", 0.25)
	_tone(659.0, 0.15, "sine", 0.22, 0.12)
	_tone(784.0, 0.20, "sine", 0.20, 0.24)


func play_welcome() -> void:
	_tone(440.0, 0.08, "sine", 0.20)
	_tone(554.0, 0.08, "sine", 0.18, 0.08)
	_tone(659.0, 0.12, "sine", 0.20, 0.16)


func play_attack_warning() -> void:
	_tone(220.0, 0.15, "sawtooth", 0.35)
	_tone(180.0, 0.12, "sawtooth", 0.30, 0.10)
	_tone(220.0, 0.10, "sawtooth", 0.25, 0.20)


func play_port() -> void:
	_exp(200.0, 800.0, 0.15, 0.20, "sine", 0.25)
	_exp(400.0, 1200.0, 0.12, 0.15, "triangle", 0.15)


func _process(delta: float) -> void:
	if _queue.is_empty():
		return
	_time += delta
	var i := 0
	while i < _queue.size():
		if float(_queue[i]["at"]) <= _time:
			var ev: Dictionary = _queue[i]
			_queue.remove_at(i)
			_emit(ev)
		else:
			i += 1


func _tone(freq: float, duration: float, wave: String, volume: float, delay: float = 0.0) -> void:
	_at(delay, {
		"kind": "tone",
		"freq": freq,
		"dur": duration,
		"wave": wave,
		"vol": volume,
	})


func _exp(f0: float, f1: float, sweep: float, duration: float, wave: String, volume: float, delay: float = 0.0) -> void:
	_at(delay, {
		"kind": "curve",
		"curve": "exp",
		"f0": f0,
		"f1": f1,
		"sweep": sweep,
		"dur": duration,
		"wave": wave,
		"vol": volume,
	})


func _points(points: PackedVector2Array, duration: float, wave: String, volume: float, delay: float = 0.0) -> void:
	_at(delay, {
		"kind": "curve",
		"curve": "points",
		"points": points,
		"dur": duration,
		"wave": wave,
		"vol": volume,
	})


func _at(delay: float, ev: Dictionary) -> void:
	if _muted:
		return
	setup()
	if delay <= 0.0:
		_emit(ev)
		return
	ev["at"] = _time + delay
	_queue.append(ev)


func _emit(ev: Dictionary) -> void:
	if _muted:
		return
	match str(ev.get("kind", "")):
		"adopt":
			play_adoption_by_type(int(ev["pet"]))
		"tone":
			_play_stream(_steady_wav(float(ev["freq"]), float(ev["dur"]), str(ev["wave"]), float(ev["vol"])))
		"curve":
			_play_stream(_curve_wav(ev))


func _play_stream(stream: AudioStream) -> void:
	if stream == null or _muted or _voices.is_empty():
		return
	var voice := _voices[_next_voice]
	_next_voice = (_next_voice + 1) % _voices.size()
	voice.stream = stream
	voice.play()


func _steady_wav(freq: float, duration: float, wave: String, volume: float) -> AudioStreamWAV:
	var key := "%s|%.2f|%.3f|%.3f" % [wave, freq, duration, volume]
	if _cache.has(key):
		return _cache[key]
	var wav := _make_wav(duration, wave, volume, "hold", freq, freq, freq, 0.0, PackedVector2Array())
	_cache[key] = wav
	return wav


func _curve_wav(ev: Dictionary) -> AudioStreamWAV:
	var points: PackedVector2Array = ev.get("points", PackedVector2Array())
	return _make_wav(
		float(ev["dur"]),
		str(ev["wave"]),
		float(ev["vol"]),
		str(ev.get("curve", "exp")),
		0.0,
		float(ev.get("f0", 0.0)),
		float(ev.get("f1", 0.0)),
		float(ev.get("sweep", 0.0)),
		points
	)


func _make_wav(
	duration: float,
	wave: String,
	volume: float,
	curve: String,
	freq: float,
	f0: float,
	f1: float,
	sweep: float,
	points: PackedVector2Array
) -> AudioStreamWAV:
	duration = maxf(duration, 0.01)
	var count := maxi(1, int(float(RATE) * duration))
	var data := PackedByteArray()
	data.resize(count * 2)
	var amp := volume * 26000.0
	var phase := 0.0
	var rate := float(RATE)
	for i in count:
		var t := float(i) / rate
		var hz := freq
		if curve == "exp":
			hz = _exp_freq(t, f0, f1, sweep)
		elif curve == "points":
			hz = _points_freq(t, points)
		phase = fmod(phase + hz / rate, 1.0)
		var env := pow(0.001, clampf(t / duration, 0.0, 1.0))
		var sample := int(clampf(_osc(wave, phase) * env * amp, -32767.0, 32767.0))
		data.encode_s16(i * 2, sample)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = data
	return wav


func _exp_freq(t: float, f0: float, f1: float, sweep: float) -> float:
	if sweep <= 0.0 or f0 <= 0.0 or f1 <= 0.0:
		return f1
	var u := clampf(t / sweep, 0.0, 1.0)
	return f0 * pow(f1 / f0, u)


func _points_freq(t: float, points: PackedVector2Array) -> float:
	if points.is_empty():
		return 440.0
	if t <= points[0].x:
		return points[0].y
	for i in range(1, points.size()):
		var a := points[i - 1]
		var b := points[i]
		if t <= b.x:
			var span := b.x - a.x
			if span <= 0.0:
				return b.y
			return lerpf(a.y, b.y, (t - a.x) / span)
	return points[points.size() - 1].y


func _osc(wave: String, phase: float) -> float:
	match wave:
		"square":
			return 1.0 if phase < 0.5 else -1.0
		"sawtooth":
			return phase * 2.0 - 1.0
		"triangle":
			if phase < 0.5:
				return 4.0 * phase - 1.0
			return 3.0 - 4.0 * phase
		_:
			return sin(TAU * phase)

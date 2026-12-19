extends Node
## Client audio entry. Music and SFX buses, match/boss tracks, and the audio.ts cues.
## Game code already calls play_music, play_boss, play_pickup, play_adopt, and play_port.

const MusicScript = preload("res://audio/music_player.gd")
const SfxScript = preload("res://audio/sfx_player.gd")
const EngineScript = preload("res://audio/engine_loop.gd")

const MUSIC_BUS := "Music"
const SFX_BUS := "SFX"
const ENGINE_OFF := "off"
const ENGINE_CAMARO := "camaro"
const ENGINE_BEETLE := "beetle"
const ENGINE_EV := "ev"

var music: MusicScript
var sfx: SfxScript
var engine: EngineScript
var _built := false


func _ready() -> void:
	_build()


func play_music() -> void:
	_build()
	music.play_music()


func stop_music() -> void:
	_build()
	music.stop_music()


func play_boss() -> void:
	set_boss_mode(true)


func stop_boss() -> void:
	set_boss_mode(false)


func set_boss_mode(active: bool) -> void:
	_build()
	music.set_boss_mode(active)


func is_boss_mode() -> bool:
	_build()
	return music.boss_mode


func set_music_volume_percent(percent: float) -> void:
	_build()
	var clamped := clampf(percent, 0.0, 100.0)
	music.set_volume_percent(clamped)
	# The original landing slider treats 0 as mute and any higher value as play.
	set_music_muted(clamped <= 0.0)
	if clamped > 0.0:
		play_music()


func set_music_muted(muted: bool) -> void:
	_build()
	music.set_muted(muted)


func set_sfx_muted(muted: bool) -> void:
	_build()
	sfx.set_muted(muted)
	engine.set_muted(muted)
	# Bus mute on the web can pause the HTML music element. Putting effects
	# back must not leave the match silent.
	if not muted:
		music.ensure_playback()


func is_music_muted() -> bool:
	_build()
	return music.muted


func is_sfx_muted() -> bool:
	_build()
	return sfx.is_muted()


func set_van_sound_type(kind: String) -> void:
	_build()
	if kind != ENGINE_OFF and kind != ENGINE_CAMARO and kind != ENGINE_BEETLE and kind != ENGINE_EV:
		push_warning("Audio: unknown van sound '%s'" % kind)
		return
	engine.set_kind(kind)


func get_van_sound_type() -> String:
	_build()
	return engine.kind


func start_engine_loop() -> void:
	_build()
	engine.start_engine_loop()


func stop_engine_loop() -> void:
	_build()
	engine.stop_engine_loop()


func start_boost_engine_loop() -> void:
	_build()
	engine.start_boost_engine_loop()


func stop_boost_engine_loop() -> void:
	_build()
	engine.stop_boost_engine_loop()


func update_engine_state(is_moving: bool, is_boosted: bool) -> void:
	_build()
	engine.update_engine_state(is_moving, is_boosted)


func update_engine_throttle(throttle: float) -> void:
	_build()
	engine.update_engine_throttle(throttle)


func play_pickup() -> void:
	_build()
	sfx.play_pickup()


func play_adopt() -> void:
	_build()
	sfx.play_adopt()


func play_pickup_growth() -> void:
	_build()
	sfx.play_pickup_growth()


func play_pickup_speed() -> void:
	_build()
	sfx.play_pickup_speed()


func play_pickup_boost() -> void:
	_build()
	sfx.play_pickup_boost()


func play_adoption_cat() -> void:
	_build()
	sfx.play_adoption_cat()


func play_adoption_dog() -> void:
	_build()
	sfx.play_adoption_dog()


func play_adoption_bird() -> void:
	_build()
	sfx.play_adoption_bird()


func play_adoption_rabbit() -> void:
	_build()
	sfx.play_adoption_rabbit()


func play_adoption_horse() -> void:
	_build()
	sfx.play_adoption_horse()


func play_adoption_special() -> void:
	_build()
	sfx.play_adoption_special()


func play_adoption_by_type(pet_type: int) -> void:
	_build()
	sfx.play_adoption_by_type(pet_type)


func play_adoption_sounds(pet_types: Array) -> void:
	_build()
	sfx.play_adoption_sounds(pet_types)


func play_drop_off() -> void:
	_build()
	sfx.play_drop_off()


func play_stray_collected() -> void:
	_build()
	sfx.play_stray_collected()


func play_match_end() -> void:
	_build()
	sfx.play_match_end()


func play_welcome() -> void:
	_build()
	sfx.play_welcome()


func play_attack_warning() -> void:
	_build()
	sfx.play_attack_warning()


func play_port() -> void:
	_build()
	sfx.play_port()


func _build() -> void:
	if _built:
		return
	_built = true
	# Web sample playback uses its own bus graph, separate from the HTML
	# music elements. add_bus() defaults to position -1. The web driver then
	# moves that bus in front of Master, and set_bus_send disconnects Master
	# from the speakers. Every Godot cue goes silent. HTML music does not.
	# Effects stay on Master so the sample graph still reaches the output.
	if not OS.has_feature("web"):
		_ensure_bus(MUSIC_BUS)
		_ensure_bus(SFX_BUS)
	music = MusicScript.new()
	sfx = SfxScript.new()
	engine = EngineScript.new()
	add_child(music)
	add_child(sfx)
	add_child(engine)
	music.setup()
	sfx.setup()
	engine.setup()


func _ensure_bus(bus_name: String) -> void:
	if AudioServer.get_bus_index(bus_name) != -1:
		return
	AudioServer.add_bus()
	var idx := AudioServer.bus_count - 1
	AudioServer.set_bus_name(idx, bus_name)
	AudioServer.set_bus_send(idx, "Master")

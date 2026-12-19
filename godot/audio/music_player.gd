extends Node
## Match and boss music. The bytes match client/public/music.mp3 and boss.mp3.
## Desktop and the editor play the imported res://assets streams.
## Browsers play music.mp3 and boss.mp3 with HTML audio, the same way the
## original page did. Those files are copied next to the web export. A host
## path outside the pack is not readable in the browser, and Godot's web
## driver would decode the whole track into memory before playback.

const MATCH_TRACK := "res://assets/music.mp3"
const BOSS_TRACK := "res://assets/boss.mp3"
const MUSIC_BUS := "Music"

var match_player: AudioStreamPlayer
var boss_player: AudioStreamPlayer
var boss_mode := false
var match_requested := false
var muted := false
var match_pos := 0.0
var boss_pos := 0.0
var _ready_players := false
var _use_html := false
var _volume := 1.0


func setup() -> void:
	if _ready_players:
		return
	_ready_players = true
	_use_html = OS.has_feature("web")
	if _use_html:
		_html_boot()
		return
	match_player = AudioStreamPlayer.new()
	boss_player = AudioStreamPlayer.new()
	match_player.bus = MUSIC_BUS
	boss_player.bus = MUSIC_BUS
	# 100% matches the original HTMLAudioElement volume of 1.
	match_player.volume_db = 0.0
	boss_player.volume_db = 0.0
	add_child(match_player)
	add_child(boss_player)
	match_player.stream = _load_mp3(MATCH_TRACK)
	boss_player.stream = _load_mp3(BOSS_TRACK)
	if match_player.stream != null and not match_player.stream.loop:
		match_player.finished.connect(_on_match_finished)
	if boss_player.stream != null and not boss_player.stream.loop:
		boss_player.finished.connect(_on_boss_finished)


func play_music() -> void:
	setup()
	match_requested = true
	if _use_html:
		_html_sync()
		return
	if boss_mode or muted:
		return
	_play_match()


func stop_music() -> void:
	setup()
	match_requested = false
	if _use_html:
		_html_sync()
		return
	_remember_match()
	match_player.stop()


func play_boss() -> void:
	set_boss_mode(true)


func stop_boss() -> void:
	set_boss_mode(false)


func set_boss_mode(active: bool) -> void:
	setup()
	if active == boss_mode:
		return
	boss_mode = active
	if _use_html:
		if active:
			_html("if (window.__adoptarBoss) window.__adoptarBoss.currentTime = 0;")
		_html_sync()
		return
	if active:
		_remember_match()
		if match_player.playing:
			match_player.stream_paused = true
		_play_boss(true)
	else:
		_remember_boss()
		boss_player.stop()
		if match_requested:
			_play_match()


func set_volume_percent(percent: float) -> void:
	setup()
	_volume = clampf(percent, 0.0, 100.0) / 100.0
	if _use_html:
		_html_sync()
		return
	var db := -80.0 if _volume <= 0.001 else linear_to_db(_volume)
	match_player.volume_db = db
	boss_player.volume_db = db


func set_muted(on: bool) -> void:
	setup()
	muted = on
	var idx := AudioServer.get_bus_index(MUSIC_BUS)
	if idx >= 0:
		AudioServer.set_bus_mute(idx, on)
	if _use_html:
		_html_sync()
		return
	if on:
		_remember_match()
		_remember_boss()
		if match_player.playing:
			match_player.stream_paused = true
		if boss_player.playing:
			boss_player.stream_paused = true
		return
	if boss_mode:
		_play_boss(false)
	elif match_requested:
		_play_match()


func ensure_playback() -> void:
	setup()
	if _use_html:
		_html_sync()
		return
	if muted:
		return
	if boss_mode:
		_play_boss(false)
	elif match_requested:
		_play_match()


func is_playback_active() -> bool:
	if muted:
		return false
	if _use_html:
		return match_requested or boss_mode
	if boss_mode:
		return boss_player != null and boss_player.playing and not boss_player.stream_paused
	if not match_requested:
		return false
	return match_player != null and match_player.playing and not match_player.stream_paused


func _play_match() -> void:
	if muted or match_player == null or match_player.stream == null:
		return
	match_player.stream_paused = false
	if not match_player.playing:
		match_player.play(match_pos)


func _play_boss(from_start: bool) -> void:
	if muted or boss_player == null or boss_player.stream == null:
		return
	boss_player.stream_paused = false
	if from_start:
		boss_pos = 0.0
		boss_player.play(0.0)
	elif not boss_player.playing:
		boss_player.play(boss_pos)


func _remember_match() -> void:
	if match_player != null and match_player.playing:
		match_pos = match_player.get_playback_position()


func _remember_boss() -> void:
	if boss_player != null and boss_player.playing:
		boss_pos = boss_player.get_playback_position()


func _on_match_finished() -> void:
	if boss_mode or muted or not match_requested:
		return
	match_pos = 0.0
	match_player.play(0.0)


func _on_boss_finished() -> void:
	if not boss_mode or muted:
		return
	boss_player.play(0.0)


func _load_mp3(path: String) -> AudioStream:
	var loaded: AudioStream = load(path) as AudioStream
	if loaded == null:
		push_warning("Audio: missing %s" % path)
		return null
	if loaded is AudioStreamMP3:
		(loaded as AudioStreamMP3).loop = true
	if loaded.get_length() <= 0.0:
		push_warning("Audio: %s did not decode" % path)
		return null
	return loaded


func _html_boot() -> void:
	# Mute ducks volume and leaves the element playing, then unmute calls play()
	# again. Pausing on mute left the element stopped when play() was rejected.
	_html("if (!window.__adoptarApplyMusic) { var music = new Audio('music.mp3'); music.loop = true; music.preload = 'auto'; var boss = new Audio('boss.mp3'); boss.loop = true; boss.preload = 'auto'; window.__adoptarMusic = music; window.__adoptarBoss = boss; window.__adoptarMusicWanted = false; window.__adoptarBossWanted = false; window.__adoptarMusicMuted = false; window.__adoptarMusicVolume = 1; window.__adoptarApplyMusic = function () { var m = window.__adoptarMusic; var b = window.__adoptarBoss; if (!m || !b) return; var audible = !window.__adoptarMusicMuted && window.__adoptarMusicVolume > 0; if (!audible || (!window.__adoptarMusicWanted && !window.__adoptarBossWanted)) { m.volume = 0; b.volume = 0; if (!window.__adoptarMusicWanted && !window.__adoptarBossWanted) { m.pause(); b.pause(); } return; } if (window.__adoptarBossWanted) { m.pause(); b.volume = window.__adoptarMusicVolume; var pb = b.play(); if (pb && pb.catch) pb.catch(function () {}); return; } b.pause(); m.volume = window.__adoptarMusicVolume; var pm = m.play(); if (pm && pm.catch) pm.catch(function () {}); }; }")


func _html_sync() -> void:
	if not _use_html:
		return
	_html_boot()
	var wanted := "true" if match_requested else "false"
	var boss := "true" if boss_mode else "false"
	var muted_js := "true" if muted else "false"
	_html("window.__adoptarMusicWanted=%s; window.__adoptarBossWanted=%s; window.__adoptarMusicMuted=%s; window.__adoptarMusicVolume=%s; if (window.__adoptarApplyMusic) window.__adoptarApplyMusic();" % [wanted, boss, muted_js, str(_volume)])


func _html(body: String) -> void:
	if not OS.has_feature("web") or not ClassDB.class_exists("JavaScriptBridge"):
		return
	var bridge = Engine.get_singleton("JavaScriptBridge")
	if bridge == null:
		return
	bridge.call("eval", "(function(){%s return '';})()" % body, true)

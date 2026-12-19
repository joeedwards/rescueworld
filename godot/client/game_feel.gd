extends Node
## Client-only juice. Trauma shake, a squash pop, a short flash, and a number.
## Never writes Engine.time_scale: a hit-stop would freeze this client while the
## 25 Hz server keeps ticking. Never moves the van or its collision.
## CameraRig owns follow. This node only writes CameraRig.shake_offset.
## Match session already plays pickup, adopt, port, feed-ok, and feed-wrong.

const TRAUMA_SMALL := 0.16
const TRAUMA_MEDIUM := 0.42
const POP_TIME := 0.18
const FLASH_TIME := 0.08
const FLASH_CAP := 2
const ORB_SLACK := 4.0
const RETREAT_RADIUS := 120.0

var decay := 1.2
var max_offset := Vector2(16, 10)
var strength := 1.0
var trauma := 0.0
var events_fired := 0

var _t := 0.0
var _offset := Vector2.ZERO
var _rig_connected := false
var _layer: CanvasLayer
var _flash: ColorRect
var _pop: Label
var _pop_tween: Tween
var _flash_tween: Tween
var _pop_gen := 0
var _flash_times: Array[float] = []

var _track := false
var _pid := ""
var _ports := 0
var _homes := 0
var _money := 0
var _orbs: Dictionary = {}
var _breeders: Dictionary = {}
var _mills: Dictionary = {}
var _mini := false
var _rescued := 0
var _rev := 0
var _ingredients := 0
var _need := 1
var _mill_game := false


func _ready() -> void:
	# Run before WorldView follow so this frame's offset is the one it adds.
	process_priority = -10
	_build_layer()


func set_shake_enabled(on: bool) -> void:
	strength = 1.0 if on else 0.0
	if strength <= 0.0:
		_offset = Vector2.ZERO
		_push_rig()


func pickup(at: Vector2, text: String = "+1") -> void:
	_fire(TRAUMA_SMALL, at, text, Color("7bed9f"))


func adopt(at: Vector2) -> void:
	_fire(TRAUMA_MEDIUM, at, "Adopt", Color("7bed9f"))


func port_used(at: Vector2, home: bool) -> void:
	_fire(TRAUMA_MEDIUM, at, "Home" if home else "Port", Color("70a1ff"))


func camp_clear(at: Vector2) -> void:
	_fire(TRAUMA_MEDIUM, at, "Clear", Color("ffd700"))


func minigame_hit(at: Vector2) -> void:
	_fire(TRAUMA_SMALL, at, "+1", Color("7bed9f"))


func minigame_fail(at: Vector2) -> void:
	_fire(TRAUMA_SMALL, at, "Nope", Color("ff6b6b"))


func apply_shake_offset(camera_position: Vector2) -> Vector2:
	# CameraRig.follow already adds shake_offset. Adding it here would double.
	if _rig_connected:
		return camera_position
	return camera_position + _offset


func reset_track() -> void:
	_track = false
	_pid = ""
	_mini = false
	_orbs = {}
	_breeders = {}
	_mills = {}


func note_snapshot(snap: Dictionary, player_id: String) -> void:
	var me := _player(snap, player_id)
	if player_id == "" or player_id == "spectator" or me.is_empty() or bool(me.get("eliminated", false)):
		_track = false
		_pid = player_id
		return
	if not _track or player_id != _pid:
		_remember(snap, me, player_id)
		return
	var pos := Vector2(float(me.get("x", 0.0)), float(me.get("y", 0.0)))
	var ports := int(me.get("port_charges", me.get("portCharges", 0)))
	var homes := int(me.get("shelter_port_charges", me.get("shelterPortCharges", 0)))
	if ports < _ports:
		port_used(pos, false)
	if homes < _homes:
		port_used(pos, true)
	var orbs := _orb_map(snap)
	var reach := GameConstants.VAN_FIXED_RADIUS + GameConstants.GROWTH_ORB_RADIUS + ORB_SLACK
	for id in _orbs.keys():
		if orbs.has(id):
			continue
		var rec: Dictionary = _orbs[id]
		var at: Vector2 = rec.get("at", pos)
		if pos.distance_to(at) <= reach:
			pickup(at, _orb_text(int(rec.get("kind", 0))))
	var mine := _mini_of(snap, player_id)
	var breeders := _breeder_map(snap)
	var mills := _mill_map(snap)
	if _mini and mine.is_empty():
		if _mill_game:
			if mills.size() < _mills.size():
				camp_clear(pos)
		elif not _restored_camp(pos, breeders):
			camp_clear(pos)
	elif _mini and not mine.is_empty():
		_note_minigame(pos, me, mine)
	_remember(snap, me, player_id)


func _process(dt: float) -> void:
	var real_dt := dt / maxf(Engine.time_scale, 0.0001)
	if trauma > 0.0:
		trauma = maxf(trauma - decay * real_dt, 0.0)
		if trauma <= 0.0:
			trauma = 0.0
			_offset = Vector2.ZERO
		else:
			var shake := trauma * trauma * strength
			_t += real_dt * 30.0
			_offset = Vector2(max_offset.x * shake * _axis(0.0, _t), max_offset.y * shake * _axis(1.3, _t))
	_push_rig()


func _fire(amount: float, at: Vector2, text: String, color: Color) -> void:
	_build_layer()
	events_fired += 1
	trauma = clampf(trauma + amount, 0.0, 1.0)
	_pop_at(text, color, at)
	_try_flash(color)


func _note_minigame(pos: Vector2, me: Dictionary, mine: Dictionary) -> void:
	var rescued := int(mine.get("rescued", 0))
	var rev := int(mine.get("ui_rev", 0))
	var ing := _list_count(mine.get("ingredients", []))
	var money := int(me.get("money", me.get("rt", 0)))
	if rescued > _rescued:
		minigame_hit(pos)
	elif ing > _ingredients:
		pass
	elif money < _money:
		minigame_fail(pos)
	elif _need > 1 and _ingredients >= _need and ing == 0:
		minigame_fail(pos)
	elif rev > _rev:
		minigame_fail(pos)


func _restored_camp(pos: Vector2, breeders: Dictionary) -> bool:
	for id in breeders.keys():
		if _breeders.has(id):
			continue
		var at: Vector2 = breeders[id]
		if pos.distance_to(at) <= RETREAT_RADIUS:
			return true
	return false


func _remember(snap: Dictionary, me: Dictionary, player_id: String) -> void:
	_track = true
	_pid = player_id
	_ports = int(me.get("port_charges", me.get("portCharges", 0)))
	_homes = int(me.get("shelter_port_charges", me.get("shelterPortCharges", 0)))
	_money = int(me.get("money", me.get("rt", 0)))
	_orbs = _orb_map(snap)
	_breeders = _breeder_map(snap)
	_mills = _mill_map(snap)
	var mine := _mini_of(snap, player_id)
	_mini = not mine.is_empty()
	_rescued = int(mine.get("rescued", 0))
	_rev = int(mine.get("ui_rev", 0))
	_ingredients = _list_count(mine.get("ingredients", []))
	_need = maxi(1, int(mine.get("ingredient_count", 1)))
	_mill_game = bool(mine.get("is_mill", false))


func _push_rig() -> void:
	_rig_connected = false
	var host := get_parent()
	if host == null:
		return
	var rig = host.get("_cam_rig")
	if rig != null and rig.has_method("set_shake_offset"):
		rig.set_shake_offset(_offset)
		_rig_connected = true
		return
	for child in host.get_children():
		if child == self or not child.has_method("set_shake_offset"):
			continue
		child.set_shake_offset(_offset)
		_rig_connected = true
		return


func _build_layer() -> void:
	if _pop != null:
		return
	_layer = CanvasLayer.new()
	_layer.name = "Juice"
	_layer.layer = 40
	add_child(_layer)
	_flash = ColorRect.new()
	_flash.name = "Flash"
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.color = Color(1, 1, 1, 0)
	_layer.add_child(_flash)
	_pop = Label.new()
	_pop.name = "Pop"
	_pop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pop.scale = Vector2.ONE
	_pop.modulate = Color(1, 1, 1, 0)
	_pop.add_theme_font_size_override("font_size", 28)
	_pop.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_pop.add_theme_constant_override("outline_size", 6)
	_pop.z_index = 2
	_layer.add_child(_pop)


func _pop_at(text: String, color: Color, at: Vector2) -> void:
	if _pop == null:
		return
	if _pop_tween != null and _pop_tween.is_valid():
		_pop_tween.kill()
	_pop_gen += 1
	var gen := _pop_gen
	_pop.text = text if text != "" else "+"
	_pop.add_theme_color_override("font_color", color)
	_pop.reset_size()
	_pop.pivot_offset = _pop.size * 0.5
	_pop.position = _screen_point(at) - _pop.pivot_offset
	_pop.scale = Vector2(1.28, 0.74)
	_pop.modulate = Color(1, 1, 1, 1)
	var rise := _pop.position.y - 42.0
	_pop_tween = create_tween()
	_pop_tween.set_ignore_time_scale(true)
	_pop_tween.set_parallel(true)
	_pop_tween.tween_property(_pop, "scale", Vector2.ONE, POP_TIME).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_pop_tween.tween_property(_pop, "position:y", rise, 0.32).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_pop_tween.tween_property(_pop, "modulate:a", 0.0, 0.32).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_pop_tween.finished.connect(_rest_pop.bind(gen), CONNECT_ONE_SHOT)


func _rest_pop(gen: int) -> void:
	if gen != _pop_gen or _pop == null:
		return
	_pop.scale = Vector2.ONE


func _try_flash(color: Color) -> void:
	if _flash == null:
		return
	var now := Time.get_ticks_msec() / 1000.0
	var keep: Array[float] = []
	for t in _flash_times:
		if now - t < 1.0:
			keep.append(t)
	if keep.size() >= FLASH_CAP:
		_flash_times = keep
		return
	keep.append(now)
	_flash_times = keep
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_flash.color = Color(color.r, color.g, color.b, 0.22)
	_flash_tween = create_tween()
	_flash_tween.set_ignore_time_scale(true)
	_flash_tween.tween_property(_flash, "color:a", 0.0, FLASH_TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _screen_point(world_at: Vector2) -> Vector2:
	var size := Vector2(1280, 720)
	var vp := get_viewport()
	if vp != null:
		size = vp.get_visible_rect().size
	var drift := Vector2(randf_range(-16.0, 16.0), randf_range(-6.0, 6.0))
	var host := get_parent()
	var cam: Camera2D = null
	if host != null:
		var maybe = host.get("camera")
		if maybe is Camera2D:
			cam = maybe
		if cam == null:
			cam = host.get_node_or_null("Camera2D") as Camera2D
	if cam == null:
		return size * 0.5 + Vector2(0, -36) + drift
	var zx := cam.zoom.x if cam.zoom.x != 0.0 else 1.0
	var zy := cam.zoom.y if cam.zoom.y != 0.0 else 1.0
	var screen := (world_at - cam.global_position) * Vector2(zx, zy) + size * 0.5
	screen.x = clampf(screen.x, 28.0, maxf(28.0, size.x - 28.0))
	screen.y = clampf(screen.y, 72.0, maxf(72.0, size.y - 72.0))
	return screen + Vector2(0, -34) + drift


func _axis(seed: float, t: float) -> float:
	return 0.6 * sin(t * 1.7 + seed) + 0.4 * sin(t * 2.3 + seed * 2.0)


func _player(snap: Dictionary, player_id: String) -> Dictionary:
	for p in snap.get("players", []):
		if typeof(p) == TYPE_DICTIONARY and str(p.get("id", "")) == player_id:
			return p
	return {}


func _mini_of(snap: Dictionary, player_id: String) -> Dictionary:
	var games = snap.get("breeder_minigames", {})
	if typeof(games) != TYPE_DICTIONARY:
		return {}
	var raw = games.get(player_id, {})
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	return raw


func _orb_map(snap: Dictionary) -> Dictionary:
	var out := {}
	for u in snap.get("pickups", []):
		if typeof(u) != TYPE_DICTIONARY:
			continue
		var kind := int(u.get("type", -1))
		if kind == GameConstants.PICKUP_BREEDER:
			continue
		var id := str(u.get("id", ""))
		if id == "":
			continue
		out[id] = {"at": Vector2(float(u.get("x", 0.0)), float(u.get("y", 0.0))), "kind": kind}
	return out


func _breeder_map(snap: Dictionary) -> Dictionary:
	var out := {}
	for u in snap.get("pickups", []):
		if typeof(u) != TYPE_DICTIONARY:
			continue
		if int(u.get("type", -1)) != GameConstants.PICKUP_BREEDER:
			continue
		var id := str(u.get("id", ""))
		if id == "":
			continue
		out[id] = Vector2(float(u.get("x", 0.0)), float(u.get("y", 0.0)))
	return out


func _mill_map(snap: Dictionary) -> Dictionary:
	var out := {}
	for m in snap.get("breeder_shelters", []):
		if typeof(m) != TYPE_DICTIONARY:
			continue
		var id := str(m.get("id", ""))
		if id != "":
			out[id] = true
	return out


func _orb_text(kind: int) -> String:
	match kind:
		GameConstants.PICKUP_GROWTH:
			return "+Size"
		GameConstants.PICKUP_SPEED:
			return "Speed"
		GameConstants.PICKUP_PORT:
			return "+Port"
		GameConstants.PICKUP_SHELTER_PORT:
			return "+Home"
		_:
			return "+1"


func _list_count(value) -> int:
	if value is Array:
		return value.size()
	if value is PackedStringArray:
		return value.size()
	return 0

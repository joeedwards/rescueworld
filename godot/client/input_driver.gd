extends Node
class_name ClientInputDriver
## 8-direction digital input for the rescue van.
## WASD and the arrow keys. Opposing keys cancel, adjacent keys combine,
## matching server/src applyInput and client/src/main.ts onKeyDown.
## There is no click-to-move and no tap-to-destination.
##
## Where the flags go:
## - bind_world() calls GameWorld.set_input (godot/server/world.gd).
## - Under match_session.gd, that node already sends the same bitmask with
##   rpc_input, so this driver does not send a second packet.
## - With no server, drive_snapshot() moves one van inside a dictionary.
##   That preview does not adopt, rescue, or fight. See README.md.

var player_id: String = ""
var world: Object = null
var auto_tick: bool = false
var block_movement: bool = false
var flags: int = 0
var seq: int = 0
var prefer_local: bool = false
var driving_local: bool = false
var local_snap: Dictionary = {}

var _acc := 0.0
var _wind_acc := 0.0


func bind_world(next_world: Object, id: String, tick: bool = false) -> void:
	## tick=true calls tick_world at 25 Hz. Leave it false when match_session
	## (or any other host) already advances the world.
	world = next_world
	player_id = id
	auto_tick = tick
	prefer_local = false
	driving_local = false
	_acc = 0.0


func drive_snapshot(next_snap: Dictionary, id: String = "local") -> void:
	local_snap = next_snap
	player_id = id
	if not local_snap.has("vans"):
		local_snap["vans"] = [{
			"id": id,
			"x": GameConstants.MAP_WIDTH * 0.5,
			"y": GameConstants.MAP_HEIGHT * 0.5,
			"vx": 0.0,
			"vy": 0.0,
			"size": float(local_snap.get("size", GameConstants.INITIAL_SHELTER_SIZE)),
			"rt": int(local_snap.get("rt", 0)),
			"display_name": "You",
			"pets_inside_count": 0,
		}]
	if not local_snap.has("zone"):
		local_snap["zone"] = {
			"x": GameConstants.MAP_WIDTH * 0.5,
			"y": GameConstants.MAP_HEIGHT * 0.5,
			"radius": GameConstants.ADOPTION_ZONE_RADIUS,
		}
	if not local_snap.has("strays"):
		local_snap["strays"] = []
	if str(local_snap.get("season", "")) == "":
		local_snap["season"] = GameConstants.get_current_season()
	for v in local_snap.get("vans", []):
		if typeof(v) != TYPE_DICTIONARY:
			continue
		if not v.has("size"):
			v["size"] = local_snap.get("size", GameConstants.INITIAL_SHELTER_SIZE)
		if not v.has("rt"):
			v["rt"] = local_snap.get("rt", 0)
	world = null
	auto_tick = false
	driving_local = true
	prefer_local = true
	_present_local()


func note_server_snapshot() -> void:
	prefer_local = false
	driving_local = false


static func combine_drive_flags(keys: int, stick: int) -> int:
	# client/src/main.ts applyJoystickToInput returns early while hasMovementKeyDown.
	# A touch stick must not cancel WASD or the arrow keys.
	if keys != 0:
		return keys
	return stick


func movement_flags() -> int:
	# Touch screens and narrow windows do not turn this off. Desktop browsers
	# that report ontouchstart still drive with WASD and the arrows.
	if block_movement:
		return 0
	var vp := get_viewport()
	if vp != null:
		var focus := vp.gui_get_focus_owner()
		if (focus is LineEdit or focus is TextEdit) and focus.is_visible_in_tree():
			return 0
	var f := 0
	# Physical keys, same positions as the canvas KeyboardEvent.code (KeyW, ArrowUp).
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		f |= GameConstants.INPUT_LEFT
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		f |= GameConstants.INPUT_RIGHT
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		f |= GameConstants.INPUT_UP
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		f |= GameConstants.INPUT_DOWN
	return f


func _process(delta: float) -> void:
	flags = movement_flags()
	if world != null and player_id != "" and not prefer_local and world.has_method("set_input"):
		_push_world(delta)
		return
	if prefer_local and driving_local:
		_step_local(delta)
		return
	# match_session._send_input already rpcs this bitmask. Do not send it twice.
	if _session_owns_input():
		return
	_push_rpc()


func _session_owns_input() -> bool:
	var n: Node = self
	while n != null:
		if n.has_method("_send_input"):
			return true
		n = n.get_parent()
	return false


func _push_world(delta: float) -> void:
	seq += 1
	world.set_input(player_id, flags, seq)
	if not auto_tick or not world.has_method("tick_world"):
		return
	_acc += delta
	var steps := 0
	while _acc >= GameConstants.TICK_SEC and steps < 5:
		_acc -= GameConstants.TICK_SEC
		steps += 1
		world.tick_world()
	var view := get_parent()
	if view != null and view.has_method("apply_snapshot") and world.has_method("get_snapshot"):
		view.apply_snapshot(world.get_snapshot(), player_id)


func _push_rpc() -> bool:
	var host: Node = self
	while host != null and not host.has_method("rpc_input"):
		host = host.get_parent()
	if host == null:
		return false
	var mp := host.multiplayer
	if mp == null or mp.multiplayer_peer == null:
		return false
	if mp.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return false
	if mp.is_server():
		return false
	seq += 1
	host.rpc_id(1, "rpc_input", flags, seq)
	return true


func _step_local(delta: float) -> void:
	var van := _local_van()
	if van.is_empty():
		return
	_wind_acc += delta
	var bumps := 0
	while _wind_acc >= GameConstants.TICK_SEC and bumps < 5:
		_wind_acc -= GameConstants.TICK_SEC
		local_snap["tick"] = int(local_snap.get("tick", 0)) + 1
		bumps += 1
	if bumps == 5:
		_wind_acc = 0.0
	var dx := 0.0
	var dy := 0.0
	if flags & GameConstants.INPUT_LEFT:
		dx -= 1.0
	if flags & GameConstants.INPUT_RIGHT:
		dx += 1.0
	if flags & GameConstants.INPUT_UP:
		dy -= 1.0
	if flags & GameConstants.INPUT_DOWN:
		dy += 1.0
	var radius := GameConstants.VAN_FIXED_RADIUS
	if dx == 0.0 and dy == 0.0:
		van["vx"] = 0.0
		van["vy"] = 0.0
	else:
		var length := sqrt(dx * dx + dy * dy)
		var base := _local_speed(van)
		# Snapshot vx on the live server is units per tick. Store the same unit.
		var per_tick := base / float(GameConstants.TICK_RATE)
		van["vx"] = (dx / length) * per_tick
		van["vy"] = (dy / length) * per_tick
		var step := float(GameConstants.TICK_RATE) * delta
		van["x"] = clampf(float(van["x"]) + float(van["vx"]) * step, radius, GameConstants.MAP_WIDTH - radius)
		van["y"] = clampf(float(van["y"]) + float(van["vy"]) * step, radius, GameConstants.MAP_HEIGHT - radius)
	local_snap["size"] = van.get("size", local_snap.get("size", 1))
	local_snap["rt"] = int(van.get("rt", van.get("money", local_snap.get("rt", 0))))
	_present_local()


func _local_speed(van: Dictionary) -> float:
	# client/src/main.ts predictPlayerByDt. Underdog (1.1x) is not in the snapshot.
	var season := str(local_snap.get("season", GameConstants.get_current_season()))
	var base := GameConstants.SHELTER_SPEED
	if bool(van.get("van_speed", van.get("vanSpeedUpgrade", false))):
		base *= GameConstants.VAN_SPEED_MULT
	base *= float(GameConstants.SEASON_SPEED.get(season, 1.0))
	if season == "spring" and GameConstants.is_in_vegetation_patch(float(van.get("x", 0)), float(van.get("y", 0))):
		base *= GameConstants.SPRING_VEGETATION_SPEED
	if season == "fall":
		base *= GameConstants.get_wind_multiplier(int(local_snap.get("tick", 0)))
	var until := int(van.get("speed_boost_until", van.get("speedBoostUntil", 0)))
	if until > int(local_snap.get("tick", 0)):
		base *= GameConstants.SPEED_BOOST_MULTIPLIER
	return base


func _local_van() -> Dictionary:
	var vans: Array = local_snap.get("vans", [])
	for v in vans:
		if typeof(v) == TYPE_DICTIONARY and str(v.get("id", "")) == player_id:
			return v
	if not vans.is_empty() and typeof(vans[0]) == TYPE_DICTIONARY:
		return vans[0]
	return {}


func _present_local() -> void:
	var view := get_parent()
	if view != null and view.has_method("present_snapshot"):
		view.present_snapshot(local_snap, player_id)

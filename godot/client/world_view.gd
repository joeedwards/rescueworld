extends Node2D
## Gameplay view: 4800×4800 seasonal map, adoption zone, strays, vans, shelters.
## Ground patches follow client/src/main.ts paintGroundDecor / drawMapBackground.
## Vegetation uses GameConstants.is_in_vegetation_patch (shared/src/constants.ts).
## Van and shelter art follow drawPlayerShelter and drawShelter, simplified.
## Close strays are posed animals. Birds flap and hover even when still. Dogs and
## cats walk, rabbits hop, and the special stray sparkles. Still pets idle in
## place. Wandering strays past 500px are a 3×3 dot. The cull is the full camera
## view, not the HUD bars.
## The local van is predicted every frame. Other vans and strays interpolate
## across INTERP_BUFFER_MS. Driving follow matches CAMERA_SMOOTH 0.22 at 60 FPS.
## Spectators follow a living van (client/src/main.ts onKeyDown / handleObserverTapOnVan).
## Eliminated players pan with WASD, arrows, and drag (isPlayerObserver).

const UiStyle = preload("res://ui/ui_style.gd")
const HudScript := preload("res://client/gameplay_hud.gd")
const InputScript := preload("res://client/input_driver.gd")
const CameraRigScript := preload("res://client/camera_rig.gd")
const FeelScript := preload("res://client/game_feel.gd")
const StoryMap := preload("res://story/story_map.gd")

# client/src/main.ts strayDotColors. Cat, dog, bird, rabbit, special.
const PET_COLOR := [
	Color("d4a574"),
	Color("a0785a"),
	Color("7ec8e3"),
	Color("d4b896"),
	Color("ffd700"),
]
const SEASON_BG := {
	"winter": Color("b8cce0"),
	"spring": Color("2d7a2d"),
	"summer": Color("5a7a3d"),
	"fall": Color("4a6b3d"),
}
const SEASON_DOT := {
	"winter": Color(1, 1, 1, 0.5),
	"spring": Color(1, 1, 1, 0.3),
	"summer": Color(1, 1, 200.0 / 255.0, 0.3),
	"fall": Color(1, 240.0 / 255.0, 220.0 / 255.0, 0.3),
}
const FLOWER_COLORS := [
	Color("ff69b4"), Color("ff6347"), Color("ffd700"), Color("da70d6"), Color("ffffff"),
]
const LEAF_COLORS := [
	Color("c0392b"), Color("e67e22"), Color("d4a017"), Color("b8860b"), Color("8B4513"),
]
const ROOM_FLOOR := {
	"kennel": Color("f5e6c8"),
	"medical": Color("e0f0f5"),
	"reception": Color("f0dbb8"),
	"corridor": Color("d9d0c4"),
	"grooming": Color("e6d8ef"),
	"catRoom": Color("fce4d6"),
	"birdRoom": Color("daf0e0"),
	"education": Color("e2e8f0"),
	"community": Color("fff5e0"),
	"breakRoom": Color("e8f5e8"),
}
const TIER_COLORS := [Color("888888"), Color("7bed9f"), Color("70a3ff"), Color("c77dff"), Color("ffd700")]
const DOT_SPACING := 36.0
const DOT_R := 1.8
# client/src/main.ts STRAY_PET_EMOJIS and STRAY_SPRITE_SIZE. Far LOD is a 3×3 rect.
const STRAY_ANIMALS := ["cat", "dog", "bird", "rabbit", "special"]
# client/src/main.ts CAMP_PET_EMOJIS. Cat, dog, rabbit, bird.
const CAMP_PETS := ["cat", "dog", "rabbit", "bird"]
const INTERP_BUFFER_MS := 100
const PLAYER_DISPLAY_SMOOTH := 0.2
const LOD_DIST_SQ := 500.0 * 500.0
const STRAY_SPRITE := 40.0
# client/src/main.ts handleObserverTapOnVan. Circle around the van center.
const VAN_TAP_RADIUS := 70.0
# client/src/main.ts OBSERVER_PAN_SPEED. Pixels per frame, not per second.
const OBSERVER_PAN_SPEED := 15.0

var snap: Dictionary = {}
var local_id: String = ""
var cam_pos := Vector2(GameConstants.MAP_WIDTH * 0.5, GameConstants.MAP_HEIGHT * 0.5)
var drag_offset := Vector2.ZERO
var dragging := false
var boss: Dictionary = {}
var camera: Camera2D
var _cam_rig = CameraRigScript.new()

var _hud: CanvasLayer
var _input: Node
var _follow_id := ""
var _cam_snapped := false
var _last_follow := Vector2.ZERO
var _have_follow := false
# Full spectator (local id "spectator"). Index matches observerFollowIndex.
var _spec_index := 0
var _spec_free := false
var _spec_followed_id := ""
var _spec_cam := Vector2(GameConstants.MAP_WIDTH * 0.5, GameConstants.MAP_HEIGHT * 0.5)
var _elim_cam := Vector2.ZERO
var _elim_ready := false
var _elim_dragging := false
var _touch_origin := Vector2.ZERO
var _touch_last := Vector2.ZERO
var _touching := false
var _ignore_mouse_until := 0
var _facing: Dictionary = {}
var _door: Dictionary = {}
var _event_tex: Texture2D
var _mill_tex: Texture2D
var _snow: Array = []
var _leaves: Array = []
var _weather_rng := RandomNumberGenerator.new()
var _net := false
var _move_flags := 0
var _pred := Vector2.ZERO
var _disp := Vector2.ZERO
var _pred_ok := false
var _local_frozen := false
var _srv_pos := Vector2.ZERO
var _srv_vel := Vector2.ZERO
var _srv_msec := 0
var _bodies: Dictionary = {}
var _pets_motion: Dictionary = {}
var _stray_tex: Array[Texture2D] = []
var _camp_pet_tex: Dictionary = {}
# client/src/main.ts triggerAdoptionAnimation. 2500ms walk, 150ms stagger.
const ADOPTION_ANIM_MS := 2500
const ADOPTION_STAGGER_MS := 150
const ADOPT_LOOKS := [
	{"skin": Color("f5d5b8"), "skin_edge": Color("c8a888"), "hair": Color("6a4030"), "cloth": Color("d4784a"), "cloth_edge": Color("b05830")},
	{"skin": Color("f0c8a0"), "skin_edge": Color("c8a080"), "hair": Color("4a3020"), "cloth": Color("5a8ab0"), "cloth_edge": Color("3a6a90")},
	{"skin": Color("c89060"), "skin_edge": Color("a07048"), "hair": Color("2a1a10"), "cloth": Color("7a5a9a"), "cloth_edge": Color("5a3a7a")},
	{"skin": Color("a06838"), "skin_edge": Color("805028"), "hair": Color("1a1010"), "cloth": Color("c85050"), "cloth_edge": Color("a03030")},
	{"skin": Color("704020"), "skin_edge": Color("503010"), "hair": Color("0a0808"), "cloth": Color("4aaa70"), "cloth_edge": Color("2a8a50")},
	{"skin": Color("4a2a10"), "skin_edge": Color("3a1a08"), "hair": Color("050404"), "cloth": Color("e0a040"), "cloth_edge": Color("c08020")},
	{"skin": Color("d4a878"), "skin_edge": Color("b08858"), "hair": Color("8a6040"), "cloth": Color("6080c0"), "cloth_edge": Color("4060a0")},
	{"skin": Color("e8c498"), "skin_edge": Color("c0a070"), "hair": Color("c89050"), "cloth": Color("50b0a0"), "cloth_edge": Color("309080")},
]
var _adopt_anims: Array = []
var _last_van_pets: Array = []
var _last_shelter_pets: Array = []
var _last_adoptions := -1
var _adopt_rng := RandomNumberGenerator.new()
var _camp_local: Dictionary = {}
# Presentation only. The sim still assigns the pet on the pickup tick.
const BOARD_ANIM_MS := 800
var _board_anims: Array = []
var _board_ready := false
var _outdoor_mem: Dictionary = {}
var _carried_mem: Dictionary = {}
var _carried_known_mem: Dictionary = {}
var _carry_count_mem: Dictionary = {}
# Drawn spoke angle. 0 while the van is still, rolling while it moves.
var _wheel_roll: Dictionary = {}
var _wheel_shown: Dictionary = {}
# Driver lean. An impulse from the van's velocity change, then a spring back to
# the seat. Constant speed does not keep it moving.
const DRIVER_OMEGA := 10.5
const DRIVER_ZETA := 0.45
const DRIVER_KICK := 4.0
const DRIVER_ANG_KICK := 0.04
const DRIVER_MAX_OFFSET := 2.6
const DRIVER_MAX_ANGLE := 0.3
var _driver_vel: Dictionary = {}
var _driver_face: Dictionary = {}
var _driver_lean: Dictionary = {}
var _driver_lean_v: Dictionary = {}
var _driver_ang: Dictionary = {}
var _driver_ang_v: Dictionary = {}


func _ready() -> void:
	camera = get_node_or_null("Camera2D") as Camera2D
	if camera == null:
		camera = Camera2D.new()
		camera.name = "Camera2D"
		add_child(camera)
	camera.enabled = true
	camera.position = cam_pos
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_event_tex = _load_public("adoption-event-transparent.png")
	_mill_tex = _load_public("breeder-mill.png")
	_stray_tex.clear()
	for animal in STRAY_ANIMALS:
		var loaded := load("res://client/strays/%s.png" % animal)
		_stray_tex.append(loaded as Texture2D)
	_init_weather()
	if has_node("GameplayHud"):
		_hud = get_node("GameplayHud")
	else:
		_hud = HudScript.new()
		_hud.name = "GameplayHud"
		add_child(_hud)
	if has_node("InputDriver"):
		_input = get_node("InputDriver")
	else:
		_input = InputScript.new()
		_input.name = "InputDriver"
		add_child(_input)
	if not has_node("GameFeel"):
		var feel := FeelScript.new()
		feel.name = "GameFeel"
		add_child(feel)


func apply_snapshot(next_snap: Dictionary, player_id: String) -> void:
	# Networked matches arrive at the server tick (25 Hz). Mark them so the
	# draw path predicts and interpolates instead of sitting on this pose.
	_net = true
	if _input != null and _input.has_method("note_server_snapshot"):
		_input.note_server_snapshot()
	present_snapshot(next_snap, player_id)
	if _input != null:
		_input.block_movement = bool(snap.get("match_over", false))


func present_snapshot(next_snap: Dictionary, player_id: String) -> void:
	var id_changed := player_id != local_id
	snap = _normalize(next_snap) if _needs_normalize(next_snap) else next_snap
	if id_changed:
		_pred_ok = false
		_reset_observer_camera()
	local_id = player_id
	if not local_eliminated():
		_elim_ready = false
		_elim_dragging = false
	if _net:
		_ingest_motion()
	if local_id != _follow_id:
		_follow_id = local_id
		_cam_snapped = false
		_have_follow = false
	# First view of this player only records the van. Later snapshots match
	# the canvas check: totalAdoptions rose and pet ids left the van or shelter.
	if id_changed:
		_baseline_adoption_track()
		_baseline_board()
	else:
		_sync_adoption_anims()
		_sync_board_anims()
	if _hud != null and _hud.has_method("update_from"):
		_hud.update_from(snap, local_id)
	var feel := get_node_or_null("GameFeel")
	if feel != null and feel.has_method("note_snapshot"):
		feel.note_snapshot(snap, local_id)
	queue_redraw()


func apply_boss(state: Dictionary) -> void:
	boss = state
	queue_redraw()


func _process(delta: float) -> void:
	if _net:
		_advance_local(delta)
	step_wheels(delta)
	step_driver(delta)
	_follow_camera(delta)
	_step_weather(delta)
	queue_redraw()


func _follow_camera(delta: float) -> void:
	# client/src/main.ts getCamera: a full spectator follows one living van,
	# and an eliminated player pans a free camera. Driving keeps the path below.
	if local_id == "spectator":
		_spectator_camera()
		return
	if local_eliminated():
		_eliminated_camera()
		return
	# client/src/main.ts getCamera clamps the view (px - h/2), not the pan offset.
	# Clamping drag_offset every frame baked the map edge into the offset, so the
	# van stayed on the bottom of the screen — inside the 72px bar — while driving
	# up and after a home port. The bar is an overlay. It is not a world position.
	var follow := _follow_point()
	var jumped := _have_follow and follow.distance_to(_last_follow) > 300.0
	_last_follow = follow
	_have_follow = true
	if jumped:
		# jump > 300 while porting: clear the pan and drop cameraSmoothed so the
		# next frame is already on the shelter. client/src/main.ts ~3734.
		drag_offset = Vector2.ZERO
	var target := _clamp_cam(follow + drag_offset)
	var limits := _cam_limits()
	if jumped or (_player_present() and not _cam_snapped):
		cam_pos = _cam_rig.snap(target, limits)
		_cam_snapped = true
	else:
		# Same feel as CAMERA_SMOOTH 0.22 at 60 FPS, using 1 - exp(-rate * dt).
		cam_pos = _cam_rig.follow(target, delta, limits)
	if camera != null:
		camera.position = cam_pos


func _unhandled_input(event: InputEvent) -> void:
	# Spectating and eliminated observing never drive. Left click stays free
	# for the left-half stick in match_session while actually playing.
	if local_id == "spectator":
		_spectator_input(event)
		return
	if local_eliminated():
		_eliminated_input(event)
		return
	# Grab the map. Double-click clears the offset. This is not click-to-move.
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT or mb.button_index == MOUSE_BUTTON_MIDDLE:
			dragging = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_LEFT and mb.double_click and mb.pressed:
			drag_offset = Vector2.ZERO
	elif event is InputEventMouseMotion and dragging:
		var motion := event as InputEventMouseMotion
		var zoom := 1.0
		if camera != null and camera.zoom.x != 0.0:
			zoom = camera.zoom.x
		drag_offset -= motion.relative / zoom
		# client/src/main.ts applyPanDelta. Only a real pan changes the offset.
		_clamp_drag(_follow_point())


func _draw() -> void:
	var story_beat := str(snap.get("solo_beat", ""))
	if int(snap.get("solo_chapter", 1)) >= 2 and story_beat != "" and story_beat != "bridge":
		StoryMap.paint(self, snap)
		return
	var season := _season()
	var bg: Color = SEASON_BG.get(season, Color("5a7a3d"))
	draw_rect(Rect2(0, 0, GameConstants.MAP_WIDTH, GameConstants.MAP_HEIGHT), bg)
	_draw_ground(season, _view_rect())
	_draw_zones()
	for u in snap.get("pickups", []):
		if typeof(u) == TYPE_DICTIONARY:
			_draw_pickup(u)
	for shelter in snap.get("shelters", []):
		if typeof(shelter) == TYPE_DICTIONARY:
			_draw_shelter(shelter)
	for mill in snap.get("breeder_shelters", []):
		if typeof(mill) == TYPE_DICTIONARY:
			_draw_mill(mill)
	for ev in snap.get("adoption_events", []):
		if typeof(ev) == TYPE_DICTIONARY:
			_draw_event(ev)
	if not boss.is_empty() and bool(boss.get("active", false)):
		_draw_boss()
	for pet in snap.get("pets", []):
		if typeof(pet) == TYPE_DICTIONARY:
			_draw_stray(pet)
	_draw_stray_rings()
	var players: Array = snap.get("players", [])
	var ordered: Array = players.duplicate()
	ordered.sort_custom(func(a, b):
		return float(a.get("size", 0)) < float(b.get("size", 0))
	)
	for p in ordered:
		if typeof(p) == TYPE_DICTIONARY:
			_draw_van(p)
	# triggerAdoptionAnimation walk-away. Drawn in world space, same as the canvas.
	_draw_adoption_anims()
	# Stray boarding. The pet is already out of the outdoor list; this keeps it
	# on screen while it hops into the rear doors.
	_draw_board_anims()
	_draw_weather(season)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _needs_normalize(raw: Dictionary) -> bool:
	if raw.has("players"):
		return false
	return raw.has("vans") or raw.has("strays") or raw.has("zone") or raw.has("rt") or raw.has("size")


func _normalize(raw: Dictionary) -> Dictionary:
	var out := raw.duplicate(true)
	if not out.has("players"):
		var players: Array = []
		for v in out.get("vans", []):
			if typeof(v) != TYPE_DICTIONARY:
				continue
			var p: Dictionary = (v as Dictionary).duplicate()
			if not p.has("money"):
				p["money"] = p.get("rt", out.get("rt", 0))
			if not p.has("size"):
				p["size"] = out.get("size", GameConstants.INITIAL_SHELTER_SIZE)
			if not p.has("pets_inside_count"):
				p["pets_inside_count"] = _pets_in(p)
			if not p.has("display_name"):
				p["display_name"] = str(p.get("name", p.get("id", "")))
			players.append(p)
		out["players"] = players
		if players.is_empty() and (out.has("size") or out.has("rt")):
			out["players"] = [{
				"id": "local",
				"x": GameConstants.MAP_WIDTH * 0.5,
				"y": GameConstants.MAP_HEIGHT * 0.5,
				"size": out.get("size", 1),
				"money": out.get("rt", 0),
				"display_name": "You",
				"pets_inside_count": 0,
			}]
	if not out.has("pets"):
		var pets: Array = []
		for s in out.get("strays", []):
			if typeof(s) != TYPE_DICTIONARY:
				continue
			var pet: Dictionary = (s as Dictionary).duplicate()
			if not pet.has("pet_type"):
				pet["pet_type"] = int(pet.get("petType", pet.get("type", 0)))
			pets.append(pet)
		out["pets"] = pets
	if not out.has("adoption_zones"):
		if out.has("zone"):
			var z = out["zone"]
			out["adoption_zones"] = z if z is Array else [z]
		elif out.has("zones"):
			out["adoption_zones"] = out["zones"]
	if str(out.get("season", "")) == "":
		out["season"] = GameConstants.get_current_season()
	return out


func _draw_zones() -> void:
	var zones: Array = snap.get("adoption_zones", [])
	if zones.is_empty():
		zones = [{
			"x": GameConstants.MAP_WIDTH * 0.5,
			"y": GameConstants.MAP_HEIGHT * 0.5,
			"radius": GameConstants.ADOPTION_ZONE_RADIUS,
		}]
	for zone in zones:
		if typeof(zone) != TYPE_DICTIONARY:
			continue
		var c := Vector2(_num(zone, "x", GameConstants.MAP_WIDTH * 0.5), _num(zone, "y", GameConstants.MAP_HEIGHT * 0.5))
		var r := _num(zone, "radius", GameConstants.ADOPTION_ZONE_RADIUS)
		if r <= 0.0:
			r = GameConstants.ADOPTION_ZONE_RADIUS
		if _offscreen(c, r + 40.0):
			continue
		# drawAdoptionZone: filled square, dashed green stroke, not a circle.
		var rect := Rect2(c.x - r, c.y - r, r * 2.0, r * 2.0)
		draw_rect(rect, Color(74.0 / 255.0, 124.0 / 255.0, 89.0 / 255.0, 0.2))
		_draw_dashed_rect(rect, Color(123.0 / 255.0, 237.0 / 255.0, 159.0 / 255.0, 0.6), 4.0, 8.0, 8.0)
		_draw_centered("ADOPTION CENTER", c + Vector2(0, -r - 8.0), 16, Color("7bed9f"))
		_draw_centered("Bring pets here to adopt out", c + Vector2(0, 6.0), 14, Color("7bed9f"))


func _draw_pickup(u: Dictionary) -> void:
	var c := Vector2(_num(u, "x"), _num(u, "y"))
	var t := int(u.get("type", 0))
	if t == GameConstants.PICKUP_BREEDER:
		# drawBreederCamp: tent, cages, fence, level badge, LvN ~RT label.
		if _offscreen(c, 80.0):
			return
		_draw_breeder_camp(c, int(u.get("level", 1)))
		return
	if _offscreen(c, 40.0):
		return
	# client/src/main.ts drawPickup. Same words and colors. The marker stays a
	# circle (the live power-up) and carries an icon plus the canvas label.
	var marker := pickup_marker(t)
	var radius := GameConstants.GROWTH_ORB_RADIUS
	draw_circle(c, radius, marker.fill)
	_draw_pickup_icon(c, str(marker.icon))
	draw_arc(c, radius, 0.0, TAU, 28, marker.stroke, 2.5)
	var baseline := c + Vector2(0.0, radius + 14.0)
	for nudge in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)]:
		_draw_centered(str(marker.label), baseline + nudge, 12, Color(0, 0, 0, 0.8))
	_draw_centered(str(marker.label), baseline, 12, Color.WHITE)


func _draw_breeder_camp(origin: Vector2, level: int) -> void:
	for op in breeder_camp_draw_ops(level, origin):
		_exec_draw_op(op)


func breeder_camp_draw_ops(level: int, origin: Vector2 = Vector2.ZERO) -> Array:
	var out: Array = []
	for op in _camp_local_ops(level):
		out.append(_offset_draw_op(op, origin))
	return out


func breeder_camp_summary(level: int) -> Dictionary:
	var summary := {
		"level": clampi(level, 1, 20),
		"pink_circle": false,
		"tent": false,
		"cages": 0,
		"pets": 0,
		"fence": false,
		"badge": "",
		"label": "",
		"mill_png": false,
	}
	for op in breeder_camp_draw_ops(level):
		var role := str(op.get("role", ""))
		if role == "tent":
			summary.tent = true
		elif role == "cage":
			summary.cages += 1
		elif role == "pet":
			summary.pets += 1
		elif role == "fence":
			summary.fence = true
		elif role == "badge" and str(op.get("op", "")) == "text":
			summary.badge = str(op.get("text", ""))
		elif role == "label":
			summary.label = str(op.get("text", ""))
		if str(op.get("op", "")) == "circle" and float(op.get("r", 0.0)) >= 14.0:
			summary.pink_circle = true
		if str(op.get("animal", "")) == "breeder-mill.png" or bool(op.get("mill_png", false)):
			summary.mill_png = true
	return summary


func _camp_rt_label(level: int) -> String:
	# client/src/main.ts drawBreederCamp live overlay.
	var base_pets := 3 + mini(2, int(floor(float(level) / 2.0)))
	var pet_count := mini(base_pets + int(floor(float(level) / 2.0)), 8)
	var ingredient := 1
	var avg := 8
	if level >= 10:
		ingredient = 4
		avg = 13
	elif level >= 6:
		ingredient = 3
		avg = 11
	elif level >= 3:
		ingredient = 2
	return "Lv%d ~%dRT" % [level, pet_count * ingredient * avg]


func _camp_rng_next(state: Dictionary) -> float:
	var s := int(state.s)
	s = (s * 1103515245 + 12345) & 0x7fffffff
	state.s = s
	return float(s >> 16) / 32768.0


func _camp_local_ops(level: int) -> Array:
	var lv := clampi(level, 1, 20)
	if _camp_local.has(lv):
		return _camp_local[lv]
	var ops: Array = []
	var rng := {"s": (lv * 101) & 0x7fffffff}
	var camp_w := 110.0
	var camp_h := 80.0
	ops.append({
		"op": "round_rect",
		"rect": Rect2(-camp_w * 0.5, -camp_h * 0.5, camp_w, camp_h),
		"radius": 5.0,
		"fill": Color("3a2e20"),
		"stroke": Color("5a3a1a"),
		"width": 2.0,
		"role": "ground",
	})
	for _i in 4:
		var sx := -camp_w * 0.5 + 10.0 + _camp_rng_next(rng) * (camp_w - 20.0)
		var sy := -camp_h * 0.5 + 8.0 + _camp_rng_next(rng) * (camp_h - 16.0)
		ops.append({
			"op": "ellipse",
			"at": Vector2(sx, sy),
			"rx": 4.0 + _camp_rng_next(rng) * 5.0,
			"ry": 3.0 + _camp_rng_next(rng) * 3.0,
			"rot": _camp_rng_next(rng) * 3.0,
			"color": Color(70.0 / 255.0, 40.0 / 255.0, 20.0 / 255.0, 0.25),
			"role": "dirt",
		})
	var breed_idx := int(floor(_camp_rng_next(rng) * float(CAMP_PETS.size()))) % CAMP_PETS.size()
	var breed_count := 2 + int(floor(_camp_rng_next(rng) * 3.0))
	var regular := mini(3, 1 + int(floor(float(lv) / 4.0)))
	var cage_w := 22.0
	var cage_h := 18.0
	var cage_pad := 4.0
	var total := 1 + regular
	var block_w := float(total) * (cage_w + cage_pad) - cage_pad
	var start_x := -block_w * 0.5
	var cage_y := -camp_h * 0.5 + 10.0
	ops.append({
		"op": "round_rect",
		"rect": Rect2(start_x - 4.0, cage_y - 4.0, block_w + 8.0, cage_h + 8.0),
		"radius": 2.0,
		"fill": Color("4a3828"),
		"stroke": Color("5a4030"),
		"width": 0.8,
		"role": "cage",
	})
	_append_camp_cage(ops, start_x, cage_y, cage_w, cage_h, CAMP_PETS[breed_idx], breed_count)
	for i in regular:
		var kx := start_x + float(i + 1) * (cage_w + cage_pad)
		var pet_idx := int(floor(_camp_rng_next(rng) * float(CAMP_PETS.size()))) % CAMP_PETS.size()
		_append_camp_cage(ops, kx, cage_y, cage_w, cage_h, CAMP_PETS[pet_idx], 1)
	var tent_y := 8.0
	ops.append({
		"op": "poly",
		"pts": PackedVector2Array([Vector2(-28, tent_y + 18), Vector2(0, tent_y - 14), Vector2(28, tent_y + 18)]),
		"fill": Color("c4a47a"),
		"stroke": Color("8a7050"),
		"width": 1.5,
		"role": "tent",
	})
	ops.append({
		"op": "poly",
		"pts": PackedVector2Array([Vector2(-9, tent_y + 18), Vector2(0, tent_y + 6), Vector2(9, tent_y + 18)]),
		"fill": Color("3a2a1a"),
		"role": "tent",
	})
	var post_x := -camp_w * 0.5 + 6.0
	while post_x < camp_w * 0.5 - 4.0:
		ops.append({"op": "rect", "rect": Rect2(post_x, -camp_h * 0.5, 2, 3), "fill": Color("6a4a28"), "role": "fence"})
		ops.append({"op": "rect", "rect": Rect2(post_x, camp_h * 0.5 - 3.0, 2, 3), "fill": Color("6a4a28"), "role": "fence"})
		post_x += 16.0
	var post_y := -camp_h * 0.5 + 6.0
	while post_y < camp_h * 0.5 - 4.0:
		ops.append({"op": "rect", "rect": Rect2(-camp_w * 0.5, post_y, 3, 2), "fill": Color("6a4a28"), "role": "fence"})
		ops.append({"op": "rect", "rect": Rect2(camp_w * 0.5 - 3.0, post_y, 3, 2), "fill": Color("6a4a28"), "role": "fence"})
		post_y += 16.0
	ops.append({
		"op": "dashed_rect",
		"rect": Rect2(-camp_w * 0.5 + 1.0, -camp_h * 0.5 + 1.0, camp_w - 2.0, camp_h - 2.0),
		"color": Color(100.0 / 255.0, 70.0 / 255.0, 40.0 / 255.0, 0.4),
		"width": 0.6,
		"dash": 3.0,
		"gap": 2.0,
		"role": "fence",
	})
	var badge_at := Vector2(camp_w * 0.5 - 6.0, -camp_h * 0.5 + 6.0)
	ops.append({
		"op": "round_rect",
		"rect": Rect2(badge_at.x - 10.0, badge_at.y - 8.0, 20, 16),
		"radius": 3.0,
		"fill": Color.WHITE,
		"stroke": Color("333333"),
		"width": 1.0,
		"role": "badge",
	})
	ops.append({
		"op": "text",
		"text": str(lv),
		"at": badge_at + Vector2(0, 4),
		"size": 11,
		"color": Color.BLACK,
		"role": "badge",
	})
	ops.append({
		"op": "text",
		"text": _camp_rt_label(lv),
		"at": Vector2(0, camp_h * 0.5 + 14.0),
		"size": 12,
		"color": Color("ff6b6b"),
		"role": "label",
	})
	_camp_local[lv] = ops
	return ops


func _append_camp_cage(ops: Array, x: float, y: float, w: float, h: float, animal: String, count: int) -> void:
	var breeding := count > 1
	ops.append({
		"op": "rect",
		"rect": Rect2(x, y, w, h),
		"fill": Color("4a3020") if breeding else Color("4a3828"),
		"stroke": Color(140.0 / 255.0, 70.0 / 255.0, 30.0 / 255.0, 0.8),
		"width": 1.2 if breeding else 1.0,
		"role": "cage",
	})
	var bars := 4 if breeding else 3
	for b in range(1, bars):
		var bx := x + float(b) * w / float(bars)
		ops.append({
			"op": "line",
			"a": Vector2(bx, y),
			"b": Vector2(bx, y + h),
			"color": Color(110.0 / 255.0, 60.0 / 255.0, 25.0 / 255.0, 0.5),
			"width": 0.6,
			"role": "cage",
		})
	var spots: Array = [Vector2(0.5, 0.5)]
	if count == 2:
		spots = [Vector2(0.35, 0.45), Vector2(0.65, 0.6)]
	elif count == 3:
		spots = [Vector2(0.25, 0.4), Vector2(0.6, 0.35), Vector2(0.45, 0.72)]
	elif count >= 4:
		spots = [Vector2(0.28, 0.3), Vector2(0.72, 0.3), Vector2(0.28, 0.72), Vector2(0.72, 0.72)]
	var side := 7.0 if count >= 4 else 8.0
	for i in spots.size():
		var spot: Vector2 = spots[i]
		var center := Vector2(x + w * spot.x, y + h * spot.y)
		ops.append({
			"op": "pet",
			"animal": animal,
			"rect": Rect2(center.x - side * 0.5, center.y - side * 0.5, side, side),
			"alpha": 0.7 - float(i) * 0.05,
			"role": "pet",
		})


func _offset_draw_op(op: Dictionary, origin: Vector2) -> Dictionary:
	var next: Dictionary = op.duplicate()
	if origin == Vector2.ZERO:
		return next
	if next.has("rect"):
		var rect: Rect2 = next.rect
		rect.position += origin
		next.rect = rect
	if next.has("at"):
		next.at = (next.at as Vector2) + origin
	if next.has("a"):
		next.a = (next.a as Vector2) + origin
		next.b = (next.b as Vector2) + origin
	if next.has("pts"):
		var moved := PackedVector2Array()
		for point in next.pts:
			moved.append((point as Vector2) + origin)
		next.pts = moved
	return next


func _exec_draw_op(op: Dictionary) -> void:
	match str(op.get("op", "")):
		"round_rect":
			var pts := _round_rect(op.rect, float(op.get("radius", 4.0)))
			if op.has("fill"):
				draw_colored_polygon(pts, op.fill)
			if op.has("stroke") and pts.size() > 1:
				var closed := pts.duplicate()
				closed.append(pts[0])
				draw_polyline(closed, op.stroke, float(op.get("width", 1.0)))
		"rect":
			draw_rect(op.rect, op.fill)
			if op.has("stroke"):
				draw_rect(op.rect, op.stroke, false, float(op.get("width", 1.0)))
		"poly":
			draw_colored_polygon(op.pts, op.fill)
			if op.has("stroke"):
				var outline: PackedVector2Array = op.pts
				if outline.size() > 1:
					var closed := outline.duplicate()
					closed.append(outline[0])
					draw_polyline(closed, op.stroke, float(op.get("width", 1.0)))
		"line":
			draw_line(op.a, op.b, op.color, float(op.get("width", 1.0)))
		"ellipse":
			_draw_ellipse(op.at, float(op.rx), float(op.ry), float(op.get("rot", 0.0)), op.color)
		"dashed_rect":
			_draw_dashed_rect(op.rect, op.color, float(op.get("width", 1.0)), float(op.get("dash", 3.0)), float(op.get("gap", 2.0)))
		"text":
			_draw_centered(str(op.text), op.at, int(op.get("size", 11)), op.color)
		"pet":
			var pet_rect: Rect2 = op.rect
			var alpha := float(op.get("alpha", 1.0))
			var animal := str(op.get("animal", "cat"))
			var tex := _camp_pet_texture(animal)
			if tex != null:
				draw_texture_rect(tex, pet_rect, false, Color(1, 1, 1, alpha))
			else:
				var fallback := _stray_texture(animal)
				if fallback != null:
					draw_texture_rect(fallback, pet_rect, false, Color(1, 1, 1, alpha))
				else:
					draw_circle(pet_rect.get_center(), minf(pet_rect.size.x, pet_rect.size.y) * 0.28, Color(PET_COLOR[0], alpha))


func stray_draw_list() -> Array:
	# Pets this frame will paint. Same predicate as _draw_stray.
	var out: Array = []
	for pet in snap.get("pets", []):
		if typeof(pet) != TYPE_DICTIONARY:
			continue
		var plan := stray_draw_plan(pet)
		if bool(plan.get("draw", false)):
			out.append(plan)
	return out


func stray_draw_plan(pet: Dictionary) -> Dictionary:
	# client/src/main.ts stray loop. Cull the raw snapshot point, then paint the
	# interpolated one. Still strays are the tile emoji at any distance. Only
	# wandering strays become the 3×3 dot past 500px from the camera center.
	var raw := Vector2(_num(pet, "x"), _num(pet, "y"))
	var drawn := _pet_draw_pos(pet)
	var show := _stray_in_view(pet, raw, drawn)
	var sprite := show and _stray_emoji(pet, drawn)
	return {
		"id": str(pet.get("id", "")),
		"draw": show,
		"sprite": sprite,
		"pos": drawn,
		"raw": raw,
	}


func _draw_stray(pet: Dictionary) -> void:
	var plan := stray_draw_plan(pet)
	if not bool(plan.get("draw", false)):
		return
	var c: Vector2 = plan.pos
	var typ := _pet_type(pet)
	var animal := stray_visual_id(typ)
	if not bool(plan.get("sprite", false)):
		var col: Color = PET_COLOR[posmod(typ, PET_COLOR.size())]
		draw_rect(Rect2(c.x - 1.5, c.y - 1.5, 3.0, 3.0), col)
		return
	var wandering := absf(_num(pet, "vx")) > 0.001 or absf(_num(pet, "vy")) > 0.001
	var clock := float(Time.get_ticks_msec()) * 0.001 + _stray_clock(str(pet.get("id", "")))
	var motion := stray_motion(animal, wandering, clock)
	var face := -1.0 if _num(pet, "vx") < -0.05 else 1.0
	_paint_stray(animal, c, motion, face)


func stray_motion(animal: String, wandering: bool, time_sec: float) -> Dictionary:
	# Local pose only. slide is always 0, so a waiting stray does not creep.
	var pose := {
		"gait": "idle",
		"wing": 0.0,
		"bob": 0.0,
		"leg": 0.0,
		"hop": 0.0,
		"tail": 0.0,
		"spin": 0.0,
		"breathe": 0.0,
		"slide": 0.0,
	}
	if animal == "bird":
		var flap := sin(time_sec * 14.0)
		pose.gait = "fly"
		pose.wing = flap * (1.05 if wandering else 0.85)
		pose.bob = sin(time_sec * 7.5) * (4.2 if wandering else 2.6)
		pose.tail = flap * 0.25
		return pose
	if animal == "special":
		pose.gait = "spark"
		pose.spin = time_sec * (2.4 if wandering else 1.2)
		pose.bob = sin(time_sec * (5.0 if wandering else 3.0)) * (3.0 if wandering else 1.2)
		pose.breathe = sin(time_sec * 4.0) * 0.08
		return pose
	if animal == "rabbit":
		var period := 0.42 if wandering else 0.85
		var lift := 12.0 if wandering else 3.2
		var u := fmod(time_sec, period) / period
		var hop := sin(u * PI)
		pose.gait = "hop" if wandering else "idle"
		pose.hop = hop
		pose.bob = -hop * lift
		pose.tail = hop * 0.3
		pose.breathe = (1.0 - hop) * 0.05
		return pose
	var rate := 9.0 if animal == "dog" else 8.2
	if wandering:
		var step := sin(time_sec * rate)
		pose.gait = "walk"
		pose.leg = step
		pose.bob = -absf(step) * 1.15
		pose.tail = sin(time_sec * rate * 0.5) * 0.4
		return pose
	pose.gait = "idle"
	pose.tail = sin(time_sec * 3.2) * 0.55
	pose.breathe = sin(time_sec * 2.4) * 0.07
	pose.bob = sin(time_sec * 2.4) * 0.45
	return pose


func _stray_clock(pet_id: String) -> float:
	var h := 0
	for i in pet_id.length():
		h = (h * 33 + pet_id.unicode_at(i)) & 0xFFFF
	return float(h % 628) / 100.0


func _paint_stray(animal: String, at: Vector2, motion: Dictionary, face: float) -> void:
	var bob := float(motion.get("bob", 0.0))
	var breathe := float(motion.get("breathe", 0.0))
	var lift := clampf(absf(bob) / 14.0, 0.0, 0.75)
	_draw_ellipse(at + Vector2(0.0, 13.0), 8.0 - lift * 2.0, 2.3, 0.0, Color(0, 0, 0, 0.2 * (1.0 - lift)))
	draw_set_transform(at + Vector2(0.0, bob), 0.0, Vector2(face * (1.0 + breathe * 0.35), 1.0 + breathe))
	match animal:
		"bird":
			_paint_bird(motion)
		"dog":
			_paint_dog(motion, false)
		"cat":
			_paint_dog(motion, true)
		"rabbit":
			_paint_rabbit(motion)
		_:
			_paint_special(motion)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _paint_bird(motion: Dictionary) -> void:
	var wing := float(motion.get("wing", 0.0))
	var shoulder := Vector2(-1.0, -1.0)
	_paint_wing(shoulder, -0.2 + wing, 14.0, Color("3d86a8"))
	draw_colored_polygon(PackedVector2Array([
		Vector2(-6.0, -1.0),
		Vector2(-14.0, -3.5 + wing * 2.0),
		Vector2(-13.0, 2.0),
		Vector2(-5.0, 2.0),
	]), Color("4a90b0"))
	_draw_ellipse(Vector2(0.5, 0.5), 8.2, 5.4, 0.0, Color("7ec8e3"))
	_draw_ellipse(Vector2(2.0, 2.0), 4.4, 2.5, 0.0, Color("e7f6fb"))
	_paint_wing(shoulder + Vector2(0.6, 0.4), 0.15 - wing, 12.5, Color("b7e4f4"))
	draw_circle(Vector2(7.2, -3.2), 4.3, Color("7ec8e3"))
	draw_colored_polygon(PackedVector2Array([
		Vector2(10.4, -3.4),
		Vector2(16.2, -2.2),
		Vector2(10.4, -1.0),
	]), Color("e0a040"))
	draw_circle(Vector2(8.4, -4.4), 1.15, Color("1c2430"))
	draw_circle(Vector2(8.75, -4.75), 0.4, Color.WHITE)
	if absf(float(motion.get("bob", 0.0))) < 2.4:
		draw_line(Vector2(1.5, 4.5), Vector2(1.2, 9.0), Color("c47a3a"), 1.3)
		draw_line(Vector2(4.5, 4.5), Vector2(4.8, 9.0), Color("c47a3a"), 1.3)
	else:
		draw_line(Vector2(3.0, 3.2), Vector2(1.0, 5.2), Color("c47a3a"), 1.3)


func _paint_wing(shoulder: Vector2, angle: float, length: float, color: Color) -> void:
	var dir := Vector2(cos(angle), sin(angle))
	var n := Vector2(-dir.y, dir.x)
	draw_colored_polygon(PackedVector2Array([
		shoulder,
		shoulder + dir * length + n * 3.4,
		shoulder + dir * length * 0.62 - n * 2.2,
	]), color)


func _paint_dog(motion: Dictionary, cat: bool) -> void:
	var swing := float(motion.get("leg", 0.0))
	var tail_a := float(motion.get("tail", 0.0))
	var coat := Color("d0894a") if cat else Color("a0785a")
	var shade := Color("8a4e28") if cat else Color("6b4630")
	if cat:
		var tail := Vector2(-8.0, -1.0)
		draw_line(tail, tail + Vector2(-6.0, -5.0 + tail_a * 4.0), shade, 1.8)
		draw_line(tail + Vector2(-6.0, -5.0 + tail_a * 4.0), tail + Vector2(-4.0 + tail_a * 3.0, -9.0), shade, 1.6)
	else:
		var dir := Vector2(cos(PI * 0.85 + tail_a), sin(PI * 0.15 + tail_a))
		draw_line(Vector2(-8.0, -1.0), Vector2(-8.0, -1.0) + dir * 9.0, shade, 2.3)
	draw_line(Vector2(-5.0, 3.0), Vector2(-5.0 - swing * 4.0, 12.0), shade, 2.5)
	draw_line(Vector2(4.5, 3.0), Vector2(4.5 + swing * 4.0, 12.0), shade, 2.5)
	_draw_ellipse(Vector2(0.0, 0.4), 9.0, 5.6, 0.0, coat)
	_draw_ellipse(Vector2(1.2, 2.2), 5.0, 2.4, 0.0, coat.lerp(Color.WHITE, 0.28))
	draw_circle(Vector2(8.0, -3.2), 4.7, coat)
	if cat:
		draw_colored_polygon(PackedVector2Array([
			Vector2(5.2, -6.2), Vector2(6.4, -12.0), Vector2(8.2, -6.0),
		]), coat)
		draw_colored_polygon(PackedVector2Array([
			Vector2(8.6, -6.4), Vector2(10.6, -12.2), Vector2(11.4, -5.6),
		]), coat)
	else:
		draw_colored_polygon(PackedVector2Array([
			Vector2(5.4, -6.6), Vector2(3.6, -1.5), Vector2(8.0, -3.0),
		]), shade)
	_draw_ellipse(Vector2(12.0, -1.6), 2.5, 1.7, 0.0, coat.lerp(Color.WHITE, 0.35))
	draw_circle(Vector2(13.8, -1.7), 0.85, Color("3a2a22"))
	draw_circle(Vector2(9.3, -4.3), 1.05, Color("1c1814"))
	draw_circle(Vector2(9.6, -4.6), 0.36, Color.WHITE)


func _paint_rabbit(motion: Dictionary) -> void:
	var hop := float(motion.get("hop", 0.0))
	var ear := hop * 0.55
	var fur := Color("f3d7b8")
	var inner := Color("f4b8c4")
	_draw_ellipse(Vector2(-2.2, 8.2), 4.6, 1.7 + (1.0 - hop) * 0.5, 0.0, Color("e7c4a4"))
	_draw_ellipse(Vector2(3.4, 8.4), 4.2, 1.7 + (1.0 - hop) * 0.4, 0.0, Color("e7c4a4"))
	draw_circle(Vector2(-8.2, 1.2), 2.3, Color.WHITE)
	_draw_ellipse(Vector2(0.4, 2.0), 8.2, 6.0 - hop * 1.3, 0.0, fur)
	draw_circle(Vector2(6.4, -2.6), 4.5, fur)
	draw_colored_polygon(PackedVector2Array([
		Vector2(4.2, -6.0),
		Vector2(2.4 - ear * 4.0, -17.0),
		Vector2(6.2, -6.2),
	]), fur)
	draw_colored_polygon(PackedVector2Array([
		Vector2(3.4, -7.2),
		Vector2(3.2 - ear * 2.0, -14.5),
		Vector2(5.2, -7.0),
	]), inner)
	draw_colored_polygon(PackedVector2Array([
		Vector2(7.6, -6.2),
		Vector2(8.8 + ear * 2.0, -17.4),
		Vector2(10.4, -5.8),
	]), fur)
	draw_circle(Vector2(7.8, -3.4), 1.05, Color("3a2a22"))
	draw_circle(Vector2(8.1, -3.7), 0.35, Color.WHITE)
	draw_circle(Vector2(10.6, -1.6), 0.7, Color("e07a8a"))


func _paint_special(motion: Dictionary) -> void:
	var spin := float(motion.get("spin", 0.0))
	draw_colored_polygon(_star_pts(Vector2.ZERO, 12.0, 5.2, spin), Color("ffd700"))
	draw_colored_polygon(_star_pts(Vector2.ZERO, 6.0, 2.6, -spin * 1.4), Color("fff6c8"))
	var spark := Vector2(cos(spin * 2.2), sin(spin * 2.2)) * 13.0
	draw_circle(spark, 1.7, Color.WHITE)
	draw_circle(spark * 0.45 + Vector2(-4.0, 2.0), 1.1, Color("fff6c8"))


func _star_pts(center: Vector2, outer: float, inner: float, rot: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 10:
		var radius := outer if i % 2 == 0 else inner
		var ang := rot - PI * 0.5 + float(i) * TAU / 10.0
		pts.append(center + Vector2(cos(ang), sin(ang)) * radius)
	return pts


func _stray_cull_rect() -> Rect2:
	# client/src/main.ts strayL/R/T/B: the camera view plus strayMargin 50.
	# The 48px top bar and 72px bottom bar are overlays. They do not shrink this.
	return _view_rect().grow(50.0)


func _stray_in_view(pet: Dictionary, raw: Vector2, drawn: Vector2) -> bool:
	var inside := str(pet.get("inside_shelter_id", pet.get("insideShelterId", "")))
	if inside != "":
		return false
	# Placeholder the canvas skips. A real stray is clamped inside the map.
	if raw.x == 0.0 and raw.y == 0.0:
		return false
	var rect := _stray_cull_rect()
	# Include the server point even when interpolation has stepped outside.
	return _point_in_closed(raw, rect) or _point_in_closed(drawn, rect)


func _point_in_closed(p: Vector2, rect: Rect2) -> bool:
	return p.x >= rect.position.x and p.x <= rect.end.x and p.y >= rect.position.y and p.y <= rect.end.y


func _stray_emoji(pet: Dictionary, pos: Vector2) -> bool:
	# updateStrayTiles paints vx=0, vy=0 pets as the full sprite. drawStray's
	# 500px dot is only for wandering strays.
	if absf(_num(pet, "vx")) < 0.001 and absf(_num(pet, "vy")) < 0.001:
		return true
	var dx := pos.x - cam_pos.x
	var dy := pos.y - cam_pos.y
	return dx * dx + dy * dy <= LOD_DIST_SQ


func _draw_stray_rings() -> void:
	var stray_n := 0
	if snap.has("total_outdoor_strays"):
		stray_n = int(snap.get("total_outdoor_strays", 0))
	else:
		stray_n = (snap.get("pets", []) as Array).size()
	if stray_n <= 0 or stray_n > 40:
		return
	for pet in snap.get("pets", []):
		if typeof(pet) != TYPE_DICTIONARY:
			continue
		var c := _pet_draw_pos(pet)
		if _offscreen(c, 0.0):
			continue
		draw_arc(c, 22.0, 0, TAU, 20, Color(0.48, 0.93, 0.62, 0.7), 2.0)


func _draw_event(ev: Dictionary) -> void:
	# client/src/main.ts drawAdoptionEvent. Countdown needs start_tick and duration_ticks.
	var c := Vector2(_num(ev, "x"), _num(ev, "y"))
	var r := _num(ev, "radius", 300.0)
	if _offscreen(c, r + 40.0):
		return
	var me := _local_player()
	var nearby := false
	if not me.is_empty():
		nearby = Vector2(_num(me, "x"), _num(me, "y")).distance_to(c) <= r
	var pulse := 0.8 + 0.2 * sin(float(_int_key(snap, "tick")) * 0.15)
	if nearby:
		draw_circle(c, r + 20.0, Color(1, 193.0 / 255.0, 7.0 / 255.0, 0.15 * pulse))
	var fill := Color(123.0 / 255.0, 237.0 / 255.0, 159.0 / 255.0, 0.15) if nearby else Color(1, 193.0 / 255.0, 7.0 / 255.0, 0.15)
	draw_circle(c, r, fill)
	var ring := Color("7bed9f") if nearby else Color("ffc107")
	draw_arc(c, r, 0, TAU, 48, Color(ring.r, ring.g, ring.b, 0.8 * pulse), 6.0 if nearby else 4.0)
	if _event_tex != null:
		draw_texture_rect(_event_tex, Rect2(c.x - 50.0, c.y - 50.0, 100.0, 100.0), false)
	else:
		draw_circle(c, 50.0, Color(1, 193.0 / 255.0, 7.0 / 255.0, 0.5 * pulse))
		draw_arc(c, 50.0, 0, TAU, 24, Color("ffc107"), 4.0)
	var label := _title_type(str(ev.get("type", "event")))
	_draw_centered(label, c + Vector2(0, -r - 12.0), 16, ring)
	var start := int(ev.get("start_tick", ev.get("startTick", -1)))
	var dur := int(ev.get("duration_ticks", ev.get("durationTicks", -1)))
	var rescued := int(ev.get("total_rescued", ev.get("totalRescued", 0)))
	var needed := int(ev.get("total_needed", ev.get("totalNeeded", 100)))
	if start >= 0 and dur >= 0:
		var remaining := maxi(0, start + dur - _int_key(snap, "tick"))
		var sec_left := int(ceil(float(remaining) / float(GameConstants.TICK_RATE)))
		var timer := "%ds - DROP PETS HERE!" % sec_left if nearby else "%ds left - bring pets here!" % sec_left
		_draw_centered(timer, c + Vector2(0, 68.0), 14, ring)
	if needed > 0:
		_draw_centered("%d/%d rescued" % [rescued, needed], c + Vector2(0, 86.0), 14, ring)


func _draw_mill(m: Dictionary) -> void:
	var c := Vector2(_num(m, "x"), _num(m, "y"))
	var r := minf(40.0 + _num(m, "size") * 0.5, 160.0)
	if _offscreen(c, r + 40.0):
		return
	# client/public/breeder-mill.png — the image the original client loads for mills.
	# Camps are the canvas tent (drawBreederCamp), not this texture.
	if _mill_tex != null:
		var w := maxf(r * 1.6, 96.0)
		var h := w * (121.0 / 155.0)
		draw_texture_rect(_mill_tex, Rect2(c.x - w * 0.5, c.y - h * 0.55, w, h), false)
	else:
		draw_rect(Rect2(c.x - 36.0, c.y - 28.0, 72.0, 52.0), Color("2a2018"))
	var mill_count := int(m.get("mill_count", 1))
	var mill_level := int(m.get("level", 1))
	var title := "Pet Mall Lv%d (x%d)" % [mill_level, mill_count] if mill_count > 1 else "Breeder Mill Lv%d" % mill_level
	_draw_centered(title, c + Vector2(0, -r - 10.0), 14, Color("ff3333"))
	var warning := "Spawning wild strays! (x%d)" % mill_count if mill_count > 1 else "Spawning wild strays!"
	_draw_centered(warning, c + Vector2(0, r * 0.15 + 36.0), 12, Color("ff8800"))


func _draw_boss() -> void:
	for mill in boss.get("mills", []):
		if typeof(mill) != TYPE_DICTIONARY:
			continue
		var c := Vector2(_num(mill, "x"), _num(mill, "y"))
		var done := bool(mill.get("completed", false))
		draw_circle(c, GameConstants.BOSS_MILL_RADIUS, Color(0.4, 0.15, 0.5, 0.08 if done else 0.25))
		draw_arc(c, GameConstants.BOSS_MILL_RADIUS, 0, TAU, 40, Color(0.4, 0.4, 0.4) if done else Color("ffd700"), 3.0)
		var name := str(GameConstants.BOSS_MILL_NAMES.get(int(mill.get("pet_type", 0)), "Mill"))
		_draw_centered(name, c + Vector2(0, 6.0), 16, Color.WHITE)
	if not boss.has("tycoon_x"):
		return
	var ty := Vector2(_num(boss, "tycoon_x"), _num(boss, "tycoon_y"))
	draw_circle(ty, 22.0, Color("ff4444"))
	_draw_centered("TYCOON", ty + Vector2(0, -28.0), 14, Color("ff6666"))


func _draw_van(p: Dictionary) -> void:
	# drawPlayerShelter. half is VAN_BASE_SIZE (50), so the body is 100×60.
	# VAN_FIXED_RADIUS (30) is the collision radius, not the sprite size.
	var c := _body_draw_pos(p)
	if _offscreen(c, 140.0):
		return
	var id := str(p.get("id", ""))
	var vx := _num(p, "vx")
	var vy := _num(p, "vy")
	if absf(vx) > 0.5:
		_facing[id] = 1.0 if vx > 0.0 else -1.0
	var is_me := id == local_id and local_id != ""
	if is_me and _net:
		if _move_flags & GameConstants.INPUT_LEFT:
			_facing[id] = -1.0
		elif _move_flags & GameConstants.INPUT_RIGHT:
			_facing[id] = 1.0
	var facing := float(_facing.get(id, 1.0))
	var moving := Vector2(vx, vy).length() > 0.01 or (is_me and _net and _move_flags != 0)
	var bob := sin(float(Time.get_ticks_msec()) * 0.012) * 3.0 if moving else 0.0
	var origin := c + Vector2(0, bob)
	var eliminated := bool(p.get("eliminated", false))
	var half := GameConstants.VAN_BASE_SIZE
	var van_w := half * 2.0
	var van_h := half * 1.2
	var fill := _van_fill(p)
	if not eliminated and bool(p.get("van_lure", p.get("vanLure", false))):
		var lure_r := GameConstants.RESCUE_RADIUS + GameConstants.VAN_LURE_BONUS_RADIUS
		var pulse := 0.5 + 0.5 * sin(float(Time.get_ticks_msec()) * 0.004)
		draw_circle(c, lure_r, Color(251.0 / 255.0, 191.0 / 255.0, 36.0 / 255.0, 0.05 + 0.04 * pulse))
		draw_arc(c, lure_r, 0, TAU, 40, Color(251.0 / 255.0, 191.0 / 255.0, 36.0 / 255.0, 0.45 + 0.2 * pulse), 2.5)
		_draw_centered("Lure", c + Vector2(0, -lure_r - 4.0), 12, Color(251.0 / 255.0, 191.0 / 255.0, 36.0 / 255.0, 0.9))
	draw_set_transform(origin, 0.0, Vector2(facing, 1.0))
	if not eliminated:
		var boosted := _int_key(p, "speed_boost_until") > _int_key(snap, "tick")
		if not boosted:
			boosted = int(p.get("speedBoostUntil", 0)) > _int_key(snap, "tick")
		var permanent := bool(p.get("van_speed", p.get("vanSpeedUpgrade", false)))
		if boosted:
			_draw_flame(half, true)
		elif permanent:
			_draw_flame(half, false)
	_draw_ellipse(Vector2(4, 8), half * 0.85, 10.0, 0.0, Color(0, 0, 0, 0.22))
	var body := Rect2(-half, -van_h * 0.5, van_w, van_h)
	var body_r := minf(12.0, half * 0.3)
	var pts := _round_rect_corners(body, body_r, body_r, body_r, body_r)
	draw_colored_polygon(pts, fill)
	var shade_h := van_h * 0.34
	var top_band := Rect2(body.position, Vector2(body.size.x, shade_h))
	draw_colored_polygon(_round_rect_corners(top_band, body_r, body_r, 0.0, 0.0), Color(1, 1, 1, 0.2))
	var bot_band := Rect2(body.position.x, body.end.y - shade_h, body.size.x, shade_h)
	draw_colored_polygon(_round_rect_corners(bot_band, 0.0, 0.0, body_r, body_r), Color(0, 0, 0, 0.18))
	var cabin_w := van_w * 0.3
	var cabin := Rect2(-half + van_w - cabin_w, -van_h * 0.5, cabin_w, van_h)
	draw_colored_polygon(_round_rect_corners(cabin, 0.0, body_r, body_r, 0.0), Color(0, 0, 0, 0.16))
	var pad := 4.0
	var window := Rect2(-half + van_w - cabin_w + pad, -van_h * 0.5 + pad, cabin_w - pad * 2.0, van_h * 0.4)
	var frame := window.grow(1.5)
	draw_colored_polygon(_round_rect_corners(frame, 3.0, 3.0, 3.0, 3.0), Color(0.04, 0.07, 0.09, 0.92))
	draw_rect(window, _window_color(p))
	draw_rect(Rect2(window.position + Vector2(1.2, 1.2), Vector2(window.size.x - 2.4, window.size.y * 0.36)), Color(1, 1, 1, 0.28))
	if not eliminated:
		_draw_driver(cab_driver(p), window)
	var border := Color(1, 1, 1, 0.9 if is_me else 0.5)
	var closed := pts.duplicate()
	if not pts.is_empty():
		closed.append(pts[0])
		draw_polyline(closed, Color(0, 0, 0, 0.28), 5.0, true)
		draw_polyline(closed, border, 3.0 if is_me else 2.0, true)
	if not eliminated:
		var cap := mini(int(floorf(_num(p, "size", 1.0))), int(GameConstants.VAN_MAX_CAPACITY))
		var carrying := _pets_in(p)
		var target := 1.0 if carrying < cap else 0.0
		var open := float(_door.get(id, target))
		open += (target - open) * 0.15
		if absf(target - open) < 0.01:
			open = target
		_door[id] = open
		_draw_doors(half, van_h, open, fill)
	var wheel_r := minf(10.0, half * 0.25)
	var front_x := half - van_w * 0.3
	var rear_x := -half + van_w * 0.3
	var wheel_y := van_h * 0.5 + wheel_r * 0.3
	var spin := wheel_angle(id)
	_draw_wheel(Vector2(rear_x, wheel_y), wheel_r, spin)
	_draw_wheel(Vector2(front_x, wheel_y), wheel_r, spin)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var cap_n := mini(int(floorf(_num(p, "size", 1.0))), int(GameConstants.VAN_MAX_CAPACITY))
	_draw_centered("Pets: %d/%d" % [_pets_in(p), cap_n], origin + Vector2(0, 14.0), 13, Color.WHITE)
	if not is_me:
		var name := str(p.get("display_name", p.get("displayName", p.get("name", id))))
		_draw_centered(name, origin + Vector2(0, -van_h * 0.5 - 8.0), 14, Color.WHITE)
	if eliminated:
		_draw_centered("OUT", origin + Vector2(0, -2.0), 16, Color.WHITE)


func _draw_flame(half: float, large: bool) -> void:
	var scale := 1.0 if large else 0.5
	var t := float(Time.get_ticks_msec()) / 100.0
	var flicker := sin(t * 3.0) * 0.3 + 0.7
	var length := (18.0 + sin(t * 5.0) * 4.0) * scale
	var width := (10.0 + cos(t * 6.0) * 2.0) * scale * flicker
	var fire_x := -half - 8.0 * scale
	var alpha := 0.9 if large else 0.55
	draw_colored_polygon(PackedVector2Array([
		Vector2(fire_x + 5.0, -width * 0.5),
		Vector2(fire_x - length, 0),
		Vector2(fire_x + 5.0, width * 0.5),
	]), Color(1.0, 0.45, 0.05, alpha))
	draw_colored_polygon(PackedVector2Array([
		Vector2(fire_x + 4.0, -width * 0.22),
		Vector2(fire_x - length * 0.55, 0),
		Vector2(fire_x + 4.0, width * 0.22),
	]), Color(1.0, 0.97, 0.55, alpha))


func _draw_doors(half: float, van_h: float, open: float, fill: Color) -> void:
	# The hole is an opaque cavity inset on the body's own corner centers.
	# A single alpha rect sat on the mint shell and the sharp box corner cut it.
	var geom := _rear_opening_geom(open)
	var mouth: Rect2 = geom.mouth
	var back: Rect2 = geom.back
	var floor_rect: Rect2 = geom.floor_rect
	var colors: Dictionary = geom.colors
	var tl := float(geom.mouth_tl)
	var tr := float(geom.mouth_tr)
	var mouth_pts := _round_rect_corners(mouth, tl, tr, tr, tl)
	draw_colored_polygon(mouth_pts, colors.jamb)
	var back_r := float(geom.back_r)
	draw_colored_polygon(_round_rect_corners(back, back_r, back_r, back_r, back_r), colors.back)
	draw_colored_polygon(_round_rect_corners(floor_rect, 1.5, 1.5, back_r, back_r), colors.floor)
	var lintel := Rect2(mouth.position.x + tl * 0.85, mouth.position.y + 1.6, mouth.size.x - tl - 2.0, 2.8)
	draw_rect(lintel, Color(0, 0, 0, 0.38))
	if not mouth_pts.is_empty():
		var lip := mouth_pts.duplicate()
		lip.append(mouth_pts[0])
		draw_polyline(lip, fill.lerp(Color.WHITE, 0.62), 2.2, true)
	var length := float(geom.leaf_len)
	var thick := float(geom.leaf_thick)
	_draw_door_leaf(geom.hinge_top, float(geom.theta_top), length, thick, fill)
	_draw_door_leaf(geom.hinge_bot, float(geom.theta_bot), length, thick, fill)


func rear_opening(open_amount: float = 1.0) -> Dictionary:
	var geom := _rear_opening_geom(open_amount)
	geom["kind"] = "interior"
	geom["single_rect"] = false
	return geom


func _rear_opening_geom(open_amount: float) -> Dictionary:
	var half := GameConstants.VAN_BASE_SIZE
	var van_h := half * 1.2
	var body_r := minf(12.0, half * 0.3)
	var wall := 5.0
	var mouth_r := body_r - wall
	var mouth := Rect2(-half + wall, -van_h * 0.5 + wall, 16.0, van_h - wall * 2.0)
	var depth := 5.5
	var back := Rect2(mouth.position.x + depth, mouth.position.y + 2.4, mouth.size.x - depth - 1.2, mouth.size.y - 4.8)
	var floor_h := back.size.y * 0.26
	var floor_rect := Rect2(back.position.x + 1.1, back.end.y - floor_h - 1.0, back.size.x - 2.2, floor_h)
	var open := clampf(open_amount, 0.0, 1.0)
	var swing := 1.85 * open
	var hinge_top := Vector2(mouth.position.x + mouth_r, mouth.position.y)
	var hinge_bot := Vector2(mouth.position.x + mouth_r, mouth.end.y)
	var leaf_len := mouth.size.y * 0.46
	var theta_top := PI * 0.5 + swing
	var theta_bot := -(PI * 0.5 + swing)
	var tip := hinge_top + Vector2(cos(theta_top), sin(theta_top)) * leaf_len
	var center_tl := Vector2(-half + body_r, -van_h * 0.5 + body_r)
	var center_bl := Vector2(-half + body_r, van_h * 0.5 - body_r)
	var mouth_center := Vector2(mouth.position.x + mouth_r, mouth.position.y + mouth_r)
	var gaps: Array = []
	for t in [0.2, 0.55, 0.85]:
		var ang := PI + (PI * 0.5) * float(t)
		var dir := Vector2(cos(ang), sin(ang))
		var on_body := center_tl + dir * body_r
		var on_mouth := mouth_center + dir * mouth_r
		gaps.append(on_body.distance_to(on_mouth))
	gaps.append(mouth.position.x - (-half))
	var mid_y := mouth.get_center().y
	var y_corner := mouth.position.y + mouth_r * 0.2
	var y_inner := mid_y - mouth.size.y * 0.22
	var left_x: Array = [
		_opening_left_x(mouth, mouth_r, y_corner),
		_opening_left_x(mouth, mouth_r, y_inner),
		_opening_left_x(mouth, mouth_r, mid_y),
		_opening_left_x(mouth, mouth_r, mid_y + mouth.size.y * 0.22),
		_opening_left_x(mouth, mouth_r, mouth.end.y - mouth_r * 0.2),
	]
	var right_x: Array = [mouth.end.x, mouth.end.x, mouth.end.x]
	return {
		"kind": "interior",
		"single_rect": false,
		"parts": ["jamb", "back_wall", "floor", "rim", "door", "door"],
		"colors": _opening_colors(),
		"mouth": mouth,
		"back": back,
		"floor_rect": floor_rect,
		"mouth_tl": mouth_r,
		"mouth_tr": 2.5,
		"back_r": 2.2,
		"rim_gap": gaps,
		"left_x": left_x,
		"right_x": right_x,
		"back_shift": back.position.x - mouth.position.x,
		"door_swing": swing,
		"leaf_len": leaf_len,
		"leaf_thick": 8.0,
		"hinge_top": hinge_top,
		"hinge_bot": hinge_bot,
		"hinge_x": hinge_top.x,
		"hinge_y": hinge_top.y,
		"theta_top": theta_top,
		"theta_bot": theta_bot,
		"door_tip_x": tip.x,
		"door_tip_y": tip.y,
		"corner_tl": center_tl,
		"corner_bl": center_bl,
	}


func _opening_colors() -> Dictionary:
	return {
		"jamb": Color(0.17, 0.12, 0.09, 1.0),
		"back": Color(0.045, 0.034, 0.028, 1.0),
		"floor": Color(0.14, 0.1, 0.07, 1.0),
	}


func _opening_left_x(rect: Rect2, radius: float, y: float) -> float:
	var cy := rect.position.y + radius
	var cy_bot := rect.end.y - radius
	var cx := rect.position.x + radius
	if y < cy:
		var dy := y - cy
		return cx - sqrt(maxf(0.0, radius * radius - dy * dy))
	if y > cy_bot:
		var dy := y - cy_bot
		return cx - sqrt(maxf(0.0, radius * radius - dy * dy))
	return rect.position.x


func _draw_door_leaf(hinge: Vector2, angle: float, length: float, thick: float, fill: Color) -> void:
	var edge := fill.lerp(Color.BLACK, 0.32)
	var face := fill.lerp(Color.WHITE, 0.22)
	draw_colored_polygon(_oriented_panel(hinge, angle, length, thick), edge)
	var n := Vector2(-sin(angle), cos(angle))
	var inner_h := hinge + n * thick * 0.14
	draw_colored_polygon(_oriented_panel(inner_h, angle, length * 0.9, thick * 0.52), face)
	var dir := Vector2(cos(angle), sin(angle))
	draw_circle(hinge, thick * 0.28, edge)
	draw_circle(hinge + n * thick * 0.08, thick * 0.14, face)
	draw_circle(hinge + dir * length * 0.72, thick * 0.16, Color(0, 0, 0, 0.5))


func _oriented_panel(hinge: Vector2, angle: float, length: float, thick: float) -> PackedVector2Array:
	var radius := minf(thick * 0.45, length * 0.45)
	var local := _round_rect_corners(Rect2(0.0, -thick * 0.5, length, thick), radius, radius, radius, radius)
	var c := cos(angle)
	var s := sin(angle)
	var pts := PackedVector2Array()
	for p in local:
		pts.append(hinge + Vector2(p.x * c - p.y * s, p.x * s + p.y * c))
	return pts


func pickup_marker(pickup_type: int) -> Dictionary:
	# client/src/main.ts drawPickup labels. Breeder camps are the tent, not a marker.
	if pickup_type == GameConstants.PICKUP_BREEDER:
		return {"label": "", "icon": "tent", "fill": Color("c4a47a"), "stroke": Color("8a7050"), "camp": true}
	var label := "+Size"
	var icon := "growth"
	var fill := Color("7bed9f")
	var stroke := Color("2d5a38")
	if pickup_type == GameConstants.PICKUP_SPEED:
		label = "Speed"
		icon = "speed"
		fill = Color("70a3ff")
		stroke = Color("2d4a6e")
	elif pickup_type == GameConstants.PICKUP_PORT:
		label = "Random"
		icon = "port"
		fill = Color("c77dff")
		stroke = Color("6a3d7a")
	elif pickup_type == GameConstants.PICKUP_SHELTER_PORT:
		label = "Home"
		icon = "home"
		fill = Color("10b981")
		stroke = Color("047857")
	return {"label": label, "icon": icon, "fill": fill, "stroke": stroke, "camp": false}


func _draw_pickup_icon(center: Vector2, icon: String) -> void:
	var ink := Color("1a241c")
	if icon == "growth":
		draw_line(center + Vector2(-6, 0), center + Vector2(6, 0), ink, 2.6)
		draw_line(center + Vector2(0, -6), center + Vector2(0, 6), ink, 2.6)
	elif icon == "speed":
		for i in 3:
			var x := -7.0 + float(i) * 5.0
			draw_line(center + Vector2(x, -5), center + Vector2(x + 4.0, 0), ink, 2.2)
			draw_line(center + Vector2(x + 4.0, 0), center + Vector2(x, 5), ink, 2.2)
	elif icon == "port":
		draw_arc(center, 6.5, 0.5, TAU - 0.15, 18, ink, 2.2)
		draw_line(center + Vector2(4.2, -5.6), center + Vector2(8.0, -2.2), ink, 2.2)
		draw_line(center + Vector2(4.2, -5.6), center + Vector2(2.4, -1.6), ink, 2.2)
	elif icon == "home":
		draw_colored_polygon(PackedVector2Array([
			center + Vector2(0, -7),
			center + Vector2(-7, -1),
			center + Vector2(7, -1),
		]), ink)
		draw_rect(Rect2(center + Vector2(-4.2, -1), Vector2(8.4, 7.2)), ink)
	else:
		draw_circle(center, 3.0, ink)


func wheel_angle(player_id: String) -> float:
	return float(_wheel_shown.get(player_id, 0.0))


func step_wheels(delta: float) -> void:
	# vx/vy are pixels per tick. A still van's spokes sit at angle 0.
	var seen := {}
	for p in snap.get("players", []):
		if typeof(p) != TYPE_DICTIONARY:
			continue
		var id := str(p.get("id", ""))
		if id == "":
			continue
		seen[id] = true
		var speed := _van_speed_px_per_tick(p)
		if speed <= 0.01 or bool(p.get("eliminated", false)):
			_wheel_roll[id] = 0.0
			_wheel_shown[id] = 0.0
			continue
		var wheel_r := minf(10.0, GameConstants.VAN_BASE_SIZE * 0.25)
		var roll := float(_wheel_roll.get(id, 0.0))
		roll += (speed * float(GameConstants.TICK_RATE) * delta) / wheel_r
		_wheel_roll[id] = roll
		_wheel_shown[id] = roll
	var drop: Array = []
	for id in _wheel_shown.keys():
		if not seen.has(id):
			drop.append(id)
	for id in drop:
		_wheel_roll.erase(id)
		_wheel_shown.erase(id)


func _van_speed_px_per_tick(p: Dictionary) -> float:
	var speed := Vector2(_num(p, "vx"), _num(p, "vy")).length()
	var id := str(p.get("id", ""))
	if speed <= 0.01 and id == local_id and local_id != "" and _net and _move_flags != 0:
		if not bool(p.get("eliminated", false)):
			var pos := _body_draw_pos(p)
			speed = _predict_speed(pos, p, _season(), _int_key(snap, "tick")) / float(GameConstants.TICK_RATE)
	return speed


func _draw_wheel(at: Vector2, radius: float, angle: float) -> void:
	draw_circle(at, radius, Color("2b2b2b"))
	draw_arc(at, radius * 0.78, PI * 1.05, PI * 1.9, 8, Color(1, 1, 1, 0.38), 1.5)
	for i in 4:
		var a := angle + float(i) * (TAU / 4.0)
		var dir := Vector2(cos(a), sin(a))
		draw_line(at, at + dir * radius * 0.82, Color("9a9a9a"), 2.0)
	draw_circle(at, radius * 0.42, Color("5c5c5c"))
	draw_circle(at + Vector2(-0.22, -0.28) * radius, radius * 0.2, Color("c8c8c8"))
	draw_circle(at + Vector2(cos(angle), sin(angle)) * radius * 0.18, maxf(1.4, radius * 0.14), Color("dddddd"))


func cab_driver(p: Dictionary) -> Dictionary:
	# The canvas cab is only a window. The driver sits in that window.
	# Shirt uses the van color. There is no separate avatar texture.
	# The head shifts with the van's velocity change (see step_driver).
	if bool(p.get("eliminated", false)):
		return {"drawn": false, "place": "cab", "shirt": _van_fill(p)}
	var half := GameConstants.VAN_BASE_SIZE
	var van_w := half * 2.0
	var van_h := half * 1.2
	var cabin_w := van_w * 0.3
	var pad := 4.0
	var window := Rect2(-half + van_w - cabin_w + pad, -van_h * 0.5 + pad, cabin_w - pad * 2.0, van_h * 0.4)
	var head_r := minf(5.2, window.size.y * 0.22)
	var rest_head := window.get_center() + Vector2(0.0, -1.2)
	var rest_shoulder := Vector2(rest_head.x, window.position.y + window.size.y - head_r * 0.15)
	var pose := driver_pose(str(p.get("id", "")))
	var offset: Vector2 = pose.offset
	var ang := float(pose.angle)
	var pivot := rest_shoulder + offset
	var head := _rotate_about(rest_head + offset, pivot, ang)
	return {
		"drawn": true,
		"place": "cab",
		"shirt": _van_fill(p),
		"head": head,
		"rest_head": rest_head,
		"shoulder": pivot,
		"head_r": head_r,
		"window": window,
		"offset": offset,
		"angle": ang,
	}


func driver_pose(player_id: String) -> Dictionary:
	var offset: Vector2 = _driver_lean.get(player_id, Vector2.ZERO)
	var speed_v: Vector2 = _driver_vel.get(player_id, Vector2.ZERO)
	return {
		"offset": offset,
		"angle": float(_driver_ang.get(player_id, 0.0)),
		"speed": speed_v.length(),
	}


func _spring_step(x: float, v: float, dt: float) -> Vector2:
	# Underdamped oscillator, closed form. Euler drifted between 30 and 60 FPS.
	var w := DRIVER_OMEGA
	var zeta := DRIVER_ZETA
	var wd := w * sqrt(maxf(0.0, 1.0 - zeta * zeta))
	var decay := exp(-zeta * w * dt)
	var a := zeta * w
	var b := (v + a * x) / wd
	var c := cos(wd * dt)
	var s := sin(wd * dt)
	var x2 := decay * (x * c + b * s)
	var v2 := -a * x2 + decay * (-x * wd * s + b * wd * c)
	return Vector2(x2, v2)


func step_driver(delta: float) -> void:
	# Lean is the integral of the van's velocity change. A stop kicks the
	# driver forward, the spring carries them back past the seat, then they rest.
	# One 30 FPS step matches two 60 FPS steps. A leftover under a pixel is rest.
	var dt := clampf(delta, 0.001, 0.05)
	var seen := {}
	var w := DRIVER_OMEGA
	for p in snap.get("players", []):
		if typeof(p) != TYPE_DICTIONARY:
			continue
		var id := str(p.get("id", ""))
		if id == "":
			continue
		seen[id] = true
		if bool(p.get("eliminated", false)):
			_clear_driver(id)
			continue
		var vel := _driver_velocity(p)
		if not _driver_vel.has(id):
			_driver_vel[id] = vel
			_driver_face[id] = 1.0 if vel.x >= 0.0 else -1.0
			_driver_lean[id] = Vector2.ZERO
			_driver_lean_v[id] = Vector2.ZERO
			_driver_ang[id] = 0.0
			_driver_ang_v[id] = 0.0
			continue
		var prev: Vector2 = _driver_vel[id]
		var face := float(_driver_face.get(id, 1.0))
		if absf(prev.x) > 0.35:
			face = 1.0 if prev.x > 0.0 else -1.0
		elif absf(vel.x) > 0.35:
			face = 1.0 if vel.x > 0.0 else -1.0
		_driver_face[id] = face
		var dv := vel - prev
		_driver_vel[id] = vel
		var lvx: Vector2 = _driver_lean_v.get(id, Vector2.ZERO)
		lvx.x += -dv.x * face * DRIVER_KICK
		lvx.y += dv.y * DRIVER_KICK * 0.4
		var av := float(_driver_ang_v.get(id, 0.0))
		av += prev.cross(vel) * DRIVER_ANG_KICK
		var lean: Vector2 = _driver_lean.get(id, Vector2.ZERO)
		var ang := float(_driver_ang.get(id, 0.0))
		var stepped_x := _spring_step(lean.x, lvx.x, dt)
		var stepped_y := _spring_step(lean.y, lvx.y, dt)
		var stepped_a := _spring_step(ang, av, dt)
		lean.x = stepped_x.x
		lvx.x = stepped_x.y
		lean.y = stepped_y.x
		lvx.y = stepped_y.y
		lean = lean.limit_length(DRIVER_MAX_OFFSET)
		ang = clampf(stepped_a.x, -DRIVER_MAX_ANGLE, DRIVER_MAX_ANGLE)
		av = stepped_a.y
		var amp := sqrt(lean.length_squared() + lvx.length_squared() / (w * w))
		var ang_amp := sqrt(ang * ang + (av * av) / (w * w))
		if amp < 0.08 and ang_amp < 0.02:
			lean = Vector2.ZERO
			lvx = Vector2.ZERO
			ang = 0.0
			av = 0.0
		_driver_lean[id] = lean
		_driver_lean_v[id] = lvx
		_driver_ang[id] = ang
		_driver_ang_v[id] = av
	var drop: Array = []
	for id in _driver_vel.keys():
		if not seen.has(id):
			drop.append(id)
	for id in drop:
		_clear_driver(str(id))


func _clear_driver(id: String) -> void:
	_driver_vel.erase(id)
	_driver_face.erase(id)
	_driver_lean.erase(id)
	_driver_lean_v.erase(id)
	_driver_ang.erase(id)
	_driver_ang_v.erase(id)


func _driver_velocity(p: Dictionary) -> Vector2:
	var vel := Vector2(_num(p, "vx"), _num(p, "vy"))
	var id := str(p.get("id", ""))
	if id != local_id or local_id == "" or not _net or bool(p.get("eliminated", false)):
		return vel
	if _move_flags == 0:
		return Vector2.ZERO
	if vel.length() > 0.01:
		return vel
	var dir := Vector2.ZERO
	if _move_flags & GameConstants.INPUT_LEFT:
		dir.x -= 1.0
	if _move_flags & GameConstants.INPUT_RIGHT:
		dir.x += 1.0
	if _move_flags & GameConstants.INPUT_UP:
		dir.y -= 1.0
	if _move_flags & GameConstants.INPUT_DOWN:
		dir.y += 1.0
	if dir == Vector2.ZERO:
		return vel
	var speed := _predict_speed(_body_draw_pos(p), p, _season(), _int_key(snap, "tick")) / float(GameConstants.TICK_RATE)
	return dir.normalized() * speed


func _rotate_about(point: Vector2, pivot: Vector2, angle: float) -> Vector2:
	var d := point - pivot
	var c := cos(angle)
	var s := sin(angle)
	return pivot + Vector2(d.x * c - d.y * s, d.x * s + d.y * c)


func _draw_driver(spec: Dictionary, window: Rect2) -> void:
	if not bool(spec.get("drawn", false)):
		return
	var head: Vector2 = spec.head
	var head_r := float(spec.get("head_r", 5.0))
	var shirt: Color = spec.shirt
	var ang := float(spec.get("angle", 0.0))
	var shoulder: Vector2 = spec.shoulder if spec.has("shoulder") else Vector2(head.x, window.position.y + window.size.y - head_r * 0.15)
	var skin := Color("f1c7a3")
	draw_circle(shoulder + Vector2(0.7, 1.1), head_r * 1.22, Color(0, 0, 0, 0.28))
	draw_circle(shoulder, head_r * 1.15, shirt.lerp(Color.BLACK, 0.18))
	draw_circle(shoulder + _flat_rot(Vector2(-0.35, -0.55), ang), head_r * 0.72, shirt.lerp(Color.WHITE, 0.2))
	draw_circle(head + _flat_rot(Vector2(0.55, 0.7), ang), head_r, skin.lerp(Color.BLACK, 0.18))
	draw_circle(head, head_r, skin)
	draw_circle(head + _flat_rot(Vector2(-0.38, -0.42), ang) * head_r * 0.55, head_r * 0.55, skin.lerp(Color.WHITE, 0.35))
	draw_arc(head, head_r, 0.0, TAU, 14, Color("8a6248"), 1.0)
	var hair := PackedVector2Array()
	for i in 8:
		var a := PI + PI * float(i) / 7.0
		hair.append(head + _flat_rot(Vector2(cos(a), sin(a)), ang) * head_r * 1.02)
	hair.append(head + _flat_rot(Vector2(0.0, -0.2), ang) * head_r)
	draw_colored_polygon(hair, Color("4a3020"))
	var streak := PackedVector2Array()
	for i in 4:
		var a := PI * 1.15 + PI * 0.55 * float(i) / 3.0
		streak.append(head + _flat_rot(Vector2(cos(a), sin(a)), ang) * head_r * 0.72)
	streak.append(head + _flat_rot(Vector2(-0.1, -0.15), ang) * head_r)
	draw_colored_polygon(streak, Color("6a4830"))
	for side in [-1.0, 1.0]:
		var eye := head + _flat_rot(Vector2(side * head_r * 0.32, head_r * 0.12), ang)
		draw_circle(eye, 0.95, Color("2a211c"))
		draw_circle(eye + _flat_rot(Vector2(-0.25, -0.28), ang), 0.32, Color(1, 1, 1, 0.85))


func _flat_rot(v: Vector2, angle: float) -> Vector2:
	var c := cos(angle)
	var s := sin(angle)
	return Vector2(v.x * c - v.y * s, v.x * s + v.y * c)


func board_anims() -> Array:
	var out: Array = []
	for anim in _board_anims:
		out.append({
			"id": str(anim.get("id", "")),
			"pet_type": int(anim.get("pet_type", 0)),
			"animal": str(anim.get("animal", "")),
			"van_id": str(anim.get("van_id", "")),
		})
	return out


func _baseline_board() -> void:
	_board_anims.clear()
	_board_ready = true
	_remember_board()


func _sync_board_anims() -> void:
	if not _board_ready:
		_baseline_board()
		return
	var outdoor_now := _outdoor_map()
	var claimed := {}
	for p in snap.get("players", []):
		if typeof(p) != TYPE_DICTIONARY:
			continue
		var id := str(p.get("id", ""))
		if id == "":
			continue
		if bool(_carried_known_mem.get(id, false)) and _carried_known(p):
			var prev_bag: Dictionary = _carried_mem.get(id, {})
			for pet_id in _carried_ids_of(p):
				if pet_id == "" or prev_bag.has(pet_id) or claimed.has(pet_id):
					continue
				if outdoor_now.has(pet_id) or not _outdoor_mem.has(pet_id):
					continue
				claimed[pet_id] = true
				_start_board(pet_id, _outdoor_mem[pet_id], id)
			continue
		var gain := _pets_in(p) - int(_carry_count_mem.get(id, 0))
		if gain <= 0:
			continue
		for rec in _nearest_lost(p, outdoor_now, claimed, gain):
			claimed[str(rec.id)] = true
			_start_board(str(rec.id), rec, id)
	_remember_board()


func _remember_board() -> void:
	_outdoor_mem = _outdoor_map()
	_carried_mem.clear()
	_carried_known_mem.clear()
	_carry_count_mem.clear()
	for p in snap.get("players", []):
		if typeof(p) != TYPE_DICTIONARY:
			continue
		var id := str(p.get("id", ""))
		if id == "":
			continue
		_carry_count_mem[id] = _pets_in(p)
		var known := _carried_known(p)
		_carried_known_mem[id] = known
		if not known:
			continue
		var bag := {}
		for pet_id in _carried_ids_of(p):
			if pet_id != "":
				bag[pet_id] = true
		_carried_mem[id] = bag


func _outdoor_map() -> Dictionary:
	var out := {}
	for pet in snap.get("pets", []):
		if typeof(pet) != TYPE_DICTIONARY:
			continue
		var inside := str(pet.get("inside_shelter_id", pet.get("insideShelterId", "")))
		if inside != "":
			continue
		var id := str(pet.get("id", ""))
		if id == "":
			continue
		var seen := _pet_draw_pos(pet)
		out[id] = {
			"id": id,
			"x": seen.x,
			"y": seen.y,
			"pet_type": _pet_type(pet),
		}
	return out


func _carried_known(p: Dictionary) -> bool:
	for key in ["pets_carried_ids", "petsCarriedIds", "pets_inside", "petsInside"]:
		if not p.has(key):
			continue
		var raw = p[key]
		if raw is Array or raw is PackedStringArray:
			return true
	return false


func _carried_ids_of(p: Dictionary) -> Array:
	for key in ["pets_carried_ids", "petsCarriedIds", "pets_inside", "petsInside"]:
		if not p.has(key):
			continue
		var raw = p[key]
		if not (raw is Array or raw is PackedStringArray):
			continue
		var out: Array = []
		for item in raw:
			if item is Dictionary:
				out.append(str(item.get("id", "")))
			else:
				out.append(str(item))
		return out
	return []


func _nearest_lost(p: Dictionary, outdoor_now: Dictionary, claimed: Dictionary, gain: int) -> Array:
	var lost: Array = []
	var van := Vector2(_num(p, "x"), _num(p, "y"))
	for pet_id in _outdoor_mem.keys():
		if outdoor_now.has(pet_id) or claimed.has(pet_id):
			continue
		var rec: Dictionary = _outdoor_mem[pet_id]
		var pos := Vector2(float(rec.get("x", 0.0)), float(rec.get("y", 0.0)))
		lost.append({"id": str(pet_id), "pet_type": int(rec.get("pet_type", 0)), "x": pos.x, "y": pos.y, "d": pos.distance_squared_to(van)})
	lost.sort_custom(func(a, b): return float(a.d) < float(b.d))
	if lost.size() > gain:
		lost = lost.slice(0, gain)
	return lost


func _start_board(pet_id: String, rec: Dictionary, van_id: String) -> void:
	for anim in _board_anims:
		if str(anim.get("id", "")) == pet_id:
			return
	var typ := int(rec.get("pet_type", 0))
	_board_anims.append({
		"id": pet_id,
		"pet_type": typ,
		"animal": stray_visual_id(typ),
		"from": Vector2(float(rec.get("x", 0.0)), float(rec.get("y", 0.0))),
		"van_id": van_id,
		"start": Time.get_ticks_msec(),
		"ms": BOARD_ANIM_MS,
	})
	if van_id == local_id:
		var feel := get_node_or_null("GameFeel")
		if feel != null and feel.has_method("pickup"):
			feel.pickup(Vector2(float(rec.get("x", 0.0)), float(rec.get("y", 0.0))))


func _draw_board_anims() -> void:
	if _board_anims.is_empty():
		return
	var now := Time.get_ticks_msec()
	var keep: Array = []
	for anim in _board_anims:
		var elapsed := now - int(anim.get("start", now))
		var limit := int(anim.get("ms", BOARD_ANIM_MS))
		if elapsed > limit:
			continue
		keep.append(anim)
		if elapsed < 0:
			continue
		_draw_one_board(anim, clampf(float(elapsed) / float(maxi(1, limit)), 0.0, 1.0))
	_board_anims = keep


func pickup_hop(progress: float) -> float:
	# One arch into the rear doors. Rest is 0 at the start and at the end.
	var u := clampf(progress, 0.0, 1.0)
	return sin(u * PI) * 28.0


func _draw_one_board(anim: Dictionary, progress: float) -> void:
	var van := _player_by_id(str(anim.get("van_id", "")))
	var origin: Vector2 = anim.from
	var dest := origin
	if not van.is_empty():
		dest = _van_rear_world(van)
	var eased := progress * progress * (3.0 - 2.0 * progress)
	var pos := origin.lerp(dest, eased)
	pos.y -= pickup_hop(progress)
	var alpha := 1.0 if progress < 0.82 else 1.0 - (progress - 0.82) / 0.18
	var side := lerpf(STRAY_SPRITE, 16.0, progress)
	var animal := str(anim.get("animal", "cat"))
	var tex := _stray_texture(animal)
	if tex != null:
		draw_texture_rect(tex, Rect2(pos.x - side * 0.5, pos.y - side * 0.5, side, side), false, Color(1, 1, 1, alpha))
	else:
		var col: Color = PET_COLOR[posmod(int(anim.get("pet_type", 0)), PET_COLOR.size())]
		draw_circle(pos, side * 0.28, Color(col.r, col.g, col.b, alpha))
		_draw_centered(animal, pos + Vector2(0.0, 6.0), 14, Color(1, 1, 1, alpha))


func _van_rear_world(p: Dictionary) -> Vector2:
	var id := str(p.get("id", ""))
	var facing := float(_facing.get(id, 1.0))
	var moving := _van_speed_px_per_tick(p) > 0.01
	var bob := sin(float(Time.get_ticks_msec()) * 0.012) * 3.0 if moving else 0.0
	var half := GameConstants.VAN_BASE_SIZE
	return _body_draw_pos(p) + Vector2(0.0, bob) + Vector2(-facing * half * 0.85, 4.0)


func _player_by_id(id: String) -> Dictionary:
	if id == "":
		return {}
	for p in snap.get("players", []):
		if typeof(p) == TYPE_DICTIONARY and str(p.get("id", "")) == id:
			return p
	return {}


func _draw_shelter(s: Dictionary) -> void:
	var c := Vector2(_num(s, "x"), _num(s, "y"))
	var size := _num(s, "size", 10.0)
	var reach := minf(GameConstants.shelter_visual_radius(size), 220.0)
	if _offscreen(c, maxf(reach, 260.0)):
		return
	draw_circle(c, reach, Color(0.56, 0.78, 0.49, 0.18))
	if _flag(s, "has_gravity", "hasGravity"):
		draw_arc(c, reach, 0, TAU, 40, Color("70a3ff"), 2.0)
	var half := minf(200.0, maxf(100.0, GameConstants.SHELTER_BASE_RADIUS + size * GameConstants.SHELTER_RADIUS_PER_SIZE))
	var sc := half / 100.0
	var tier := int(s.get("tier", 0))
	if tier <= 0:
		tier = GameConstants.shelter_tier(size)
	tier = clampi(tier, 1, 5)
	var accent := _owner_accent(s)
	draw_set_transform(c, 0.0, Vector2.ONE)
	_draw_shelter_local(s, sc, tier, accent)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_shelter_local(s: Dictionary, sc: float, tier: int, accent: Color) -> void:
	# Floorplan from getShelterRooms / getShelterYards / drawShelter.
	# Workers and kennel emoji are omitted; occupied cells are brown dots.
	var found_w := _foundation_span(tier, [110.0, 110.0, 185.0, 185.0, 240.0]) * sc
	var found_h := _foundation_span(tier, [55.0, 80.0, 100.0, 120.0, 200.0]) * sc
	var found_x := (-95.0 if tier >= 3 else -55.0) * sc
	var found_y := (-105.0 if tier >= 5 else (-70.0 if tier >= 3 else -35.0)) * sc
	var slab := _round_rect(Rect2(found_x, found_y, found_w, found_h), 6.0)
	draw_colored_polygon(slab, Color("e8e0d8"))
	var slab_line := slab.duplicate()
	if not slab.is_empty():
		slab_line.append(slab[0])
		draw_polyline(slab_line, accent, 2.0, true)
	var yards := _yards(tier, sc)
	for yard in yards:
		_draw_yard(yard, accent)
	var rooms := _rooms(tier, sc)
	var pets_left := int(s.get("pets_inside_count", s.get("petsInsideCount", 0)))
	var reception: Dictionary = {}
	var medical: Dictionary = {}
	var grooming: Dictionary = {}
	for room in rooms:
		_draw_room(room)
		pets_left = _draw_kennels(room, pets_left)
		var kind := str(room.get("type", ""))
		if reception.is_empty() and kind == "reception":
			reception = room
		if medical.is_empty() and kind == "medical":
			medical = room
		if grooming.is_empty() and kind == "grooming":
			grooming = room
	if not reception.is_empty():
		_draw_desk(reception, sc, accent)
	if not medical.is_empty():
		_draw_medical(medical)
	if not grooming.is_empty():
		_draw_grooming(grooming)
	var door_y := found_y + found_h - 6.0 * sc
	draw_rect(Rect2(-6.0 * sc, door_y, 12.0 * sc, 5.0 * sc), Color("8B6914"))
	draw_rect(Rect2(-4.0 * sc, door_y + sc, 8.0 * sc, 3.0 * sc), accent)
	var owner_id := str(s.get("owner_id", s.get("ownerId", "")))
	var banner := "Your Shelter" if owner_id == local_id and local_id != "" else "Shelter"
	var banner_y := found_y - 14.0
	var font := UiStyle.regular()
	var text_w := 80.0
	if font != null:
		text_w = font.get_string_size(banner, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 16.0
	draw_rect(Rect2(-text_w * 0.5, banner_y - 14.0, text_w, 18.0), Color(accent.r, accent.g, accent.b, 0.85))
	_draw_centered(banner, Vector2(0, banner_y), 14, Color.WHITE)
	var icon_x := -36.0
	var icon_y := banner_y - 22.0
	if _flag(s, "has_adoption_center", "hasAdoptionCenter"):
		_draw_centered("Adopt", Vector2(icon_x, icon_y), 11, Color("7bed9f"))
		icon_x += 40.0
	if _flag(s, "has_gravity", "hasGravity"):
		_draw_centered("Pull", Vector2(icon_x, icon_y), 11, Color("70a3ff"))
		icon_x += 36.0
	if _flag(s, "has_advertising", "hasAdvertising"):
		_draw_centered("Ads", Vector2(icon_x, icon_y), 11, Color("ffd93d"))
	var badge := Vector2(found_x + found_w - 8.0, found_y + 8.0)
	var tier_col: Color = TIER_COLORS[clampi(tier - 1, 0, TIER_COLORS.size() - 1)]
	draw_circle(badge, 12.0, tier_col)
	draw_arc(badge, 12.0, 0, TAU, 16, Color.WHITE, 2.0)
	_draw_centered(str(tier), badge + Vector2(0, 4.0), 12, Color("333333") if tier >= 5 else Color.WHITE)
	var stats_y := found_y + found_h + 18.0
	var pets_n := int(s.get("pets_inside_count", s.get("petsInsideCount", 0)))
	var adopts := int(s.get("total_adoptions", s.get("totalAdoptions", 0)))
	_draw_centered("Pets: %d" % pets_n, Vector2(0, stats_y), 12, Color.WHITE)
	_draw_centered("Adoptions: %d" % adopts, Vector2(0, stats_y + 14.0), 12, Color("7bed9f"))


func _foundation_span(tier: int, by_tier: Array) -> float:
	return float(by_tier[clampi(tier, 1, 5) - 1])


func _draw_room(room: Dictionary) -> void:
	var rx := float(room.get("rx", 0))
	var ry := float(room.get("ry", 0))
	var w := float(room.get("w", 0))
	var h := float(room.get("h", 0))
	var kind := str(room.get("type", "corridor"))
	var floor: Color = ROOM_FLOOR.get(kind, Color("d9d0c4"))
	var pts := _round_rect(Rect2(rx, ry, w, h), 3.0)
	draw_colored_polygon(pts, floor)
	var line := pts.duplicate()
	if not line.is_empty():
		line.append(pts[0])
		draw_polyline(line, Color("8a7b6b"), 1.5, true)
	var label := str(room.get("label", ""))
	if label == "":
		return
	var has_slots := int(room.get("slots", 0)) > 0
	var ly := ry + h - 8.0 if has_slots else ry + h * 0.55
	_draw_centered(label, Vector2(rx + w * 0.5, ly), 10, Color(0.39, 0.31, 0.24, 0.7))


func _draw_kennels(room: Dictionary, pets_left: int) -> int:
	var slots := int(room.get("slots", 0))
	if slots <= 0:
		return pets_left
	var rx := float(room.rx)
	var ry := float(room.ry)
	var room_w := float(room.w)
	var room_h := float(room.h)
	var cell := 14.0
	var pad := 3.0
	var cols := maxi(1, int(floorf((room_w - 6.0) / (cell + pad))))
	for i in slots:
		var row := int(i / cols)
		var col := i % cols
		var kx := rx + 4.0 + float(col) * (cell + pad)
		var ky := ry + 4.0 + float(row) * (cell + pad)
		if ky + cell > ry + room_h - 2.0:
			break
		draw_rect(Rect2(kx, ky, cell, cell), Color("efe4d2"))
		draw_rect(Rect2(kx, ky, cell, cell), Color("8a7b6b"), false, 1.0)
		if pets_left > 0:
			draw_circle(Vector2(kx + cell * 0.5, ky + cell * 0.5), 4.0, Color("a0785a"))
			pets_left -= 1
	return pets_left


func _draw_yard(yard: Dictionary, accent: Color) -> void:
	var rx := float(yard.rx)
	var ry := float(yard.ry)
	var w := float(yard.w)
	var h := float(yard.h)
	if w < 4.0 or h < 4.0:
		return
	var pts := _round_rect(Rect2(rx, ry, w, h), 4.0)
	draw_colored_polygon(pts, Color("90c67c"))
	var span_x := maxi(1, int(w) - 12)
	var span_y := maxi(1, int(h) - 12)
	for i in 6:
		var gx := rx + 6.0 + float((i * 37 + 13) % span_x)
		var gy := ry + 6.0 + float((i * 23 + 7) % span_y)
		draw_circle(Vector2(gx, gy), 2.0 + float(i % 2), Color("7db86a"))
	draw_rect(Rect2(rx + 1.0, ry + 1.0, w - 2.0, h - 2.0), accent, false, 1.0)
	if bool(yard.get("path", false)):
		draw_line(Vector2(rx + 8.0, ry + h * 0.5), Vector2(rx + w - 8.0, ry + h * 0.5), Color("c8b898"), 3.0)
	if bool(yard.get("gear", false)):
		draw_arc(Vector2(rx + w * 0.3, ry + h * 0.6), 5.0, 0, TAU, 10, Color("6b8f5a"), 1.2)
		draw_arc(Vector2(rx + w * 0.7, ry + h * 0.4), 6.0, 0, TAU, 12, Color("6b8f5a"), 1.2)
	var label := str(yard.get("label", ""))
	if label != "":
		_draw_centered(label, Vector2(rx + w * 0.5, ry + 12.0), 10, Color(0.16, 0.31, 0.12, 0.65))


func _draw_desk(room: Dictionary, sc: float, accent: Color) -> void:
	var desk_w := float(room.w) * 0.6
	var desk_h := 5.0 * sc
	var desk_x := float(room.rx) + float(room.w) * 0.2
	var desk_y := float(room.ry) + float(room.h) * 0.6
	draw_rect(Rect2(desk_x, desk_y, desk_w, desk_h), Color(accent.r, accent.g, accent.b, 0.7))
	draw_circle(Vector2(desk_x + desk_w * 0.5, desk_y + desk_h + 4.0 * sc), maxf(2.0, 3.0 * sc), Color("6b5b4b"))


func _draw_medical(room: Dictionary) -> void:
	var rx := float(room.rx)
	var ry := float(room.ry)
	var w := float(room.w)
	var h := float(room.h)
	draw_rect(Rect2(rx + w * 0.25, ry + h * 0.35, w * 0.5, h * 0.3), Color("c8d8e0"))
	var cross := Vector2(rx + w * 0.5, ry + h * 0.2)
	draw_rect(Rect2(cross.x - 2.0, cross.y - 4.0, 4.0, 8.0), Color("e05050"))
	draw_rect(Rect2(cross.x - 4.0, cross.y - 2.0, 8.0, 4.0), Color("e05050"))


func _draw_grooming(room: Dictionary) -> void:
	var rx := float(room.rx)
	var ry := float(room.ry)
	var w := float(room.w)
	var h := float(room.h)
	draw_rect(Rect2(rx + w * 0.15, ry + h * 0.25, w * 0.7, h * 0.4), Color("b8d8e8"))
	draw_rect(Rect2(rx + w * 0.3, ry + h * 0.72, w * 0.4, h * 0.2), Color("d8c8b8"))


func _rooms(tier: int, s: float) -> Array:
	var rooms: Array = []
	rooms.append(_room(-50, -30, 35, 30, "reception", "Lobby", 0, s))
	rooms.append(_room(-10, -30, 55, 55, "kennel", "Kennels", 6, s))
	rooms.append(_room(-52, 2, 100, 12, "corridor", "", 0, s))
	if tier >= 2:
		rooms.append(_room(-10, 16, 55, 45, "kennel", "Dog Wing", 8, s))
		rooms.append(_room(-50, 16, 35, 25, "grooming", "Grooming", 0, s))
	if tier >= 3:
		rooms.append(_room(-90, -30, 36, 30, "catRoom", "Cat Room", 5, s))
		rooms.append(_room(50, -30, 36, 30, "birdRoom", "Small Animals", 4, s))
		rooms.append(_room(-90, 2, 36, 25, "medical", "Medical", 0, s))
		rooms.append(_room(-92, 2, 40, 12, "corridor", "", 0, s))
		rooms.append(_room(48, 2, 40, 12, "corridor", "", 0, s))
	if tier >= 4:
		rooms.append(_room(50, 16, 36, 35, "education", "Education", 0, s))
		rooms.append(_room(-90, 30, 36, 28, "breakRoom", "Staff Room", 0, s))
		rooms.append(_room(-92, 28, 182, 10, "corridor", "", 0, s))
	if tier >= 5:
		rooms.append(_room(90, -30, 42, 40, "community", "Community", 0, s))
		rooms.append(_room(90, 14, 42, 38, "kennel", "Overflow", 6, s))
		rooms.append(_room(86, 2, 48, 12, "corridor", "", 0, s))
		rooms.append(_room(-45, -68, 50, 34, "reception", "Adopt Events", 0, s))
		rooms.append(_room(-47, -34, 54, 6, "corridor", "", 0, s))
		rooms.append(_room(-90, 60, 36, 26, "medical", "Quarantine", 0, s))
		rooms.append(_room(-50, 60, 35, 26, "breakRoom", "Supply", 0, s))
		rooms.append(_room(-92, 56, 182, 8, "corridor", "", 0, s))
	return rooms


func _room(rx: float, ry: float, w: float, h: float, kind: String, label: String, slots: int, s: float) -> Dictionary:
	return {
		"rx": rx * s, "ry": ry * s, "w": w * s, "h": h * s,
		"type": kind, "label": label, "slots": slots,
	}


func _yards(tier: int, s: float) -> Array:
	var yards: Array = []
	if tier < 2:
		yards.append(_yard(-50, 16, 35, 30, "Yard", false, false, s))
	if tier >= 2 and tier < 4:
		yards.append(_yard(50, 16, 36, 40, "Dog Walk", true, true, s))
		yards.append(_yard(-50, 44, 35, 22, "Yard", false, false, s))
	if tier >= 3 and tier < 5:
		yards.append(_yard(-90, -65, 36, 30, "Cat Yard", false, false, s))
		yards.append(_yard(50, -65, 36, 30, "Play Area", true, false, s))
	if tier >= 4:
		yards.append(_yard(50, 55, 36, 30, "Dog Walk", true, true, s))
		yards.append(_yard(-90, 62, 36, 22, "Garden", false, true, s))
		yards.append(_yard(-50, 44, 35, 12, "Yard", false, false, s))
	if tier >= 5:
		yards.append(_yard(-10, 64, 55, 24, "Courtyard", false, true, s))
		yards.append(_yard(-90, -100, 222, 28, "Entrance Gardens", false, true, s))
		yards.append(_yard(-90, -68, 40, 34, "Cat Yard", false, false, s))
		yards.append(_yard(90, -68, 42, 34, "Play Area", true, false, s))
		yards.append(_yard(90, 56, 42, 30, "Agility", true, true, s))
		yards.append(_yard(-90, 88, 36, 20, "Garden", false, true, s))
	return yards


func _yard(rx: float, ry: float, w: float, h: float, label: String, gear: bool, path: bool, s: float) -> Dictionary:
	return {
		"rx": rx * s, "ry": ry * s, "w": w * s, "h": h * s,
		"label": label, "gear": gear, "path": path,
	}


func _draw_ground(season: String, rect: Rect2) -> void:
	# paintGroundDecor. Lattice hashes are the same formulas as the canvas.
	var margin := 120.0
	if season == "winter":
		_draw_patches(rect, 0, 300.0, margin, 0.017, 0.013, 0.55, 30.0, 60.0, 0.7, PI, 7.0, 13.0, 0.5)
	elif season == "spring":
		_draw_vegetation(rect)
		_draw_flowers(rect)
	elif season == "summer":
		_draw_patches(rect, 1, 280.0, margin, 0.019, 0.011, 0.45, 25.0, 55.0, 0.65, TAU, 9.0, 15.0, 0.4)
	if season == "fall":
		_draw_patches(rect, 2, 200.0, margin, 0.021, 0.017, 0.5, 20.0, 40.0, 0.7, PI, 7.0, 11.0, 0.5)
	var dot: Color = SEASON_DOT.get(season, Color(1, 1, 1, 0.3))
	var x0 := floorf((rect.position.x - DOT_SPACING) / DOT_SPACING) * DOT_SPACING
	var y0 := floorf((rect.position.y - DOT_SPACING) / DOT_SPACING) * DOT_SPACING
	var x1 := ceilf((rect.end.x + DOT_SPACING) / DOT_SPACING) * DOT_SPACING
	var y1 := ceilf((rect.end.y + DOT_SPACING) / DOT_SPACING) * DOT_SPACING
	var x := x0
	while x <= x1:
		var y := y0
		while y <= y1:
			draw_rect(Rect2(x - DOT_R, y - DOT_R, DOT_R * 2.0, DOT_R * 2.0), dot)
			y += DOT_SPACING
		x += DOT_SPACING


func _patch_color(kind: int, t: float) -> Color:
	if kind == 0:
		if t > 0.3:
			return Color(220.0 / 255.0, 235.0 / 255.0, 248.0 / 255.0, 0.4)
		return Color(200.0 / 255.0, 220.0 / 255.0, 240.0 / 255.0, 0.3)
	if kind == 1:
		if t > 0.25:
			return Color(160.0 / 255.0, 140.0 / 255.0, 80.0 / 255.0, 0.2)
		return Color(140.0 / 255.0, 120.0 / 255.0, 60.0 / 255.0, 0.15)
	if t > 0.3:
		return Color(180.0 / 255.0, 120.0 / 255.0, 50.0 / 255.0, 0.12)
	return Color(160.0 / 255.0, 100.0 / 255.0, 40.0 / 255.0, 0.1)


func _draw_patches(rect: Rect2, kind: int, spacing: float, margin: float, ax: float, ay: float, skip_above: float, r0: float, r_span: float, ry_scale: float, rot_scale: float, ox_mul: float, oy_mul: float, off_scale: float) -> void:
	var x0 := floorf((rect.position.x - margin) / spacing) * spacing
	var y0 := floorf((rect.position.y - margin) / spacing) * spacing
	var x1 := ceilf((rect.end.x + margin) / spacing) * spacing
	var y1 := ceilf((rect.end.y + margin) / spacing) * spacing
	var px := x0
	while px <= x1:
		var py := y0
		while py <= y1:
			var h := _decor_hash(px, py, ax, ay)
			var t := h - floorf(h)
			if t <= skip_above:
				var patch_r := r0 + t * r_span
				var off := Vector2(fmod(h * ox_mul, spacing) * off_scale, fmod(h * oy_mul, spacing) * off_scale)
				_draw_ellipse(Vector2(px, py) + off, patch_r, patch_r * ry_scale, t * rot_scale, _patch_color(kind, t))
			py += spacing
		px += spacing


func _draw_vegetation(rect: Rect2) -> void:
	# isInVegetationPatch on the 60px lattice. Each hit is a 60×60 square.
	var spacing := 60.0
	var x0 := floorf((rect.position.x - spacing) / spacing) * spacing
	var y0 := floorf((rect.position.y - spacing) / spacing) * spacing
	var x1 := ceilf((rect.end.x + spacing) / spacing) * spacing
	var y1 := ceilf((rect.end.y + spacing) / spacing) * spacing
	var col := Color(20.0 / 255.0, 90.0 / 255.0, 20.0 / 255.0, 0.25)
	var vx := x0
	while vx <= x1:
		var vy := y0
		while vy <= y1:
			if GameConstants.is_in_vegetation_patch(vx, vy):
				draw_rect(Rect2(vx - spacing * 0.5, vy - spacing * 0.5, spacing, spacing), col)
			vy += spacing
		vx += spacing


func _draw_flowers(rect: Rect2) -> void:
	var spacing := 150.0
	var x0 := floorf((rect.position.x - spacing) / spacing) * spacing
	var y0 := floorf((rect.position.y - spacing) / spacing) * spacing
	var x1 := ceilf((rect.end.x + spacing) / spacing) * spacing
	var y1 := ceilf((rect.end.y + spacing) / spacing) * spacing
	var fx := x0
	while fx <= x1:
		var fy := y0
		while fy <= y1:
			var h := _decor_hash(fx, fy, 0.031, 0.023)
			var t := h - floorf(h)
			if t <= 0.4:
				var idx := int(floorf(t * 5.0 * float(FLOWER_COLORS.size()))) % FLOWER_COLORS.size()
				var at := Vector2(fx + fmod(h * 11.0, spacing) * 0.6, fy + fmod(h * 17.0, spacing) * 0.6)
				draw_circle(at, 2.0, FLOWER_COLORS[idx])
			fy += spacing
		fx += spacing


func _init_weather() -> void:
	_weather_rng.seed = 48004800
	_snow.clear()
	for _i in 120:
		_snow.append({
			"x": _weather_rng.randf() * 2000.0,
			"y": _weather_rng.randf() * 2000.0,
			"r": 1.0 + _weather_rng.randf() * 2.5,
			"speed": 20.0 + _weather_rng.randf() * 40.0,
			"drift": (_weather_rng.randf() - 0.5) * 15.0,
		})
	_leaves.clear()
	for _i in 80:
		_leaves.append({
			"x": _weather_rng.randf() * 2000.0,
			"y": _weather_rng.randf() * 2000.0,
			"r": 2.0 + _weather_rng.randf() * 3.0,
			"angle": _weather_rng.randf() * TAU,
			"speed": 30.0 + _weather_rng.randf() * 50.0,
			"color": LEAF_COLORS[_weather_rng.randi() % LEAF_COLORS.size()],
			"rot": (_weather_rng.randf() - 0.5) * 4.0,
		})


func _step_weather(delta: float) -> void:
	var season := _season()
	var rect := _view_rect()
	if season == "winter":
		for flake in _snow:
			flake["y"] = float(flake["y"]) + float(flake["speed"]) * delta
			flake["x"] = float(flake["x"]) + float(flake["drift"]) * delta
			if float(flake["y"]) > rect.end.y + 20.0:
				flake["y"] = rect.position.y - 20.0
				flake["x"] = rect.position.x + _weather_rng.randf() * maxf(1.0, rect.size.x)
			if float(flake["x"]) < rect.position.x - 20.0:
				flake["x"] = rect.end.x + 10.0
			elif float(flake["x"]) > rect.end.x + 20.0:
				flake["x"] = rect.position.x - 10.0
	elif season == "fall":
		var wind := GameConstants.get_wind_multiplier(_int_key(snap, "tick"))
		for leaf in _leaves:
			var ang := float(leaf["angle"])
			leaf["x"] = float(leaf["x"]) + (float(leaf["speed"]) * wind * 0.8 + sin(ang) * 10.0) * delta
			leaf["y"] = float(leaf["y"]) + (float(leaf["speed"]) * 0.4 + cos(ang) * 5.0) * delta
			leaf["angle"] = ang + float(leaf["rot"]) * delta
			if float(leaf["y"]) > rect.end.y + 20.0:
				leaf["y"] = rect.position.y - 20.0
				leaf["x"] = rect.position.x + _weather_rng.randf() * maxf(1.0, rect.size.x)
			if float(leaf["x"]) > rect.end.x + 40.0:
				leaf["x"] = rect.position.x - 30.0
				leaf["y"] = rect.position.y + _weather_rng.randf() * maxf(1.0, rect.size.y)
			elif float(leaf["x"]) < rect.position.x - 40.0:
				leaf["x"] = rect.end.x + 20.0


func _draw_weather(season: String) -> void:
	var rect := _view_rect()
	if season == "winter":
		for flake in _snow:
			var p := Vector2(float(flake["x"]), float(flake["y"]))
			if p.x < rect.position.x - 10.0 or p.x > rect.end.x + 10.0:
				continue
			if p.y < rect.position.y - 10.0 or p.y > rect.end.y + 10.0:
				continue
			draw_circle(p, float(flake["r"]), Color(1, 1, 1, 0.8))
	elif season == "fall":
		var tick := _int_key(snap, "tick")
		var wind := GameConstants.get_wind_multiplier(tick)
		var fade := 0.08 + absf(wind - 1.0) * 0.3
		var streak := Color(200.0 / 255.0, 200.0 / 255.0, 200.0 / 255.0, 0.5 * fade)
		var angle := -0.3 if wind > 1.0 else 0.3
		var dir := Vector2(cos(angle), sin(angle)) * (30.0 + absf(wind - 1.0) * 80.0)
		var span_x := maxf(1.0, rect.size.x + 200.0)
		var span_y := maxf(1.0, rect.size.y + 200.0)
		for i in 25:
			var sx := rect.position.x + fmod(float(i * 137 + tick * 2), span_x) - 100.0
			var sy := rect.position.y + fmod(float(i * 89 + tick * 3), span_y) - 100.0
			draw_line(Vector2(sx, sy), Vector2(sx, sy) + dir, streak, 1.0)
		for leaf in _leaves:
			var p := Vector2(float(leaf["x"]), float(leaf["y"]))
			if p.x < rect.position.x - 10.0 or p.x > rect.end.x + 10.0:
				continue
			if p.y < rect.position.y - 10.0 or p.y > rect.end.y + 10.0:
				continue
			var rad := float(leaf["r"])
			draw_set_transform(p, float(leaf["angle"]), Vector2.ONE)
			draw_colored_polygon(PackedVector2Array([
				Vector2(0, -rad), Vector2(rad * 0.7, 0), Vector2(0, rad), Vector2(-rad * 0.7, 0),
			]), leaf["color"])
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _load_public(filename: String) -> Texture2D:
	# The web export can only read files packed into the build. assets/ is that copy
	# of client/public (breeder-mill.png, adoption-event-transparent.png).
	var packed := load("res://assets/%s" % filename)
	if packed is Texture2D:
		return packed
	var path := ProjectSettings.globalize_path("res://").path_join("../client/public/%s" % filename).simplify_path()
	if not FileAccess.file_exists(path):
		push_warning("Adoptar client image missing: %s" % path)
		return null
	var img := Image.load_from_file(path)
	if img == null or img.is_empty():
		push_warning("Adoptar client image failed to load: %s" % path)
		return null
	return ImageTexture.create_from_image(img)


func _follow_point() -> Vector2:
	# Camera eases toward the predicted van. The sprite uses the smoothed display pose.
	if _net and _pred_ok and local_id != "" and local_id != "spectator":
		return _pred
	var me := _local_player()
	if me.is_empty():
		return Vector2(GameConstants.MAP_WIDTH * 0.5, GameConstants.MAP_HEIGHT * 0.5)
	return Vector2(_num(me, "x"), _num(me, "y"))


func set_move_flags(flags: int) -> void:
	_move_flags = flags


func pan_to_world(world_pos: Vector2) -> void:
	# client/src/main.ts panCameraToMinimapPos. Spectators drop follow and
	# put the camera on the clicked world point. Eliminated observers do not
	# use the minimap (WASD, arrows, and drag only).
	if local_id == "spectator":
		_set_spectator_free_look(world_pos)
		return
	if local_eliminated():
		return
	var follow := _follow_point()
	drag_offset = world_pos - follow
	_clamp_drag(follow)


func local_eliminated() -> bool:
	var me := _local_player()
	return not me.is_empty() and bool(me.get("eliminated", false))


func spectator_followed_id() -> String:
	if local_id != "spectator" or _spec_free:
		return ""
	var alive := _alive_players()
	if alive.is_empty():
		return ""
	return str((alive[_spec_index % alive.size()] as Dictionary).get("id", ""))


func spectator_follow_index() -> int:
	return _spec_index


func spectator_is_free_look() -> bool:
	return local_id == "spectator" and _spec_free


func spectator_hud_player() -> Dictionary:
	if local_id != "spectator" or _spec_free:
		return {}
	var alive := _alive_players()
	if alive.is_empty():
		return {}
	return alive[_spec_index % alive.size()]


func cycle_spectator(step: int) -> String:
	# client/src/main.ts onKeyDown. Right/D increments. Left/A clamps at 0.
	# The render index wraps with modulo. Free look ends.
	if local_id != "spectator" or step == 0:
		return spectator_followed_id()
	if step > 0:
		_spec_index += 1
	else:
		_spec_index = maxi(0, _spec_index - 1)
	_spec_free = false
	_spectator_camera()
	_refresh_spec_hud()
	return spectator_followed_id()


func select_spectator_screen(screen: Vector2) -> String:
	# client/src/main.ts handleObserverTapOnVan. First living van within 70px.
	if local_id != "spectator":
		return ""
	var world := _screen_to_world(screen)
	var alive := _alive_players()
	var reach := VAN_TAP_RADIUS * VAN_TAP_RADIUS
	for i in alive.size():
		var pl: Dictionary = alive[i]
		var delta := world - Vector2(_num(pl, "x"), _num(pl, "y"))
		if delta.length_squared() <= reach:
			_spec_index = i
			_spec_free = false
			_spectator_camera()
			_refresh_spec_hud()
			return str(pl.get("id", ""))
	return ""


func _set_spectator_free_look(world_pos: Vector2) -> void:
	_spec_free = true
	_spec_cam = world_pos
	_spectator_camera()
	_refresh_spec_hud()


func _spectator_camera() -> void:
	# client/src/main.ts getCamera when isObserver. Snap on target change,
	# otherwise ease with CAMERA_SMOOTH toward the interpolated van.
	if not _spec_free:
		var alive := _alive_players()
		if not alive.is_empty():
			var target: Dictionary = alive[_spec_index % alive.size()]
			var id := str(target.get("id", ""))
			var it := _body_draw_pos(target)
			if _spec_followed_id != id:
				_spec_cam = it
				_spec_followed_id = id
			else:
				_spec_cam += (it - _spec_cam) * GameConstants.CAMERA_SMOOTH
	cam_pos = _clamp_cam(_spec_cam)
	if camera != null:
		camera.position = cam_pos


func _eliminated_camera() -> void:
	# client/src/main.ts tick: WASD and arrows pan observerCamera while eliminated.
	if not _elim_ready:
		var me := _local_player()
		if me.is_empty():
			_elim_cam = cam_pos
		else:
			_elim_cam = Vector2(_num(me, "x"), _num(me, "y"))
		_elim_ready = true
	if not _typing():
		var step := OBSERVER_PAN_SPEED
		if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
			_elim_cam.y -= step
		if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
			_elim_cam.y += step
		if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
			_elim_cam.x -= step
		if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
			_elim_cam.x += step
	_elim_cam = _clamp_cam(_elim_cam)
	cam_pos = _elim_cam
	if camera != null:
		camera.position = cam_pos


func _spectator_input(event: InputEvent) -> void:
	if event is InputEventKey and (event as InputEventKey).pressed and not _typing():
		var step := _spectator_key_step(event as InputEventKey)
		if step != 0:
			cycle_spectator(step)
		return
	if event is InputEventScreenTouch:
		_note_touch()
		var touch := event as InputEventScreenTouch
		if touch.index != 0:
			return
		if touch.pressed:
			_touching = true
			_touch_origin = touch.position
			_touch_last = touch.position
		elif _touching:
			_touch_last = touch.position
			_finish_spectator_swipe()
			_touching = false
		return
	if event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index != 0 or not _touching:
			return
		_note_touch()
		_touch_last = drag.position
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT or mb.pressed:
			return
		if Time.get_ticks_msec() < _ignore_mouse_until:
			return
		select_spectator_screen(mb.position)


func _eliminated_input(event: InputEvent) -> void:
	# client/src/main.ts mousedown/mousemove on the canvas while isPlayerObserver.
	if event is InputEventMouseButton:
		_elim_dragging = (event as InputEventMouseButton).pressed
	elif event is InputEventMouseMotion and _elim_dragging:
		var motion := event as InputEventMouseMotion
		var zoom := 1.0
		if camera != null and camera.zoom.x != 0.0:
			zoom = camera.zoom.x
		_elim_cam -= motion.relative / zoom
		_elim_ready = true
		_elim_cam = _clamp_cam(_elim_cam)
		cam_pos = _elim_cam
		if camera != null:
			camera.position = cam_pos


func _finish_spectator_swipe() -> void:
	# client/src/main.ts touchend: horizontal swipe cycles, a short tap selects.
	var delta := _touch_last - _touch_origin
	var dist := delta.length()
	if dist >= GameConstants.JOYSTICK_DEADZONE:
		var nx := delta.x / dist
		if nx > 0.5:
			cycle_spectator(1)
		elif nx < -0.5:
			cycle_spectator(-1)
		return
	select_spectator_screen(_touch_last)


func _spectator_key_step(event: InputEventKey) -> int:
	# KeyboardEvent.code: ArrowRight/KeyD next, ArrowLeft/KeyA previous. Not Space.
	if _spec_key_next(event.physical_keycode) or _spec_key_next(event.keycode):
		return 1
	if _spec_key_prev(event.physical_keycode) or _spec_key_prev(event.keycode):
		return -1
	return 0


func _spec_key_next(code: Key) -> bool:
	return code == KEY_RIGHT or code == KEY_D


func _spec_key_prev(code: Key) -> bool:
	return code == KEY_LEFT or code == KEY_A


func _alive_players() -> Array:
	var out: Array = []
	for p in snap.get("players", []):
		if typeof(p) != TYPE_DICTIONARY:
			continue
		if bool(p.get("eliminated", false)):
			continue
		out.append(p)
	return out


func _reset_observer_camera() -> void:
	_spec_index = 0
	_spec_free = false
	_spec_followed_id = ""
	_spec_cam = Vector2(GameConstants.MAP_WIDTH * 0.5, GameConstants.MAP_HEIGHT * 0.5)
	_elim_ready = false
	_elim_dragging = false
	_touching = false


func _refresh_spec_hud() -> void:
	if _hud != null and _hud.has_method("update_from"):
		_hud.update_from(snap, local_id)


func _screen_to_world(screen: Vector2) -> Vector2:
	var view := Vector2(1280, 720)
	var vp := get_viewport()
	if vp != null:
		view = vp.get_visible_rect().size
	var zoom := Vector2.ONE
	if camera != null:
		zoom = camera.zoom
	if zoom.x == 0.0:
		zoom.x = 1.0
	if zoom.y == 0.0:
		zoom.y = 1.0
	return cam_pos + Vector2((screen.x - view.x * 0.5) / zoom.x, (screen.y - view.y * 0.5) / zoom.y)


func _note_touch() -> void:
	_ignore_mouse_until = Time.get_ticks_msec() + 500


func _typing() -> bool:
	var vp := get_viewport()
	if vp == null:
		return false
	var focus := vp.gui_get_focus_owner()
	return focus is LineEdit or focus is TextEdit


func clear_match_view() -> void:
	_net = false
	_move_flags = 0
	_pred_ok = false
	_local_frozen = false
	if _input != null:
		_input.block_movement = false
	_bodies.clear()
	_pets_motion.clear()
	snap = {}
	local_id = ""
	_adopt_anims.clear()
	_last_van_pets = []
	_last_shelter_pets = []
	_last_adoptions = -1
	_board_anims.clear()
	_board_ready = false
	_outdoor_mem.clear()
	_carried_mem.clear()
	_carried_known_mem.clear()
	_carry_count_mem.clear()
	_wheel_roll.clear()
	_wheel_shown.clear()
	drag_offset = Vector2.ZERO
	_cam_snapped = false
	_have_follow = false
	_reset_observer_camera()
	var gh := get_node_or_null("GameplayHud")
	if gh != null and gh.has_method("hide_match"):
		gh.hide_match()
	var feel := get_node_or_null("GameFeel")
	if feel != null and feel.has_method("reset_track"):
		feel.reset_track()
	queue_redraw()


func stray_visual_id(pet_type: int) -> String:
	var n := STRAY_ANIMALS.size()
	if n <= 0:
		return "cat"
	var i := pet_type % n
	if i < 0:
		i += n
	return STRAY_ANIMALS[i]


func predict_local_step(pos: Vector2, flags: int, delta: float, body: Dictionary, season: String, tick: int) -> Vector2:
	# client/src/main.ts predictPlayerByDt. Display only. The server sim is unchanged.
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
	var x := pos.x
	var y := pos.y
	if dx != 0.0 or dy != 0.0:
		var length := sqrt(dx * dx + dy * dy)
		var speed := _predict_speed(pos, body, season, tick)
		var step := speed * delta
		x += (dx / length) * step
		y += (dy / length) * step
	var radius := GameConstants.VAN_FIXED_RADIUS
	x = clampf(x, radius, GameConstants.MAP_WIDTH - radius)
	y = clampf(y, radius, GameConstants.MAP_HEIGHT - radius)
	return Vector2(x, y)


func body_position_at(samples: Array, now_msec: int) -> Vector2:
	# Render INTERP_BUFFER_MS behind the newest sample, lerping the two that bracket that time.
	if samples.is_empty():
		return Vector2.ZERO
	var render_t := float(now_msec - INTERP_BUFFER_MS)
	var first: Vector3 = samples[0]
	if first.x > render_t:
		var last: Vector3 = samples[samples.size() - 1]
		return Vector2(last.y, last.z)
	var prev: Vector3 = first
	for i in range(1, samples.size()):
		var nxt: Vector3 = samples[i]
		if nxt.x >= render_t:
			var span := maxf(1.0, nxt.x - prev.x)
			var u := clampf((render_t - prev.x) / span, 0.0, 1.0)
			return Vector2(prev.y, prev.z).lerp(Vector2(nxt.y, nxt.z), u)
		prev = nxt
	return Vector2(prev.y, prev.z)


func _predict_speed(pos: Vector2, body: Dictionary, season: String, tick: int) -> float:
	var base := GameConstants.SHELTER_SPEED
	if bool(body.get("van_speed", body.get("vanSpeedUpgrade", false))):
		base *= GameConstants.VAN_SPEED_MULT
	base *= float(GameConstants.SEASON_SPEED.get(season, 1.0))
	if season == "spring" and GameConstants.is_in_vegetation_patch(pos.x, pos.y):
		base *= GameConstants.SPRING_VEGETATION_SPEED
	if season == "fall":
		base *= GameConstants.get_wind_multiplier(tick)
	var until := int(body.get("speed_boost_until", body.get("speedBoostUntil", 0)))
	if until > tick:
		base *= GameConstants.SPEED_BOOST_MULTIPLIER
	return base


func _advance_local(delta: float) -> void:
	if bool(snap.get("match_over", false)):
		_move_flags = 0
		return
	if not _pred_ok or _local_frozen or local_id == "" or local_id == "spectator":
		return
	var me := _local_player()
	if me.is_empty():
		return
	_pred = predict_local_step(_pred, _move_flags, delta, me, _season(), _int_key(snap, "tick"))
	var age := float(Time.get_ticks_msec() - _srv_msec) / 1000.0
	var expected := _srv_pos + _srv_vel * age
	var err := expected - _pred
	var dist := err.length()
	if dist > 200.0:
		_pred = expected
		_disp = expected
	elif dist > 4.0:
		_pred = _pred.lerp(expected, clampf(delta * 8.0, 0.0, 1.0))
	_disp = _disp.lerp(_pred, PLAYER_DISPLAY_SMOOTH)
	if _disp.distance_to(_pred) < 0.05:
		_disp = _pred


func _ingest_motion() -> void:
	var now := Time.get_ticks_msec()
	var seen_players := {}
	for p in snap.get("players", []):
		if typeof(p) != TYPE_DICTIONARY:
			continue
		var id := str(p.get("id", ""))
		if id == "":
			continue
		seen_players[id] = true
		if id == local_id:
			_reconcile_local(p, now)
		else:
			_push_sample(_bodies, id, _num(p, "x"), _num(p, "y"), now)
	_drop_missing(_bodies, seen_players)
	var seen_pets := {}
	for pet in snap.get("pets", []):
		if typeof(pet) != TYPE_DICTIONARY:
			continue
		var pid := str(pet.get("id", ""))
		if pid == "":
			continue
		seen_pets[pid] = true
		_push_sample(_pets_motion, pid, _num(pet, "x"), _num(pet, "y"), now)
	_drop_missing(_pets_motion, seen_pets)


func _reconcile_local(p: Dictionary, now: int) -> void:
	var server := Vector2(_num(p, "x"), _num(p, "y"))
	_srv_pos = server
	_srv_vel = Vector2(_num(p, "vx"), _num(p, "vy")) * float(GameConstants.TICK_RATE)
	_srv_msec = now
	_local_frozen = bool(p.get("eliminated", false))
	if not _pred_ok or _local_frozen or server.distance_to(_pred) > 200.0:
		_pred = server
		_disp = server
		_pred_ok = true


func _push_sample(bucket: Dictionary, id: String, x: float, y: float, now: int) -> void:
	var samples: Array = bucket.get(id, [])
	samples.append(Vector3(float(now), x, y))
	var keep: Array = []
	for sample in samples:
		var point := sample as Vector3
		if float(now) - point.x < 500.0:
			keep.append(point)
	if keep.size() > 6:
		keep = keep.slice(keep.size() - 6)
	bucket[id] = keep


func _drop_missing(bucket: Dictionary, seen: Dictionary) -> void:
	var drop: Array = []
	for id in bucket.keys():
		if not seen.has(id):
			drop.append(id)
	for id in drop:
		bucket.erase(id)


func _body_draw_pos(p: Dictionary) -> Vector2:
	var id := str(p.get("id", ""))
	if _net and id == local_id and _pred_ok:
		return _disp
	if _net and _bodies.has(id):
		return body_position_at(_bodies[id], Time.get_ticks_msec())
	return Vector2(_num(p, "x"), _num(p, "y"))


func _pet_draw_pos(pet: Dictionary) -> Vector2:
	var id := str(pet.get("id", ""))
	if _net and _pets_motion.has(id):
		return body_position_at(_pets_motion[id], Time.get_ticks_msec())
	return Vector2(_num(pet, "x"), _num(pet, "y"))


func _stray_texture(animal: String) -> Texture2D:
	for i in STRAY_ANIMALS.size():
		if STRAY_ANIMALS[i] == animal and i < _stray_tex.size():
			return _stray_tex[i]
	return null


func _camp_pet_texture(animal: String) -> Texture2D:
	if _camp_pet_tex.has(animal):
		return _camp_pet_tex[animal]
	var path := "res://assets/mobile/camp-pet-%s.png" % animal
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	_camp_pet_tex[animal] = tex
	return tex


func _local_player() -> Dictionary:
	if local_id == "":
		return {}
	for p in snap.get("players", []):
		if typeof(p) == TYPE_DICTIONARY and str(p.get("id", "")) == local_id:
			return p
	return {}


func _player_present() -> bool:
	return not _local_player().is_empty()


func _clamp_drag(follow: Vector2) -> void:
	var lim := _cam_limits()
	drag_offset.x = clampf(drag_offset.x, lim.position.x - follow.x, lim.end.x - follow.x)
	drag_offset.y = clampf(drag_offset.y, lim.position.y - follow.y, lim.end.y - follow.y)


func _clamp_cam(p: Vector2) -> Vector2:
	var lim := _cam_limits()
	return Vector2(
		clampf(p.x, lim.position.x, lim.end.x),
		clampf(p.y, lim.position.y, lim.end.y)
	)


func _van_visual_extent() -> Vector2:
	# Same body and wheel math as _draw_van. x is how far the sprite reaches
	# above the van center, y is how far it reaches below (wheel bottoms).
	var half := GameConstants.VAN_BASE_SIZE
	var van_h := half * 1.2
	var wheel_r := minf(10.0, half * 0.25)
	return Vector2(van_h * 0.5, van_h * 0.5 + wheel_r * 0.3 + wheel_r)


func _cam_limits() -> Rect2:
	# client/src/main.ts getCamera: center stays where the full view is inside
	# the map (top-left in [0, MAP - view]). The bars in client/index.html are
	# overlays (.top-bar 48px, .bottom-bar 72px). Shift the center limits by
	# that inset, plus the sprite that hangs past VAN_FIXED_RADIUS, so the van
	# along the bottom edge sits on the world above the bar.
	var half := _view_half()
	var extent := _van_visual_extent()
	var radius := GameConstants.VAN_FIXED_RADIUS
	var bars := _hud_pad()
	var top_pad := bars.x + extent.x - radius
	var bottom_pad := bars.y + extent.y - radius
	var lo := Vector2(half.x, half.y - top_pad)
	var hi := Vector2(GameConstants.MAP_WIDTH - half.x, GameConstants.MAP_HEIGHT - half.y + bottom_pad)
	if lo.x > hi.x:
		lo.x = GameConstants.MAP_WIDTH * 0.5
		hi.x = lo.x
	if lo.y > hi.y:
		lo.y = GameConstants.MAP_HEIGHT * 0.5
		hi.y = lo.y
	return Rect2(lo, hi - lo)


func _hud_pad() -> Vector2:
	var gh := get_node_or_null("GameplayHud")
	if gh != null and gh.has_method("bar_pad"):
		var pad = gh.bar_pad()
		if pad is Vector2 and pad.x > 0.0 and pad.y > 0.0:
			return pad
	return Vector2(HudScript.HUD_TOP_PX, HudScript.HUD_BOTTOM_PX)


func _view_half() -> Vector2:
	var view := Vector2(1280, 720)
	var vp := get_viewport()
	if vp != null:
		view = vp.get_visible_rect().size
	var zoom := Vector2.ONE
	if camera != null:
		zoom = camera.zoom
	if zoom.x == 0.0:
		zoom.x = 1.0
	if zoom.y == 0.0:
		zoom.y = 1.0
	return Vector2(view.x / zoom.x, view.y / zoom.y) * 0.5


func _view_rect() -> Rect2:
	var half := _view_half()
	return Rect2(cam_pos - half, half * 2.0)


func _offscreen(p: Vector2, margin: float) -> bool:
	var half := _view_half() + Vector2(margin, margin)
	return absf(p.x - cam_pos.x) > half.x or absf(p.y - cam_pos.y) > half.y


func _season() -> String:
	var s := str(snap.get("season", ""))
	if s == "":
		return GameConstants.get_current_season()
	return s


func _van_fill(p: Dictionary) -> Color:
	if bool(p.get("eliminated", false)):
		return Color(100.0 / 255.0, 100.0 / 255.0, 100.0 / 255.0, 0.5)
	var id := str(p.get("id", ""))
	var team := str(p.get("team", ""))
	if id.begins_with("cpu-") and (team == "red" or team == "blue"):
		return Color("c0392b") if team == "red" else Color("2980b9")
	var raw := str(p.get("color", p.get("shelter_color", p.get("shelterColor", ""))))
	if raw.begins_with("gradient:"):
		var parts := raw.split(":")
		raw = parts[1] if parts.size() > 1 else ""
	if raw.begins_with("#") and (raw.length() == 7 or raw.length() == 9):
		return Color(raw)
	if id == local_id and local_id != "":
		return Color("7bed9f")
	return _hash_color(id if id != "" else "van")


func _window_color(p: Dictionary) -> Color:
	var team := str(p.get("team", ""))
	if team == "red":
		return Color(231.0 / 255.0, 76.0 / 255.0, 60.0 / 255.0, 0.75)
	if team == "blue":
		return Color(52.0 / 255.0, 152.0 / 255.0, 219.0 / 255.0, 0.75)
	return Color(135.0 / 255.0, 206.0 / 255.0, 250.0 / 255.0, 0.7)


func _owner_accent(s: Dictionary) -> Color:
	var oid := str(s.get("owner_id", s.get("ownerId", "")))
	for p in snap.get("players", []):
		if typeof(p) == TYPE_DICTIONARY and str(p.get("id", "")) == oid:
			return _van_fill(p)
	if oid == local_id and local_id != "":
		return Color("7bed9f")
	return _hash_color(oid if oid != "" else "shelter")


func _hash_color(id: String) -> Color:
	# client/src/main.ts hashColor: hsl(hash % 360, 72%, 58%).
	var h := 0
	for i in id.length():
		h = (h * 31 + id.unicode_at(i)) & 0xFFFFFFFF
	return _hsl(float(h % 360), 0.72, 0.58)


func _hsl(hue_deg: float, sat: float, light: float) -> Color:
	var c := (1.0 - absf(2.0 * light - 1.0)) * sat
	var hp := hue_deg / 60.0
	var x := c * (1.0 - absf(fmod(hp, 2.0) - 1.0))
	var rgb := Vector3.ZERO
	if hp < 1.0:
		rgb = Vector3(c, x, 0)
	elif hp < 2.0:
		rgb = Vector3(x, c, 0)
	elif hp < 3.0:
		rgb = Vector3(0, c, x)
	elif hp < 4.0:
		rgb = Vector3(0, x, c)
	elif hp < 5.0:
		rgb = Vector3(x, 0, c)
	else:
		rgb = Vector3(c, 0, x)
	var m := light - c * 0.5
	return Color(rgb.x + m, rgb.y + m, rgb.z + m)


func _pets_in(p: Dictionary) -> int:
	if p.has("pets_inside_count"):
		return int(p["pets_inside_count"])
	if p.has("petsInsideCount"):
		return int(p["petsInsideCount"])
	for key in ["pets_inside", "petsInside", "pets"]:
		if p.has(key) and p[key] is Array:
			return (p[key] as Array).size()
	return int(p.get("pets", 0)) if typeof(p.get("pets", 0)) != TYPE_ARRAY else 0


func _pet_type(pet: Dictionary) -> int:
	return int(pet.get("pet_type", pet.get("petType", pet.get("type", 0))))


func _flag(d: Dictionary, snake: String, camel: String) -> bool:
	return bool(d.get(snake, d.get(camel, false)))


func _num(d: Dictionary, key: String, fallback: float = 0.0) -> float:
	var v = d.get(key, fallback)
	if v == null:
		return fallback
	return float(v)


func _int_key(d: Dictionary, key: String) -> int:
	var v = d.get(key, 0)
	if v == null:
		return 0
	return int(v)


func _decor_hash(x: float, y: float, ax: float, ay: float) -> float:
	return sin(x * ax + y * ay) * 43758.5453


func _title_type(raw: String) -> String:
	var out := ""
	for part in raw.replace("_", " ").split(" ", false):
		if part == "":
			continue
		out += part.substr(0, 1).to_upper() + part.substr(1) + " "
	return out.strip_edges()


func _draw_centered(text: String, baseline_center: Vector2, size: int, color: Color) -> void:
	if text == "":
		return
	var font := UiStyle.bold()
	if font == null:
		return
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var at := Vector2(baseline_center.x - width * 0.5, baseline_center.y)
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4, Color(0, 0, 0, 0.8))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


func _draw_dashed_rect(rect: Rect2, color: Color, width: float, dash: float, gap: float) -> void:
	var a := rect.position
	var b := Vector2(rect.end.x, rect.position.y)
	var c := rect.end
	var d := Vector2(rect.position.x, rect.end.y)
	_draw_dashed_line(a, b, color, width, dash, gap)
	_draw_dashed_line(b, c, color, width, dash, gap)
	_draw_dashed_line(c, d, color, width, dash, gap)
	_draw_dashed_line(d, a, color, width, dash, gap)


func _draw_dashed_line(a: Vector2, b: Vector2, color: Color, width: float, dash: float, gap: float) -> void:
	var dir := b - a
	var length := dir.length()
	if length < 0.001:
		return
	dir /= length
	var t := 0.0
	while t < length:
		var t2 := minf(t + dash, length)
		draw_line(a + dir * t, a + dir * t2, color, width)
		t += dash + gap


func _round_rect_corners(rect: Rect2, tl: float, tr: float, br: float, bl: float) -> PackedVector2Array:
	var limit_x := absf(rect.size.x) * 0.5
	var limit_y := absf(rect.size.y) * 0.5
	var radii := [
		minf(maxf(tl, 0.0), minf(limit_x, limit_y)),
		minf(maxf(tr, 0.0), minf(limit_x, limit_y)),
		minf(maxf(br, 0.0), minf(limit_x, limit_y)),
		minf(maxf(bl, 0.0), minf(limit_x, limit_y)),
	]
	var pts := PackedVector2Array()
	var segs := 5
	var centers := [
		rect.position + Vector2(radii[0], radii[0]),
		Vector2(rect.end.x - radii[1], rect.position.y + radii[1]),
		rect.end - Vector2(radii[2], radii[2]),
		Vector2(rect.position.x + radii[3], rect.end.y - radii[3]),
	]
	var start := [PI, PI * 1.5, 0.0, PI * 0.5]
	var corners := [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]
	for i in 4:
		var rad: float = radii[i]
		if rad < 0.5:
			pts.append(corners[i])
			continue
		for step in segs + 1:
			var ang := float(start[i]) + (PI * 0.5) * float(step) / float(segs)
			pts.append(centers[i] + Vector2(cos(ang), sin(ang)) * rad)
	return pts


func _round_rect(rect: Rect2, radius: float) -> PackedVector2Array:
	var r := minf(radius, minf(absf(rect.size.x), absf(rect.size.y)) * 0.5)
	var pts := PackedVector2Array()
	if r < 0.5:
		pts.append(rect.position)
		pts.append(Vector2(rect.end.x, rect.position.y))
		pts.append(rect.end)
		pts.append(Vector2(rect.position.x, rect.end.y))
		return pts
	var segs := 3
	var centers := [
		rect.position + Vector2(r, r),
		Vector2(rect.end.x - r, rect.position.y + r),
		rect.end - Vector2(r, r),
		Vector2(rect.position.x + r, rect.end.y - r),
	]
	var start := [PI, PI * 1.5, 0.0, PI * 0.5]
	for i in 4:
		for step in segs:
			var ang := float(start[i]) + (PI * 0.5) * float(step) / float(segs)
			pts.append(centers[i] + Vector2(cos(ang), sin(ang)) * r)
	return pts


func _draw_ellipse(center: Vector2, rx: float, ry: float, rot: float, color: Color) -> void:
	if rx < 0.5 or ry < 0.5:
		return
	var segs := 14
	var pts := PackedVector2Array()
	for i in segs:
		var ang := TAU * float(i) / float(segs)
		pts.append(center + Vector2(cos(ang) * rx, sin(ang) * ry).rotated(rot))
	draw_colored_polygon(pts, color)


func adoption_anim_count() -> int:
	return _adopt_anims.size()


func adoption_anim_types() -> Array:
	var types: Array = []
	for anim in _adopt_anims:
		types.append(int(anim.pet_type))
	return types


func _baseline_adoption_track() -> void:
	var me := _local_player()
	if me.is_empty():
		_last_adoptions = -1
		_last_van_pets = []
		_last_shelter_pets = []
		return
	_last_adoptions = int(me.get("total_adoptions", me.get("totalAdoptions", 0)))
	_last_van_pets = _carried_list(me)
	_last_shelter_pets = _carried_list(_owned_shelter())


func _sync_adoption_anims() -> void:
	# client/src/main.ts snapshot handler: if (me.totalAdoptions > lastTotalAdoptions).
	var me := _local_player()
	if me.is_empty():
		return
	var adopts := int(me.get("total_adoptions", me.get("totalAdoptions", 0)))
	var van_now := _carried_list(me)
	var shelter := _owned_shelter()
	var shel_now := _carried_list(shelter)
	if _last_adoptions >= 0 and adopts > _last_adoptions:
		var feel := get_node_or_null("GameFeel")
		if feel != null and feel.has_method("adopt"):
			feel.adopt(Vector2(_num(me, "x"), _num(me, "y")))
		if bool(shelter.get("has_adoption_center", shelter.get("hasAdoptionCenter", false))):
			var shel_types := _types_left(_last_shelter_pets, shel_now)
			if shel_types.size() > 0:
				_trigger_adoption_anim(_num(shelter, "x"), _num(shelter, "y"), shel_types)
		var van_types := _types_left(_last_van_pets, van_now)
		if van_types.size() > 0 and not _adopt_target(me).is_empty():
			_trigger_adoption_anim(_num(me, "x"), _num(me, "y"), van_types)
	_last_adoptions = adopts
	_last_van_pets = van_now
	_last_shelter_pets = shel_now


func _owned_shelter() -> Dictionary:
	var me := _local_player()
	var sid := str(me.get("shelter_id", me.get("shelterId", "")))
	for s in snap.get("shelters", []):
		if typeof(s) != TYPE_DICTIONARY:
			continue
		if sid != "" and str(s.get("id", "")) == sid:
			return s
		if sid == "" and str(s.get("owner_id", s.get("ownerId", ""))) == local_id:
			return s
	return {}


func _carried_list(entity: Dictionary) -> Array:
	if entity.is_empty():
		return []
	var ids = null
	var types = null
	if entity.has("pets_carried_ids") or entity.has("petsCarriedIds"):
		ids = entity.get("pets_carried_ids", entity.get("petsCarriedIds"))
		types = entity.get("pets_carried_types", entity.get("petsCarriedTypes"))
	elif entity.has("pets_inside_count") or entity.has("petsInsideCount"):
		var n := int(entity.get("pets_inside_count", entity.get("petsInsideCount", 0)))
		var synthetic: Array = []
		for i in maxi(0, n):
			synthetic.append({"id": "carry-%d" % i, "pet_type": GameConstants.PET_CAT})
		return synthetic
	if ids == null:
		return []
	var out: Array = []
	var n := int(ids.size())
	for i in n:
		var typ := GameConstants.PET_CAT
		if types != null and i < int(types.size()):
			typ = int(types[i])
		out.append({"id": str(ids[i]), "pet_type": typ})
	return out


func _types_left(prev: Array, now: Array) -> Array:
	var have := {}
	for rec in now:
		have[str(rec.id)] = true
	var types: Array = []
	for rec in prev:
		if not have.has(str(rec.id)):
			types.append(int(rec.pet_type))
	return types


func _adopt_target(me: Dictionary) -> Dictionary:
	# Same choice as the canvas: event the van is inside, else the central zone.
	var mx := _num(me, "x")
	var my := _num(me, "y")
	for ev in snap.get("adoption_events", []):
		if typeof(ev) != TYPE_DICTIONARY:
			continue
		var er := _num(ev, "radius", 300.0)
		var dx := mx - _num(ev, "x")
		var dy := my - _num(ev, "y")
		if dx * dx + dy * dy <= er * er:
			return ev
	var zones: Array = snap.get("adoption_zones", [])
	if not zones.is_empty() and typeof(zones[0]) == TYPE_DICTIONARY:
		return zones[0]
	return {}


func _trigger_adoption_anim(from_x: float, from_y: float, pet_types: Array) -> void:
	# client/src/main.ts triggerAdoptionAnimation. toX/toY arguments are unused there.
	var now := Time.get_ticks_msec()
	var count := pet_types.size()
	for i in count:
		var pet_type := int(pet_types[i])
		var base := (float(i) / float(maxi(1, count))) * TAU
		var walk := base + (_adopt_rng.randf() - 0.5) * 0.8
		var dist := 180.0 + _adopt_rng.randf() * 40.0
		var origin := Vector2(from_x, from_y) + Vector2((_adopt_rng.randf() - 0.5) * 15.0, (_adopt_rng.randf() - 0.5) * 15.0)
		var look: Dictionary = ADOPT_LOOKS[_adopt_rng.randi() % ADOPT_LOOKS.size()]
		_adopt_anims.append({
			"start": now + i * ADOPTION_STAGGER_MS,
			"from": origin,
			"to": origin + Vector2(cos(walk), sin(walk)) * dist,
			"pet_type": pet_type,
			"walk": walk,
			"bird": pet_type == GameConstants.PET_BIRD,
			"look": look,
			"ms": ADOPTION_ANIM_MS,
		})


func _draw_adoption_anims() -> void:
	if _adopt_anims.is_empty():
		return
	var now := Time.get_ticks_msec()
	var keep: Array = []
	for anim in _adopt_anims:
		var elapsed := now - int(anim.start)
		if elapsed > ADOPTION_ANIM_MS:
			continue
		keep.append(anim)
		if elapsed < 0:
			continue
		_draw_one_adoption(anim, float(elapsed) / float(ADOPTION_ANIM_MS))
	_adopt_anims = keep


func _draw_one_adoption(anim: Dictionary, progress: float) -> void:
	var eased := 1.0 - pow(1.0 - progress, 3.0)
	var alpha := 1.0 if progress < 0.8 else 1.0 - (progress - 0.8) / 0.2
	var origin: Vector2 = anim.from
	var dest: Vector2 = anim.to
	var pos := origin.lerp(dest, eased)
	if bool(anim.bird):
		var flutter := Vector2(sin(progress * PI * 4.0) * 12.0, -progress * 80.0 + sin(progress * PI * 6.0) * 5.0)
		var bird := pos + flutter
		var bird_scale := 1.0 - progress * 0.4
		var side := 22.0 * bird_scale
		var tex := _stray_texture("bird")
		if tex != null:
			draw_texture_rect(tex, Rect2(bird.x - side * 0.5, bird.y - side * 0.5, side, side), false, Color(1, 1, 1, alpha))
		else:
			draw_circle(bird, side * 0.35, Color(126.0 / 255.0, 200.0 / 255.0, 227.0 / 255.0, alpha))
	else:
		var walk_cycle := progress * 12.0
		var head_bob := sin(walk_cycle * PI) * 1.2
		var leg_swing := sin(walk_cycle * PI) * 2.0
		var look: Dictionary = anim.look
		draw_set_transform(pos, 0.0, Vector2.ONE)
		_draw_ellipse(Vector2(0, 1.0 + head_bob * 0.3), 3.5, 5.0, 0.0, _fade(look.cloth, alpha))
		draw_arc(Vector2(0, 1.0 + head_bob * 0.3), 4.2, 0, TAU, 12, _fade(look.cloth_edge, alpha), 0.6)
		draw_circle(Vector2(0, -4.5 + head_bob), 3.0, _fade(look.skin, alpha))
		draw_arc(Vector2(0, -4.5 + head_bob), 3.0, 0, TAU, 12, _fade(look.skin_edge, alpha), 0.5)
		_draw_hair(Vector2(0, -5.5 + head_bob), 3.0, _fade(look.hair, alpha))
		draw_line(Vector2(-1.5, 5), Vector2(-1.5 - leg_swing, 10), Color(74.0 / 255.0, 106.0 / 255.0, 138.0 / 255.0, alpha), 1.5)
		draw_line(Vector2(1.5, 5), Vector2(1.5 + leg_swing, 10), Color(74.0 / 255.0, 106.0 / 255.0, 138.0 / 255.0, alpha), 1.5)
		var angle := float(anim.walk)
		var leash := 14.0
		var pet_off := Vector2(-cos(angle) * leash + sin(walk_cycle * PI * 0.7) * 2.0, -sin(angle) * leash + absf(sin(walk_cycle * PI)) * 1.5)
		var hand := Vector2(cos(angle) * 3.0, 1.0 + sin(angle) * 2.0)
		var mid := (hand + pet_off) * 0.5 + Vector2(0, 4)
		_draw_quad(hand, mid, pet_off, Color(138.0 / 255.0, 106.0 / 255.0, 74.0 / 255.0, alpha), 0.8)
		var animal := stray_visual_id(int(anim.pet_type))
		var pet_tex := _stray_texture(animal)
		if pet_tex != null:
			draw_texture_rect(pet_tex, Rect2(pet_off.x - 7.0, pet_off.y - 7.0, 14.0, 14.0), false, Color(1, 1, 1, alpha))
		else:
			draw_circle(pet_off, 5.0, Color(1, 1, 1, alpha))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if progress > 0.05 and progress < 0.6 and sin(progress * 20.0) > 0.8:
		var heart := pos
		if bool(anim.bird):
			heart += Vector2(sin(progress * PI * 4.0) * 12.0, -progress * 80.0 - 15.0)
		else:
			heart += Vector2(0, -14)
		_draw_heart(heart, Color(1, 0.3, 0.4, alpha * 0.6))


func _fade(color: Color, alpha: float) -> Color:
	return Color(color.r, color.g, color.b, color.a * alpha)


func _draw_hair(center: Vector2, radius: float, color: Color) -> void:
	var pts := PackedVector2Array()
	var steps := 6
	for i in steps + 1:
		var ang := PI + PI * float(i) / float(steps)
		pts.append(center + Vector2(cos(ang), sin(ang)) * radius)
	pts.append(center)
	draw_colored_polygon(pts, color)


func _draw_quad(a: Vector2, b: Vector2, c: Vector2, color: Color, width: float) -> void:
	var prev := a
	for i in 8:
		var t := float(i + 1) / 8.0
		var u := 1.0 - t
		var p := a * u * u + b * 2.0 * u * t + c * t * t
		draw_line(prev, p, color, width)
		prev = p


func _draw_heart(center: Vector2, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array([
		center + Vector2(0, 3),
		center + Vector2(-3.2, -0.4),
		center + Vector2(-1.6, -2.6),
		center + Vector2(0, -1.2),
		center + Vector2(1.6, -2.6),
		center + Vector2(3.2, -0.4),
	]), color)

extends Node
## Shared scene for the dedicated server and the browser client.
## Server: godot --headless --path godot res://scenes/server.tscn -- --server
## Client: the web export, or godot --path godot res://scenes/client.tscn
## Self-test: godot --headless --path godot res://scenes/server.tscn -- --server --selftest

const PORT := GameConstants.NET_PORT
const WS_BUFFER := 4 * 1024 * 1024
const UiStyle = preload("res://ui/ui_style.gd")

var is_server := false
var world: GameWorld
var peer: MultiplayerPeer
var probe_solo := false
var probe_ok := false
var probe_wait := 0.0
var connect_status: Label
var tick_acc := 0.0
var my_id := ""
var spectator := false
var last_pets := 0
var last_money := -1
var joy_active := false
var joy_origin := Vector2.ZERO
var joy_vec := Vector2.ZERO
var input_seq := 0
var countdown := 0.0
var match_mode := ""
var bots_enabled := true
var announced: Dictionary = {}
var director: MatchDirector
var lobby_state: Dictionary = {}
var lobby_poll := 0.0
var guest_id_cached := ""
var pending_join_id := ""
var pending_rejoin_id := ""
var pending_resume := false
var pending_abandon := false
var current_match_id := ""
var queued_host: Dictionary = {}

var lobby: Control
var hud: Control
var build_panel: Control
var mini_panel: Control
var notice: Label
var world_view: Node2D
var audio: Node
var menus: Control
var end_screen: Control
var story_ui: Control
var story_markers: Node2D
var pending_end_line := ""
var opening_done := false
var pending_open_nick := ""
var pending_open_diff := ""
var leaving_story := false

var mini := {
	"active": false,
	"pets": [],
	"selected": -1,
	"foods": [],
	"rescued": 0,
	"total": 0,
	"level": 1,
	"is_mill": false,
	"time_left": 0.0,
}


func _ready() -> void:
	world_view = $WorldView
	var args := OS.get_cmdline_user_args()
	is_server = args.has("--server")
	probe_solo = args.has("--probe-solo")
	if args.has("--selftest"):
		_run_selftest()
		return
	if not is_server:
		audio = preload("res://audio/audio_manager.gd").new()
		add_child(audio)
	_build_ui()
	if is_server:
		_start_server()
	else:
		# Specialist menus are the entry. The old code-built lobby stays hidden.
		lobby.visible = false
		hud.visible = false
		_wire_match_chrome()
		if menus != null:
			print("CLIENT_MENU_READY")
		if probe_solo:
			_host("solo", false, "Probe", "medium")
		else:
			_connect_background()


func _run_selftest() -> void:
	print("SERVER_TICK_LOOP starting")
	world = GameWorld.new()
	world.set_match_mode("solo")
	world.set_difficulty("medium")
	world.add_player("p1", "ServerTest")
	world.start_match()
	world.set_input("p1", GameConstants.INPUT_RIGHT, 1)
	for _i in 5:
		world.tick_world()
	print("SERVER_TICK_LOOP tick=%d x=%.1f" % [world.get_tick(), float(world.players["p1"].x)])
	if world.get_tick() < 5:
		push_error("server tick loop did not advance")
		get_tree().quit(1)
		return
	get_tree().quit(0)


func _make_ws_peer() -> WebSocketMultiplayerPeer:
	var ws := WebSocketMultiplayerPeer.new()
	ws.inbound_buffer_size = WS_BUFFER
	ws.outbound_buffer_size = WS_BUFFER
	return ws


func _start_server() -> void:
	var ws := _make_ws_peer()
	var err := ws.create_server(PORT, "127.0.0.1")
	if err != OK:
		push_error("WebSocket create_server failed: %s" % err)
		get_tree().quit(1)
		return
	peer = ws
	multiplayer.multiplayer_peer = peer
	multiplayer.peer_disconnected.connect(_on_peer_left)
	print("Adoptar server listening on WebSocket 127.0.0.1:%d (25 Hz)" % PORT)
	director = MatchDirector.new()
	print("=== STARTUP: Running initial ensureBotMatches ===")
	print("  In-memory matches: %d total, bot: 0, tracked ffa= teams=" % director.matches.size())
	director.ensure_bot_matches()
	var bot_n := 0
	for slot in director.slots():
		if slot.is_bot_match:
			bot_n += 1
	print("  After ensureBotMatches: matches=%d bot=%d ffa=%s teams=%s humans=0" % [director.matches.size(), bot_n, director.ffa_bot_match_id, director.teams_bot_match_id])
	lobby.visible = false
	hud.visible = false


func _process(delta: float) -> void:
	if probe_ok:
		get_tree().quit(0)
		return
	if probe_solo and not is_server:
		probe_wait += delta
		if probe_wait > 15.0:
			push_error("PROBE_FAIL timeout id=%s" % my_id)
			get_tree().quit(1)
			return
	if is_server and director != null:
		_server_frame(delta)
	elif is_server and world != null and world.is_match_started():
		if countdown > 0.0:
			countdown -= delta
			if countdown <= 0.0:
				_fill_bots_and_start()
			return
		tick_acc += delta
		var steps := 0
		while tick_acc >= GameConstants.TICK_SEC and steps < 5:
			tick_acc -= GameConstants.TICK_SEC
			steps += 1
			world.tick_world()
			_broadcast()
	elif not is_server:
		_send_input()
		var joy_draw := get_node_or_null("UI/JoyDraw")
		if joy_draw != null:
			joy_draw.show_joy = joy_active
			joy_draw.origin = joy_origin
			joy_draw.knob = joy_origin + joy_vec
		_lobby_frame(delta)


func _broadcast() -> void:
	var snap := world.get_snapshot()
	rpc("rpc_snapshot", snap)
	for line in world.pop_announcements():
		rpc("rpc_notice", str(line))
	for start in world.pop_minigame_starts():
		var peer_id := int(str(start.player_id).trim_prefix("p"))
		if multiplayer.get_peers().has(peer_id):
			rpc_id(peer_id, "rpc_minigame", start)
	for result in world.pop_breeder_results():
		var result_peer := int(str(result.get("player_id", "")).trim_prefix("p"))
		if multiplayer.get_peers().has(result_peer):
			rpc_id(result_peer, "rpc_breeder", result)
	for ev in world.pop_boss_events():
		var peer_id := int(str(ev.player_id).trim_prefix("p"))
		if str(ev.player_id).begins_with("p") and multiplayer.get_peers().has(peer_id):
			var state := world.boss_state_for(str(ev.player_id))
			state["event"] = ev
			rpc_id(peer_id, "rpc_boss", state)
	if bool(snap.get("boss_active", false)):
		for pid in world.players.keys():
			if not str(pid).begins_with("p"):
				continue
			var peer_id := int(str(pid).trim_prefix("p"))
			if multiplayer.get_peers().has(peer_id):
				rpc_id(peer_id, "rpc_boss", world.boss_state_for(str(pid)))


func _spawn_mode_bots() -> void:
	# GameServer.ensureCpusForMatch. Solo always gets three CPU vans.
	# "CPUs help shut down breeders" only toggles whether those vans hunt camps.
	# FFA and Teams fill empty slots up to MAX_FFA_PLAYERS (8) when bots are on.
	if world == null:
		return
	if match_mode == "solo":
		var solo_guard := 0
		while world.cpu_ids.size() < 3 and solo_guard < 8:
			world.add_cpu_player()
			solo_guard += 1
		return
	if not bots_enabled or (match_mode != "ffa" and match_mode != "teams"):
		return
	var guard := 0
	while world.players.size() < GameConstants.MAX_FFA_PLAYERS and guard < 8:
		var id := world.add_cpu_player()
		if match_mode == "teams":
			var team := "red" if world.players.size() % 2 == 1 else "blue"
			world.set_player_team(id, team)
		guard += 1
	if match_mode == "teams":
		world._form_team_alliances()


func _fill_bots_and_start() -> void:
	_spawn_mode_bots()
	world.start_match()
	print("Match started mode=%s players=%d bots=%d cpu_help=%s" % [match_mode, world.players.size(), world.cpu_ids.size(), world.cpu_can_shutdown_breeders])
	if is_inside_tree() and multiplayer.multiplayer_peer != null:
		rpc("rpc_notice", "Match started")


func _on_peer_left(id: int) -> void:
	if director != null:
		director.on_peer_left(id)
		return
	if world == null:
		return
	world.set_disconnected("p%d" % id, true)


func _match_has_finished() -> bool:
	# match_end_at defaults to 0, so an unstarted lobby is not "over".
	if world == null or not world.is_match_started():
		return false
	return bool(world.match_ended_early) or world.get_tick() >= int(world.match_end_at)


func _human_still_connected(ignore_peer: int) -> bool:
	if world == null:
		return false
	for id in world.players.keys():
		var sid := str(id)
		if not sid.begins_with("p"):
			continue
		var peer_id := sid.trim_prefix("p").to_int()
		if peer_id == ignore_peer:
			continue
		if multiplayer.get_peers().has(peer_id):
			return true
	return false


func _should_open_fresh_match(sender: int) -> bool:
	if world == null:
		return true
	if _match_has_finished():
		return true
	# The previous player already left. Do not keep their match in the way.
	if not _human_still_connected(sender):
		return world.is_match_started() or world.players.size() > 0
	return false


func _server_frame(delta: float) -> void:
	director.poll(delta)
	for slot in director.slots():
		if slot.frozen:
			continue
		if slot.countdown > 0.0:
			slot.countdown -= delta
			if slot.countdown <= 0.0:
				_fill_and_start(slot)
			else:
				var shown := int(ceil(slot.countdown))
				if shown != int(slot.wait_shown):
					_broadcast_wait(slot)
			continue
		if not slot.world.is_match_started():
			continue
		slot.tick_acc += delta
		var steps := 0
		while slot.tick_acc >= GameConstants.TICK_SEC and steps < 5:
			slot.tick_acc -= GameConstants.TICK_SEC
			steps += 1
			slot.world.tick_world()
		if steps > 0:
			_broadcast_slot(slot)


func _fill_and_start(slot) -> void:
	var prev_world = world
	var prev_mode := match_mode
	var prev_bots := bots_enabled
	world = slot.world
	match_mode = slot.mode
	bots_enabled = slot.bots_enabled
	_spawn_mode_bots()
	world.start_match()
	print("Match started mode=%s players=%d bots=%d cpu_help=%s" % [match_mode, world.players.size(), world.cpu_ids.size(), world.cpu_can_shutdown_breeders])
	world = prev_world
	match_mode = prev_mode
	bots_enabled = prev_bots
	slot.phase = "playing"
	slot.countdown = 0.0
	_broadcast_slot(slot)
	for peer_id in slot.peers.values():
		if multiplayer.get_peers().has(int(peer_id)):
			rpc_id(int(peer_id), "rpc_notice", "Match started")


func _broadcast_slot(slot) -> void:
	var snap: Dictionary = slot.world.get_snapshot()
	for peer_id in slot.peers.values():
		if multiplayer.get_peers().has(int(peer_id)):
			rpc_id(int(peer_id), "rpc_snapshot", snap)
	for peer_id in slot.observers.values():
		if multiplayer.get_peers().has(int(peer_id)):
			rpc_id(int(peer_id), "rpc_snapshot", snap)
	for line in slot.world.pop_announcements():
		for peer_id in slot.peers.values():
			if multiplayer.get_peers().has(int(peer_id)):
				rpc_id(int(peer_id), "rpc_notice", str(line))
	for start in slot.world.pop_minigame_starts():
		var peer_id := int(slot.peers.get(str(start.player_id), 0))
		if peer_id > 0 and multiplayer.get_peers().has(peer_id):
			rpc_id(peer_id, "rpc_minigame", start)
	for result in slot.world.pop_breeder_results():
		var result_peer := int(slot.peers.get(str(result.get("player_id", "")), 0))
		if result_peer > 0 and multiplayer.get_peers().has(result_peer):
			rpc_id(result_peer, "rpc_breeder", result)
	for ev in slot.world.pop_boss_events():
		var peer_id := int(slot.peers.get(str(ev.player_id), 0))
		if peer_id > 0 and multiplayer.get_peers().has(peer_id):
			var state: Dictionary = slot.world.boss_state_for(str(ev.player_id))
			state["event"] = ev
			rpc_id(peer_id, "rpc_boss", state)
	if bool(snap.get("boss_active", false)):
		for pid in slot.peers.keys():
			var peer_id := int(slot.peers[pid])
			if multiplayer.get_peers().has(peer_id):
				rpc_id(peer_id, "rpc_boss", slot.world.boss_state_for(str(pid)))


func _welcome_peer(sender: int, result: Dictionary) -> void:
	var slot = result.get("slot")
	if slot == null:
		return
	var player_id := str(result.get("player_id", ""))
	rpc_id(sender, "rpc_you", player_id)
	rpc_id(sender, "rpc_welcome", {
		"player_id": player_id,
		"match_id": slot.id,
		"mode": slot.mode,
		"resumed": bool(result.get("resumed", false)),
		"difficulty": slot.world.difficulty,
	})
	if slot.world.is_match_started():
		rpc_id(sender, "rpc_snapshot", slot.world.get_snapshot())


@rpc("any_peer", "reliable")
func rpc_lobby_hello(user_id: String) -> void:
	if not is_server or director == null:
		return
	var sender := multiplayer.get_remote_sender_id()
	rpc_id(sender, "rpc_lobby_state", director.lobby_state(user_id))


@rpc("authority", "reliable")
func rpc_lobby_state(state: Dictionary) -> void:
	if is_server:
		return
	lobby_state = state
	if menus != null and menus.has_method("apply_lobby"):
		menus.apply_lobby(state)


@rpc("authority", "reliable")
func rpc_welcome(info: Dictionary) -> void:
	if is_server:
		return
	current_match_id = str(info.get("match_id", ""))
	print("WELCOME match=%s resumed=%s mode=%s player=%s" % [
		current_match_id,
		bool(info.get("resumed", false)),
		str(info.get("mode", "")),
		str(info.get("player_id", "")),
	])


@rpc("any_peer", "reliable")
func rpc_request_match(mode: String, difficulty: String, display_name: String, spectate: bool, color: String, cpu_shutdown: bool = true, with_bots: bool = true, user_id: String = "", join_match_id: String = "", rejoin_match_id: String = "", resume_solo: bool = false, abandon: bool = false) -> void:
	if not is_server:
		return
	var sender := multiplayer.get_remote_sender_id()
	display_name = MatchDirector._clean_display_name(display_name, sender)
	if director == null:
		director = MatchDirector.new()
		director.ensure_bot_matches()
	if spectate:
		var watched := director.spectate(join_match_id, sender)
		if not bool(watched.get("ok", false)):
			rpc_id(sender, "rpc_notice", str(watched.get("error", "No match to spectate yet")))
			return
		_welcome_peer(sender, watched)
		return
	if mode == "solo" and abandon and user_id != "":
		director.abandon_solo(user_id)
	if mode == "solo" and resume_solo and not abandon:
		var resumed := director.resume_solo(user_id, sender, join_match_id if join_match_id != "" else rejoin_match_id)
		if bool(resumed.get("ok", false)):
			_welcome_peer(sender, resumed)
			return
		rpc_id(sender, "rpc_notice", str(resumed.get("error", "No saved match")))
		return
	if rejoin_match_id != "" and user_id != "" and mode != "solo":
		var rejoined := director.rejoin(user_id, rejoin_match_id, sender, display_name)
		if bool(rejoined.get("ok", false)):
			_welcome_peer(sender, rejoined)
			return
		if str(rejoined.get("error", "")) != "":
			rpc_id(sender, "rpc_notice", str(rejoined.error))
			return
	if join_match_id != "":
		var joined := director.hot_join(join_match_id, sender, display_name, user_id, color)
		if bool(joined.get("ok", false)):
			_welcome_peer(sender, joined)
			var joined_slot = joined.get("slot")
			if joined_slot != null and float(joined_slot.countdown) > 0.0:
				_broadcast_wait(joined_slot)
			return
		rpc_id(sender, "rpc_notice", str(joined.get("error", "Match is not available for joining.")))
		return
	var opened := director.open_play(sender, mode, difficulty, display_name, color, cpu_shutdown, with_bots, user_id)
	if not bool(opened.get("ok", false)):
		rpc_id(sender, "rpc_notice", str(opened.get("error", "Could not start")))
		return
	var slot = opened.slot
	if mode == "solo":
		slot.world.set_cpu_breeder_behavior(cpu_shutdown)
		_fill_and_start(slot)
	var pid := str(opened.get("player_id", ""))
	print("Player %s joined %s as %s cpu_help=%s bots=%s" % [pid, slot.world.match_mode, display_name, slot.world.cpu_can_shutdown_breeders, slot.bots_enabled])
	_welcome_peer(sender, opened)
	if mode != "solo":
		_broadcast_wait(slot)


@rpc("any_peer", "unreliable")
func rpc_input(flags: int, seq: int) -> void:
	if not is_server:
		return
	var sender := multiplayer.get_remote_sender_id()
	if director != null:
		var slot := director.slot_for_peer(sender)
		var pid := director.player_id_for_peer(sender)
		if slot == null or pid == "" or pid == "spectator":
			return
		if slot.world.pending_minigames.has(pid):
			flags = 0
		slot.world.set_input(pid, flags, seq)
		return
	if world == null:
		return
	var legacy_id := "p%d" % sender
	if mini_blocks(legacy_id):
		flags = 0
	world.set_input(legacy_id, flags, seq)


func mini_blocks(pid: String) -> bool:
	return world.pending_minigames.has(pid)


@rpc("any_peer", "reliable")
func rpc_action(action: String, arg: String, amount: int) -> void:
	if not is_server:
		return
	var sender := multiplayer.get_remote_sender_id()
	var pid := "p%d" % sender
	if director != null:
		var slot := director.slot_for_peer(sender)
		if slot == null:
			return
		world = slot.world
		pid = director.player_id_for_peer(sender)
		if pid == "" or pid == "spectator":
			return
	elif world == null:
		return
	var result: Dictionary = {}
	match action:
		"build":
			result = world.build_shelter(pid)
		"adoption_center":
			result = world.buy_adoption_center(pid)
		"gravity":
			result = world.buy_gravity(pid)
		"advertising":
			result = world.buy_advertising(pid)
		"van_speed":
			result = world.buy_van_speed(pid)
		"port":
			world.use_port(pid)
		"home":
			world.use_shelter_port(pid)
		"transfer":
			var target := arg if arg != "" else world.nearest_ally_shelter(pid)
			if target != "":
				result = world.transfer_to_shelter(pid, target)
		"adopt_speed":
			result = world.use_adopt_speed_boost(pid)
		"food":
			var food_bits := arg.split("|", false, 1)
			var food_name := food_bits[0] if food_bits.size() > 0 else ""
			var pet_i := int(food_bits[1]) if food_bits.size() > 1 else -1
			result = world.use_breeder_food(pid, food_name, pet_i)
		"arm":
			world.arm_breeder_timer(pid)
		"clear_meal":
			result = world.clear_breeder_meal(pid)
		"serve":
			result = world.serve_breeder_meal(pid, int(arg))
		"breeder_done":
			result = world.finish_breeder_from_state(pid)
		"retreat":
			world.retreat_from_breeder(pid)
		"instant":
			result = world.instant_rescue(pid)
		"boss_buy":
			result = world.purchase_boss_ingredient(pid, arg, maxi(1, amount))
		"boss_submit":
			result = world.submit_boss_meal(pid)
		"color":
			world.set_player_color(pid, arg)
		"story_skip":
			world.solo_skip()
		"story_leave":
			world.solo_finish()
			if director != null:
				var story_slot := director.slot_for_peer(sender)
				var story_user := ""
				if story_slot != null:
					story_user = str(story_slot.user_ids.get(pid, ""))
				director.abandon_solo(story_user)
	if bool(result.get("breeder_ui", false)):
		result["player_id"] = pid
		rpc_id(multiplayer.get_remote_sender_id(), "rpc_breeder", result)
	elif result.has("reason") and str(result.get("reason", "")) != "":
		rpc_id(multiplayer.get_remote_sender_id(), "rpc_notice", str(result.reason))
	elif result.has("message") and not bool(result.get("success", true)):
		rpc_id(multiplayer.get_remote_sender_id(), "rpc_notice", str(result.message))


@rpc("authority", "reliable")
func rpc_you(id: String) -> void:
	my_id = id
	spectator = id == "spectator"
	lobby.visible = false
	hud.visible = true
	pending_end_line = ""
	announced.erase("over")
	if end_screen != null and end_screen.has_method("hide_screen"):
		end_screen.hide_screen()
	if menus != null and menus.has_method("set_in_match"):
		menus.set_in_match(true)
	if audio != null:
		audio.play_music()
		if audio.has_method("start_engine_loop"):
			audio.start_engine_loop()
	if connect_status != null:
		connect_status.visible = false
	if probe_solo:
		print("PROBE_JOINED %s" % id)


@rpc("authority", "unreliable")
func rpc_snapshot(snap: Dictionary) -> void:
	if is_server:
		return
	if probe_solo and my_id != "":
		print("PROBE_SNAPSHOT tick=%s mode=%s" % [str(snap.get("tick", "")), str(snap.get("mode", ""))])
		probe_ok = true
	if my_id == "":
		return
	world_view.apply_snapshot(snap, my_id)
	_update_hud(snap)
	_sync_breeder_from_snapshot(snap)
	if story_ui != null and story_ui.has_method("show_chapter"):
		story_ui.show_chapter(snap)
	if story_markers != null and story_markers.has_method("apply_map"):
		story_markers.apply_map(snap.get("solo_map", {}))
	var story_on := int(snap.get("solo_chapter", 1)) >= 2
	if audio != null and story_on and audio.has_method("set_boss_mode"):
		audio.set_boss_mode(false)
	elif audio != null and bool(snap.get("boss_active", false)) and not announced.has("boss-music"):
		announced["boss-music"] = true
		audio.set_boss_mode(true)
	if bool(snap.get("match_over", false)) and not announced.has("over"):
		announced["over"] = true
		if leaving_story or str(snap.get("solo_outcome", "")) == "foundation":
			return
		_present_end(snap)


func _broadcast_wait(slot) -> void:
	if slot == null:
		return
	var line := MatchDirector.wait_notice(slot.peers.size(), slot.countdown)
	slot.wait_shown = int(ceil(slot.countdown))
	for peer_id in slot.peers.values():
		if multiplayer.get_peers().has(int(peer_id)):
			rpc_id(int(peer_id), "rpc_notice", line)
	for peer_id in slot.observers.values():
		if multiplayer.get_peers().has(int(peer_id)):
			rpc_id(int(peer_id), "rpc_notice", line)


@rpc("authority", "reliable")
func rpc_notice(text: String) -> void:
	if is_server:
		return
	print(text)
	if end_screen != null and end_screen.has_method("is_end_announcement") and bool(end_screen.is_end_announcement(text)):
		var story_snap: Dictionary = world_view.snap if world_view != null else {}
		if int(story_snap.get("solo_chapter", 1)) >= 2 and not bool(story_snap.get("match_over", false)):
			pending_end_line = ""
			if notice != null:
				notice.text = text
				_place_notice()
			return
		pending_end_line = text
		if end_screen.visible and end_screen.has_method("apply_server_line"):
			end_screen.apply_server_line(text)
			return
		if notice != null:
			notice.text = text
			_place_notice()
		return
	if end_screen != null and end_screen.visible:
		return
	notice.text = text
	_place_notice()
	if my_id == "":
		_show_connect_error(text)


func _place_notice() -> void:
	if notice == null:
		return
	var top := GameplayHud.HUD_TOP_PX + 8.0
	var left := 16.0
	var width := 900.0
	var font := 16
	var gh := world_view.get_node_or_null("GameplayHud") if world_view != null else null
	if gh != null and gh.has_method("notice_rect"):
		var spec: Dictionary = gh.notice_rect()
		top = float(spec.get("y", top))
		left = float(spec.get("x", left))
		width = float(spec.get("w", width))
		font = int(spec.get("font", font))
	notice.position = Vector2(left, top)
	notice.size = Vector2(width, float(font) * 2.0 + 16.0)
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notice.add_theme_font_override("font", UiStyle.bold())
	notice.add_theme_font_size_override("font_size", font)
	notice.add_theme_color_override("font_color", Color.WHITE)
	notice.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.88))
	notice.add_theme_constant_override("outline_size", 5)
	notice.mouse_filter = Control.MOUSE_FILTER_IGNORE


@rpc("authority", "reliable")
func rpc_minigame(data: Dictionary) -> void:
	if is_server or my_id == "":
		return
	_open_minigame(data)


@rpc("authority", "reliable")
func rpc_breeder(data: Dictionary) -> void:
	if is_server or mini_panel == null or not mini_panel.has_method("apply_result"):
		return
	mini_panel.apply_result(data)
	if audio == null:
		return
	if bool(data.get("fed_ok", false)) and audio.has_method("play_pickup_boost"):
		audio.play_pickup_boost()
	elif bool(data.get("fed_wrong", false)) and audio.has_method("play_attack_warning"):
		audio.play_attack_warning()


@rpc("authority", "reliable")
func rpc_boss(state: Dictionary) -> void:
	if is_server:
		return
	world_view.apply_boss(state)
	_refresh_boss_panel(state)


func _send_input() -> void:
	if _ended_on_screen():
		joy_active = false
		_publish_move_flags(0)
		return
	if my_id == "" or spectator or _observing_eliminated() or not multiplayer.multiplayer_peer:
		joy_active = false
		_publish_move_flags(0)
		return
	if story_ui != null and story_ui.has_method("blocks_drive") and bool(story_ui.blocks_drive()):
		joy_active = false
		_publish_move_flags(0)
		rpc_id(1, "rpc_input", 0, input_seq)
		input_seq += 1
		return
	if _minigame_blocks_drive():
		joy_active = false
		_publish_move_flags(0)
		rpc_id(1, "rpc_input", 0, input_seq)
		input_seq += 1
		return
	# Keyboard is read every frame, including on touch laptops and narrow windows.
	# The stick is added only while no WASD or arrow key is held.
	var keys := _keyboard_drive_flags()
	if keys != 0:
		joy_active = false
		joy_vec = Vector2.ZERO
	var flags := ClientInputDriver.combine_drive_flags(keys, _joystick_flags())
	_publish_move_flags(flags)
	input_seq += 1
	rpc_id(1, "rpc_input", flags, input_seq)


func _publish_move_flags(flags: int) -> void:
	if world_view != null and world_view.has_method("set_move_flags"):
		world_view.set_move_flags(flags)


func exit_to_lobby() -> void:
	# Drop the client socket and show the menu. The dedicated server process stays up.
	if is_server:
		return
	pending_end_line = ""
	opening_done = false
	leaving_story = false
	if story_ui != null:
		story_ui.visible = false
		story_ui.playing = false
		story_ui.mode = ""
		story_ui.beat = ""
	if end_screen != null and end_screen.has_method("hide_screen"):
		end_screen.hide_screen()
	my_id = ""
	spectator = false
	announced.clear()
	last_money = -1
	last_pets = 0
	joy_active = false
	_close_minigame()
	if audio != null:
		audio.stop_music()
		if audio.has_method("stop_engine_loop"):
			audio.stop_engine_loop()
		if audio.has_method("stop_boost_engine_loop"):
			audio.stop_boost_engine_loop()
		if audio.has_method("set_boss_mode"):
			audio.set_boss_mode(false)
	if world_view != null and world_view.has_method("clear_match_view"):
		world_view.clear_match_view()
	if hud != null:
		hud.visible = false
	if notice != null:
		notice.text = ""
	if menus != null and menus.has_method("set_in_match"):
		menus.set_in_match(false)
	if multiplayer.connected_to_server.is_connected(_on_background_connected):
		multiplayer.connected_to_server.disconnect(_on_background_connected)
	if multiplayer.connection_failed.is_connected(_on_background_failed):
		multiplayer.connection_failed.disconnect(_on_background_failed)
	var closing: MultiplayerPeer = peer
	peer = null
	multiplayer.multiplayer_peer = null
	if closing != null and closing.has_method("close"):
		closing.close()


func _wire_match_chrome() -> void:
	var gh := world_view.get_node_or_null("GameplayHud") if world_view != null else null
	if gh == null:
		return
	if audio != null and gh.has_method("bind_audio"):
		gh.bind_audio(audio)
	if gh.has_signal("exit_to_lobby") and not gh.exit_to_lobby.is_connected(exit_to_lobby):
		gh.exit_to_lobby.connect(exit_to_lobby)
	if gh.has_signal("random_port_pressed") and gh.random_port_pressed.get_connections().is_empty():
		gh.random_port_pressed.connect(_request_port.bind("port"))
	if gh.has_signal("home_port_pressed") and gh.home_port_pressed.get_connections().is_empty():
		gh.home_port_pressed.connect(_request_port.bind("home"))
	if gh.has_signal("build_pressed") and gh.build_pressed.get_connections().is_empty():
		gh.build_pressed.connect(_toggle_build_from_hud)


func _request_port(action: String) -> void:
	if is_server or my_id == "" or spectator:
		return
	rpc_id(1, "rpc_action", action, "", 0)
	if audio != null and audio.has_method("play_port"):
		audio.play_port()


func _unhandled_input(event: InputEvent) -> void:
	if is_server or my_id == "":
		return
	if _ended_on_screen():
		joy_active = false
		_publish_move_flags(0)
		return
	# client/src/main.ts onKeyDown returns before movement when isObserver or
	# isPlayerObserver. WorldView cycles vans or pans. Do not drive or port.
	if spectator or _observing_eliminated():
		return
	if _minigame_blocks_drive():
		joy_active = false
		if event is InputEventKey and event.pressed and not event.echo:
			match event.keycode:
				KEY_I:
					if mini_panel != null and mini_panel.has_method("press_instant"):
						mini_panel.press_instant()
				KEY_R:
					if mini_panel != null and mini_panel.has_method("press_retreat"):
						mini_panel.press_retreat()
				KEY_C:
					if mini_panel != null and mini_panel.has_method("press_continue"):
						mini_panel.press_continue()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_E:
				# PlayerMenus handles E and emits build_requested. Do not open a second panel.
				if menus == null:
					build_panel.visible = not build_panel.visible
			KEY_P:
				rpc_id(1, "rpc_action", "port", "", 0)
				audio.play_port()
			KEY_H:
				rpc_id(1, "rpc_action", "home", "", 0)
				audio.play_port()
			KEY_T:
				rpc_id(1, "rpc_action", "transfer", "", 0)
			KEY_B:
				rpc_id(1, "rpc_action", "adopt_speed", "", 0)
	_joystick_event(event)


func _observing_eliminated() -> bool:
	if spectator or world_view == null or not world_view.has_method("local_eliminated"):
		return false
	return bool(world_view.local_eliminated())


static func is_drive_stick_event(event: InputEvent) -> bool:
	# Real touch only. A mouse click, a touchscreen laptop, or a narrow window
	# must not turn the desktop into stick-only driving.
	return event is InputEventScreenTouch or event is InputEventScreenDrag


func _minigame_blocks_drive() -> bool:
	if mini_panel != null and mini_panel.has_method("blocks_drive"):
		return bool(mini_panel.blocks_drive())
	return bool(mini.get("active", false))


func _keyboard_drive_flags() -> int:
	var driver := world_view.get_node_or_null("InputDriver") if world_view != null else null
	if driver != null and driver.has_method("movement_flags"):
		return int(driver.movement_flags())
	var f := 0
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		f |= GameConstants.INPUT_LEFT
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		f |= GameConstants.INPUT_RIGHT
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		f |= GameConstants.INPUT_UP
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		f |= GameConstants.INPUT_DOWN
	return f


func _toggle_build_from_hud() -> void:
	if menus != null and menus.has_method("toggle_build_menu"):
		menus.toggle_build_menu()
	elif build_panel != null:
		build_panel.visible = not build_panel.visible


func _joystick_event(event: InputEvent) -> void:
	if not is_drive_stick_event(event):
		return
	var pos := Vector2.ZERO
	var pressed := false
	var released := false
	if event is InputEventScreenTouch:
		if event.index != 0:
			return
		_note_touch_play()
		pos = event.position
		pressed = event.pressed and event.position.x < get_viewport().get_visible_rect().size.x * 0.5
		released = not event.pressed
	elif event is InputEventScreenDrag:
		if event.index != 0:
			return
		pos = event.position
	else:
		return
	if pressed:
		joy_active = true
		joy_origin = pos
		joy_vec = Vector2.ZERO
	elif released and joy_active:
		joy_active = false
		joy_vec = Vector2.ZERO
	elif joy_active:
		var delta := pos - joy_origin
		if delta.length() > GameConstants.JOYSTICK_RADIUS:
			delta = delta.normalized() * GameConstants.JOYSTICK_RADIUS
		joy_vec = delta


func _joystick_flags() -> int:
	if not joy_active or joy_vec.length() < GameConstants.JOYSTICK_DEADZONE:
		return 0
	var sector := int(round(joy_vec.angle() / (PI / 4.0)))
	sector = posmod(sector, 8)
	match sector:
		0:
			return GameConstants.INPUT_RIGHT
		1:
			return GameConstants.INPUT_RIGHT | GameConstants.INPUT_DOWN
		2:
			return GameConstants.INPUT_DOWN
		3:
			return GameConstants.INPUT_LEFT | GameConstants.INPUT_DOWN
		4:
			return GameConstants.INPUT_LEFT
		5:
			return GameConstants.INPUT_LEFT | GameConstants.INPUT_UP
		6:
			return GameConstants.INPUT_UP
		_:
			return GameConstants.INPUT_RIGHT | GameConstants.INPUT_UP


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.name = "UI"
	layer.layer = 10
	add_child(layer)
	lobby = _panel(Vector2(360, 520))
	layer.add_child(lobby)
	lobby.position = Vector2(40, 40)
	var title := Label.new()
	title.text = "Adoptar.io"
	title.add_theme_font_size_override("font_size", 32)
	title.position = Vector2(16, 12)
	lobby.add_child(title)
	var hint := Label.new()
	hint.text = "Rescue strays. Adopt them for Rescue Tokens.\nWASD move. E build. P port. H home. T transfer. B adopt-speed.\nDrag the camera with the right mouse button."
	hint.position = Vector2(16, 56)
	hint.size = Vector2(320, 80)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lobby.add_child(hint)
	var nick := LineEdit.new()
	nick.name = "Nick"
	nick.placeholder_text = "Nickname"
	nick.text = "rescue"
	nick.position = Vector2(16, 150)
	nick.size = Vector2(320, 36)
	lobby.add_child(nick)
	var diff := OptionButton.new()
	diff.name = "Difficulty"
	diff.position = Vector2(16, 196)
	diff.size = Vector2(320, 36)
	diff.add_item("Easy", 0)
	diff.add_item("Medium", 1)
	diff.add_item("Hard", 2)
	diff.select(1)
	lobby.add_child(diff)
	_button(lobby, "Solo", Vector2(16, 250), func(): _host("solo"))
	_button(lobby, "Free For All", Vector2(16, 300), func(): _host("ffa"))
	_button(lobby, "Teams", Vector2(16, 350), func(): _host("teams"))
	_button(lobby, "Spectate", Vector2(16, 400), func(): _host("solo", true))
	var addr := LineEdit.new()
	addr.name = "Address"
	addr.text = "127.0.0.1"
	addr.position = Vector2(16, 460)
	addr.size = Vector2(320, 32)
	lobby.add_child(addr)

	hud = Control.new()
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	layer.add_child(hud)
	var size_label := Label.new()
	size_label.name = "SizeLabel"
	size_label.position = Vector2(16, 12)
	size_label.size = Vector2(520, 28)
	size_label.add_theme_font_size_override("font_size", 20)
	hud.add_child(size_label)
	notice = Label.new()
	notice.name = "Notice"
	notice.position = Vector2(16, 56)
	notice.size = Vector2(900, 48)
	notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	notice.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	hud.add_child(notice)
	_place_notice()

	build_panel = _panel(Vector2(280, 280))
	build_panel.visible = false
	build_panel.position = Vector2(16, 90)
	layer.add_child(build_panel)
	var by := 12.0
	for spec in [
		["Build shelter (250 RT)", "build"],
		["Adoption center (250 RT)", "adoption_center"],
		["Gravity (300 RT)", "gravity"],
		["Advertising (200 RT)", "advertising"],
		["Van speed (150 RT)", "van_speed"],
	]:
		_button(build_panel, str(spec[0]), Vector2(12, by), _send_action.bind(str(spec[1])))
		by += 52.0

	var breeder_layer := CanvasLayer.new()
	breeder_layer.name = "BreederLayer"
	breeder_layer.layer = 30
	add_child(breeder_layer)
	mini_panel = preload("res://ui/breeder_minigame.gd").new()
	mini_panel.name = "BreederMinigame"
	mini_panel.visible = false
	breeder_layer.add_child(mini_panel)
	if mini_panel.has_signal("food_pressed"):
		mini_panel.food_pressed.connect(_send_breeder_food)
	if mini_panel.has_signal("instant_pressed"):
		mini_panel.instant_pressed.connect(_send_instant_rescue)
	if mini_panel.has_signal("retreat_pressed"):
		mini_panel.retreat_pressed.connect(_retreat_minigame)
	if mini_panel.has_signal("warning_retreat_pressed"):
		mini_panel.warning_retreat_pressed.connect(_retreat_minigame)
	if mini_panel.has_signal("continue_pressed"):
		mini_panel.continue_pressed.connect(_close_minigame)
	if mini_panel.has_signal("arm_pressed"):
		mini_panel.arm_pressed.connect(_arm_breeder)
	if mini_panel.has_signal("clear_meal_pressed"):
		mini_panel.clear_meal_pressed.connect(_clear_breeder_meal)
	if mini_panel.has_signal("serve_pressed"):
		mini_panel.serve_pressed.connect(_send_breeder_serve)

	var joy := Node2D.new()
	joy.name = "JoyDraw"
	joy.set_script(preload("res://client/joystick_draw.gd"))
	layer.add_child(joy)
	if not is_server:
		_attach_menus(layer)
		_attach_end_screen()
		_attach_story()


func _attach_menus(layer: CanvasLayer) -> void:
	var packed: PackedScene = load("res://ui/menus.tscn")
	menus = packed.instantiate()
	menus.name = "PlayerMenus"
	menus.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(menus)
	menus.start_solo.connect(_start_from_menu.bind("solo"))
	menus.start_ffa.connect(_start_from_menu.bind("ffa"))
	menus.start_teams.connect(_start_from_menu.bind("teams"))
	menus.build_requested.connect(_on_build_requested)
	if menus.has_signal("join_live"):
		menus.join_live.connect(request_hot_join)
	if menus.has_signal("watch_live"):
		menus.watch_live.connect(request_watch)
	if menus.has_signal("resume_solo"):
		menus.resume_solo.connect(request_resume)
	if menus.has_signal("rejoin_live"):
		menus.rejoin_live.connect(request_rejoin)
	if menus.has_signal("request_music"):
		menus.request_music.connect(_start_menu_music)
	if menus.has_signal("music_volume_changed"):
		menus.music_volume_changed.connect(_on_menu_music_volume)


func _start_menu_music() -> void:
	if audio != null:
		audio.play_music()


func _on_menu_music_volume(percent: float) -> void:
	if audio != null and audio.has_method("set_music_volume_percent"):
		audio.set_music_volume_percent(percent)


func _attach_story() -> void:
	var story_layer := CanvasLayer.new()
	story_layer.name = "StoryLayer"
	story_layer.layer = 28
	add_child(story_layer)
	story_ui = preload("res://story/story_playback.gd").new()
	story_layer.add_child(story_ui)
	story_ui.skip_pressed.connect(_on_story_skip)
	story_ui.leave_pressed.connect(_on_story_leave)
	story_markers = preload("res://story/chapter_markers.gd").new()
	story_markers.name = "ChapterMarkers"
	if world_view != null:
		world_view.add_child(story_markers)


func _on_story_skip() -> void:
	if my_id == "" or is_server:
		return
	rpc_id(1, "rpc_action", "story_skip", "", 0)


func _on_story_leave() -> void:
	leaving_story = true
	if my_id != "" and not is_server:
		rpc_id(1, "rpc_action", "story_leave", "", 0)
	exit_to_lobby()


func _play_opening(nick: String, diff: String) -> void:
	if story_ui != null and str(story_ui.mode) == "intro" and bool(story_ui.playing):
		return
	pending_open_nick = nick
	pending_open_diff = diff
	if story_ui.finished.is_connected(_on_intro_finished):
		story_ui.finished.disconnect(_on_intro_finished)
	story_ui.finished.connect(_on_intro_finished, CONNECT_ONE_SHOT)
	story_ui.play_intro()


func _on_intro_finished() -> void:
	opening_done = true
	_host("solo", false, pending_open_nick, pending_open_diff)


func _should_play_opening(mode: String, spectate: bool) -> bool:
	if opening_done or probe_solo or story_ui == null:
		return false
	if mode != "solo" or spectate or pending_resume:
		return false
	return true


func _attach_end_screen() -> void:
	var end_layer := CanvasLayer.new()
	end_layer.name = "EndLayer"
	end_layer.layer = 40
	add_child(end_layer)
	end_screen = preload("res://ui/match_end_screen.gd").new()
	end_screen.name = "MatchEnd"
	end_layer.add_child(end_screen)
	if end_screen.has_signal("lobby_pressed"):
		end_screen.lobby_pressed.connect(exit_to_lobby)
	if end_screen.has_signal("play_again_pressed"):
		end_screen.play_again_pressed.connect(_play_again)


func _ended_on_screen() -> bool:
	return end_screen != null and end_screen.visible


func _present_end(snap: Dictionary) -> void:
	joy_active = false
	_publish_move_flags(0)
	mini.active = false
	if mini_panel != null and mini_panel.has_method("close_minigame"):
		mini_panel.close_minigame()
	if build_panel != null:
		build_panel.visible = false
	if hud != null:
		hud.visible = false
	if notice != null:
		notice.text = ""
	if audio != null:
		if audio.has_method("stop_engine_loop"):
			audio.stop_engine_loop()
		if audio.has_method("stop_boost_engine_loop"):
			audio.stop_boost_engine_loop()
		if audio.has_method("play_match_end"):
			audio.play_match_end()
	if end_screen != null and end_screen.has_method("present"):
		end_screen.present(snap, my_id, spectator)
		if pending_end_line != "" and end_screen.has_method("apply_server_line"):
			end_screen.apply_server_line(pending_end_line)


func _play_again() -> void:
	var mode := "ffa"
	if end_screen != null and end_screen.has_method("ended_mode"):
		var picked := str(end_screen.ended_mode())
		if picked == "solo" or picked == "ffa" or picked == "teams":
			mode = picked
	var nick := ""
	var diff := "medium"
	if menus != null:
		if menus.has_method("nickname_text"):
			nick = str(menus.nickname_text())
		diff = str(menus.get("difficulty"))
	exit_to_lobby()
	_host(mode, false, nick, diff)


func _start_from_menu(nick: String, mode: String) -> void:
	var diff := "medium"
	if menus != null:
		diff = str(menus.get("difficulty"))
	_host(mode, false, nick, diff)


func _on_build_requested(item: String) -> void:
	if my_id == "":
		return
	var action := "build" if item == "shelter" else item
	rpc_id(1, "rpc_action", action, "", 0)


func _send_action(action: String) -> void:
	rpc_id(1, "rpc_action", action, "", 0)


func _panel(size: Vector2) -> Panel:
	var panel := Panel.new()
	panel.custom_minimum_size = size
	panel.size = size
	return panel


func _button(parent: Control, text: String, pos: Vector2, cb: Callable) -> void:
	var btn := Button.new()
	btn.text = text
	btn.position = pos
	btn.size = Vector2(250, 40)
	btn.pressed.connect(cb)
	parent.add_child(btn)


func request_hot_join(match_id: String, mode: String) -> void:
	pending_join_id = match_id
	pending_rejoin_id = ""
	pending_resume = false
	pending_abandon = false
	_host(mode)


func request_rejoin(match_id: String, mode: String) -> void:
	pending_rejoin_id = match_id
	pending_join_id = ""
	pending_resume = false
	pending_abandon = false
	_host(mode)


func request_resume(match_id: String) -> void:
	pending_resume = true
	pending_join_id = match_id
	pending_rejoin_id = ""
	pending_abandon = false
	_host("solo")


func request_watch(match_id: String) -> void:
	pending_join_id = match_id
	pending_rejoin_id = ""
	pending_resume = false
	pending_abandon = false
	_host("ffa", true)


func _host(mode: String, spectate: bool = false, nick_override: String = "", diff_override: String = "") -> void:
	if _should_play_opening(mode, spectate):
		_play_opening(nick_override, diff_override)
		return
	opening_done = false
	queued_host = {
		"mode": mode,
		"spectate": spectate,
		"nick": nick_override,
		"diff": diff_override,
	}
	var status := MultiplayerPeer.CONNECTION_DISCONNECTED
	if peer != null:
		status = peer.get_connection_status()
	if status == MultiplayerPeer.CONNECTION_CONNECTED:
		_flush_queued_host()
		return
	if status == MultiplayerPeer.CONNECTION_CONNECTING:
		return
	var url := _server_url()
	if url == "":
		_show_connect_error("Could not connect")
		if probe_solo:
			get_tree().quit(1)
		return
	var ws := _make_ws_peer()
	print("CLIENT_WS %s" % url)
	_show_connect_error("Connecting…")
	var err := ws.create_client(url)
	if err != OK:
		_show_connect_error("Could not connect")
		if probe_solo:
			get_tree().quit(1)
		return
	var state := {"connected": false, "failed": false}
	multiplayer.connected_to_server.connect(func() -> void: state.connected = true, CONNECT_ONE_SHOT)
	multiplayer.connection_failed.connect(func() -> void: state.failed = true, CONNECT_ONE_SHOT)
	peer = ws
	multiplayer.multiplayer_peer = peer
	var waited := 0.0
	while not bool(state.connected) and not bool(state.failed) and waited < 8.0:
		await get_tree().process_frame
		waited += get_process_delta_time()
	if not bool(state.connected):
		_show_connect_error("Could not connect")
		multiplayer.multiplayer_peer = null
		peer = null
		if probe_solo:
			get_tree().quit(1)
		return
	_flush_queued_host()


func _flush_queued_host() -> void:
	if queued_host.is_empty():
		return
	var mode := str(queued_host.get("mode", "ffa"))
	var spectate := bool(queued_host.get("spectate", false))
	var nick := str(queued_host.get("nick", ""))
	var diff := str(queued_host.get("diff", ""))
	queued_host = {}
	_request_match(mode, spectate, nick, diff)


func _request_match(mode: String, spectate: bool, nick_override: String, diff_override: String) -> void:
	var nick := nick_override
	var diff := diff_override
	var color := "#7bed9f"
	if nick == "":
		var nick_node := lobby.get_node_or_null("Nick")
		if nick_node is LineEdit:
			nick = nick_node.text
	if diff == "":
		diff = "medium"
		var diff_node := lobby.get_node_or_null("Difficulty")
		if diff_node is OptionButton:
			diff = ["easy", "medium", "hard"][diff_node.selected]
	var cpu_help := true
	var with_bots := true
	if menus != null:
		cpu_help = bool(menus.get("cpu_shutdown_breeders"))
		with_bots = bool(menus.get("bots_enabled"))
	var user_id := _guest_id()
	var join_id := pending_join_id
	var rejoin_id := pending_rejoin_id
	var do_resume := pending_resume
	var do_abandon := pending_abandon
	pending_join_id = ""
	pending_rejoin_id = ""
	pending_resume = false
	pending_abandon = false
	if mode == "solo" and not do_resume and not spectate and menus != null and menus.has_method("should_abandon_solo") and bool(menus.should_abandon_solo()):
		do_abandon = true
	if menus != null and menus.has_method("picked_color"):
		var picked := str(menus.picked_color())
		if picked != "":
			color = picked if picked.begins_with("#") else "#" + picked
	print("CLIENT_REQUEST %s as %s cpu_help=%s bots=%s join=%s resume=%s" % [mode, nick, cpu_help, with_bots, join_id, do_resume])
	rpc_id(1, "rpc_request_match", mode, diff, nick, spectate, color, cpu_help, with_bots, user_id, join_id, rejoin_id, do_resume, do_abandon)


func _lobby_frame(delta: float) -> void:
	if is_server or probe_solo or my_id != "":
		return
	lobby_poll += delta
	if lobby_poll < 2.0:
		return
	lobby_poll = 0.0
	var status := MultiplayerPeer.CONNECTION_DISCONNECTED
	if peer != null:
		status = peer.get_connection_status()
	if status == MultiplayerPeer.CONNECTION_CONNECTED:
		if queued_host.is_empty():
			rpc_id(1, "rpc_lobby_hello", _guest_id())
	elif status == MultiplayerPeer.CONNECTION_DISCONNECTED:
		_connect_background()


func _connect_background() -> void:
	if is_server or probe_solo or my_id != "" or peer != null:
		return
	var url := _server_url()
	if url == "":
		return
	var ws := _make_ws_peer()
	if ws.create_client(url) != OK:
		return
	peer = ws
	multiplayer.multiplayer_peer = peer
	if not multiplayer.connected_to_server.is_connected(_on_background_connected):
		multiplayer.connected_to_server.connect(_on_background_connected, CONNECT_ONE_SHOT)
	if not multiplayer.connection_failed.is_connected(_on_background_failed):
		multiplayer.connection_failed.connect(_on_background_failed, CONNECT_ONE_SHOT)


func _on_background_connected() -> void:
	if not queued_host.is_empty():
		_flush_queued_host()
		return
	if my_id == "":
		rpc_id(1, "rpc_lobby_hello", _guest_id())


func _on_background_failed() -> void:
	peer = null
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer = null


func _signed_in_account_id() -> String:
	if not OS.has_feature("web"):
		return ""
	return _js_string("(function(){try{var raw=window.__adoptarAuthJson||'';if(!raw)return '';var data=JSON.parse(raw);if(data&&data.signedIn&&typeof data.userId==='string'&&data.userId.indexOf('u-')===0)return data.userId;return '';}catch(e){return '';}})()")


func _guest_id() -> String:
	var account := _signed_in_account_id()
	if account.begins_with("u-"):
		guest_id_cached = account
		return guest_id_cached
	if guest_id_cached.begins_with("guest-") or guest_id_cached.begins_with("u-"):
		return guest_id_cached
	if OS.has_feature("web"):
		var existing := _js_string("(function(){try{return localStorage.getItem('adoptar_guest_id')||'';}catch(e){return '';}})()")
		if existing.begins_with("guest-") or existing.begins_with("u-"):
			guest_id_cached = existing
			return guest_id_cached
	else:
		var path := "user://adoptar_guest_id.txt"
		if FileAccess.file_exists(path):
			var stored := FileAccess.get_file_as_string(path).strip_edges()
			if stored.begins_with("guest-") or stored.begins_with("u-"):
				guest_id_cached = stored
				return guest_id_cached
	# authServer guest id: guest-${Date.now()}-${Math.random().toString(36).slice(2, 9)}
	var ms := int(Time.get_unix_time_from_system() * 1000.0)
	var tail := _base36_id(randi())
	if tail.length() < 7:
		tail = tail.lpad(7, "0")
	else:
		tail = tail.substr(0, 7)
	guest_id_cached = "guest-%d-%s" % [ms, tail]
	if OS.has_feature("web"):
		_js_string("(function(){try{localStorage.setItem('adoptar_guest_id',%s);}catch(e){}})()" % JSON.stringify(guest_id_cached))
	else:
		var file := FileAccess.open("user://adoptar_guest_id.txt", FileAccess.WRITE)
		if file != null:
			file.store_string(guest_id_cached)
			file.close()
	return guest_id_cached


func _base36_id(value: int) -> String:
	var digits := "0123456789abcdefghijklmnopqrstuvwxyz"
	var number := absi(value)
	if number == 0:
		return "0"
	var text := ""
	while number > 0:
		text = digits[number % 36] + text
		number = int(number / 36)
	return text


func _server_url() -> String:
	if OS.has_feature("web"):
		var hostname := _js_string("String(window.location.hostname)")
		var host := _js_string("String(window.location.host)")
		var scheme := _js_string("String(window.location.protocol)")
		var local := hostname == "localhost" or hostname == "127.0.0.1" or hostname == "::1"
		if local:
			return "ws://127.0.0.1:%d" % PORT
		if host == "":
			return ""
		var ws_scheme := "wss" if scheme.begins_with("https") else "ws"
		return "%s://%s%s" % [ws_scheme, host, GameConstants.NET_WS_PATH]
	return "ws://%s:%d" % [_address(), PORT]


func _js_string(code: String) -> String:
	if not ClassDB.class_exists("JavaScriptBridge"):
		return ""
	var bridge = Engine.get_singleton("JavaScriptBridge")
	if bridge == null:
		return ""
	var value = bridge.call("eval", code, true)
	if value == null:
		return ""
	return str(value).strip_edges()


func _show_connect_error(text: String) -> void:
	push_warning(text)
	if notice != null:
		notice.text = text
	if connect_status == null:
		connect_status = Label.new()
		connect_status.name = "ConnectStatus"
		connect_status.position = Vector2(24, 16)
		connect_status.size = Vector2(700, 36)
		connect_status.z_index = 100
		connect_status.add_theme_font_size_override("font_size", 20)
		connect_status.add_theme_color_override("font_color", Color(1, 0.45, 0.4))
		var ui := get_node_or_null("UI")
		if ui is Node:
			ui.add_child(connect_status)
	if connect_status != null:
		connect_status.text = text
		connect_status.visible = true


func _address() -> String:
	var node := lobby.get_node_or_null("Address")
	if node is LineEdit and node.text.strip_edges() != "":
		return node.text.strip_edges()
	return "127.0.0.1"


func _update_hud(snap: Dictionary) -> void:
	var label: Label = hud.get_node("SizeLabel")
	var me := {}
	for p in snap.get("players", []):
		if str(p.id) == my_id:
			me = p
			break
	if me.is_empty():
		label.text = ""
		return
	var money := int(me.money)
	if audio != null and last_money >= 0 and money > last_money:
		audio.play_adopt()
	elif audio != null and int(me.pets_inside_count) > last_pets:
		audio.play_pickup()
	last_money = money
	last_pets = int(me.pets_inside_count)
	# Size, RT, timer, season, and adoptions are drawn by GameplayHud.
	label.text = ""


func _open_minigame(data: Dictionary) -> void:
	if my_id == "":
		return
	mini.active = true
	if mini_panel != null and mini_panel.has_method("open_from_server"):
		mini_panel.open_from_server(data, _my_money_now())


func _sync_breeder_from_snapshot(snap: Dictionary) -> void:
	if mini_panel == null or not mini_panel.has_method("is_playing") or not bool(mini_panel.is_playing()):
		return
	var games: Dictionary = snap.get("breeder_minigames", {})
	var mine: Dictionary = games.get(my_id, {})
	if mine.is_empty():
		return
	mini_panel.apply_live(mine, _my_money_now())


func _my_money_now() -> int:
	return last_money if last_money >= 0 else 0


func _send_breeder_food(food: String, pet_index: int) -> void:
	if is_server or my_id == "":
		return
	rpc_id(1, "rpc_action", "food", "%s|%d" % [food, pet_index], 0)


func _send_breeder_serve(pet_index: int) -> void:
	if is_server or my_id == "":
		return
	rpc_id(1, "rpc_action", "serve", str(pet_index), 0)


func _send_instant_rescue() -> void:
	if is_server or my_id == "":
		return
	# The server charges calculateInstantRescueCost from this tick. Do not send a guessed cost.
	rpc_id(1, "rpc_action", "instant", "", 0)


func _arm_breeder() -> void:
	if is_server or my_id == "":
		return
	rpc_id(1, "rpc_action", "arm", "", 0)


func _clear_breeder_meal() -> void:
	if is_server or my_id == "":
		return
	rpc_id(1, "rpc_action", "clear_meal", "", 0)


func _retreat_minigame() -> void:
	if not is_server and my_id != "":
		rpc_id(1, "rpc_action", "retreat", "", 0)
	_close_minigame()


func _close_minigame() -> void:
	mini.active = false
	if mini_panel != null and mini_panel.has_method("close_minigame"):
		mini_panel.close_minigame()


func _note_touch_play() -> void:
	var gh := world_view.get_node_or_null("GameplayHud") if world_view != null else null
	if gh != null and gh.has_method("note_touch_play"):
		gh.note_touch_play()


var boss_panel: Panel
var boss_sig := ""


func _refresh_boss_panel(state: Dictionary) -> void:
	if boss_panel == null:
		boss_panel = _panel(Vector2(280, 320))
		boss_panel.position = Vector2(880, 80)
		var ui := get_node_or_null("UI")
		if ui:
			ui.add_child(boss_panel)
	if not bool(state.get("active", false)):
		boss_panel.visible = false
		boss_sig = ""
		return
	var at_mill := int(state.get("player_at_mill", -1))
	boss_panel.visible = at_mill >= 0
	if not boss_panel.visible:
		return
	var sig := "%d|%s|%d" % [at_mill, str(state.get("purchased", {})), int(state.get("mills_cleared", 0))]
	var timer := boss_panel.get_node_or_null("Timer")
	if sig == boss_sig and timer is Label:
		var mill_id := at_mill
		var mill: Dictionary = state.mills[mill_id]
		timer.text = _boss_title(state, mill)
		return
	boss_sig = sig
	for child in boss_panel.get_children():
		boss_panel.remove_child(child)
		child.free()
	var mill: Dictionary = state.mills[at_mill]
	var title := Label.new()
	title.name = "Timer"
	title.text = _boss_title(state, mill)
	title.position = Vector2(12, 8)
	title.size = Vector2(260, 48)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	boss_panel.add_child(title)
	var y := 64.0
	var purchased: Dictionary = state.get("purchased", {})
	for ing in (mill.recipe as Dictionary).keys():
		var have := int(purchased.get(ing, 0))
		var need := int(mill.recipe[ing])
		_button(boss_panel, "%s %d/%d" % [str(ing), have, need], Vector2(12, y), _buy_boss.bind(str(ing)))
		y += 44.0
	_button(boss_panel, "Serve meal", Vector2(12, y), _send_action.bind("boss_submit"))


func _boss_title(state: Dictionary, mill: Dictionary) -> String:
	var remain := int((int(state.time_limit) - int(state.elapsed)) / GameConstants.TICK_RATE)
	return "%s\n%d/5 cleared   %ds left" % [
		str(GameConstants.BOSS_MILL_NAMES.get(int(mill.pet_type), "Mill")),
		int(state.mills_cleared), remain,
	]


func _buy_boss(ingredient: String) -> void:
	rpc_id(1, "rpc_action", "boss_buy", ingredient, 1)

class_name MatchDirector
extends RefCounted
## Match list from server/src/GameServer.ts.
## One always-on FFA bot match and one always-on Teams bot match exist even
## when no human is connected. A human hot-joins by replacing a bot, can leave,
## and can rejoin that same match. Solo leave writes saved_matches and resume
## loads that row by its match id.

const HumanPlayerRecord := preload("res://server/human_player_record.gd")
const MAX_SIMULTANEOUS_MATCHES := 5
const MAX_PLAYERS := 8
const BOT_COOLDOWN_MS := 10000
const DIFFICULTIES: Array[String] = ["easy", "medium", "hard"]

var matches: Dictionary = {}
var ffa_bot_match_id := ""
var teams_bot_match_id := ""
var last_bot_create_ms := 0
var match_id_counter := 0
var difficulty_rotation := 0
var ensure_wait := 0.0
var user_solo: Dictionary = {}
var user_ffa: Dictionary = {}
var peer_player: Dictionary = {}
var peer_match: Dictionary = {}
var store: SavedMatchStore


class Slot:
	extends RefCounted
	var id := ""
	var world: GameWorld
	var phase := "lobby"
	var mode := "ffa"
	var bots_enabled := true
	var is_bot_match := false
	var frozen := false
	var retired := false
	var countdown := 0.0
	var wait_shown := -1
	var tick_acc := 0.0
	var peers: Dictionary = {}
	var observers: Dictionary = {}
	var humans: Dictionary = {}
	var user_ids: Dictionary = {}
	var solo_user_id := ""
	var solo_player_id := ""
	var solo_display_name := ""


func _init(saved: SavedMatchStore = null) -> void:
	store = saved if saved != null else SavedMatchStore.new()
	difficulty_rotation = randi() % DIFFICULTIES.size()


static func wait_notice(player_count: int, countdown: float) -> String:
	var secs := maxi(0, int(ceil(countdown)))
	return "Waiting for players (%d) — start in %ds" % [player_count, secs]


static func _clean_display_name(display_name: String, peer_id: int) -> String:
	var pname := display_name.strip_edges()
	if pname == "" or pname == "<null>" or pname.to_lower() == "null":
		return "rescue%d" % (100 + peer_id % 900)
	return pname


func poll(delta: float) -> void:
	_retire_finished_bot_matches()
	ensure_wait += delta
	if ensure_wait < 5.0:
		return
	ensure_wait = 0.0
	ensure_bot_matches()


func ensure_bot_matches() -> void:
	_cleanup_zombie_bot_matches()
	_retire_finished_bot_matches()
	if _live_player_matches() >= 2:
		return
	var now := int(Time.get_unix_time_from_system() * 1000.0)
	if last_bot_create_ms > 0 and now - last_bot_create_ms < BOT_COOLDOWN_MS:
		return
	if ffa_bot_match_id == "":
		var ffa := create_bot_match("ffa")
		ffa_bot_match_id = ffa.id
		return
	if teams_bot_match_id == "":
		var teams := create_bot_match("teams")
		teams_bot_match_id = teams.id


func create_bot_match(mode: String) -> Slot:
	var world := GameWorld.new()
	world.set_match_mode(mode)
	var level := _next_difficulty()
	world.set_difficulty(level)
	var slot := _blank(world, mode)
	slot.phase = "playing"
	slot.bots_enabled = true
	slot.is_bot_match = true
	if mode == "ffa":
		var bot_count := 2 + randi() % 5
		for _i in bot_count:
			world.add_cpu_player()
	else:
		var per_team := 2 + randi() % 3
		for _i in per_team:
			var red_id := world.add_cpu_player()
			world.set_player_team(red_id, "red")
		for _i in per_team:
			var blue_id := world.add_cpu_player()
			world.set_player_team(blue_id, "blue")
		world._form_team_alliances()
	world.start_match()
	matches[slot.id] = slot
	last_bot_create_ms = int(Time.get_unix_time_from_system() * 1000.0)
	print("Bot match created id=%s mode=%s bots=%d difficulty=%s humans=0" % [slot.id, mode, world.cpu_ids.size(), level])
	return slot


func slots() -> Array:
	return matches.values()


func slot_by_id(match_id: String) -> Slot:
	return matches.get(match_id) as Slot


func player_id_for_peer(peer_id: int) -> String:
	return str(peer_player.get(peer_id, ""))


func slot_for_peer(peer_id: int) -> Slot:
	return matches.get(str(peer_match.get(peer_id, ""))) as Slot


func first_watchable_id() -> String:
	if ffa_bot_match_id != "" and matches.has(ffa_bot_match_id):
		return ffa_bot_match_id
	if teams_bot_match_id != "" and matches.has(teams_bot_match_id):
		return teams_bot_match_id
	for slot in matches.values():
		if slot.mode != "solo" and slot.phase == "playing" and not slot.frozen:
			return slot.id
	return ""


func lobby_state(user_id: String) -> Dictionary:
	var live: Array = []
	for slot in matches.values():
		var row := _live_row(slot)
		if not row.is_empty():
			live.append(row)
	var saved_id := ""
	if user_id != "":
		var memory_id := str(user_solo.get(user_id, ""))
		if memory_id != "" and matches.has(memory_id):
			saved_id = memory_id
		else:
			var row := store.get_saved_match(user_id)
			saved_id = str(row.get("id", ""))
	return {
		"live": live,
		"saved_solo_id": saved_id,
		"rejoin": _rejoin_rows(user_id),
	}


func open_play(peer_id: int, mode: String, difficulty: String, display_name: String, color: String, cpu_shutdown: bool, with_bots: bool, user_id: String) -> Dictionary:
	if peer_match.has(peer_id):
		return {"ok": false, "error": "Match already running. Use Spectate."}
	if mode != "solo" and user_id != "" and _rejoin_rows(user_id).size() >= MAX_SIMULTANEOUS_MATCHES:
		return {"ok": false, "error": "Maximum matches reached (5)"}
	var world := GameWorld.new()
	world.set_match_mode(mode)
	world.set_difficulty(difficulty if difficulty != "" else "medium")
	if mode == "solo":
		world.set_cpu_breeder_behavior(cpu_shutdown)
	var slot := _blank(world, world.match_mode)
	slot.bots_enabled = with_bots
	slot.countdown = 0.0 if mode == "solo" else 10.0
	slot.phase = "playing" if mode == "solo" else "countdown"
	var pname := _clean_display_name(display_name, peer_id)
	var player_id := _seat_new_human(slot, peer_id, pname, user_id, color)
	if mode == "solo":
		slot.solo_user_id = user_id
		slot.solo_player_id = player_id
		slot.solo_display_name = pname
		if user_id != "":
			user_solo[user_id] = slot.id
	matches[slot.id] = slot
	return {"ok": true, "player_id": player_id, "slot": slot, "resumed": false}


func hot_join(match_id: String, peer_id: int, display_name: String, user_id: String, color: String) -> Dictionary:
	if peer_match.has(peer_id):
		return {"ok": false, "error": "Match already running. Use Spectate."}
	if user_id != "":
		for seat in _rejoin_rows(user_id):
			if str(seat.get("match_id", "")) == match_id:
				return rejoin(user_id, match_id, peer_id, display_name)
	var slot := slot_by_id(match_id)
	if slot == null or slot.mode == "solo":
		return {"ok": false, "error": "Match is not available for joining."}
	if slot.frozen or slot.world.finished():
		return {"ok": false, "error": "Match is not available for joining."}
	if slot.phase != "playing":
		var waiting_id := _seat_new_human(slot, peer_id, display_name, user_id, color)
		print("Player %s joined %s lobby %s" % [display_name, slot.mode, slot.id])
		return {"ok": true, "player_id": waiting_id, "slot": slot, "resumed": false}
	if _human_count(slot) >= MAX_PLAYERS:
		return {"ok": false, "error": "Match is full (8 real players)."}
	var bot_id := ""
	var replaced_team := ""
	for id in slot.world.cpu_ids.keys():
		bot_id = str(id)
		break
	if bot_id != "":
		replaced_team = str(slot.world.player_teams.get(bot_id, ""))
		slot.world.remove_player(bot_id)
	var player_id := _seat_new_human(slot, peer_id, display_name, user_id, color, replaced_team)
	var replaced := (" replacing %s" % bot_id) if bot_id != "" else ""
	print("Player %s hot-joined %s match %s%s" % [display_name, slot.mode.to_upper(), slot.id, replaced])
	return {"ok": true, "player_id": player_id, "slot": slot, "resumed": false}


func rejoin(user_id: String, match_id: String, peer_id: int, display_name: String) -> Dictionary:
	if peer_match.has(peer_id):
		return {"ok": false, "error": "Match already running. Use Spectate."}
	var player_id := ""
	for seat in _rejoin_rows(user_id):
		if str(seat.get("match_id", "")) == match_id:
			player_id = str(seat.get("player_id", ""))
			break
	var slot := slot_by_id(match_id)
	if player_id == "" or slot == null or not slot.world.players.has(player_id) or slot.world.finished():
		_drop_rejoin(user_id, match_id)
		return {"ok": false, "error": "Match has already ended."}
	slot.world.set_disconnected(player_id, false)
	slot.peers[player_id] = peer_id
	peer_player[peer_id] = player_id
	peer_match[peer_id] = slot.id
	if slot.frozen:
		slot.world.record_resume()
		slot.frozen = false
		print("%s match %s resumed - player reconnected" % [slot.mode.to_upper(), slot.id])
	_drop_rejoin(user_id, match_id)
	HumanPlayerRecord.note(user_id, display_name)
	print("%s match rejoined by %s playerId=%s matchId=%s" % [slot.mode.to_upper(), user_id, player_id, slot.id])
	return {"ok": true, "resumed": true, "player_id": player_id, "slot": slot}


func resume_solo(user_id: String, peer_id: int, match_id: String) -> Dictionary:
	if peer_match.has(peer_id):
		return {"ok": false, "error": "Match already running. Use Spectate."}
	if user_id == "" or not (user_id.begins_with("u-") or user_id.begins_with("guest-")):
		return {"ok": false, "error": "A guest id is required to resume"}
	var memory_id := str(user_solo.get(user_id, ""))
	if memory_id != "" and matches.has(memory_id):
		var memory: Slot = matches[memory_id]
		if match_id != "" and match_id != memory.id:
			return {"ok": false, "error": "That save belongs to a different match"}
		if memory.world.finished():
			store.delete_saved_match(user_id)
			user_solo.erase(user_id)
			_destroy(memory.id)
			return {"ok": false, "expired": true, "error": "Match already ended"}
		_attach_solo(memory, peer_id)
		return {"ok": true, "resumed": true, "player_id": memory.solo_player_id, "slot": memory}
	var row := {}
	if match_id != "":
		row = store.get_saved_match_by_id(match_id)
		if row.is_empty():
			return {"ok": false, "error": "No saved match for that id"}
		if str(row.get("user_id", "")) != user_id:
			return {"ok": false, "error": "That save belongs to another player"}
	else:
		row = store.get_saved_match(user_id)
	if row.is_empty():
		return {"ok": false}
	return _load_solo_row(row, peer_id, user_id)


func abandon_solo(user_id: String) -> void:
	if user_id == "":
		return
	store.delete_saved_match(user_id)
	var memory_id := str(user_solo.get(user_id, ""))
	user_solo.erase(user_id)
	if memory_id != "" and matches.has(memory_id):
		var slot: Slot = matches[memory_id]
		if slot.peers.is_empty():
			_destroy(memory_id)


func spectate(match_id: String, peer_id: int) -> Dictionary:
	if peer_match.has(peer_id):
		return {"ok": false, "error": "Match already running. Use Spectate."}
	var target := match_id if match_id != "" else first_watchable_id()
	var slot := slot_by_id(target)
	if slot == null or slot.mode == "solo" or slot.phase != "playing" or slot.world.finished():
		return {"ok": false, "error": "No match to spectate yet"}
	var obs_id := "obs-%d" % peer_id
	slot.observers[obs_id] = peer_id
	peer_player[peer_id] = "spectator"
	peer_match[peer_id] = slot.id
	print("Spectator %s joined match %s (%s)" % [obs_id, slot.id, slot.mode])
	return {"ok": true, "player_id": "spectator", "slot": slot}


func on_peer_left(peer_id: int) -> void:
	var slot := slot_for_peer(peer_id)
	if slot == null:
		return
	var player_id := str(peer_player.get(peer_id, ""))
	peer_player.erase(peer_id)
	peer_match.erase(peer_id)
	if player_id == "spectator" or player_id.begins_with("obs-"):
		var drop: Array = []
		for obs_id in slot.observers.keys():
			if int(slot.observers[obs_id]) == peer_id:
				drop.append(obs_id)
		for obs_id in drop:
			slot.observers.erase(obs_id)
		return
	if player_id == "" or not slot.peers.has(player_id):
		return
	slot.peers.erase(player_id)
	var user_id := str(slot.user_ids.get(player_id, ""))
	if slot.world.finished():
		if slot.peers.is_empty() and slot.observers.is_empty():
			_destroy(slot.id)
		return
	if slot.mode == "solo" and slot.phase == "playing" and not slot.world.finished():
		_freeze_solo(slot, player_id, user_id)
		return
	if (slot.mode == "ffa" or slot.mode == "teams") and slot.phase == "playing" and slot.world.players.has(player_id):
		slot.world.set_disconnected(player_id, true)
		if user_id != "":
			_remember_rejoin(user_id, slot.id, player_id)
			print("FFA/Teams player %s (userId=%s) disconnected - can rejoin matchId=%s (%d active matches)" % [
				player_id, user_id, slot.id, _rejoin_rows(user_id).size(),
			])
		var has_bots := slot.world.cpu_ids.size() > 0
		if slot.peers.is_empty() and not has_bots and not slot.frozen:
			slot.world.record_pause()
			slot.frozen = true
			print("FFA/Teams match %s paused - all human players disconnected (no bots)" % slot.id)
		return
	if slot.world.players.has(player_id):
		slot.world.remove_player(player_id)
	slot.humans.erase(player_id)
	slot.user_ids.erase(player_id)
	if slot.peers.is_empty() and slot.observers.is_empty() and not slot.is_bot_match:
		_destroy(slot.id)


func _load_solo_row(row: Dictionary, peer_id: int, user_id: String) -> Dictionary:
	var world := GameWorld.new()
	if not world.deserialize(str(row.get("world_state", ""))):
		return {"ok": false, "error": "Saved match could not be restored"}
	if world.finished():
		store.delete_saved_match(user_id)
		return {"ok": false, "expired": true, "error": "Match already ended"}
	var human_id := ""
	for pid in world.players.keys():
		if not str(pid).begins_with("cpu-"):
			human_id = str(pid)
			break
	if human_id == "":
		return {"ok": false, "error": "Saved match has no player"}
	var slot := Slot.new()
	slot.id = str(row.get("id", ""))
	slot.world = world
	slot.phase = "playing"
	slot.mode = "solo"
	slot.bots_enabled = true
	slot.solo_user_id = user_id
	slot.solo_player_id = human_id
	var player: Dictionary = world.players.get(human_id, {})
	slot.solo_display_name = str(player.get("display_name", "Player"))
	slot.user_ids[human_id] = user_id
	slot.humans[human_id] = true
	matches[slot.id] = slot
	user_solo[user_id] = slot.id
	_attach_solo(slot, peer_id)
	print("Solo match loaded from DB for %s matchId=%s" % [user_id, slot.id])
	return {"ok": true, "resumed": true, "player_id": human_id, "slot": slot}


func _attach_solo(slot: Slot, peer_id: int) -> void:
	slot.frozen = false
	slot.world.record_resume()
	slot.world.set_disconnected(slot.solo_player_id, false)
	slot.peers[slot.solo_player_id] = peer_id
	slot.humans[slot.solo_player_id] = true
	slot.user_ids[slot.solo_player_id] = slot.solo_user_id
	peer_player[peer_id] = slot.solo_player_id
	peer_match[peer_id] = slot.id
	HumanPlayerRecord.note(slot.solo_user_id, slot.solo_display_name)
	print("Solo match resumed for %s playerId=%s" % [slot.solo_user_id, slot.solo_player_id])


func _freeze_solo(slot: Slot, player_id: String, user_id: String) -> void:
	if user_id == "":
		return
	slot.world.record_pause()
	slot.world.set_disconnected(player_id, true)
	var state := slot.world.serialize()
	if state == "":
		push_error("Solo save failed: empty state")
		return
	slot.solo_user_id = user_id
	slot.solo_player_id = player_id
	var player: Dictionary = slot.world.players.get(player_id, {})
	slot.solo_display_name = str(player.get("display_name", slot.solo_display_name))
	if not store.save_saved_match(user_id, "solo", state, slot.id):
		push_error("Solo save failed for %s" % user_id)
		return
	slot.frozen = true
	user_solo[user_id] = slot.id
	print("Solo match saved for %s, frozen matchId=%s" % [user_id, slot.id])


func _seat_new_human(slot: Slot, peer_id: int, display_name: String, user_id: String, color: String, team: String = "") -> String:
	var player_id := "p%d" % peer_id
	var pname := _clean_display_name(display_name, peer_id)
	slot.world.add_player(player_id, pname)
	if color != "":
		slot.world.set_player_color(player_id, color)
	if slot.mode == "teams":
		var chosen := team
		if chosen != "red" and chosen != "blue":
			var red_n := 0
			var blue_n := 0
			for existing in slot.world.player_teams.values():
				if str(existing) == "red":
					red_n += 1
				elif str(existing) == "blue":
					blue_n += 1
			chosen = "red" if red_n <= blue_n else "blue"
		slot.world.set_player_team(player_id, chosen)
		if slot.phase == "playing":
			slot.world._form_team_alliances()
	slot.peers[player_id] = peer_id
	slot.humans[player_id] = true
	if user_id != "":
		slot.user_ids[player_id] = user_id
	peer_player[peer_id] = player_id
	peer_match[peer_id] = slot.id
	HumanPlayerRecord.note(user_id, pname)
	return player_id


func _remember_rejoin(user_id: String, match_id: String, player_id: String) -> void:
	var seats: Array = user_ffa.get(user_id, []).duplicate(true)
	for seat in seats:
		if str(seat.get("match_id", "")) == match_id:
			user_ffa[user_id] = seats
			return
	seats.append({"match_id": match_id, "player_id": player_id})
	user_ffa[user_id] = seats


func _drop_rejoin(user_id: String, match_id: String) -> void:
	var kept: Array = []
	for seat in user_ffa.get(user_id, []):
		if str(seat.get("match_id", "")) != match_id:
			kept.append(seat)
	if kept.is_empty():
		user_ffa.erase(user_id)
	else:
		user_ffa[user_id] = kept


func _rejoin_rows(user_id: String) -> Array:
	if user_id == "":
		return []
	var kept: Array = []
	var out: Array = []
	for seat in user_ffa.get(user_id, []):
		var slot := slot_by_id(str(seat.get("match_id", "")))
		if slot == null or slot.world.finished():
			continue
		kept.append(seat)
		out.append({
			"match_id": slot.id,
			"player_id": str(seat.get("player_id", "")),
			"mode": slot.mode,
		})
	if kept.size() != user_ffa.get(user_id, []).size():
		if kept.is_empty():
			user_ffa.erase(user_id)
		else:
			user_ffa[user_id] = kept
	return out


func _live_row(slot: Slot) -> Dictionary:
	if slot.mode == "solo" or slot.frozen or slot.retired:
		return {}
	if slot.world.finished():
		return {}
	var humans_connected := 0
	for pid in slot.peers.keys():
		if not str(pid).begins_with("cpu-"):
			humans_connected += 1
	if slot.phase != "playing":
		if humans_connected == 0:
			return {}
		return {
			"match_id": slot.id,
			"mode": slot.mode,
			"player_count": humans_connected,
			"bot_count": slot.world.cpu_ids.size(),
			"spectator_count": slot.observers.size(),
			"duration_ms": 0,
			"is_bot_match": slot.is_bot_match,
			"waiting": true,
			"can_hot_join": true,
		}
	return {
		"match_id": slot.id,
		"mode": slot.mode,
		"player_count": humans_connected,
		"bot_count": slot.world.cpu_ids.size(),
		"spectator_count": slot.observers.size(),
		"duration_ms": slot.world.get_match_duration_ms(),
		"is_bot_match": slot.is_bot_match,
		"waiting": false,
		"can_hot_join": _human_count(slot) < MAX_PLAYERS,
	}


func _human_count(slot: Slot) -> int:
	var count := 0
	for pid in slot.humans.keys():
		if slot.world.players.has(pid):
			count += 1
	return count


func _live_player_matches() -> int:
	var count := 0
	for slot in matches.values():
		if slot.mode == "solo" or slot.is_bot_match or slot.phase != "playing":
			continue
		if not slot.peers.is_empty():
			count += 1
	return count


func _retire_finished_bot_matches() -> void:
	for which in ["ffa", "teams"]:
		var tracked := ffa_bot_match_id if which == "ffa" else teams_bot_match_id
		if tracked == "":
			continue
		var slot := slot_by_id(tracked)
		if slot == null or slot.world.finished():
			if slot != null:
				if slot.peers.is_empty() and slot.observers.is_empty():
					_destroy(tracked)
				else:
					slot.retired = true
					if which == "ffa":
						ffa_bot_match_id = ""
					else:
						teams_bot_match_id = ""
			else:
				if which == "ffa":
					ffa_bot_match_id = ""
				else:
					teams_bot_match_id = ""


func _cleanup_zombie_bot_matches() -> void:
	var drop: Array[String] = []
	for match_id in matches.keys():
		var slot: Slot = matches[match_id]
		if not slot.is_bot_match:
			continue
		if match_id == ffa_bot_match_id or match_id == teams_bot_match_id:
			continue
		if not slot.peers.is_empty() or not slot.observers.is_empty():
			continue
		drop.append(str(match_id))
	for match_id in drop:
		print("Cleaning up zombie bot match %s" % match_id)
		_destroy(match_id)


func _blank(world: GameWorld, mode: String) -> Slot:
	var slot := Slot.new()
	slot.id = generate_match_id()
	slot.world = world
	slot.mode = world.match_mode if world.match_mode != "" else mode
	return slot


func generate_match_id() -> String:
	# GameServer.generateMatchId: match-${Date.now().toString(36)}-${(++counter).toString(36)}
	match_id_counter += 1
	var ms := int(Time.get_unix_time_from_system() * 1000.0)
	return "match-%s-%s" % [_base36(ms), _base36(match_id_counter)]


func _next_difficulty() -> String:
	var level := DIFFICULTIES[difficulty_rotation % DIFFICULTIES.size()]
	difficulty_rotation = (difficulty_rotation + 1) % DIFFICULTIES.size()
	return level


func _destroy(match_id: String) -> void:
	var slot := slot_by_id(match_id)
	matches.erase(match_id)
	if ffa_bot_match_id == match_id:
		ffa_bot_match_id = ""
	if teams_bot_match_id == match_id:
		teams_bot_match_id = ""
	if slot == null:
		return
	if slot.solo_user_id != "" and str(user_solo.get(slot.solo_user_id, "")) == match_id:
		user_solo.erase(slot.solo_user_id)
	for user_id in user_ffa.keys():
		_drop_rejoin(str(user_id), match_id)


func _base36(value: int) -> String:
	var digits := "0123456789abcdefghijklmnopqrstuvwxyz"
	var number := value
	if number < 0:
		number = -number
	if number == 0:
		return "0"
	var text := ""
	while number > 0:
		text = digits[number % 36] + text
		number = int(number / 36)
	return text

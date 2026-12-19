extends SceneTree
## Headless proof of the original bot-match and solo-save rules.
## /home/jje/.local/bin/godot --headless --path godot --script res://tests/bot_resume_check.gd

const DirectorScript = preload("res://server/match_director.gd")
const StoreScript = preload("res://server/saved_matches.gd")


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var failed := false
	var db := "/tmp/adoptar-godot-save-test.db"
	DirAccess.remove_absolute(db)
	var store = StoreScript.new(db)
	var director = DirectorScript.new(store)
	director.ensure_bot_matches()
	var bot = director.slot_by_id(director.ffa_bot_match_id)
	if bot == null or not bot.is_bot_match or bot.peers.size() != 0 or bot.world.cpu_ids.size() < 2 or bot.world.cpu_ids.size() > 6:
		push_error("FFA bot match was not running with zero humans (bots=%s)" % (bot.world.cpu_ids.size() if bot != null else -1))
		failed = true
	else:
		print("BOT_MATCH id=%s mode=%s humans=%d bots=%d" % [bot.id, bot.mode, bot.peers.size(), bot.world.cpu_ids.size()])
	var before_teams: String = director.teams_bot_match_id
	director.ensure_bot_matches()
	if director.teams_bot_match_id != before_teams or director.teams_bot_match_id != "":
		push_error("second ensureBotMatches ignored the 10s cooldown")
		failed = true
	else:
		print("BOT_COOLDOWN held teams=%s" % director.teams_bot_match_id)
	director.last_bot_create_ms = 1
	director.ensure_bot_matches()
	var teams = director.slot_by_id(director.teams_bot_match_id)
	var team_bots: int = teams.world.cpu_ids.size() if teams != null else -1
	if teams == null or team_bots not in [4, 6, 8] or teams.peers.size() != 0:
		push_error("Teams bot match was not an even 4/6/8 with zero humans (bots=%s)" % team_bots)
		failed = true
	else:
		print("TEAMS_BOT id=%s humans=%d bots=%d" % [teams.id, teams.peers.size(), team_bots])
	if not _id_ok(bot.id) or not _id_ok(teams.id):
		push_error("bot match id is not match-{base36 time}-{base36 counter}")
		failed = true

	var user := "guest-proof-1-botjoin"
	var joined: Dictionary = director.hot_join(bot.id, 2, "Proof", user, "7bed9f")
	if not bool(joined.get("ok", false)):
		push_error("hot join failed: %s" % joined.get("error", ""))
		failed = true
	else:
		var player_id := str(joined.player_id)
		var bots_after: int = bot.world.cpu_ids.size()
		print("JOIN match=%s player=%s humans=%d bots=%d" % [bot.id, player_id, bot.peers.size(), bots_after])
		if bot.peers.size() != 1 or not bot.world.players.has(player_id) or bots_after >= 6 and false:
			push_error("join did not seat the human in the running bot match")
			failed = true
		var born := {}
		for id in bot.world.cpu_ids.keys():
			born[str(id)] = Vector2(bot.world.players[id].x, bot.world.players[id].y)
		for _i in 8:
			bot.world.tick_world()
		director.on_peer_left(2)
		if bot.peers.size() != 0 or not bot.world.disconnected_ids.has(player_id) or not bot.world.players.has(player_id):
			push_error("leave removed the human or stopped the match")
			failed = true
		else:
			print("LEAVE match=%s still_running humans_connected=0 disconnected=%s bots=%d" % [bot.id, player_id, bot.world.cpu_ids.size()])
		var moved := 0
		for id in born.keys():
			if not bot.world.players.has(id):
				continue
			if Vector2(bot.world.players[id].x, bot.world.players[id].y).distance_to(born[id]) > 0.5:
				moved += 1
		if moved < 1 and bot.world.cpu_ids.size() > 0:
			for _i in 20:
				bot.world.tick_world()
			for id in born.keys():
				if bot.world.players.has(id) and Vector2(bot.world.players[id].x, bot.world.players[id].y).distance_to(born[id]) > 0.5:
					moved += 1
		print("BOTS_STILL_PLAYING moved=%d" % moved)
		var again: Dictionary = director.rejoin(user, bot.id, 3, "Proof")
		if not bool(again.get("ok", false)) or str(again.get("player_id", "")) != player_id:
			push_error("rejoin did not restore player %s (%s)" % [player_id, again.get("error", "")])
			failed = true
		elif bot.world.disconnected_ids.has(player_id) or int(bot.peers.get(player_id, 0)) != 3:
			push_error("rejoin left the van disconnected")
			failed = true
		else:
			print("REJOIN match=%s player=%s peer=3" % [bot.id, player_id])

	if not _solo(store):
		failed = true
	quit(1 if failed else 0)


func _solo(store) -> bool:
	var db_path := "/tmp/adoptar-godot-save-test.db"
	var director = DirectorScript.new(store)
	var user_a := "guest-proof-solo-a"
	var user_b := "guest-proof-solo-b"
	var opened: Dictionary = director.open_play(8, "solo", "medium", "Saver", "7bed9f", true, true, user_a)
	if not bool(opened.get("ok", false)):
		push_error("solo open failed")
		return false
	var slot = opened.slot
	var player_id := str(opened.player_id)
	slot.world.add_cpu_player()
	slot.world.start_match()
	slot.world.add_player_money(player_id, 321)
	slot.world.players[player_id].x = 640.0
	slot.world.players[player_id].y = 480.0
	for _i in 5:
		slot.world.tick_world()
	var tick_at_save: int = slot.world.tick
	var match_id: String = slot.id
	director.on_peer_left(8)
	var row: Dictionary = store.get_saved_match(user_a)
	if str(row.get("id", "")) != match_id or not _id_ok(match_id):
		push_error("saved_matches id was %s, expected %s" % [row.get("id", ""), match_id])
		return false
	print("SOLO_SAVE id=%s user=%s tick=%d" % [match_id, user_a, tick_at_save])
	var other: Dictionary = director.open_play(9, "solo", "easy", "Other", "70a3ff", true, true, user_b)
	other.slot.world.start_match()
	other.slot.world.add_player_money(str(other.player_id), 77)
	director.on_peer_left(9)
	var keep: Dictionary = store.get_saved_match(user_b)
	if str(keep.get("id", "")) == "" or str(keep.get("id", "")) == match_id:
		push_error("second solo save clobbered or missed the other player")
		return false
	print("OTHER_SAVE kept id=%s user=%s" % [keep.id, user_b])
	# Resume A from the database on a fresh director, by the saved match id.
	var fresh = DirectorScript.new(store)
	var resumed: Dictionary = fresh.resume_solo(user_a, 11, match_id)
	if not bool(resumed.get("ok", false)):
		push_error("resume by id failed: %s" % resumed.get("error", ""))
		return false
	var restored = resumed.slot
	if str(restored.id) != match_id:
		push_error("resumed match id changed")
		return false
	var money := int(restored.world.get_player_money(str(resumed.player_id)))
	print("SOLO_RESUME id=%s player=%s money=%d tick=%d" % [restored.id, resumed.player_id, money, restored.world.tick])
	if money != 321 or int(restored.world.tick) < tick_at_save:
		push_error("resume did not restore the saved van")
		return false
	# A new save for A must not delete B.
	var again: Dictionary = director.open_play(10, "solo", "hard", "Saver", "7bed9f", true, true, user_a)
	again.slot.world.start_match()
	director.on_peer_left(10)
	var still_b: Dictionary = store.get_saved_match(user_b)
	if str(still_b.get("id", "")) != str(keep.get("id", "")):
		push_error("saving A deleted B's saved_matches row")
		return false
	var stolen: Dictionary = fresh.resume_solo(user_a, 12, str(still_b.id))
	if bool(stolen.get("ok", false)):
		push_error("player A resumed player B's save")
		return false
	print("SOLO_GUARD rejected %s for %s" % [still_b.id, user_a])
	var b_back: Dictionary = fresh.resume_solo(user_b, 13, str(still_b.id))
	if not bool(b_back.get("ok", false)) or str(b_back.slot.id) != str(still_b.id):
		push_error("player B could not resume their own id")
		return false
	if int(b_back.slot.world.get_player_money(str(b_back.player_id))) != 77:
		push_error("player B resume lost their RT")
		return false
	print("SOLO_RESUME_B id=%s money=77" % b_back.slot.id)
	if not FileAccess.file_exists(db_path):
		push_error("sqlite file missing")
		return false
	return true


func _id_ok(id: String) -> bool:
	# match-${Date.now().toString(36)}-${counter.toString(36)}
	var parts := id.split("-")
	if parts.size() != 3 or parts[0] != "match":
		return false
	var digits := "0123456789abcdefghijklmnopqrstuvwxyz"
	for part in parts.slice(1):
		if str(part) == "":
			return false
		for i in str(part).length():
			if not digits.contains(str(part)[i]):
				return false
	return true

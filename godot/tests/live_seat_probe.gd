extends SceneTree
## Talks to the dedicated server on 127.0.0.1:7777.
## Joins a bot match that is already running, leaves, rejoins the same id,
## then saves a solo match and resumes it by that id.

func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var session: Node = load("res://scenes/client.tscn").instantiate()
	root.add_child(session)
	var match_id := ""
	var mode := ""
	var frames := 0
	while frames < 900 and match_id == "":
		await process_frame
		frames += 1
		var state: Dictionary = session.get("lobby_state")
		for entry in state.get("live", []):
			if typeof(entry) != TYPE_DICTIONARY:
				continue
			if int(entry.get("bot_count", 0)) < 2:
				continue
			if int(entry.get("player_count", 0)) != 0:
				continue
			if not bool(entry.get("is_bot_match", false)):
				continue
			match_id = str(entry.get("match_id", ""))
			mode = str(entry.get("mode", "ffa"))
			break
	if match_id == "":
		push_error("no empty bot match reached the lobby")
		quit(1)
		return
	print("LIVE_BOT id=%s mode=%s humans=0" % [match_id, mode])
	session.call("request_hot_join", match_id, mode)
	var player_id := await _wait_id(session, 400)
	if player_id == "":
		push_error("hot join timed out")
		quit(1)
		return
	print("LIVE_JOIN player=%s match=%s" % [player_id, str(session.get("current_match_id"))])
	await create_timer(0.4).timeout
	session.call("exit_to_lobby")
	print("LIVE_LEFT match=%s" % match_id)
	await create_timer(1.2).timeout
	session.call("request_rejoin", match_id, mode)
	var again := await _wait_id(session, 500)
	if again != player_id or str(session.get("current_match_id")) != match_id:
		push_error("rejoin got player=%s match=%s" % [again, str(session.get("current_match_id"))])
		quit(1)
		return
	print("LIVE_REJOIN player=%s match=%s" % [again, match_id])
	session.call("exit_to_lobby")
	await create_timer(0.6).timeout
	session.call("_host", "solo", false, "Saver", "medium")
	var solo_player := await _wait_id(session, 500)
	var solo_id := str(session.get("current_match_id"))
	if solo_player == "" or not solo_id.begins_with("match-"):
		push_error("solo start failed player=%s id=%s" % [solo_player, solo_id])
		quit(1)
		return
	print("LIVE_SOLO id=%s player=%s" % [solo_id, solo_player])
	await create_timer(0.4).timeout
	session.call("exit_to_lobby")
	var saved := ""
	frames = 0
	while frames < 600 and saved == "":
		await process_frame
		frames += 1
		var state: Dictionary = session.get("lobby_state")
		saved = str(state.get("saved_solo_id", ""))
	if saved != solo_id:
		push_error("lobby save id was %s, expected %s" % [saved, solo_id])
		quit(1)
		return
	print("LIVE_SAVED id=%s" % saved)
	session.call("request_resume", saved)
	var back := await _wait_id(session, 500)
	if back != solo_player or str(session.get("current_match_id")) != solo_id:
		push_error("resume got player=%s match=%s" % [back, str(session.get("current_match_id"))])
		quit(1)
		return
	print("LIVE_RESUME id=%s player=%s" % [solo_id, back])
	quit(0)


func _wait_id(session: Node, limit: int) -> String:
	var frames := 0
	while str(session.get("my_id")) == "" and frames < limit:
		await process_frame
		frames += 1
	return str(session.get("my_id"))

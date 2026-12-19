extends SceneTree
## After a server restart, resume the solo row by its saved_matches id.

func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var session: Node = load("res://scenes/client.tscn").instantiate()
	root.add_child(session)
	var frames := 0
	while frames < 400:
		await process_frame
		frames += 1
		var peer = session.get("peer")
		if peer != null and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
			break
	session.call("request_resume", "match-mwstmyk5-3")
	frames = 0
	while str(session.get("my_id")) == "" and frames < 500:
		await process_frame
		frames += 1
	print("DB_RESUME player=%s match=%s" % [str(session.get("my_id")), str(session.get("current_match_id"))])
	if str(session.get("current_match_id")) != "match-mwstmyk5-3":
		quit(1)
		return
	quit(0)

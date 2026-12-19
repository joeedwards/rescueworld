extends SceneTree
## Headless check: the match-end card shows the stray-cap loss, the other
## endings the server already emits, and a lobby button. It does not simulate.

func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var failed := false
	var screen: Control = load("res://ui/match_end_screen.gd").new()
	root.add_child(screen)
	if not screen.is_end_announcement("Time's up! The match has reached its time limit."):
		push_error("time-limit line was not recognized")
		failed = true
	if not screen.is_end_announcement("VICTORY! All pets rescued from the PetMall! Bonus: 10 RT + 1 Karma Point!"):
		push_error("boss clear line was not recognized")
		failed = true
	if not screen.is_end_announcement("You lost the boss! The Breeder Tycoon escaped with all the pets. No boss bonus."):
		push_error("boss loss line was not recognized")
		failed = true
	if screen.is_end_announcement("URGENT: 1,700 strays! Hurry and rescue more - game over at 2,000!"):
		push_error("a warning was treated as an ending")
		failed = true

	var stray := {
		"match_over": true,
		"stray_loss": true,
		"winner_id": "",
		"winning_team": "",
		"boss_full_clear": false,
		"mode": "ffa",
		"players": [
			{"id": "p1", "display_name": "Ada", "size": 12, "total_adoptions": 4, "eliminated": false, "team": ""},
			{"id": "p2", "display_name": "Bea", "size": 30, "total_adoptions": 1, "eliminated": false, "team": ""},
		],
	}
	screen.present(stray, "p1", false)
	print("END_TITLE %s" % screen.title_label.text)
	print("END_REASON %s" % screen.reason_label.text)
	print("END_OVER %s" % screen.over_label.text)
	print("END_TOKENS %s" % screen.tokens_label.text)
	print("END_LOBBY %s visible=%s" % [screen.lobby_button.text, screen.lobby_button.visible])
	print("END_AGAIN %s visible=%s" % [screen.again_button.text, screen.again_button.visible])
	if screen.title_label.text != "Match lost \u2014 too many strays!":
		push_error("stray title mismatch: %s" % screen.title_label.text)
		failed = true
	if screen.reason_label.text != "Too many strays. Everyone loses.":
		push_error("stray reason missing")
		failed = true
	if screen.over_label.text.find("The match is over") == -1 or screen.over_label.text.find("stopped") == -1:
		push_error("match-over line missing")
		failed = true
	if screen.tokens_label.text != "No RT \u2014 too many strays!":
		push_error("stray RT line missing")
		failed = true
	if not screen.visible or screen.mouse_filter != Control.MOUSE_FILTER_STOP:
		push_error("end screen does not cover input")
		failed = true
	if screen.anchor_right < 0.99 or screen.anchor_bottom < 0.99:
		push_error("end screen is not full rect")
		failed = true
	var dim := screen.get_node_or_null("Dim")
	if dim == null or dim.mouse_filter != Control.MOUSE_FILTER_STOP:
		push_error("dim does not cover the match")
		failed = true
	if screen.reason_label.get_theme_font_size("font_size") < 20:
		push_error("stray reason is still tiny")
		failed = true
	if not screen.lobby_button.visible or screen.lobby_button.text != "Back to lobby":
		push_error("lobby button missing")
		failed = true
	if not screen.again_button.visible or screen.again_button.text != "Play again":
		push_error("play again button missing")
		failed = true
	if screen.standings_label.text.find("1. You: size 12 (4 adoptions)") == -1:
		push_error("standings missing: %s" % screen.standings_label.text)
		failed = true
	var hits: Array = []
	screen.lobby_pressed.connect(func() -> void: hits.append("lobby"))
	screen.lobby_button.pressed.emit()
	if hits.size() != 1:
		push_error("lobby button did not emit")
		failed = true
	screen.apply_server_line("VICTORY! All pets rescued from the PetMall! Bonus: 10 RT + 1 Karma Point!")
	if screen.title_label.text != "Match lost \u2014 too many strays!":
		push_error("stray loss was overwritten")
		failed = true

	var win := {
		"match_over": true,
		"stray_loss": false,
		"winner_id": "p1",
		"winning_team": "",
		"boss_full_clear": false,
		"mode": "solo",
		"players": stray.players,
	}
	screen.present(win, "p1", false)
	if screen.title_label.text != "You won!" or screen.reason_label.text != "Most adoptions.":
		push_error("adoption win mismatch: %s / %s" % [screen.title_label.text, screen.reason_label.text])
		failed = true
	screen.apply_server_line("Time's up! The match has reached its time limit.")
	if screen.reason_label.text != "Time's up! The match has reached its time limit." or screen.title_label.text != "You won!":
		push_error("time-limit line did not land")
		failed = true
	screen.present(win, "p2", false)
	if screen.title_label.text != "Ada won!":
		push_error("other winner mismatch: %s" % screen.title_label.text)
		failed = true

	var teams := {
		"match_over": true,
		"stray_loss": false,
		"winner_id": "p1",
		"winning_team": "red",
		"boss_full_clear": false,
		"mode": "teams",
		"team_scores": {"red": 9, "blue": 4},
		"players": [
			{"id": "p1", "display_name": "Ada", "size": 10, "total_adoptions": 9, "eliminated": false, "team": "red"},
			{"id": "p2", "display_name": "Bea", "size": 8, "total_adoptions": 4, "eliminated": false, "team": "blue"},
		],
	}
	screen.present(teams, "p1", false)
	if screen.title_label.text != "Your team won! (Team Red)":
		push_error("team win mismatch: %s" % screen.title_label.text)
		failed = true
	if screen.scores_label.text.find("Red: 9") == -1 or screen.scores_label.text.find("Blue: 4") == -1:
		push_error("team scores missing")
		failed = true
	screen.present(teams, "p2", false)
	if screen.title_label.text != "Team Red won!":
		push_error("other team mismatch: %s" % screen.title_label.text)
		failed = true

	var boss := {
		"match_over": true,
		"stray_loss": false,
		"winner_id": "p1",
		"winning_team": "",
		"boss_full_clear": true,
		"mode": "ffa",
		"players": stray.players,
	}
	screen.present(boss, "p1", false)
	if screen.title_label.text != "You won!" or screen.reason_label.text.find("PetMall") == -1:
		push_error("boss clear mismatch: %s / %s" % [screen.title_label.text, screen.reason_label.text])
		failed = true
	var victory := "VICTORY! All pets rescued from the PetMall! Bonus: 40 RT + 1 Karma Point!"
	screen.apply_server_line(victory)
	if screen.reason_label.text != victory:
		push_error("victory line was dropped")
		failed = true
	var boss_loss := "You lost the boss! The Breeder Tycoon escaped with all the pets. No boss bonus."
	screen.apply_server_line(boss_loss)
	if screen.title_label.text != "You lost the boss!" or screen.reason_label.text != boss_loss:
		push_error("boss loss mismatch: %s / %s" % [screen.title_label.text, screen.reason_label.text])
		failed = true

	var eaten := {
		"match_over": true,
		"stray_loss": false,
		"winner_id": "p2",
		"winning_team": "",
		"boss_full_clear": false,
		"mode": "ffa",
		"players": [
			{"id": "p1", "display_name": "Ada", "size": 12, "total_adoptions": 4, "eliminated": true, "team": ""},
			{"id": "p2", "display_name": "Bea", "size": 30, "total_adoptions": 1, "eliminated": false, "team": ""},
		],
	}
	screen.present(eaten, "p1", false)
	if screen.title_label.text != "You were consumed":
		push_error("eliminated title mismatch: %s" % screen.title_label.text)
		failed = true
	if screen.standings_label.text.find("size \u2014") == -1:
		push_error("eliminated size not dashed")
		failed = true

	var plain := {
		"match_over": true,
		"stray_loss": false,
		"winner_id": "",
		"winning_team": "",
		"boss_full_clear": false,
		"mode": "ffa",
		"players": [],
	}
	screen.present(plain, "p1", false)
	if screen.title_label.text != "Match over":
		push_error("plain end mismatch: %s" % screen.title_label.text)
		failed = true
	screen.present(stray, "spectator", true)
	if screen.again_button.visible or not screen.lobby_button.visible:
		push_error("spectator buttons wrong")
		failed = true
	if screen.title_label.text != "Match lost \u2014 too many strays!":
		push_error("spectator still needed the stray loss")
		failed = true

	var hud: Node = load("res://client/gameplay_hud.gd").new()
	root.add_child(hud)
	hud.update_from({"tick": 5, "season": "fall", "match_over": false, "players": [], "pets": [], "total_outdoor_strays": 3}, "p1")
	if not hud.visible:
		push_error("hud hidden during play")
		failed = true
	hud.update_from({"tick": 6, "season": "fall", "match_over": true, "stray_loss": true, "players": [], "pets": [], "total_outdoor_strays": 2001}, "p1")
	if hud.visible:
		push_error("hud stayed up after the match ended")
		failed = true

	var session_src := FileAccess.get_file_as_string("res://match_session.gd")
	if session_src.find("lobby_pressed.connect(exit_to_lobby)") == -1:
		push_error("lobby button does not use exit_to_lobby")
		failed = true
	if session_src.find("Too many strays") != -1:
		push_error("stray line is still written as a corner notice")
		failed = true
	var exit_at := session_src.find("func exit_to_lobby")
	var exit_end := session_src.find("\nfunc ", exit_at + 10)
	var exit_body := session_src.substr(exit_at, exit_end - exit_at)
	if exit_body.find("get_tree().quit") != -1 or exit_body.find("pm2") != -1:
		push_error("exit_to_lobby stops the server")
		failed = true
	if exit_body.find("hide_screen") == -1:
		push_error("exit_to_lobby leaves the end screen up")
		failed = true
	var view_src := FileAccess.get_file_as_string("res://client/world_view.gd")
	var advance_at := view_src.find("func _advance_local")
	var advance_end := view_src.find("\nfunc ", advance_at + 10)
	var advance_body := view_src.substr(advance_at, advance_end - advance_at)
	if advance_body.find("match_over") == -1:
		push_error("van still predicts after the match ends")
		failed = true

	screen.queue_free()
	hud.queue_free()
	if failed:
		quit(1)
		return
	print("MATCH_END_CHECK ok")
	quit(0)

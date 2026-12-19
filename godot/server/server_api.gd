class_name ServerApi
extends RefCounted
## Client-facing match API. Same simulation the WebSocket peer in res://match_session.gd ticks.
## That peer already accepts rpc_input (8-direction flags) and rpc_action, and sends rpc_snapshot.
## Use this object when there is no peer: start a match, submit a direction, read a snapshot.
##
## Headless:
## /home/jje/.local/bin/godot --headless --path /srv/www/games/io/rescueworld/godot --script res://server/headless_sim.gd

const WorldScript = preload("res://server/world.gd")
const C = preload("res://shared/constants.gd")

var world = WorldScript.new()


func start_solo_match(display_name: String = "Rescue", difficulty: String = "medium", player_id: String = "p1") -> String:
	world = WorldScript.new()
	world.set_match_mode("solo")
	world.set_difficulty(difficulty)
	world.add_player(player_id, display_name)
	world.start_match()
	return player_id


func start_ffa_match(display_name: String = "Rescue", bots: int = 7, difficulty: String = "medium", player_id: String = "p1") -> String:
	world = WorldScript.new()
	world.set_match_mode("ffa")
	world.set_difficulty(difficulty)
	world.add_player(player_id, display_name)
	var n := clampi(bots, 0, C.MAX_FFA_PLAYERS - 1)
	for _i in n:
		world.add_cpu_player()
	world.start_match()
	return player_id


func start_teams_match(display_name: String = "Rescue", human_team: String = "red", difficulty: String = "medium", player_id: String = "p1") -> String:
	world = WorldScript.new()
	world.set_match_mode("teams")
	world.set_difficulty(difficulty)
	world.add_player(player_id, display_name)
	var team := "blue" if human_team == "blue" else "red"
	world.set_player_team(player_id, team)
	var guard := 0
	while world.players.size() < C.MAX_FFA_PLAYERS and guard < 8:
		var id := world.add_cpu_player()
		var bot_team := "red" if world.players.size() % 2 == 1 else "blue"
		world.set_player_team(id, bot_team)
		guard += 1
	world.start_match()
	return player_id


## dx and dy are each -1, 0, or 1. The eight diagonals are the non-zero pairs. 0,0 stops.
func submit_direction(player_id: String, dx: int, dy: int, seq: int = 0) -> void:
	var flags := 0
	if dx < 0:
		flags |= C.INPUT_LEFT
	elif dx > 0:
		flags |= C.INPUT_RIGHT
	if dy < 0:
		flags |= C.INPUT_UP
	elif dy > 0:
		flags |= C.INPUT_DOWN
	world.set_input(player_id, flags, seq)


func submit_input(player_id: String, flags: int, seq: int = 0) -> void:
	world.set_input(player_id, flags, seq)


func tick(steps: int = 1) -> void:
	for _i in maxi(0, steps):
		world.tick_world()


func snapshot() -> Dictionary:
	var raw := world.get_snapshot()
	var vans: Array = []
	for p in raw.players:
		vans.append({
			"id": p.id,
			"name": p.display_name,
			"x": p.x,
			"y": p.y,
			"vx": p.vx,
			"vy": p.vy,
			"size": p.size,
			"rt": int(p.money),
			"adoptions": p.total_adoptions,
			"carried": p.pets_inside_count,
			"team": p.team,
		})
	var zone: Dictionary = {}
	var zones: Array = raw.adoption_zones
	if zones.size() > 0:
		zone = zones[0]
	var size := 0.0
	var rt := 0
	if vans.size() > 0:
		size = float(vans[0]["size"])
		rt = int(vans[0]["rt"])
	return {
		"tick": int(raw.tick),
		"vans": vans,
		"strays": raw.pets,
		"zone": zone,
		"size": size,
		"rt": rt,
		"match_over": bool(raw.match_over),
		"stray_loss": bool(raw.stray_loss),
		"winner_id": str(raw.winner_id),
		"winning_team": str(raw.winning_team),
		"team_scores": raw.team_scores,
		"full": raw,
	}

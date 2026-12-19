class_name SavedMatchStore
extends RefCounted
## Solo saves use the saved_matches columns from server/src/referrals.ts.
## One row per user_id. A new save deletes only that user's row.
## The file is the Godot server's own database so the live Node process
## keeps every save already stored in server/rescueworld.db.

const DEFAULT_PATH := "/srv/www/games/io/rescueworld/godot/data/rescueworld.db"

var db_path := DEFAULT_PATH


func _init(path: String = DEFAULT_PATH) -> void:
	db_path = path if path != "" else DEFAULT_PATH
	DirAccess.make_dir_recursive_absolute(db_path.get_base_dir())
	_exec("""
CREATE TABLE IF NOT EXISTS saved_matches (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL,
  mode TEXT NOT NULL,
  world_state TEXT NOT NULL,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL,
  FOREIGN KEY (user_id) REFERENCES users(id)
);
""")


func save_saved_match(user_id: String, mode: String, world_state: String, match_id: String) -> bool:
	if user_id == "" or match_id == "" or world_state == "":
		return false
	var now := int(Time.get_unix_time_from_system() * 1000.0)
	var existing := _query("SELECT created_at FROM saved_matches WHERE user_id = %s" % _q(user_id))
	var created := now
	if existing.size() > 0:
		created = int(existing[0].get("created_at", now))
	# referrals.ts saveSavedMatch: delete this user only, then insert their row.
	var sql := "DELETE FROM saved_matches WHERE user_id = %s;\nINSERT INTO saved_matches (id, user_id, mode, world_state, created_at, updated_at) VALUES (%s, %s, %s, %s, %d, %d);\n" % [
		_q(user_id), _q(match_id), _q(user_id), _q(mode), _q(world_state), created, now,
	]
	return _exec(sql) == 0


func get_saved_match(user_id: String) -> Dictionary:
	if user_id == "":
		return {}
	var rows := _query("SELECT id, user_id, mode, world_state, created_at, updated_at FROM saved_matches WHERE user_id = %s" % _q(user_id))
	if rows.is_empty():
		return {}
	return rows[0]


func get_saved_match_by_id(match_id: String) -> Dictionary:
	if match_id == "":
		return {}
	var rows := _query("SELECT id, user_id, mode, world_state, created_at, updated_at FROM saved_matches WHERE id = %s" % _q(match_id))
	if rows.is_empty():
		return {}
	return rows[0]


func delete_saved_match(user_id: String) -> void:
	if user_id == "":
		return
	_exec("DELETE FROM saved_matches WHERE user_id = %s;" % _q(user_id))


func saved_ids() -> Array:
	var rows := _query("SELECT id, user_id FROM saved_matches ORDER BY updated_at")
	return rows


func _q(value: String) -> String:
	return "'" + value.replace("'", "''") + "'"


func _query(sql: String) -> Array:
	var output: Array = []
	var code := OS.execute("sqlite3", ["-json", db_path, sql], output, true)
	var text := ""
	for line in output:
		text += str(line)
	text = text.strip_edges()
	if code != 0:
		push_error("saved_matches query failed: %s" % text.substr(0, 240))
		return []
	if text == "":
		return []
	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_ARRAY:
		push_error("saved_matches query was not a list")
		return []
	var rows: Array = []
	for item in parsed:
		if typeof(item) == TYPE_DICTIONARY:
			rows.append(item)
	return rows


func _exec(sql: String) -> int:
	var dir := db_path.get_base_dir()
	var path := dir.path_join(".stmt-%d.sql" % (Time.get_ticks_usec() % 1000000000))
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("saved_matches could not write SQL")
		return 1
	file.store_string(sql)
	file.close()
	var output: Array = []
	var code := OS.execute("bash", ["-c", "sqlite3 %s < %s" % [_sh(db_path), _sh(path)]], output, true)
	DirAccess.remove_absolute(path)
	if code != 0:
		push_error("saved_matches exec failed: %s" % "\n".join(output).substr(0, 240))
	return code


func _sh(path: String) -> String:
	return "'" + path.replace("'", "'\\''") + "'"

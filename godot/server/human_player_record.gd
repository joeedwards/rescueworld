extends RefCounted
## Tells the Node process that owns server/rescueworld.db that a human sat down.
## Loopback port 4003 is not proxied by nginx. Bots never reach this.
## A second match for the same guest id does not create another users row.

const PORT := 4003
const DEADLINE_MS := 250


static func note(user_id: String, display_name: String) -> void:
	if not _should_record(user_id):
		return
	var http := HTTPClient.new()
	var err := http.connect_to_host("127.0.0.1", PORT)
	if err != OK:
		push_warning("New player was not recorded")
		return
	var deadline := Time.get_ticks_msec() + DEADLINE_MS
	while http.get_status() == HTTPClient.STATUS_CONNECTING or http.get_status() == HTTPClient.STATUS_RESOLVING:
		http.poll()
		if Time.get_ticks_msec() > deadline:
			http.close()
			push_warning("New player was not recorded")
			return
		OS.delay_msec(5)
	if http.get_status() != HTTPClient.STATUS_CONNECTED:
		http.close()
		push_warning("New player was not recorded")
		return
	var payload := JSON.stringify({
		"userId": user_id,
		"displayName": display_name,
	})
	err = http.request(
		HTTPClient.METHOD_POST,
		"/player-started",
		PackedStringArray(["Content-Type: application/json", "Accept: application/json"]),
		payload
	)
	if err != OK:
		http.close()
		push_warning("New player was not recorded")
		return
	while http.get_status() == HTTPClient.STATUS_REQUESTING:
		http.poll()
		if Time.get_ticks_msec() > deadline:
			break
		OS.delay_msec(5)
	if http.get_status() == HTTPClient.STATUS_BODY:
		while http.get_status() == HTTPClient.STATUS_BODY:
			http.poll()
			var chunk := http.read_response_body_chunk()
			if chunk.is_empty():
				break
	http.close()


static func _should_record(user_id: String) -> bool:
	if user_id == "" or user_id.begins_with("bot-") or user_id.begins_with("cpu"):
		return false
	return user_id.begins_with("guest-") or user_id.begins_with("u-")

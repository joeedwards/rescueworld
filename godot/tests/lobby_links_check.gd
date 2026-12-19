extends SceneTree
## Confirms each lobby header control has a pressed handler and the original href.
## Run: godot --headless --path godot --script res://tests/lobby_links_check.gd

const HEADER := {
	"Privacy": "privacy.html",
	"Cookies": "cookies.html",
	"Terms": "terms.html",
	"Contact": "contact.html",
	"PrivacySettings": "privacy-settings.html",
	"IOParty": "https://iogames.party/",
}


func _init() -> void:
	call_deferred("_check")


func _check() -> void:
	var exit_code := 1
	var problems: PackedStringArray = []
	var landing: Node = load("res://ui/landing.tscn").instantiate()
	root.add_child(landing)
	var policy := landing.get_node("%Policy")
	for link_name in HEADER.keys():
		var node := policy.get_node_or_null(link_name)
		if node == null:
			problems.append("missing " + link_name)
			continue
		if not node is BaseButton:
			problems.append(link_name + " is not a button")
			continue
		var href := str(node.get_meta("href", ""))
		var handlers := node.get_signal_connection_list("pressed").size()
		print("HEADER %s %s pressed=%d" % [link_name, href, handlers])
		if href != str(HEADER[link_name]):
			problems.append("%s href %s" % [link_name, href])
		if handlers < 1:
			problems.append(link_name + " has no pressed handler")
	var google := landing.get_node("%GoogleButton") as BaseButton
	var google_href := str(google.get_meta("href", ""))
	var google_handlers := google.get_signal_connection_list("pressed").size()
	print("GOOGLE %s pressed=%d enabled=%s" % [google_href, google_handlers, str(not google.disabled)])
	if google.disabled:
		problems.append("google button disabled")
	if google_href != "/auth/google":
		problems.append("google href " + google_href)
	if google_handlers < 1:
		problems.append("google has no pressed handler")
	var discord := landing.find_child("DiscordButton", true, false) as BaseButton
	if discord == null:
		problems.append("missing discord button")
	else:
		var discord_href := str(discord.get_meta("href", ""))
		var discord_handlers := discord.get_signal_connection_list("pressed").size()
		print("DISCORD %s pressed=%d enabled=%s" % [discord_href, discord_handlers, str(not discord.disabled)])
		if discord.disabled:
			problems.append("discord button disabled")
		if discord_href != "/auth/discord":
			problems.append("discord href " + discord_href)
		if discord_handlers < 1:
			problems.append("discord has no pressed handler")
		if discord.get_parent() != google.get_parent():
			problems.append("discord is not beside google")
	if problems.is_empty():
		print("LOBBY_LINKS_OK")
		exit_code = 0
	else:
		for problem in problems:
			push_error(problem)
		print("LOBBY_LINKS_FAIL")
	quit(exit_code)

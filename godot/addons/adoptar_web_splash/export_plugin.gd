@tool
extends EditorExportPlugin

var _export_path := ""

func _get_name() -> String:
	return "AdoptarWebSplash"

func _export_begin(features: PackedStringArray, is_debug: bool, path: String, flags: int) -> void:
	_export_path = path

func _export_end() -> void:
	if not _export_path.ends_with(".html"):
		return
	var src := ProjectSettings.globalize_path("res://assets/favicon.svg")
	var dst := _export_path.get_base_dir().path_join("favicon.svg")
	var err := DirAccess.copy_absolute(src, dst)
	if err != OK:
		push_error("Adoptar splash: failed to copy favicon.svg to %s (error %s)" % [dst, err])
	else:
		print("Adoptar splash: copied favicon.svg to %s" % dst)
	var project := ProjectSettings.globalize_path("res://").trim_suffix("/")
	var public_dir := project.get_base_dir().path_join("client/public")
	var dest_dir := _export_path.get_base_dir()
	for page in ["privacy.html", "cookies.html", "terms.html", "contact.html", "privacy-settings.html"]:
		var page_err := DirAccess.copy_absolute(public_dir.path_join(page), dest_dir.path_join(page))
		if page_err != OK:
			push_error("Adoptar splash: failed to copy %s (error %s)" % [page, page_err])
		else:
			print("Adoptar splash: copied %s" % page)
	# Same bytes as client/public. The page plays these with HTML audio.
	var assets := ProjectSettings.globalize_path("res://assets")
	for track in ["music.mp3", "boss.mp3"]:
		var track_err := DirAccess.copy_absolute(assets.path_join(track), dest_dir.path_join(track))
		if track_err != OK:
			push_error("Adoptar splash: failed to copy %s (error %s)" % [track, track_err])
		else:
			print("Adoptar splash: copied %s" % track)
	_silence_worklet_underrun()


func _silence_worklet_underrun() -> void:
	# The no-threads worklet skips the output quantum when the main thread is
	# late and leaves the buffer unwritten. Browsers play that as static.
	var worklet := _export_path.get_base_dir().path_join("index.audio.worklet.js")
	if not worklet.is_absolute_path():
		worklet = ProjectSettings.globalize_path("res://").path_join(worklet)
	var src := FileAccess.get_file_as_string(worklet)
	if src.is_empty():
		push_error("Adoptar audio: worklet missing at %s" % worklet)
		return
	var needle := "\t\t\t} else {\n\t\t\t\t// this.port.postMessage('Output buffer has not enough frames! Skipping output frame.'); // Uncomment this line to debug output buffer.\n\t\t\t}"
	var replacement := "\t\t\t} else {\n\t\t\t\tfor (let ch = 0; ch < output.length; ch++) {\n\t\t\t\t\toutput[ch].fill(0);\n\t\t\t\t}\n\t\t\t}"
	if src.find(needle) == -1:
		if src.find("output[ch].fill(0)") != -1:
			print("Adoptar audio: worklet underrun already silent")
			return
		push_error("Adoptar audio: worklet underrun pattern not found")
		return
	var file := FileAccess.open(worklet, FileAccess.WRITE)
	if file == null:
		push_error("Adoptar audio: cannot write worklet")
		return
	file.store_string(src.replace(needle, replacement))
	print("Adoptar audio: worklet underrun writes silence")

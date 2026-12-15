extends RefCounted
## Only game choices, numeric scores, and preferences live on disk.
## A save never contains a student name, hardware ID or key log.
const Voyage := preload("res://core/voyage.gd")
const Collection := preload("res://core/collection.gd")
const DEFAULTS := {
	"paint": 0,
	"medals": Collection.FIRST,
	"music": 6,
	"sound": 7,
	"mute": false,
	"motion": true,
	"slow": false,
	"fullscreen": false,
	"high": true,
	"manual_confirm": false,
	"best": 0
}
const CAP := 2_000_000
# Crew 1 retains the original path. A second class can never replace it by
# joining a free berth. File names are fixed here, never supplied by players.
const CREWS := ["crew", "crew2", "crew3", "crew4"]
const VOYAGES := ["solo", "crew", "crew2", "crew3", "crew4"]

var base: String
var fault := ""
var recovered := false
var unreadable := {}
var rejected := {}


static func title(slot: String) -> String:
	return "Solo" if slot == "solo" else "Crew %d" % (CREWS.find(slot) + 1)


func _init(folder: String = "user://voyages") -> void:
	base = ProjectSettings.globalize_path(folder)
	if DirAccess.make_dir_recursive_absolute(base) != OK:
		fault = "Cannot open the save folder."


func file(slot: String) -> String:
	assert(slot == "settings" or slot in VOYAGES)
	return base.path_join(slot + ".tws")


func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if not f or f.get_length() > CAP or f.get_length() < 12:
		return {}
	var checksum := f.get_line()
	var payload := f.get_buffer(f.get_length() - f.get_position()).get_string_from_utf8()
	f.close()
	if checksum != payload.sha256_text():
		return {}
	var data: Variant = JSON.parse_string(payload)
	return data if data is Dictionary else {}


func _write(slot: String, data: Dictionary) -> bool:
	fault = ""
	if not save_checked(slot, data):
		fault = "Could not save. Keep the game open and check the disk."
	return fault.is_empty()


func save_checked(slot: String, data: Dictionary) -> bool:
	var path := file(slot)
	var payload := JSON.stringify(data)
	# Keep an unreadable or newer-version slot intact unless the user chose
	# Start over. The first replacement preserves its bytes for inspection.
	if unreadable.has(slot):
		var original: String = unreadable[slot]
		var rescue := original + ".unreadable"
		var suffix := 0
		while FileAccess.file_exists(rescue):
			suffix += 1
			rescue = original + ".unreadable-" + str(suffix)
		if DirAccess.copy_absolute(original, rescue) != OK:
			return false
		unreadable.erase(slot)
	var tmp := path + ".part"
	if rejected.get(path, "") == tmp:
		tmp = path + ".new"
	var writer := FileAccess.open(tmp, FileAccess.WRITE)
	if not writer:
		return false
	writer.store_string(payload.sha256_text() + "\n" + payload)
	writer.flush()
	var ok := writer.get_error() == OK
	writer.close()
	if not ok or _read(tmp).is_empty():
		return false
	# Preserve the last good copy even when recovering from a damaged primary.
	if FileAccess.file_exists(path) and not rejected.has(path) and _read(path):
		if DirAccess.rename_absolute(path, path + ".bak") != OK:
			return false
	if DirAccess.rename_absolute(tmp, path) != OK:
		return false
	if rejected.get(path, "") == path + ".part":
		DirAccess.rename_absolute(path + ".part", path + ".bak")
	rejected.erase(path)
	return true


func save_game(slot: String, session: Voyage) -> bool:
	if slot not in VOYAGES or session.challenge or (session.first_crew == 1) != (slot == "solo"):
		return false
	return _write(slot, session.pack())


func game(slot: String):
	if slot not in VOYAGES:
		return null
	var path := file(slot)
	for candidate: String in [path, path + ".new", path + ".part", path + ".bak"]:
		var data := _read(candidate)
		if data.is_empty():
			continue
		var restored = Voyage.restore(data)
		if (
			restored != null
			and not restored.challenge
			and ((slot == "solo" and restored.first_crew == 1) or (slot in CREWS and restored.first_crew >= 2))
		):
			unreadable.erase(slot)
			if candidate != path:
				recovered = true
				rejected[path] = candidate
			return restored
	for candidate: String in [path, path + ".new", path + ".part", path + ".bak"]:
		if FileAccess.file_exists(candidate):
			unreadable[slot] = candidate
			fault = "The " + title(slot) + " save could not be read."
			break
	return null


func save_options(values: Dictionary) -> bool:
	return _write("settings", values)


func options() -> Dictionary:
	var settings := DEFAULTS.duplicate()
	var path := file("settings")
	var data := {}
	for candidate: String in [path, path + ".new", path + ".part", path + ".bak"]:
		data = _read(candidate)
		if not data.is_empty():
			if candidate != path:
				rejected[path] = candidate
			break
	for key: String in DEFAULTS:
		if key in data and typeof(DEFAULTS[key]) == TYPE_BOOL and data[key] is bool:
			settings[key] = data[key]
		elif key in data and DEFAULTS[key] is int and Voyage.whole(data[key]):
			var maximum: int = (
				{"best": 10000000, "medals": Collection.mask(), "paint": Collection.TITLES.size() - 1}.get(key, 10)
			)
			settings[key] = clampi(int(data[key]), 0, maximum)
	Collection.normalize(settings)
	return settings

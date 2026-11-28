class_name GameData
extends RefCounted
## Laedt die Spieldaten aus res://data/*.json (einmal, dann zwischengespeichert).
## JSON statt Godot-Ressourcen: laesst sich ohne Code bearbeiten und kann
## spaeter auch ein Server ohne Godot lesen (asynchroner Mehrspieler).

static var _cache := {}


static func load_json(name: String) -> Dictionary:
	if _cache.has(name):
		return _cache[name]
	var path := "res://data/%s.json" % name
	var data = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if not data is Dictionary:
		push_error("GameData: %s fehlt oder ist kein gültiges JSON" % path)
		data = {}
	_cache[name] = data
	return data


static func attributes() -> Dictionary:
	return load_json("attributes")


static func tribes() -> Dictionary:
	return load_json("tribes")


## Tierarten in fester Reihenfolge (Spalte in den Grafik-Atlanten).
static func species_order() -> Array:
	return tribes().get("order", [])


static func species(id: String) -> Dictionary:
	return tribes().get("species", {}).get(id, {})

class_name Icons
extends RefCounted
## Zuordnung Spiel-IDs -> Piktogramm (res://assets/icons/<name>.svg).
## Rein statisch, keine Abhaengigkeit von der UI. Die Dateinamen-Praefixe:
## res_ Rohstoff · bau_ Gebaeude · tool_/gear_ Werkzeug/Ausruestung · fz_ Fahrzeug
## feind_ Gegner · proj_ Projekt · akt_ Aktion · st_ Status · attr_ Attribut
## ui_ Menue · wetter_ · jahr_ · gel_ Gelaende · ort_ Orte/Objekte

const DIR := "res://assets/icons/"

static var _cache := {}


## Bild laden (gecacht). null, wenn es keine Datei gibt.
static func tex(name: String) -> Texture2D:
	if name == "":
		return null
	if _cache.has(name):
		return _cache[name]
	var path := DIR + name + ".svg"
	var t: Texture2D = load(path) if ResourceLoader.exists(path) else null
	_cache[name] = t
	return t


static func has(name: String) -> bool:
	return tex(name) != null


static func item(id: String) -> String:
	return "res_" + id


static func building(id: String) -> String:
	return "bau_" + id


## Werkzeug (axt, ...) oder Ausruestung (speer, fellruestung).
static func craft(id: String) -> String:
	if id in ["speer", "fellruestung"]:
		return "gear_" + id
	return "tool_" + id


static func vehicle(id: String) -> String:
	return "fz_" + id


static func enemy(id: String) -> String:
	return "feind_" + id.trim_prefix("schatten_")


static func project(id: String) -> String:
	return "proj_" + id


static func weather(id: String) -> String:
	return "wetter_" + id


static func terrain(id: String) -> String:
	return "gel_" + id


static func season(id: String) -> String:
	return "jahr_" + id


## Ort ("site_ruin") oder Feldobjekt ("tree_apple", "stone", ...).
static func place(id: String) -> String:
	return "ort_" + id.trim_prefix("site_")


const ATTRIBUTES := {
	"str": "attr_staerke", "end": "attr_ausdauer", "dex": "attr_geschick",
	"per": "attr_wahrnehmung", "int": "attr_intelligenz", "cha": "attr_charisma",
	"wil": "attr_willenskraft",
}


## Attribut-Kuerzel (str, end, dex, per, int, cha, wil) -> Bild.
static func attribute(id: String) -> String:
	return ATTRIBUTES.get(id.to_lower(), "")


## Spielaktion (ResourceConfig.ACT_*) bzw. Zugart -> Aktionsbild.
const ACTIONS := {
	"collect": "akt_sammeln",
	"fell": "akt_faellen",
	"mine": "akt_abbauen",
	"fish": "akt_fischen",
	"build": "tool_hammer",
	"craft": "akt_herstellen",
	"attack": "akt_angreifen",
	"trade": "akt_handeln",
	"rest": "akt_rasten",
	"store": "akt_einlagern",
	"take": "akt_holen",
	"gift": "akt_geschenk",
	"quest": "akt_auftrag",
	"end_turn": "akt_zugende",
}


static func action(id: String) -> String:
	return ACTIONS.get(id, "")

class_name Vehicles
extends RefCounted
## Fahrzeuge aus der Werkstatt (Feature "building"). Herstellen kostet Rohstoffe
## und eine Aktion, nur am eigenen Lager und nur mit gebauter Werkstatt.
## Jedes Fahrzeug gibt es je Spieler hoechstens einmal; es haelt fuer immer.
## Bollerwagen: mehr Tragen. Schlitten: Schnee und Eis kosten 1 Schritt weniger.
## Boot: Teiche, Seen und seichtes Meer sind das ganze Jahr befahrbar
## (tiefes Meer und Ozean bleiben gesperrt).
##
## Zug: TYPE_CRAFT mit Feld "vehicle" (Werkzeuge: Feld "tool").
## Spielstand: player["fahrzeug"] = Array der Fahrzeug-IDs (fehlt im alten Stand = leer).

const BOLLERWAGEN := "bollerwagen"
const SCHLITTEN := "schlitten"
const BOOT := "boot"
const ORDER := [BOLLERWAGEN, SCHLITTEN, BOOT]
## Schritte je Wasserfeld mit dem Boot (Schwimmen kostet Terrain.SWIM_COST).
const BOAT_COST := 2
## Gewaesser, die das Boot befahrbar macht.
const BOAT_KINDS := [Terrain.POND, Terrain.LAKE, Terrain.SHALLOW]
## Wetter, bei dem der Schlitten hilft (dazu zugefrorene Felder).
const SNOW_WEATHER := [Weather.SNOW, Weather.BLIZZARD]

## carry: zusaetzliche Tragegrenze je Rohstoff.
const DATA := {
	BOLLERWAGEN: {"name": "Bollerwagen", "beschreibung": "+3 Tragen für jeden Rohstoff.",
		"cost": {"holz": 4, "aeste": 2}, "carry": 3},
	SCHLITTEN: {"name": "Schlitten", "beschreibung": "Schnee und Eis kosten 1 Schritt weniger.",
		"cost": {"holz": 3, "stein": 1}, "carry": 0},
	BOOT: {"name": "Boot", "beschreibung": "Teiche, Seen und seichtes Meer befahrbar (2 Schritte).",
		"cost": {"holz": 5, "aeste": 3}, "carry": 0},
}


static func info(id: String) -> Dictionary:
	return DATA.get(id, {})


static func cost_text(id: String) -> String:
	return Villages.items_text(info(id).get("cost", {}))


static func owned(me: Dictionary) -> Array:
	return me.get("fahrzeug", [])


static func has(me: Dictionary, id: String) -> bool:
	return owned(me).has(id)


## Summe der Tragegrenzen-Boni aller Fahrzeuge.
static func carry_bonus(ids: Array) -> int:
	var total := 0
	for id in ids:
		total += int(info(str(id)).get("carry", 0))
	return total


## Boot: Gelaendekosten (vor dem Wetter) auf Wasser. base 0 = ohne Boot gesperrt.
static func boat_cost(me: Dictionary, base: int, kind: String, frozen: bool) -> int:
	if has(me, BOOT) and kind in BOAT_KINDS and not frozen:
		return BOAT_COST if base <= 0 else mini(base, BOAT_COST)
	return base


## Schlitten: Endkosten (mit Wetter) bei Schnee oder Eis 1 weniger, nie unter 1.
static func sled_cost(me: Dictionary, cost: int, weather: String, frozen: bool) -> int:
	if cost > 0 and has(me, SCHLITTEN) and (frozen or weather in SNOW_WEATHER):
		return maxi(1, cost - 1)
	return cost


## Herstellzug erzeugen (am eigenen Lager).
static func make_craft(state: GameState, id: String) -> Dictionary:
	return {"type": GameRules.TYPE_CRAFT, "player": state.current_player,
		"round": state.round_number, "vehicle": id}


## Prueft einen Herstellzug (Feature ist schon geprueft). "" = erlaubt.
static func validate(state: GameState, move: Dictionary, player: int) -> String:
	var id := str(move.get("vehicle", ""))
	if not DATA.has(id):
		return "Unbekanntes Fahrzeug"
	var me := state.players[player]
	if not Buildings.owned(me).has(Buildings.WERKSTATT):
		return "Dafür brauchst du eine Werkstatt"
	if me["pos"] != me["camp"]:
		return "Fahrzeuge baust du nur im eigenen Lager"
	if has(me, id):
		return "Du hast schon einen %s" % info(id)["name"] if id != BOOT else "Du hast schon ein Boot"
	if int(me.get("actions_left", 0)) < 1:
		return GameRules.NO_ACTIONS
	var cost: Dictionary = info(id)["cost"]
	for item in cost:
		if int(me["inv"].get(item, 0)) < int(cost[item]):
			return "Dir fehlt: %s" % Villages.items_text(cost)
	return ""


static func apply_craft(state: GameState, m: Dictionary) -> void:
	var me := state.players[int(m["player"])]
	var id := str(m["vehicle"])
	var cost: Dictionary = info(id)["cost"]
	for item in cost:
		me["inv"][item] = int(me["inv"][item]) - int(cost[item])
	me["actions_left"] = int(me["actions_left"]) - 1
	if not me.has("fahrzeug"):
		me["fahrzeug"] = []
	me["fahrzeug"].append(id)
	Specs.add_xp(me, "dex+int", 2)

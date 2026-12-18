class_name Buildings
extends RefCounted
## Gebaeude im eigenen Lager (Feature "building"). Jedes Gebaeude gibt es je
## Spieler hoechstens einmal. Bauen kostet Rohstoffe aus dem Inventar und eine
## Aktion, nur am eigenen Lager. Gebaeude wirken ab der naechsten Runde:
## Lagerhaus erhoeht die Tragegrenze, Sammelstation liefert jede Runde Ertrag.
##
## Handelsplatz: Handel mit Doerfern gibt doppelte Beziehungspunkte.
## Bibliothek: +50 % Erfahrung (aufgerundet, Specs.add_xp).
## Sternwarte: Sichtweite +1 und Wetter der naechsten Runde (forecast_weather).
##
## Spielstand: player["bau"] = Array der Gebaeude-IDs (fehlt im alten Stand = leer).

const LAGERHAUS := "lagerhaus"
const SAMMELSTATION := "sammelstation"
const WERKSTATT := "werkstatt"
const HANDELSPLATZ := "handelsplatz"
const BIBLIOTHEK := "bibliothek"
const STERNWARTE := "sternwarte"
const ORDER := [LAGERHAUS, SAMMELSTATION, WERKSTATT, HANDELSPLATZ, BIBLIOTHEK, STERNWARTE]
## Wirkung der neuen Gebaeude.
const TRADE_FACTOR := 2
const XP_FACTOR := 1.5
const SIGHT_BONUS := 1

## carry: zusaetzliche Tragegrenze je Rohstoff. produces: Ertrag je Runde.
const DATA := {
	LAGERHAUS: {"name": "Lagerhaus", "beschreibung": "+4 Tragen für jeden Rohstoff.",
		"cost": {"holz": 4, "stein": 2}, "carry": 4, "produces": {}},
	SAMMELSTATION: {"name": "Sammelstation", "beschreibung": "Jede Runde 1 Kräuter und 1 Obst ins Inventar.",
		"cost": {"holz": 3, "aeste": 2}, "carry": 0, "produces": {"kraeuter": 1, "obst": 1}},
	WERKSTATT: {"name": "Werkstatt", "beschreibung": "Hier stellst du Werkzeuge her.",
		"cost": {"holz": 5, "stein": 2}, "carry": 0, "produces": {}},
	HANDELSPLATZ: {"name": "Handelsplatz", "beschreibung": "Handel mit Dörfern bringt doppelte Beziehungspunkte.",
		"cost": {"holz": 6, "stein": 3, "fasern": 2}, "carry": 0, "produces": {}},
	BIBLIOTHEK: {"name": "Bibliothek", "beschreibung": "+50 % Erfahrung.",
		"cost": {"holz": 6, "stein": 4, "kraeuter": 2}, "carry": 0, "produces": {}},
	STERNWARTE: {"name": "Sternwarte", "beschreibung": "+1 Sichtweite, du siehst das Wetter der nächsten Runde.",
		"cost": {"holz": 5, "stein": 5, "erz": 1}, "carry": 0, "produces": {}},
}


static func info(id: String) -> Dictionary:
	return DATA.get(id, {})


static func cost_text(id: String) -> String:
	return Villages.items_text(info(id).get("cost", {}))


## Summe der Tragegrenzen-Boni aller gebauten Gebaeude.
static func carry_bonus(owned: Array) -> int:
	var total := 0
	for id in owned:
		total += int(info(str(id)).get("carry", 0))
	return total


## Bauzug erzeugen (Bauen am eigenen Lager).
static func make_build(state: GameState, id: String) -> Dictionary:
	return {"type": GameRules.TYPE_BUILD, "player": state.current_player,
		"round": state.round_number, "building": id}


## Prueft einen Bauzug (Feature ist schon geprueft). "" = erlaubt.
static func validate(state: GameState, move: Dictionary, player: int) -> String:
	var id := str(move.get("building", ""))
	if not DATA.has(id):
		return "Unbekanntes Gebäude"
	var me := state.players[player]
	if me["pos"] != me["camp"]:
		return "Gebaut wird nur im eigenen Lager"
	if owned(me).has(id):
		return "%s steht schon" % info(id)["name"]
	if int(me.get("actions_left", 0)) < 1:
		return GameRules.NO_ACTIONS
	var cost: Dictionary = info(id)["cost"]
	for item in cost:
		if int(me["inv"].get(item, 0)) < int(cost[item]):
			return "Dir fehlt: %s" % Villages.items_text(cost)
	return ""


static func owned(me: Dictionary) -> Array:
	return me.get("bau", [])


static func has(me: Dictionary, id: String) -> bool:
	return owned(me).has(id)


## Beziehungspunkte fuer einen Handel mit einem Dorf (Handelsplatz verdoppelt).
static func trade_points(me: Dictionary) -> int:
	return Diplomacy.TRADE_POINTS * (TRADE_FACTOR if has(me, HANDELSPLATZ) else 1)


## Erfahrung mit Bibliothek: +50 %, aufgerundet.
static func xp_amount(me: Dictionary, amount: int) -> int:
	return ceili(amount * XP_FACTOR) if has(me, BIBLIOTHEK) else amount


## Zusaetzliche Sichtweite (Sternwarte).
static func sight_bonus(me: Dictionary) -> int:
	return SIGHT_BONUS if has(me, STERNWARTE) else 0


## Wetter der naechsten Runde (Sternwarte), sonst "" (auch ohne Jahreszeiten).
## Fuer die Anzeige: Weather.NAMES[forecast_weather(...)].
static func forecast_weather(state: GameState, player: int) -> String:
	if player < 0 or player >= state.players.size() or not has(state.players[player], STERNWARTE):
		return ""
	return state.weather_in(state.round_number + 1)


static func apply_build(state: GameState, m: Dictionary) -> void:
	var i: int = m["player"]
	var me := state.players[i]
	var id := str(m["building"])
	var cost: Dictionary = info(id)["cost"]
	for item in cost:
		me["inv"][item] = int(me["inv"][item]) - int(cost[item])
	me["actions_left"] = int(me["actions_left"]) - 1
	if not me.has("bau"):
		me["bau"] = []
	me["bau"].append(id)
	Specs.add_xp(me, "str+end", 2)


## Gebaeude-Ertrag einer Runde: jeder Spieler bekommt, was seine Gebaeude
## liefern, aber nie ueber seine Tragegrenze.
static func produce(state: GameState) -> void:
	for i in state.players.size():
		var me := state.players[i]
		for id in owned(me):
			for item in info(str(id)).get("produces", {}):
				me["inv"][item] = mini(int(me["inv"][item]) + int(info(str(id))["produces"][item]),
					state.carry_limit(i))

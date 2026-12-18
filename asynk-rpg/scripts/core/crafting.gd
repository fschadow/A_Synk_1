class_name Crafting
extends RefCounted
## Werkzeuge aus der Werkstatt (Feature "building"). Herstellen kostet Rohstoffe
## und eine Aktion, nur am eigenen Lager und nur mit gebauter Werkstatt.
## Ein Werkzeug gibt bei seiner Aktion +1 Stueck des ergiebigsten Rohstoffs
## (nur wenn Platz ist) und verliert dabei 1 Nutzung; bei 0 ist es weg.
##
## Spielstand: player["werkzeug"] = {tool_id: uses_left} (fehlt im alten Stand = leer).

const AXT := "axt"
const SPITZHACKE := "spitzhacke"
const ANGEL := "angel"
const SICHEL := "sichel"
const ORDER := [AXT, SPITZHACKE, ANGEL, SICHEL]
const USES := 10

const DATA := {
	AXT: {"name": "Axt", "beschreibung": "+1 Holz beim Fällen.",
		"cost": {"holz": 3, "stein": 1}, "action": ResourceConfig.ACT_FELL},
	SPITZHACKE: {"name": "Spitzhacke", "beschreibung": "+1 beim Abbauen.",
		"cost": {"holz": 2, "stein": 3}, "action": ResourceConfig.ACT_MINE},
	ANGEL: {"name": "Angel", "beschreibung": "+1 beim Fischen.",
		"cost": {"holz": 2, "aeste": 2}, "action": ResourceConfig.ACT_FISH},
	SICHEL: {"name": "Sichel", "beschreibung": "+1 beim Sammeln.",
		"cost": {"holz": 1, "stein": 2}, "action": ResourceConfig.ACT_COLLECT},
}


static func info(id: String) -> Dictionary:
	return DATA.get(id, {})


static func cost_text(id: String) -> String:
	return Villages.items_text(info(id).get("cost", {}))


static func owned(me: Dictionary) -> Dictionary:
	return me.get("werkzeug", {})


## Werkzeug fuer eine Abbau-Aktion ("" = keins vorhanden).
static func tool_for(me: Dictionary, action: String) -> String:
	for id in ORDER:
		if info(id)["action"] == action and int(owned(me).get(id, 0)) > 0:
			return id
	return ""


## Herstellzug erzeugen (am eigenen Lager).
static func make_craft(state: GameState, id: String) -> Dictionary:
	return {"type": GameRules.TYPE_CRAFT, "player": state.current_player,
		"round": state.round_number, "tool": id}


## Prueft einen Herstellzug (Feature ist schon geprueft). "" = erlaubt.
static func validate(state: GameState, move: Dictionary, player: int) -> String:
	var id := str(move.get("tool", ""))
	if not DATA.has(id):
		return "Unbekanntes Werkzeug"
	var me := state.players[player]
	if not Buildings.owned(me).has(Buildings.WERKSTATT):
		return "Dafür brauchst du eine Werkstatt"
	if me["pos"] != me["camp"]:
		return "Werkzeuge stellst du nur im eigenen Lager her"
	if int(owned(me).get(id, 0)) > 0:
		return "Du hast schon eine %s" % info(id)["name"]
	if int(me.get("actions_left", 0)) < 1:
		return GameRules.NO_ACTIONS
	var cost: Dictionary = info(id)["cost"]
	for item in cost:
		if int(me["inv"].get(item, 0)) < int(cost[item]):
			return "Dir fehlt: %s" % Villages.items_text(cost)
	return ""


static func apply_craft(state: GameState, m: Dictionary) -> void:
	var me := state.players[int(m["player"])]
	var id := str(m["tool"])
	var cost: Dictionary = info(id)["cost"]
	for item in cost:
		me["inv"][item] = int(me["inv"][item]) - int(cost[item])
	me["actions_left"] = int(me["actions_left"]) - 1
	if not me.has("werkzeug"):
		me["werkzeug"] = {}
	me["werkzeug"][id] = USES
	Specs.add_xp(me, "dex+int", 2)


## Werkzeug-Bonus nach dem (schon gewuerfelten) Ertrag y einer Abbau-Aktion:
## +1 des ergiebigsten Rohstoffs mit Platz (Gleichstand: Reihenfolge in y).
## Verbraucht 1 Nutzung, auch wenn nichts mehr ins Inventar passt.
## Gibt die Sorte des Bonus zurueck ("" = kein Bonus). Kein Zufall.
static func use_tool(state: GameState, player: int, action: String, y: Dictionary) -> String:
	var me := state.players[player]
	var id := tool_for(me, action)
	if id == "":
		return ""
	var best := ""
	var limit := state.carry_limit(player)
	for item in y:
		if int(y[item]) > 0 and int(me["inv"].get(item, 0)) < limit \
				and (best == "" or int(y[item]) > int(y[best])):
			best = item
	if best != "":
		me["inv"][best] = int(me["inv"][best]) + 1
	var left := int(me["werkzeug"][id]) - 1
	if left <= 0:
		me["werkzeug"].erase(id)
	else:
		me["werkzeug"][id] = left
	return best

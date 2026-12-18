class_name Equipment
extends RefCounted
## Ausruestung fuer den Kampf (Features "combat" UND "building", Zug TYPE_CRAFT mit
## Feld "gear"). Herstellen kostet Rohstoffe und eine Aktion, nur im eigenen Lager.
##   Speer:        Werkstatt noetig, 10 Nutzungen, +2 Angriff. Ersetzt den Waffen-Bonus
##                 von Axt/Spitzhacke (+1); es zaehlt nur die staerkste Waffe, nur sie
##                 verliert 1 Nutzung.
##   Fellruestung: dauerhaft, Gegenschlag macht 1 Schaden weniger (mindestens 0).
##
## Spielstand: player["ausruestung"] = {gear_id: Nutzungen} (fehlt im alten Stand = leer).
## Dauerhafte Stuecke stehen mit 1 drin und werden nie verbraucht.

const SPEER := "speer"
const FELLRUESTUNG := "fellruestung"
const ORDER := [SPEER, FELLRUESTUNG]
const SPEER_USES := 10

## attack: Angriffsbonus (Waffe), armor: weniger Schaden beim Gegenschlag,
## uses: Nutzungen (0 = dauerhaft), werkstatt: braucht eine Werkstatt.
const DATA := {
	SPEER: {"name": "Speer", "beschreibung": "+2 Angriff im Kampf (10 Kämpfe).",
		"cost": {"holz": 2, "stein": 2}, "attack": 2, "armor": 0, "uses": SPEER_USES, "werkstatt": true},
	FELLRUESTUNG: {"name": "Fellrüstung", "beschreibung": "Gegenschläge treffen dich 1 schwächer (dauerhaft).",
		"cost": {"fasern": 4, "holz": 1}, "attack": 0, "armor": 1, "uses": 0, "werkstatt": false},
}


static func info(id: String) -> Dictionary:
	return DATA.get(id, {})


static func cost_text(id: String) -> String:
	return Villages.items_text(info(id).get("cost", {}))


static func owned(me: Dictionary) -> Dictionary:
	return me.get("ausruestung", {})


static func has(me: Dictionary, id: String) -> bool:
	return int(owned(me).get(id, 0)) > 0


## Herstellzug erzeugen (am eigenen Lager).
static func make_craft(state: GameState, id: String) -> Dictionary:
	return {"type": GameRules.TYPE_CRAFT, "player": state.current_player,
		"round": state.round_number, "gear": id}


## Prueft einen Herstellzug (Feature "building" ist schon geprueft). "" = erlaubt.
static func validate(state: GameState, move: Dictionary, player: int) -> String:
	if not GameRules.has_feature(state, "combat"):
		return "Kampf ist in diesem Spielmodus aus"
	var id := str(move.get("gear", ""))
	if not DATA.has(id):
		return "Unbekannte Ausrüstung"
	var me := state.players[player]
	if info(id)["werkstatt"] and not Buildings.has(me, Buildings.WERKSTATT):
		return "Dafür brauchst du eine Werkstatt"
	if me["pos"] != me["camp"]:
		return "Ausrüstung stellst du nur im eigenen Lager her"
	if has(me, id):
		return "Du hast schon: %s" % info(id)["name"]
	if int(me.get("actions_left", 0)) < 1:
		return GameRules.NO_ACTIONS
	var cost: Dictionary = info(id)["cost"]
	for item in cost:
		if int(me["inv"].get(item, 0)) < int(cost[item]):
			return "Dir fehlt: %s" % Villages.items_text(cost)
	return ""


static func apply_craft(state: GameState, m: Dictionary) -> void:
	var me := state.players[int(m["player"])]
	var id := str(m["gear"])
	var cost: Dictionary = info(id)["cost"]
	for item in cost:
		me["inv"][item] = int(me["inv"][item]) - int(cost[item])
	me["actions_left"] = int(me["actions_left"]) - 1
	if not me.has("ausruestung"):
		me["ausruestung"] = {}
	var uses := int(info(id)["uses"])
	me["ausruestung"][id] = uses if uses > 0 else 1
	Specs.add_xp(me, "dex+int", 2)


## Staerkste Waffe fuer einen Angriff: {"id", "bonus", "slot"} (slot "werkzeug" oder
## "ausruestung"), {} = keine. Gleichstand: Ausruestung vor Werkzeug.
static func best_weapon(me: Dictionary) -> Dictionary:
	var best := {}
	for id in ORDER:
		if has(me, id) and int(info(id)["attack"]) > 0:
			if best.is_empty() or int(info(id)["attack"]) > int(best["bonus"]):
				best = {"id": id, "bonus": int(info(id)["attack"]), "slot": "ausruestung"}
	var tool := Combat.weapon_of(me)
	if tool != "" and (best.is_empty() or Combat.WEAPON_BONUS > int(best["bonus"])):
		best = {"id": tool, "bonus": Combat.WEAPON_BONUS, "slot": "werkzeug"}
	return best


## Eine Nutzung der Waffe verbrauchen (bei 0 ist sie weg; dauerhafte bleiben).
static func use_weapon(me: Dictionary, weapon: Dictionary) -> void:
	if weapon.is_empty():
		return
	var slot := str(weapon["slot"])
	var id := str(weapon["id"])
	if slot == "ausruestung" and int(info(id).get("uses", 0)) <= 0:
		return
	var left := int(me[slot][id]) - 1
	if left <= 0:
		me[slot].erase(id)
	else:
		me[slot][id] = left


## Schutz gegen den Gegenschlag (Summe der Ruestungen).
static func armor(me: Dictionary) -> int:
	var total := 0
	for id in ORDER:
		if has(me, id):
			total += int(info(id)["armor"])
	return total

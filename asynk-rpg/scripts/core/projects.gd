class_name Projects
extends RefCounted
## Dorf-Bauprojekte (Feature "building"). Spieler geben am Dorf Rohstoffe aus dem
## Inventar in ein Projekt; jedes Dorf hat hoechstens ein aktives Projekt.
## Sind alle Kosten gedeckt, ist das Projekt fertig, das Dorf wieder frei,
## und die Beteiligten bekommen Ruf (siehe distribute_ruf).
##
## Zug: TYPE_PROJECT {"type","player","round","village","item","amount"}; der erste
## Beitrag traegt zusaetzlich "project" (Projekt-ID) und startet das Projekt.
## Spielstand: state.projekte = {Dorf-ID: {"project": id, "contrib": {Spieler-ID: {item: n}}}},
## player["ruf_bonus"] = Ruf aus Projekten (fehlt = 0).
## Fertige Bruecke: Dorffeld kommt in state.bruecken (Wirkung: GameRules.cost_func).

const BRUECKE := "bruecke"
const STEINWEG := "steinweg"
## Ruf je beteiligtem Spieler im Topf eines Projekts.
const RUF_PER_PLAYER := 2

## species: Tierart des Dorfs, das dieses Projekt anbietet.
const DATA := {
	BRUECKE: {"name": "Brücke", "species": "biber", "cost": {"holz": 6, "stein": 4}},
	STEINWEG: {"name": "Steinweg", "species": "dachs", "cost": {"stein": 8}},
}


static func info(id: String) -> Dictionary:
	return DATA.get(id, {})


## Projekte, die ein Dorf dieser Art anbietet (sortiert, deterministisch).
static func for_kind(kind: String) -> Array:
	var out := []
	var keys := DATA.keys()
	keys.sort()
	for id in keys:
		if DATA[id]["species"] == Villages.species_of(kind):
			out.append(id)
	return out


## Aktives Projekt eines Dorfs ({} = keins).
static func active(state: GameState, village_id: String) -> Dictionary:
	return state.projekte.get(village_id, {})


## Was dem Projekt noch fehlt ({item: n}, nur Eintraege > 0).
static func remaining(entry: Dictionary) -> Dictionary:
	var rest := {}
	var cost: Dictionary = info(str(entry.get("project", ""))).get("cost", {})
	for item in cost:
		var given := 0
		for pid in entry.get("contrib", {}):
			given += int(entry["contrib"][pid].get(item, 0))
		if int(cost[item]) - given > 0:
			rest[item] = int(cost[item]) - given
	return rest


## Beitragszug erzeugen; project != "" startet ein neues Projekt.
static func make_contribute(state: GameState, village_id: String, item: String, amount: int, project := "") -> Dictionary:
	var m := {"type": GameRules.TYPE_PROJECT, "player": state.current_player, "round": state.round_number,
		"village": village_id, "item": item, "amount": amount}
	if project != "":
		m["project"] = project
	return m


## Prueft einen Beitrag (Feature ist schon geprueft). "" = erlaubt.
static func validate(state: GameState, map: HexMap, move: Dictionary, objects: WorldObjects, player: int) -> String:
	var village := str(move.get("village", ""))
	var kind := objects.kind(village) if objects else ""
	if kind == "":
		kind = str(state.villages.get(village, ""))
	if not Villages.is_village(kind):
		return "Hier ist kein Dorf"
	var me := state.players[player]
	if not GameRules.work_cells(state, map, village).has(me["pos"]):
		return "Geh näher ans Dorf heran"
	var entry := active(state, village)
	var project := str(move.get("project", ""))
	if entry.is_empty():
		if project == "":
			return "In diesem Dorf läuft kein Projekt"
		if not DATA.has(project):
			return "Unbekanntes Projekt"
		if not for_kind(kind).has(project):
			return "Dieses Projekt gibt es in diesem Dorf nicht"
		entry = {"project": project, "contrib": {}}
	elif project != "" and project != str(entry["project"]):
		return "In diesem Dorf läuft schon ein Projekt (%s)" % info(str(entry["project"]))["name"]
	var item := str(move.get("item", ""))
	var amount := int(move.get("amount", 0))
	var rest := remaining(entry)
	if not rest.has(item):
		return "Das Projekt braucht kein %s" % ResourceConfig.ITEM_NAMES.get(item, item)
	if amount < 1 or int(me["inv"].get(item, 0)) < amount:
		return "Davon hast du nicht genug"
	if amount > int(rest[item]):
		return "Das Projekt braucht nur noch %s" % Villages.items_text({item: rest[item]})
	return ""


static func apply_contribute(state: GameState, m: Dictionary) -> void:
	var i := int(m["player"])
	var me := state.players[i]
	var village := str(m["village"])
	var item := str(m["item"])
	var amount := int(m["amount"])
	if not state.projekte.has(village):
		state.projekte[village] = {"project": str(m["project"]), "contrib": {}}
	var entry: Dictionary = state.projekte[village]
	me["inv"][item] = int(me["inv"][item]) - amount
	var pid := str(me["id"])
	if not entry["contrib"].has(pid):
		entry["contrib"][pid] = {}
	entry["contrib"][pid][item] = int(entry["contrib"][pid].get(item, 0)) + amount
	if remaining(entry).is_empty():
		var ruf := distribute_ruf(state, entry["contrib"])
		for idx in ruf:
			var p := state.players[idx]
			p["ruf_bonus"] = int(p.get("ruf_bonus", 0)) + int(ruf[idx])
		if str(entry["project"]) == BRUECKE:
			var cell := WorldObjects.id_cell(village)
			if not state.bruecken.has(cell):
				state.bruecken.append(cell)
		state.projekte.erase(village)


## Ruf eines fertigen Projekts: {Spieler-Index: Ruf}. Topf = 2 je Beteiligtem
## (mindestens 1 Einheit beigetragen). Jeder bekommt 1, der Rest des Topfs nach
## Beitragsanteil (abgerundet); was dann noch bleibt, geht an den groessten
## Beitrag (Gleichstand: kleinerer Spieler-Index).
static func distribute_ruf(state: GameState, contrib: Dictionary) -> Dictionary:
	var units := {}
	for idx in state.players.size():
		var pid := str(state.players[idx]["id"])
		var n := 0
		for item in contrib.get(pid, {}):
			n += int(contrib[pid][item])
		if n > 0:
			units[idx] = n
	var out := {}
	if units.is_empty():
		return out
	var total := 0
	for idx in units:
		total += int(units[idx])
	var share := (RUF_PER_PLAYER - 1) * units.size()
	var given := 0
	var best := -1
	var order := units.keys()
	order.sort()
	for idx in order:
		out[idx] = 1 + floori(float(share * int(units[idx])) / total)
		given += int(out[idx])
		if best < 0 or int(units[idx]) > int(units[best]):
			best = idx
	out[best] = int(out[best]) + RUF_PER_PLAYER * units.size() - given
	return out

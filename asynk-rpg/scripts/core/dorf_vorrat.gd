class_name DorfVorrat
extends RefCounted
## Koop-Winter: Spieler lagern Rohstoffe in den Wintervorrat eines Dorfs ein.
## Nur im Siegtyp "coop" (GameModes.KOOP_WINTER). Zug TYPE_VORRAT
## {"type","player","round","village","item","amount"}, nur vom Arbeitsfeld am Dorf
## (wie Geschenke), kostet keine Aktion. Eingelagert wird nur, was dem Dorf noch fehlt.
##
## Winterbedarf eines Dorfs (winter_need) kommt aus den Beduerfnissen der Tierart
## (tribes.json "needs", siehe Diplomacy): das Winter-Beduerfnis (Jahreszeit 3), sonst
## das der fruehesten Jahreszeit mit Beduerfnis, sonst FALLBACK; jeweils x WINTER_FACTOR.
## Gedeckt ist ein Dorf, wenn von jeder Sorte mindestens so viel eingelagert ist.
##
## Spielstand: state.dorf_vorrat = {Dorf-ID: {item: n}} (fehlt = leer).

const WINTER_FACTOR := 3
const FALLBACK := {"holz": 2}


## Winterbedarf eines Dorfs dieser Art: {item: n}.
static func winter_need(kind: String) -> Dictionary:
	var needs: Dictionary = Diplomacy.species_data(kind).get("needs", {})
	var raw = needs.get(str(Terrain.WINTER))
	if raw == null:
		var keys := needs.keys()
		keys.sort()
		raw = needs[keys[0]] if not keys.is_empty() else FALLBACK
	var out := {}
	for item in raw:
		out[str(item)] = int(raw[item]) * WINTER_FACTOR
	return out


static func stored(state: GameState, village_id: String) -> Dictionary:
	return state.dorf_vorrat.get(village_id, {})


## Was dem Dorf noch fehlt ({item: n}, nur Eintraege > 0).
static func missing(state: GameState, village_id: String) -> Dictionary:
	var kind := str(state.villages.get(village_id, ""))
	var have := stored(state, village_id)
	var out := {}
	var want := winter_need(kind)
	for item in want:
		var rest := int(want[item]) - int(have.get(item, 0))
		if rest > 0:
			out[item] = rest
	return out


static func covered(state: GameState, village_id: String) -> bool:
	return state.villages.has(village_id) and missing(state, village_id).is_empty()


## Zahl der Doerfer mit gedecktem Winterbedarf.
static func covered_count(state: GameState) -> int:
	var n := 0
	for id in state.villages:
		if covered(state, id):
			n += 1
	return n


## Wie viele Doerfer gedeckt sein muessen: win.vorrat, hoechstens alle Doerfer.
## 0 = keine Vorrats-Bedingung (alte Koop-Spielstaende ohne "vorrat").
static func required(state: GameState) -> int:
	var want := int(state.settings.get("win", {}).get("vorrat", 0))
	return mini(want, state.villages.size())


static func is_on(state: GameState) -> bool:
	return str(state.settings.get("win", {}).get("type", "")) == "coop"


static func make_store(state: GameState, village_id: String, item: String, amount: int) -> Dictionary:
	return {"type": GameRules.TYPE_VORRAT, "player": state.current_player, "round": state.round_number,
		"village": village_id, "item": item, "amount": amount}


## Prueft einen Einlager-Zug. "" = erlaubt.
static func validate(state: GameState, map: HexMap, move: Dictionary, player: int) -> String:
	if not is_on(state):
		return "Dorf-Vorräte gibt es nur im Koop-Modus"
	var village := str(move.get("village", ""))
	if not state.villages.has(village):
		return "Hier ist kein Dorf"
	var me := state.players[player]
	if map != null and not GameRules.work_cells(state, map, village).has(me["pos"]):
		return "Geh näher ans Dorf heran"
	var item := str(move.get("item", ""))
	var amount := int(move.get("amount", 0))
	var rest := missing(state, village)
	if not rest.has(item):
		return "Das Dorf braucht für den Winter kein %s" % ResourceConfig.ITEM_NAMES.get(item, item)
	if amount < 1 or int(me["inv"].get(item, 0)) < amount:
		return "Davon hast du nicht genug"
	if amount > int(rest[item]):
		return "Das Dorf braucht nur noch %s" % Villages.items_text({item: rest[item]})
	return ""


static func apply_store(state: GameState, m: Dictionary) -> void:
	var me := state.players[int(m["player"])]
	var village := str(m["village"])
	var item := str(m["item"])
	var amount := int(m["amount"])
	me["inv"][item] = int(me["inv"][item]) - amount
	if not state.dorf_vorrat.has(village):
		state.dorf_vorrat[village] = {}
	state.dorf_vorrat[village][item] = int(state.dorf_vorrat[village].get(item, 0)) + amount
	Specs.add_xp(me, "cha+wil", 1)

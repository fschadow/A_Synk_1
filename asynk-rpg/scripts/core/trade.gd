class_name Trade
extends RefCounted
## Handel zwischen Spielern: Ein Spieler macht in seinem Zug ein Angebot, der
## andere nimmt es in seinem Zug an oder lehnt ab. Angebote koennen Rohstoffe
## und Teile der erkundeten Karte enthalten, in beide Richtungen. Reine Logik.
##
## Angebot (GameState.offers):
##   {"id", "from", "to", "round", "give": {item: n}, "want": {item: n},
##    "give_map": MAP_*, "want_map": MAP_*}
## Geprueft wird beim Annehmen (beide muessen die Sachen dann noch haben und
## tragen koennen); Kartenteile werden zum Zeitpunkt des Annehmens kopiert.

const MAP_NONE := ""
const MAP_NEAR := "near"  # erkundete Felder im Umkreis um die eigene Figur
const MAP_ALL := "all"    # alles, was der Spieler erkundet hat
const MAP_OPTIONS := [MAP_NONE, MAP_NEAR, MAP_ALL]
const MAP_NAMES := {MAP_NONE: "keine Karte", MAP_NEAR: "Karte der Umgebung", MAP_ALL: "ganze erkundete Karte"}
const NEAR_RADIUS := 8
## So viele offene Angebote darf ein Spieler gleichzeitig haben.
const MAX_OPEN := 5


static func find(state: GameState, offer_id: String) -> Dictionary:
	for o in state.offers:
		if o["id"] == offer_id:
			return o
	return {}


static func open_from(state: GameState, player: int) -> Array:
	return state.offers.filter(func(o): return int(o["from"]) == player)


static func open_to(state: GameState, player: int) -> Array:
	return state.offers.filter(func(o): return int(o["to"]) == player)


## Felder ("x,y"), die der Geber bei dieser Karten-Option weitergibt.
static func map_cells(state: GameState, giver: int, spec: String) -> Array:
	var seen: Dictionary = state.explored.get(state.players[giver]["id"], {})
	match spec:
		MAP_ALL:
			return seen.keys()
		MAP_NEAR:
			var out := []
			for c in HexCoord.area(state.players[giver]["pos"], NEAR_RADIUS):
				var key := "%d,%d" % [c.x, c.y]
				if seen.has(key):
					out.append(key)
			return out
	return []


## Wie viele Felder davon kennt der Empfaenger noch nicht?
static func new_cells(state: GameState, giver: int, receiver: int, spec: String) -> int:
	var known: Dictionary = state.explored.get(state.players[receiver]["id"], {})
	var n := 0
	for key in map_cells(state, giver, spec):
		if not known.has(key):
			n += 1
	return n


static func _clean_items(raw) -> Dictionary:
	var out := {}
	if raw is Dictionary:
		for item in raw:
			var n := int(raw[item])
			if n > 0 and ResourceConfig.ITEMS.has(item):
				out[item] = n
	return out


## Zug "Angebot machen" fuer den aktuellen Spieler.
static func make_offer(state: GameState, to: int, give: Dictionary, want: Dictionary,
		give_map := MAP_NONE, want_map := MAP_NONE) -> Dictionary:
	return {"type": GameRules.TYPE_OFFER, "player": state.current_player, "round": state.round_number,
		"to": to, "give": _clean_items(give), "want": _clean_items(want), "give_map": give_map, "want_map": want_map}


static func validate_offer(state: GameState, move: Dictionary) -> String:
	var p := int(move["player"])
	var to := int(move.get("to", -1))
	if to < 0 or to >= state.players.size() or to == p:
		return "Wähle einen anderen Spieler"
	var give := _clean_items(move.get("give", {}))
	var want := _clean_items(move.get("want", {}))
	var gm := str(move.get("give_map", ""))
	var wm := str(move.get("want_map", ""))
	if not MAP_OPTIONS.has(gm) or not MAP_OPTIONS.has(wm):
		return "Unbekannte Karten-Option"
	if give.is_empty() and want.is_empty() and gm == MAP_NONE and wm == MAP_NONE:
		return "Das Angebot ist leer"
	for item in give:
		if state.players[p]["inv"][item] < give[item]:
			return "Du hast nicht genug %s" % ResourceConfig.ITEM_NAMES[item]
	if open_from(state, p).size() >= MAX_OPEN:
		return "Du hast schon %d offene Angebote" % MAX_OPEN
	return ""


static func validate_accept(state: GameState, move: Dictionary) -> String:
	var o := find(state, str(move.get("offer", "")))
	if o.is_empty():
		return "Dieses Angebot gibt es nicht mehr"
	var me := int(move["player"])
	if int(o["to"]) != me:
		return "Das Angebot ist nicht an dich"
	var giver := int(o["from"])
	for item in o["give"]:
		if state.players[giver]["inv"][item] < int(o["give"][item]):
			return "%s hat nicht mehr genug %s" % [state.players[giver]["name"], ResourceConfig.ITEM_NAMES[item]]
		if state.players[me]["inv"][item] + int(o["give"][item]) > state.carry_limit(me):
			return "Du kannst nicht so viel %s tragen" % ResourceConfig.ITEM_NAMES[item]
	for item in o["want"]:
		if state.players[me]["inv"][item] < int(o["want"][item]):
			return "Dir fehlt: %s" % Villages.items_text(o["want"])
		if state.players[giver]["inv"][item] + int(o["want"][item]) > state.carry_limit(giver):
			return "%s kann nicht so viel %s tragen" % [state.players[giver]["name"], ResourceConfig.ITEM_NAMES[item]]
	return ""


static func validate_withdraw(state: GameState, move: Dictionary) -> String:
	var o := find(state, str(move.get("offer", "")))
	if o.is_empty():
		return "Dieses Angebot gibt es nicht mehr"
	var me := int(move["player"])
	if int(o["from"]) != me and int(o["to"]) != me:
		return "Das ist nicht dein Angebot"
	return ""


static func apply_offer(state: GameState, m: Dictionary) -> void:
	state.offer_seq += 1
	state.offers.append({"id": "o%d" % state.offer_seq, "from": m["player"], "to": int(m["to"]),
		"round": m["round"], "give": _clean_items(m.get("give", {})), "want": _clean_items(m.get("want", {})),
		"give_map": str(m.get("give_map", "")), "want_map": str(m.get("want_map", ""))})


static func apply_accept(state: GameState, m: Dictionary) -> void:
	var o := find(state, m["offer"])
	var giver := int(o["from"])
	var me := int(m["player"])
	for item in o["give"]:
		state.players[giver]["inv"][item] -= int(o["give"][item])
		state.players[me]["inv"][item] += int(o["give"][item])
	for item in o["want"]:
		state.players[me]["inv"][item] -= int(o["want"][item])
		state.players[giver]["inv"][item] += int(o["want"][item])
	_copy_map(state, giver, me, o["give_map"])
	_copy_map(state, me, giver, o["want_map"])
	state.offers.erase(o)


static func apply_withdraw(state: GameState, m: Dictionary) -> void:
	state.offers.erase(find(state, m["offer"]))


static func _copy_map(state: GameState, giver: int, receiver: int, spec: String) -> void:
	if spec == MAP_NONE:
		return
	var rid: String = state.players[receiver]["id"]
	if not state.explored.has(rid):
		state.explored[rid] = {}
	for key in map_cells(state, giver, spec):
		state.explored[rid][key] = 1


## Kurzer Text fuer die Anzeige ("3 Holz + Karte der Umgebung").
static func side_text(items: Dictionary, map_spec: String) -> String:
	var parts := []
	if not items.is_empty():
		parts.append(Villages.items_text(items))
	if map_spec != MAP_NONE:
		parts.append(MAP_NAMES[map_spec])
	return " + ".join(parts) if not parts.is_empty() else "nichts"

class_name SimpleAI
extends RefCounted
## Einfache KI, die einen Spieler vertritt (KI-Mitspieler oder wenn im
## LAN-Spiel jemand die Verbindung verliert): Sie sucht den naechsten Rohstoff,
## laeuft hin und sammelt, baut ab oder fischt. Baeume faellt sie nie.
## Reine Logik, ohne Szene.

## Reihenfolge, in der die Aktionen an einem Feld probiert werden.
const ACTIONS := [ResourceConfig.ACT_COLLECT, ResourceConfig.ACT_MINE, ResourceConfig.ACT_FISH]


## Welche Sorte die KI an einem Baum sammelt: was ein offener Auftrag will,
## sonst wovon sie am wenigsten hat. "" = an diesem Feld nichts zu sammeln.
static func wanted_item(state: GameState, objects: WorldObjects, cell: Vector2i) -> String:
	var items: Array = []
	for id in objects.ids_at(cell):
		items = GameRules.collect_items(state, objects.kind(id))
		if not items.is_empty():
			break
	if items.is_empty():
		return ""
	var me := state.current()
	var limit := Attributes.carry_limit(me)
	var want := {}
	for id in objects.ids():
		var kind := objects.kind(id)
		if Villages.is_village(kind):
			var q := Villages.current_quest(state, kind, state.current_player)
			for it in q.get("want", {}):
				want[it] = true
	var best := ""
	for it in items:
		if me["inv"][it] >= limit:
			continue
		if want.has(it) and (best == "" or not want.has(best) or me["inv"][it] < me["inv"][best]):
			best = it
		elif best == "" or (not want.has(best) and me["inv"][it] < me["inv"][best]):
			best = it
	return best if best != "" else items[0]


## Die naechsten Zuege fuer den Spieler, der dran ist (Hinlaufen + Abbauen),
## oder [] wenn nichts Sinnvolles mehr geht. Dann soll der Zug enden.
static func next_moves(state: GameState, map: HexMap, objects: WorldObjects) -> Array:
	var me := state.current()
	var steps: int = me["steps_left"]
	if steps < ResourceConfig.ACTION_STEP_COST:
		return []
	# Gesetztes Ziel zuerst (vom Spieler vorgegeben).
	if me.get("goal") != null:
		var route := GameRules.make_route_moves(state, map, me["goal"])
		if route.has("moves"):
			return route["moves"]
	# Felder in Reichweite, naechste zuerst. Zum Abbauen braucht es noch einen Schritt.
	var cells := map.reachable(me["pos"], state.occupied_cells(state.current_player),
		steps - ResourceConfig.ACTION_STEP_COST, GameRules.cost_func(state, map))
	var tried := {}
	for cell in cells:
		# Objekte auf dem Feld und Gewaesser daneben (Fischen vom Ufer aus).
		var targets: Array[Vector2i] = [cell]
		for n in map.neighbors(cell):
			if map.kind_at(n) != Terrain.GRASS:
				targets.append(n)
		for t in targets:
			if tried.has(t) or objects.ids_at(t).is_empty():
				continue
			tried[t] = true
			for action in ACTIONS:
				var item := ""
				if action == ResourceConfig.ACT_COLLECT:
					item = wanted_item(state, objects, t)
				var plan := GameRules.make_action_at(state, map, objects, t, action, item)
				if not plan.has("error"):
					return plan["moves"]
	return []

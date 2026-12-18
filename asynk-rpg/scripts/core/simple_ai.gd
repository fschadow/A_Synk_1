class_name SimpleAI
extends RefCounted
## Einfache KI, die einen Spieler vertritt (KI-Mitspieler oder wenn im
## LAN-Spiel jemand die Verbindung verliert). Reine Logik, ohne Szene,
## deterministisch (feste Reihenfolgen, kein eigener Zufall). Jeder Zug wird vor
## der Rueckgabe gegen die Regeln geprueft (GameRules.validate bzw. die make_*-Helfer).
##
## Vorrang je Aufruf (der erste Treffer liefert die Zuege):
##  1. Handelsangebote beantworten.
##  2. Kampf (Feature combat): erkundeten Gegner auf dem Nachbarfeld angreifen,
##     wenn LP > 2 x Gegnerangriff.
##  3. Am Dorf, wo sie steht: Auftrag abgeben, Wintervorrat (Koop) und
##     Dorfprojekt (Feature building) beliefern.
##  4. Im eigenen Lager bauen/herstellen (BUILD_ORDER), wenn die Kosten gedeckt sind.
##  5. Gesetztem Ziel folgen.
##  6. Hingehen: ins Lager (Bau bezahlbar), zum Dorf (Auftrag/Vorrat/Projekt in der
##     Naehe), zu einem bekannten Gegner (LP hoch).
##  7. Sammeln/Abbauen/Fischen, gesuchte Rohstoffe zuerst. Baeume faellt sie nur,
##     wenn Bauen an ist und ihr Holz fehlt.
##  8. Erkunden (nur in Modi mit Siegbedingung): Richtung des naechsten unerkundeten Felds.
## Bei niedrigen LP meidet sie Felder, die ein Verfolger im naechsten Schritt erreicht.

## Reihenfolge, in der die Aktionen an einem Feld probiert werden.
const ACTIONS := [ResourceConfig.ACT_COLLECT, ResourceConfig.ACT_MINE, ResourceConfig.ACT_FISH]
## Was die KI im Lager baut/herstellt, in dieser Reihenfolge: [Feld, ID].
const BUILD_ORDER := [
	["building", Buildings.LAGERHAUS], ["building", Buildings.WERKSTATT], ["tool", Crafting.AXT],
	["gear", Equipment.SPEER], ["gear", Equipment.FELLRUESTUNG], ["building", Buildings.SAMMELSTATION],
	["tool", Crafting.SPITZHACKE], ["building", Buildings.HANDELSPLATZ], ["building", Buildings.BIBLIOTHEK],
	["building", Buildings.STERNWARTE], ["tool", Crafting.SICHEL], ["tool", Crafting.ANGEL],
]
## "Nahe am Dorf": hoechstens so viele Felder entfernt (Dorfprojekte).
const NEAR_VILLAGE := 5
## So viele Erkundungsziele probiert sie hoechstens.
const EXPLORE_TRIES := 2


## Antworten auf Handelsangebote an die KI: annehmen, wenn sie mindestens so
## viele Rohstoffe bekommt wie sie hergibt (Karten zaehlen als 1) und es geht,
## sonst ablehnen. Liefert hoechstens einen Zug.
static func offer_reply(state: GameState) -> Dictionary:
	for o in Trade.open_to(state, state.current_player):
		var gain := 0
		var loss := 0
		for item in o["give"]:
			gain += int(o["give"][item])
		for item in o["want"]:
			loss += int(o["want"][item])
		gain += 1 if o["give_map"] != "" else 0
		loss += 1 if o["want_map"] != "" else 0
		var accept := {"type": GameRules.TYPE_ACCEPT, "player": state.current_player, "round": state.round_number, "offer": o["id"]}
		if gain >= loss and Trade.validate_accept(state, accept) == "":
			return accept
		return {"type": GameRules.TYPE_WITHDRAW, "player": state.current_player, "round": state.round_number, "offer": o["id"]}
	return {}


## Die naechsten Zuege fuer den Spieler, der dran ist, oder [] wenn nichts
## Sinnvolles mehr geht. Dann soll der Zug enden.
static func next_moves(state: GameState, map: HexMap, objects: WorldObjects) -> Array:
	var me := state.current()
	var reply := offer_reply(state)
	if not reply.is_empty():
		return [reply]
	var steps: int = me["steps_left"]
	var acts: int = me["actions_left"]
	var combat := GameRules.has_feature(state, "combat")
	# Angreifen
	if combat and acts >= Combat.ACTION_COST:
		var atk := _attack(state, map, objects)
		if not atk.is_empty():
			return [atk]
	# Am Dorf abgeben (kostet bis auf Auftraege keine Aktion)
	var here := _deliver_here(state, map, objects)
	if not here.is_empty():
		return [here]
	# Im Lager bauen/herstellen
	if me["pos"] == me["camp"] and acts >= 1:
		for entry in BUILD_ORDER:
			var mv := _make_build(state, entry[0], entry[1])
			if not mv.is_empty() and _ok(state, map, mv, objects):
				return [mv]
	if acts < ResourceConfig.ACTION_COST and steps <= 0:
		return []
	# Gesetztes Ziel zuerst (vom Spieler oder frueher von der KI vorgegeben).
	if me.get("goal") != null and steps > 0:
		var route := GameRules.make_route_moves(state, map, me["goal"])
		if route.has("moves") and _ok(state, map, route["moves"][0], objects):
			return route["moves"]
	if steps > 0:
		var travel := _travel(state, map, objects)
		if not travel.is_empty():
			return travel
	var gather := _gather(state, map, objects)
	if not gather.is_empty():
		return gather
	# Erkunden nur in Modi mit Ziel (im freien Spiel endet der Zug wie bisher).
	if steps > 0 and str(state.settings.get("win", {}).get("type", "none")) != "none":
		return _explore(state, map)
	return []


# ---------------------------------------------------------------- Kampf

## LP hoch genug gegen diese Gegnerart? (LP > 2 x Angriff)
static func lp_high(me: Dictionary, kind: String) -> bool:
	var lp := int(me.get("lp", Combat.max_lp(me["char"])))
	return lp > int(Combat.info(kind).get("angriff", 0)) * 2


## LP niedrig: nicht hoch genug gegen den staerksten Gegner.
static func lp_low(me: Dictionary) -> bool:
	var strongest := 0
	for kind in Combat.KINDS:
		strongest = maxi(strongest, int(Combat.info(kind)["angriff"]))
	return int(me.get("lp", Combat.max_lp(me["char"]))) <= strongest * 2


## Felder, die ein Verfolger im naechsten Schritt erreicht (sein Feld und Nachbarn).
static func danger_cells(state: GameState) -> Dictionary:
	var out := {}
	if not GameRules.has_feature(state, "combat"):
		return out
	for id in state.gegner:
		var e: Dictionary = state.gegner[id]
		if Combat.verhalten(str(e["kind"])) != Combat.VERFOLGER:
			continue
		for c in HexCoord.area(e["cell"], 1):
			out[c] = true
	return out


static func _sorted_enemies(state: GameState) -> Array:
	var ids := state.gegner.keys()
	ids.sort()
	return ids


static func _attack(state: GameState, map: HexMap, objects: WorldObjects) -> Dictionary:
	var me := state.current()
	for id in _sorted_enemies(state):
		var e: Dictionary = state.gegner[id]
		if HexMap.distance(me["pos"], e["cell"]) != 1 or not state.is_explored(state.current_player, e["cell"]):
			continue
		if not lp_high(me, str(e["kind"])):
			continue
		var mv := Combat.make_attack(state, id)
		if _ok(state, map, mv, objects):
			return mv
	return {}


# ---------------------------------------------------------------- Doerfer

static func _village_ids(state: GameState) -> Array:
	var ids := state.villages.keys()
	ids.sort()
	return ids


static func _village_kind(state: GameState, objects: WorldObjects, id: String) -> String:
	var kind := objects.kind(id) if objects != null else ""
	return kind if kind != "" else str(state.villages.get(id, ""))


## Was die KI an einem Dorf abgeben koennte (ohne Ort): erster passender Zug oder {}.
## Projekte nur, wenn near (in der Naehe) gilt.
static func _village_move(state: GameState, objects: WorldObjects, id: String, projects: bool) -> Dictionary:
	var me := state.current()
	var kind := _village_kind(state, objects, id)
	if not Villages.is_village(kind):
		return {}
	# Auftrag
	var q := Villages.current_quest(state, kind, state.current_player)
	if not q.is_empty() and int(me["actions_left"]) >= GameRules.QUEST_ACTION_COST:
		var enough := true
		for item in q["want"]:
			if int(me["inv"].get(item, 0)) < int(q["want"][item]):
				enough = false
		if enough:
			return {"type": GameRules.TYPE_QUEST, "player": state.current_player, "round": state.round_number,
				"target": id, "quest": q["id"]}
	# Wintervorrat (Koop)
	if DorfVorrat.is_on(state):
		var rest := DorfVorrat.missing(state, id)
		for item in rest:
			var n := mini(int(me["inv"].get(item, 0)), int(rest[item]))
			if n > 0:
				return DorfVorrat.make_store(state, id, item, n)
	# Dorfprojekt
	if projects and GameRules.has_feature(state, "building"):
		var entry := Projects.active(state, id)
		var pids: Array = [str(entry["project"])] if not entry.is_empty() else Projects.for_kind(kind)
		for pid in pids:
			var cur: Dictionary = entry if not entry.is_empty() else {"project": pid, "contrib": {}}
			var rest := Projects.remaining(state, id, cur)
			for item in rest:
				var n := mini(int(me["inv"].get(item, 0)), int(rest[item]))
				if n > 0:
					return Projects.make_contribute(state, id, item, n, pid if entry.is_empty() else "")
	return {}


static func _deliver_here(state: GameState, map: HexMap, objects: WorldObjects) -> Dictionary:
	var me := state.current()
	for id in _village_ids(state):
		if HexMap.distance(me["pos"], WorldObjects.id_cell(id)) > 1:
			continue
		var mv := _village_move(state, objects, id, true)
		if not mv.is_empty() and _ok(state, map, mv, objects):
			return mv
	return {}


# ---------------------------------------------------------------- Bauen

static func _make_build(state: GameState, field: String, id: String) -> Dictionary:
	match field:
		"building":
			return Buildings.make_build(state, id)
		"tool":
			return Crafting.make_craft(state, id)
		"gear":
			if GameRules.has_feature(state, "combat"):
				return Equipment.make_craft(state, id)
	return {}


static func _cost_of(field: String, id: String) -> Dictionary:
	match field:
		"building":
			return Buildings.info(id).get("cost", {})
		"tool":
			return Crafting.info(id).get("cost", {})
		"gear":
			return Equipment.info(id).get("cost", {})
	return {}


## Naechstes Bauziel [Feld, ID] in BUILD_ORDER, das noch fehlt und dessen
## Voraussetzungen (Werkstatt, Features) erfuellt sind; [] ohne Feature building.
static func next_build(state: GameState) -> Array:
	if not GameRules.has_feature(state, "building"):
		return []
	var me := state.current()
	var ws := Buildings.has(me, Buildings.WERKSTATT)
	for entry in BUILD_ORDER:
		var field: String = entry[0]
		var id: String = entry[1]
		match field:
			"building":
				if Buildings.has(me, id):
					continue
			"tool":
				if not ws or int(Crafting.owned(me).get(id, 0)) > 0:
					continue
			"gear":
				if not GameRules.has_feature(state, "combat") or Equipment.has(me, id) \
						or (Equipment.info(id)["werkstatt"] and not ws):
					continue
		return entry
	return []


static func _covered(me: Dictionary, cost: Dictionary) -> bool:
	for item in cost:
		if int(me["inv"].get(item, 0)) < int(cost[item]):
			return false
	return not cost.is_empty()


## Gesuchte Rohstoffe: {item: fehlende Menge} (Bauziel, Auftraege bekannter
## Doerfer, Wintervorrat, Projekte in der Naehe).
static func wanted(state: GameState, objects: WorldObjects) -> Dictionary:
	var me := state.current()
	var out := {}
	var add := func(item: String, n: int) -> void:
		var miss := n - int(me["inv"].get(item, 0))
		if miss > 0:
			out[item] = maxi(int(out.get(item, 0)), miss)
	var nb := next_build(state)
	if not nb.is_empty():
		var cost := _cost_of(nb[0], nb[1])
		for item in cost:
			add.call(item, int(cost[item]))
	for id in _village_ids(state):
		if not state.is_explored(state.current_player, WorldObjects.id_cell(id)):
			continue
		var kind := _village_kind(state, objects, id)
		var q := Villages.current_quest(state, kind, state.current_player)
		for item in q.get("want", {}):
			add.call(item, int(q["want"][item]))
		if DorfVorrat.is_on(state):
			var rest := DorfVorrat.missing(state, id)
			for item in rest:
				add.call(item, int(rest[item]))
	return out


# ---------------------------------------------------------------- Hingehen

## Freie Felder um ein Ziel, von denen aus die KI handeln kann (naechste zuerst).
static func _spots_near(state: GameState, map: HexMap, cell: Vector2i) -> Array:
	var me := state.current()
	var out := []
	var cost := GameRules.walk_cost(state, map)
	var occupied := state.occupied_cells(state.current_player)
	for n in map.neighbors(cell):
		if int(cost.call(n)) > 0 and not occupied.has(n):
			out.append(n)
	out.sort_custom(func(a, b): return HexMap.distance(me["pos"], a) < HexMap.distance(me["pos"], b) \
		or (HexMap.distance(me["pos"], a) == HexMap.distance(me["pos"], b) and (a.x < b.x or (a.x == b.x and a.y < b.y))))
	return out


## Route zu einem Feld, wenn der erste Zug gueltig ist und (bei niedrigen LP)
## nicht neben einem Verfolger endet. [] = geht nicht.
static func _route(state: GameState, map: HexMap, objects: WorldObjects, target: Vector2i, danger: Dictionary) -> Array:
	if state.current()["pos"] == target:
		return []
	var r := GameRules.make_route_moves(state, map, target)
	if not r.has("moves"):
		return []
	var moves: Array = r["moves"]
	var has_walk := false
	for mv in moves:
		if mv["type"] == GameRules.TYPE_MOVE:
			has_walk = true
			if danger.has(GameRules.path_cells(mv)[-1]):
				return []
	if not has_walk or not _ok(state, map, moves[0], objects):
		return []
	return moves


static func _travel(state: GameState, map: HexMap, objects: WorldObjects) -> Array:
	var me := state.current()
	var danger := danger_cells(state) if lp_low(me) else {}
	# Ins Lager, wenn das naechste Bauziel bezahlbar ist.
	var nb := next_build(state)
	if not nb.is_empty() and me["pos"] != me["camp"] and _covered(me, _cost_of(nb[0], nb[1])):
		var r := _route(state, map, objects, me["camp"], danger)
		if not r.is_empty():
			return r
	# Zu einem bekannten Dorf, an dem sie etwas abgeben kann (Projekte nur in der Naehe).
	var best := []
	var best_d := -1
	for id in _village_ids(state):
		var cell := WorldObjects.id_cell(id)
		if not state.is_explored(state.current_player, cell):
			continue
		var d := HexMap.distance(me["pos"], cell)
		if d <= 1:
			continue
		if _village_move(state, objects, id, d <= NEAR_VILLAGE).is_empty():
			continue
		if best_d >= 0 and d >= best_d:
			continue
		for spot in _spots_near(state, map, cell):
			var r := _route(state, map, objects, spot, danger)
			if not r.is_empty():
				best = r
				best_d = d
				break
	if not best.is_empty():
		return best
	# Kampf: zum naechsten bekannten Gegner, wenn die LP reichen.
	if GameRules.has_feature(state, "combat"):
		var foe := ""
		var foe_d := -1
		for id in _sorted_enemies(state):
			var e: Dictionary = state.gegner[id]
			if not state.is_explored(state.current_player, e["cell"]) or not lp_high(me, str(e["kind"])):
				continue
			var d := HexMap.distance(me["pos"], e["cell"])
			if d > 1 and (foe_d < 0 or d < foe_d):
				foe = id
				foe_d = d
		if foe != "":
			for spot in _spots_near(state, map, state.gegner[foe]["cell"]):
				var r := _route(state, map, objects, spot, danger)
				if not r.is_empty():
					return r
	return []


# ---------------------------------------------------------------- Sammeln

static func _gather(state: GameState, map: HexMap, objects: WorldObjects) -> Array:
	var me := state.current()
	if int(me["actions_left"]) < ResourceConfig.ACTION_COST:
		return []
	var want := wanted(state, objects)
	var actions := ACTIONS.duplicate()
	# Holz faellen nur, wenn gebaut wird und Holz fehlt.
	if GameRules.has_feature(state, "building") and want.has(ResourceConfig.HOLZ):
		actions.append(ResourceConfig.ACT_FELL)
	var danger := danger_cells(state) if lp_low(me) else {}
	var cells := GameRules.reachable(state, map, state.current_player, int(me["steps_left"]))
	var limit := state.carry_limit(state.current_player)
	# Erst gesuchte Rohstoffe, dann alles andere (ausser Faellen).
	for pass_wanted in ([true, false] if not want.is_empty() else [false]):
		var tried := {}
		for cell in cells:
			if danger.has(cell):
				continue
			# Objekte auf dem Feld und Gewaesser daneben (Fischen vom Ufer aus).
			var targets: Array[Vector2i] = [cell]
			for n in map.neighbors(cell):
				if map.kind_at(n) != Terrain.GRASS:
					targets.append(n)
			for t in targets:
				if tried.has(t) or objects.ids_at(t).is_empty():
					continue
				tried[t] = true
				for action in actions:
					if action == ResourceConfig.ACT_FELL and not pass_wanted:
						continue
					if not _useful(state, objects, t, action, want if pass_wanted else {}, limit):
						continue
					var plan := GameRules.make_action_at(state, map, objects, t, action)
					if plan.has("error"):
						continue
					var moves: Array = plan["moves"]
					if moves[0]["type"] == GameRules.TYPE_MOVE and danger.has(GameRules.path_cells(moves[0])[-1]):
						continue
					return moves
	return []


## Lohnt sich die Aktion an diesem Feld? Mit want: nur wenn sie einen gesuchten
## Rohstoff geben kann; sonst: wenn irgendetwas davon noch ins Inventar passt.
static func _useful(state: GameState, objects: WorldObjects, cell: Vector2i, action: String, want: Dictionary, limit: int) -> bool:
	var me := state.current()
	for id in objects.ids_at(cell):
		var kind := objects.kind(id)
		if not ResourceConfig.action_fits(action, kind):
			continue
		for item in ResourceConfig.yields(action, kind, state.season()):
			if int(me["inv"].get(item, 0)) >= limit:
				continue
			if want.is_empty() or want.has(item):
				return true
	return false


# ---------------------------------------------------------------- Erkunden

## Erkunden: erst das fernste Feld in Reichweite dieses Zugs, neben dem (Umkreis 2)
## noch Unerkundetes liegt; sonst Route zum naechsten unerkundeten Feld der Karte.
## Findet die globale Suche nichts, merkt sie sich das bis zur naechsten neuen
## Erkundung (reiner Rechen-Cache, aendert keine Entscheidung).
static var _no_frontier := {}


static func _explore(state: GameState, map: HexMap) -> Array:
	var me := state.current()
	var i := state.current_player
	var danger := danger_cells(state) if lp_low(me) else {}
	var cells := GameRules.reachable(state, map, i, int(me["steps_left"]))
	for k in range(cells.size() - 1, 0, -1):
		var c: Vector2i = cells[k]
		if danger.has(c) or not _frontier(state, map, i, c):
			continue
		var mv := GameRules.make_move_to(state, map, c)
		if not mv.is_empty() and _ok(state, map, mv, null):
			return [mv]
	var key := "%d|%s" % [state.get_instance_id(), str(me["id"])]
	var known: int = state.explored.get(me["id"], {}).size()
	if int(_no_frontier.get(key, -1)) == known:
		return []
	var tries := 0
	for c in map.reachable(me["pos"], state.occupied_cells(i), -1, GameRules.walk_cost(state, map)):
		if state.is_explored(i, c):
			continue
		var r := _route(state, map, null, c, danger)
		if not r.is_empty():
			return r
		tries += 1
		if tries >= EXPLORE_TRIES:
			break
	_no_frontier[key] = known
	return []


## Liegt neben dem Feld (Umkreis 2) noch ein unerkundetes begehbares Feld?
static func _frontier(state: GameState, map: HexMap, i: int, cell: Vector2i) -> bool:
	for c in HexCoord.area(cell, 2):
		if map.is_walkable(c) and not state.is_explored(i, c):
			return true
	return false


# ---------------------------------------------------------------- Pruefen

static func _ok(state: GameState, map: HexMap, mv: Dictionary, objects: WorldObjects) -> bool:
	return GameRules.validate(state, map, mv, objects) == ""

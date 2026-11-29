class_name GameRules
extends RefCounted
## Die Spielregeln. Ein Zug ("move") ist ein einfaches Dictionary, das sich
## direkt als JSON speichern und verschicken laesst:
##
##   {"type": "move",     "player": 0, "round": 1, "path": [[x, y], ...]}
##   {"type": "end_turn", "player": 0, "round": 1}
##   {"type": "harvest",  "player": 0, "round": 1, "action": "collect", "target": "x,y,L", "item": "obst"}
##
## Sammeln mit "item": genau 1 Stueck dieser Sorte (muss gerade verfuegbar
## sein). Alte Sammel-Zuege ohne "item" geben wie frueher Aeste + Extra.
##   {"type": "join",     "player": 3, "round": 5, "name": "Mia", "pos": [x, y]}
##   {"type": "quest",    "player": 0, "round": 2, "target": "x,y,V", "quest": "fuchs_1"}
##   {"type": "set_goal", "player": 0, "round": 2, "cell": [x, y]}   (cell null = Ziel loeschen)
##
## "set_goal": Ziel ueber mehrere Runden merken (kostet nichts). Es steht in
## player["goal"] und wird automatisch geloescht, wenn die Figur dort ankommt.
##
## "join": ein neuer Spieler steigt in ein laufendes Spiel ein (nur der Host
## erzeugt diesen Zug). Er kommt ans Ende der Zugreihenfolge.
##
## Abbauen ("harvest"): Die Figur muss auf dem Feld des Objekts stehen; die
## Zahlen dazu stehen in ResourceConfig, die Objekte in WorldObjects.
##
## validate() prueft einen Zug gegen einen Spielstand, apply() fuehrt ihn aus.
## Wer denselben Startstand hat und dieselben Zuege anwendet, landet immer beim
## selben Ergebnis. Darauf baut spaeter der asynchrone Austausch auf.

## Schritte pro Zug mit Start-Attributen (siehe Attributes.steps_per_turn).
const STEPS_PER_TURN := 4

const TYPE_MOVE := "move"
const TYPE_END_TURN := "end_turn"
const TYPE_HARVEST := "harvest"
const TYPE_JOIN := "join"
const TYPE_QUEST := "quest"
const TYPE_SET_GOAL := "set_goal"
const MAX_PLAYERS := 20


## Baut einen Bewegungszug fuer den aktuellen Spieler zum Zielfeld.
## Liefert {} wenn das Ziel nicht (mit den restlichen Schritten) erreichbar ist.
static func make_move_to(state: GameState, map: HexMap, target: Vector2i) -> Dictionary:
	var me := state.current()
	var cost := cost_func(state, map)
	var path := map.find_path(me["pos"], target, state.occupied_cells(state.current_player), me["steps_left"], cost)
	if path.is_empty():
		return {}
	var total := map.path_cost(path, cost)
	if total > me["steps_left"]:
		return {}
	var p := []
	for c in path:
		p.append([c.x, c.y])
	return {"type": TYPE_MOVE, "player": state.current_player, "round": state.round_number, "path": p, "cost": total}


## Schritte, um ein Feld zu betreten (0 = geht nicht), je nach Gelaende,
## Jahreszeit und Winterhaerte.
static func step_cost(state: GameState, map: HexMap, cell: Vector2i) -> int:
	if not map.is_walkable(cell):
		return 0
	return Terrain.move_cost(map.kind_at(cell), state.season(), state.winter_level())


static func cost_func(state: GameState, map: HexMap) -> Callable:
	var season := state.season()
	var winter := state.winter_level()
	return func(cell: Vector2i) -> int:
		return Terrain.move_cost(map.kind_at(cell), season, winter) if map.is_walkable(cell) else 0


## Von wo aus kann man an diesem Objekt arbeiten? Gewaesser vom Feld selbst
## (falls begehbar) oder einem Nachbarfeld, alles andere nur darauf stehend.
static func work_cells(state: GameState, map: HexMap, id: String) -> Array[Vector2i]:
	var cell := WorldObjects.id_cell(id)
	var out: Array[Vector2i] = []
	var slot := WorldObjects.id_slot(id)
	if slot != WorldObjects.SLOT_WATER and slot != WorldObjects.SLOT_VILLAGE:
		out.append(cell)
		return out
	if step_cost(state, map, cell) > 0:
		out.append(cell)
	for n in map.neighbors(cell):
		if step_cost(state, map, n) > 0:
			out.append(n)
	return out


## Findet auf einem Feld das Objekt, an dem diese Aktion gerade moeglich ist
## (passende Art und noch Vorrat). Liefert "" wenn keins.
static func find_target(state: GameState, objects: WorldObjects, cell: Vector2i, action: String) -> String:
	if objects == null:
		return ""
	for id in objects.ids_at(cell):
		var kind := objects.kind(id)
		if Terrain.is_water(kind) and not Terrain.can_fish(kind, state.season(), state.winter_level()):
			continue
		if ResourceConfig.action_fits(action, kind) and not state.is_gone(id) 				and (action == ResourceConfig.ACT_FELL or state.resource_amount(id, kind) > 0):
			return id
	return ""


## Baut die Zuege fuer "mit Faehigkeit auf ein Feld tippen": falls noetig erst
## hinlaufen, dann abbauen. Liefert {"moves": [...]} oder {"error": "..."}.
static func make_action_at(state: GameState, map: HexMap, objects: WorldObjects, cell: Vector2i, action: String,
		item: String = "") -> Dictionary:
	var target := find_target(state, objects, cell, action)
	if target == "":
		return {"error": _nothing_here(action)}
	var moves: Array[Dictionary] = []
	var me := state.current()
	var walk_steps := 0
	var spots := work_cells(state, map, target)
	if not spots.has(me["pos"]):
		# Zum guenstigsten Feld laufen, von dem aus man arbeiten kann.
		var best := {}
		for spot in spots:
			var w := make_move_to(state, map, spot)
			if not w.is_empty() and (best.is_empty() or w["cost"] < best["cost"]):
				best = w
		if best.is_empty():
			return {"error": "Feld nicht erreichbar"}
		walk_steps = best["cost"]
		moves.append(best)
	if walk_steps + ResourceConfig.ACTION_STEP_COST > me["steps_left"]:
		return {"error": "Nicht genug Schritte zum Hinlaufen und Abbauen"}
	var harvest := {"type": TYPE_HARVEST, "player": state.current_player, "round": state.round_number,
		"action": action, "target": target, "kind": objects.kind(target)}
	if item != "" and action == ResourceConfig.ACT_COLLECT:
		harvest["item"] = item
	# Abbau gegen den Stand NACH dem Hinlaufen pruefen (z. B. Tragegrenze).
	var after := state.duplicate_state()
	for m in moves:
		apply(after, m)
	var err := validate(after, map, harvest, objects)
	if err != "":
		return {"error": err}
	moves.append(harvest)
	return {"moves": moves}


static func _nothing_here(action: String) -> String:
	match action:
		ResourceConfig.ACT_COLLECT:
			return "Hier gibt es nichts zu sammeln"
		ResourceConfig.ACT_FELL:
			return "Hier steht kein Baum"
		ResourceConfig.ACT_MINE:
			return "Hier gibt es keine Steine"
		ResourceConfig.ACT_FISH:
			return "Hier gibt es keine Fische"
	return "Hier gibt es nichts"


static func make_end_turn(state: GameState) -> Dictionary:
	return {"type": TYPE_END_TURN, "player": state.current_player, "round": state.round_number}


## Gibt "" zurueck, wenn der Zug erlaubt ist, sonst eine Fehlermeldung.
## objects wird nur fuer Abbau-Zuege gebraucht.
static func validate(state: GameState, map: HexMap, move: Dictionary, objects: WorldObjects = null) -> String:
	if check_winner(state)["over"]:
		return "Das Spiel ist vorbei"
	# Zugtypen abgeschalteter Module (z. B. Kampf) gibt es in diesem Modus nicht.
	var feature: String = Combat.MOVE_FEATURES.get(move.get("type"), "")
	if feature != "" and not has_feature(state, feature):
		return "%s ist in diesem Spielmodus aus" % FEATURE_NAMES.get(feature, feature)
	if move.get("type") == TYPE_JOIN:
		return _validate_join(state, map, move)
	var player := int(move.get("player", -1))
	if player != state.current_player:
		return "Spieler %d ist nicht am Zug" % (player + 1)
	if int(move.get("round", -1)) != state.round_number:
		return "Zug gehoert zu Runde %s, aktuell ist Runde %d" % [move.get("round"), state.round_number]
	match move.get("type"):
		TYPE_END_TURN:
			return ""
		TYPE_MOVE:
			var path: Array = move.get("path", [])
			if path.is_empty():
				return "Leerer Weg"
			var me := state.players[player]
			var blocked := state.occupied_cells(player)
			var prev: Vector2i = me["pos"]
			var total := 0
			for raw in path:
				var c := _cell(raw)
				if not map.are_neighbors(prev, c):
					return "Weg springt von %s nach %s" % [prev, c]
				var step := step_cost(state, map, c)
				if step <= 0:
					return _blocked_reason(state, map, c)
				if blocked.has(c):
					return "Feld %s ist besetzt" % c
				total += step
				prev = c
			if total > me["steps_left"]:
				return "Nicht genug Schritte (%d nötig, %d übrig)" % [total, me["steps_left"]]
			if move.has("cost") and int(move["cost"]) != total:
				return "Schrittkosten passen nicht"
			return ""
		TYPE_HARVEST:
			return _validate_harvest(state, map, move, objects)
		TYPE_QUEST:
			return _validate_quest(state, map, move, objects)
		Combat.TYPE_ATTACK:
			return Combat.validate(state, map, move)
		TYPE_SET_GOAL:
			var raw = move.get("cell")
			if raw == null:
				return ""
			if not map.is_walkable(_cell(raw)):
				return "Ziel %s ist kein begehbares Feld" % _cell(raw)
			return ""
		_:
			return "Unbekannter Zugtyp %s" % move.get("type")


## Zug fuer einen neuen Spieler, der auf `pos` startet.
static func make_join(state: GameState, player_name: String, pos: Vector2i) -> Dictionary:
	return {"type": TYPE_JOIN, "player": state.players.size(), "round": state.round_number,
		"name": player_name, "pos": [pos.x, pos.y]}


static func _validate_join(state: GameState, map: HexMap, move: Dictionary) -> String:
	if int(move.get("player", -1)) != state.players.size():
		return "Falsche Spielernummer fuer neuen Spieler"
	if state.players.size() >= MAX_PLAYERS:
		return "Spiel ist voll (%d Spieler)" % MAX_PLAYERS
	if int(move.get("round", -1)) != state.round_number:
		return "Beitritt gehoert zu einer anderen Runde"
	if str(move.get("name", "")).strip_edges() == "":
		return "Neuer Spieler braucht einen Namen"
	var pos := _cell(move.get("pos", [0, 0]))
	if not map.is_walkable(pos) or state.occupied_cells().has(pos):
		return "Startfeld %s ist nicht frei" % pos
	return ""


## Zug "Auftrag abgeben" fuer den aktuellen Spieler, oder {"error": ...}.
static func make_quest(state: GameState, objects: WorldObjects, village_id: String) -> Dictionary:
	var kind := objects.kind(village_id) if objects else ""
	if not Villages.is_village(kind):
		return {"error": "Hier ist kein Dorf"}
	var q := Villages.current_quest(state, kind, state.current_player)
	if q.is_empty():
		return {"error": "Keine Aufträge mehr"}
	return {"type": TYPE_QUEST, "player": state.current_player, "round": state.round_number,
		"target": village_id, "quest": q["id"]}


static func _validate_quest(state: GameState, map: HexMap, move: Dictionary, objects: WorldObjects) -> String:
	var target := str(move.get("target", ""))
	var kind := objects.kind(target) if objects else ""
	if not Villages.is_village(kind):
		return "Hier ist kein Dorf"
	var me := state.players[int(move["player"])]
	if not work_cells(state, map, target).has(me["pos"]):
		return "Geh näher ans Dorf heran"
	var q := Villages.current_quest(state, kind, int(move["player"]))
	if q.is_empty() or q["id"] != str(move.get("quest", "")):
		return "Dieser Auftrag ist nicht (mehr) offen"
	for item in q["want"]:
		if me["inv"][item] < q["want"][item]:
			return "Dir fehlt noch: %s" % Villages.items_text(q["want"])
	return ""


static func _blocked_reason(state: GameState, map: HexMap, c: Vector2i) -> String:
	var k := map.kind_at(c)
	if (k == Terrain.POND or k == Terrain.LAKE or k == Terrain.SHALLOW) and state.season() != Terrain.SUMMER:
		return "Zu kalt zum Schwimmen – nur im Sommer"
	if k == Terrain.DEEP or k == Terrain.OCEAN:
		return "Zu tief zum Schwimmen"
	return "Feld %s ist nicht begehbar" % c


static func _validate_harvest(state: GameState, map: HexMap, move: Dictionary, objects: WorldObjects) -> String:
	if objects == null:
		return "Keine Kartenobjekte bekannt"
	var me := state.players[int(move["player"])]
	var target := str(move.get("target", ""))
	var action := str(move.get("action", ""))
	var kind := objects.kind(target)
	if kind == "" or not ResourceConfig.action_fits(action, kind):
		return _nothing_here(action)
	if str(move.get("kind", "")) != kind:
		return "Objektart passt nicht zur Karte"
	if not work_cells(state, map, target).has(me["pos"]):
		if WorldObjects.id_slot(target) == WorldObjects.SLOT_WATER:
			return "Die Figur muss am Ufer stehen"
		return "Die Figur muss auf dem Feld stehen"
	if Terrain.is_water(kind) and not Terrain.can_fish(kind, state.season(), state.winter_level()):
		return "Zugefroren – hier kann man nicht fischen"
	if me["steps_left"] < ResourceConfig.ACTION_STEP_COST:
		return "Keine Schritte mehr übrig"
	if state.is_gone(target):
		return _nothing_here(action)
	if action != ResourceConfig.ACT_FELL and state.resource_amount(target, kind) <= 0:
		return "Leer, wächst in einigen Runden nach" if ResourceConfig.regrows(kind) else "Leer"
	var y := ResourceConfig.yields(action, kind, state.season())
	if move.has("item") and action == ResourceConfig.ACT_COLLECT:
		var item := str(move["item"])
		if not y.has(item):
			return "%s gibt es hier gerade nicht" % ResourceConfig.ITEM_NAMES.get(item, item)
		y = {item: 1}
	var room := false
	for item in y:
		if me["inv"][item] < Attributes.carry_limit(me):
			room = true
	if not room:
		return "Du kannst nicht mehr tragen (max. %d)" % Attributes.carry_limit(me)
	return ""


## Fuehrt einen (vorher validierten) Zug auf dem Spielstand aus.
static func apply(state: GameState, move: Dictionary) -> void:
	var m := normalize_move(move)
	match m["type"]:
		TYPE_MOVE:
			var me := state.players[m["player"]]
			me["pos"] = _cell(m["path"][-1])
			me["steps_left"] -= int(m["cost"]) if m.has("cost") else m["path"].size()
			for raw in m["path"]:
				discover(state, m["player"], _cell(raw))
			if me.get("goal") != null and me["goal"] == me["pos"]:
				me["goal"] = null  # Ziel erreicht
		TYPE_SET_GOAL:
			state.players[m["player"]]["goal"] = null if m["cell"] == null else _cell(m["cell"])
		TYPE_HARVEST:
			_apply_harvest(state, m)
		TYPE_QUEST:
			var me := state.players[m["player"]]
			var q := Villages.quest_by_id(m["quest"])
			for item in q.get("want", {}):
				me["inv"][item] -= q["want"][item]
			for item in q.get("reward", {}):
				me["inv"][item] = mini(me["inv"][item] + q["reward"][item], Attributes.carry_limit(me))
			me["quests"].append(m["quest"])
		TYPE_JOIN:
			state.players.append({
				"id": "p%d" % (state.players.size() + 1),
				"name": m["name"],
				"pos": _cell(m["pos"]),
				"steps_left": 0,
				"inv": ResourceConfig.empty_inventory(),
				"quests": [],
				"attr": Attributes.defaults(),
				"goal": null,
				"explored": {},
				"seen": {},
			})
			discover(state, state.players.size() - 1, _cell(m["pos"]))
		TYPE_END_TURN:
			state.players[state.current_player]["steps_left"] = 0
			state.current_player = (state.current_player + 1) % state.players.size()
			if state.current_player == 0:
				state.round_number += 1
			var next := state.players[state.current_player]
			next["steps_left"] = Attributes.steps_per_turn(next)
	state.history.append(m)


## Die Objektart steckt in der ID nicht drin, deshalb wird sie beim Erzeugen des
## Zugs mitgespeichert ("kind"), damit apply() ohne WorldObjects auskommt.
static func _apply_harvest(state: GameState, m: Dictionary) -> void:
	var me := state.players[m["player"]]
	var kind: String = m["kind"]
	var target: String = m["target"]
	me["steps_left"] -= ResourceConfig.ACTION_STEP_COST
	var y := ResourceConfig.yields(m["action"], kind, state.season())
	if m.has("item") and m["action"] == ResourceConfig.ACT_COLLECT:
		y = {m["item"]: 1}
	var bonus := Attributes.harvest_bonus(me, m["action"])
	for item in y:
		me["inv"][item] = mini(me["inv"][item] + y[item] + bonus, Attributes.carry_limit(me))
	if m["action"] == ResourceConfig.ACT_FELL:
		state.resources[target] = {"amount": 0, "since": state.round_number, "gone": true}
		return
	var left := state.resource_amount(target, kind) - 1
	var gone: bool = left <= 0 and not ResourceConfig.regrows(kind)
	state.resources[target] = {"amount": left, "since": state.round_number, "gone": gone}


## Ziel setzen (cell = null loescht es).
static func make_set_goal(state: GameState, cell: Variant) -> Dictionary:
	var c = null
	if cell != null:
		c = [cell.x, cell.y]
	return {"type": TYPE_SET_GOAL, "player": state.current_player, "round": state.round_number, "cell": c}


## Weg zu einem Ziel ueber mehrere Runden planen (wie Civilization).
## Liefert {} wenn das Ziel nie erreichbar ist, sonst
##   {"path": [Vector2i...], "segments": [[Vector2i...], ...], "turns": int, "cost": int}
## segments[i] = Felder, die in Zug i+1 gelaufen werden (Zug 1 = jetzt, mit
## den restlichen Schritten; kann leer sein, wenn sie nicht reichen), danach je
## volle Schritte (Ausdauer). turns = Anzahl Zuege bis zum Ziel.
## Andere Figuren blockieren nur im laufenden Zug: der Weg darf spaeter durch
## ihre Felder fuehren (wird beim Weiterlaufen neu berechnet).
static func plan_route(state: GameState, map: HexMap, player: int, target: Vector2i) -> Dictionary:
	var me := state.players[player]
	var start: Vector2i = me["pos"]
	if target == start or not map.is_walkable(target):
		return {}
	var cost := cost_func(state, map)
	var occupied := state.occupied_cells(player)
	if occupied.has(target):
		return {}
	# Erst mit allen Figuren als Hindernis, sonst ohne (dann zaehlen sie nur jetzt).
	var path := map.find_path(start, target, occupied, -1, cost)
	if path.is_empty():
		path = map.find_path(start, target, [], -1, cost)
	if path.is_empty():
		return {}
	var full := Attributes.steps_per_turn(me)
	var budget: int = me["steps_left"] if player == state.current_player else full
	var segments: Array = [[]]
	var used := 0
	var total := 0
	var first := true
	for c in path:
		var step: int = cost.call(c)
		if step > full:
			return {}  # Feld kostet mehr, als ein ganzer Zug hergibt
		total += step
		# Im ersten Zug darf kein besetztes Feld betreten werden.
		var blocked_now: bool = first and occupied.has(c)
		if used + step > budget or blocked_now:
			segments.append([])
			first = false
			budget = full
			used = 0
		used += step
		segments[-1].append(c)
	return {"path": path, "segments": segments, "turns": segments.size(), "cost": total}


## Zuege fuer "zum Ziel laufen": im ersten Zug so weit es geht, und das Ziel
## merken, falls es nicht in diesem Zug erreicht wird. {"moves": [...]} oder {"error": ...}.
static func make_route_moves(state: GameState, map: HexMap, target: Vector2i) -> Dictionary:
	var plan := plan_route(state, map, state.current_player, target)
	if plan.is_empty():
		return {"error": "Feld nicht erreichbar"}
	var moves: Array[Dictionary] = []
	var me := state.current()
	if plan["turns"] > 1 and me.get("goal") != target:
		moves.append(make_set_goal(state, target))
	var seg: Array = plan["segments"][0]
	if not seg.is_empty():
		var p := []
		for c in seg:
			p.append([c.x, c.y])
		moves.append({"type": TYPE_MOVE, "player": state.current_player, "round": state.round_number,
			"path": p, "cost": map.path_cost(seg, cost_func(state, map))})
	if moves.is_empty():
		return {"error": "Keine Schritte mehr – nächste Runde weiter"}
	return {"moves": moves, "turns": plan["turns"]}


const FEATURE_NAMES := {"combat": "Kampf", "building": "Bauen", "seasons": "Jahreszeiten", "fog": "Nebel"}


## Ist ein Modus-Feature an? (siehe GameModes; fehlt es, ist es aus)
static func has_feature(state: GameState, feature: String) -> bool:
	return bool(state.settings.get("features", {}).get(feature, false))


## Ist das Spiel vorbei? Liefert
##   {"over": bool, "winner": Spielerindex oder -1, "team": bool (alle gewinnen),
##    "draw": bool, "lost": bool (alle verlieren), "reason": String}
## Rein aus dem Spielstand berechnet (gleich auf allen Geraeten, replay-fest).
static func check_winner(state: GameState) -> Dictionary:
	var res := {"over": false, "winner": -1, "team": false, "draw": false, "lost": false, "reason": ""}
	if state.players.is_empty():
		return res
	var win: Dictionary = state.settings.get("win", {})
	var type := str(win.get("type", "none"))
	var rounds := int(win.get("rounds", 0))
	var limit_reached := rounds > 0 and state.round_number > rounds
	match type:
		"ruf":
			var target := int(win.get("target", 5))
			var best := _best_player(state, func(p): return GameModes.ruf(p))
			if GameModes.ruf(state.players[best["index"]]) >= target and not best["tie"]:
				res["over"] = true
				res["winner"] = best["index"]
				res["reason"] = "%s hat %d Ruf erreicht" % [state.players[best["index"]]["name"], target]
			elif limit_reached:
				_finish_ranked(res, state, best, "meisten Ruf")
		"coop":
			var target := int(win.get("target", 6))
			var total := 0
			for p in state.players:
				total += GameModes.ruf(p)
			var end := GameModes.first_winter_end(int(state.settings.get("season_length", 0)))
			if total >= target:
				res["over"] = true
				res["team"] = true
				res["reason"] = "Gemeinsam %d Aufträge erledigt – alle gewinnen!" % target
			elif (end > 0 and state.round_number > end) or limit_reached:
				res["over"] = true
				res["lost"] = true
				res["reason"] = "Der Winter ist vorbei – nur %d von %d Aufträgen geschafft." % [total, target]
		_:
			# "points" und alle anderen mit Rundenlimit: Punkte entscheiden.
			if limit_reached:
				_finish_ranked(res, state, _best_player(state, func(p): return GameModes.points(p)), "meisten Punkte")
	return res


static func _best_player(state: GameState, score: Callable) -> Dictionary:
	var best := 0
	var tie := false
	for i in range(1, state.players.size()):
		var a: int = score.call(state.players[i])
		var b: int = score.call(state.players[best])
		if a > b:
			best = i
			tie = false
		elif a == b:
			tie = true
	return {"index": best, "tie": tie}


static func _finish_ranked(res: Dictionary, state: GameState, best: Dictionary, what: String) -> void:
	res["over"] = true
	if best["tie"]:
		res["draw"] = true
		res["reason"] = "Rundenlimit erreicht – Gleichstand"
	else:
		res["winner"] = best["index"]
		res["reason"] = "Rundenlimit erreicht – %s hat die %s" % [state.players[best["index"]]["name"], what]


## Spieler steht auf cell: Felder in Erkundungsweite merken (Ressourcen
## erkannt) und mit Nebel auch die Felder in Sichtweite.
static func discover(state: GameState, player: int, cell: Vector2i) -> void:
	var p := state.players[player]
	var explored: Dictionary = p["explored"]
	for c in HexMap.cells_within(cell, Attributes.explore_range(p)):
		explored[c] = true
	if has_feature(state, "fog"):
		var seen: Dictionary = p["seen"]
		for c in HexMap.cells_within(cell, Attributes.sight_range(p)):
			seen[c] = true


static func is_explored(state: GameState, player: int, cell: Vector2i) -> bool:
	return state.players[player]["explored"].has(cell)


## Liegt das Feld gerade in Erkundungsweite (aktueller Bestand sichtbar)?
static func in_explore_range(state: GameState, player: int, cell: Vector2i) -> bool:
	var p := state.players[player]
	return HexMap.distance(p["pos"], cell) <= Attributes.explore_range(p)


## Was ein Objekt fuer die Anzeige ist: "wood", "stone", "fish" oder "".
static func resource_icon(kind: String) -> String:
	if ResourceConfig.is_tree(kind):
		return "wood"
	if kind == ResourceConfig.KIND_STONE:
		return "stone"
	if kind == ResourceConfig.KIND_PUDDLE or Terrain.is_water(kind):
		return "fish"
	return ""


## Was der Spieler ueber dieses Objekt weiss (fuer die Ressourcen-Pips).
## {} = nichts, sonst {"icon", "max", "filled", "known"} (known = aktueller Bestand bekannt).
static func resource_info(state: GameState, player: int, id: String, kind: String) -> Dictionary:
	var icon := resource_icon(kind)
	if icon == "" or state.is_gone(id):
		return {}
	var cell := WorldObjects.id_cell(id)
	var near := in_explore_range(state, player, cell)
	if not near and (icon == "fish" and kind != ResourceConfig.KIND_PUDDLE or not is_explored(state, player, cell)):
		return {}
	var full := ResourceConfig.stock(kind)
	return {"icon": icon, "max": full, "filled": state.resource_amount(id, kind) if near else 0, "known": near}


## Sorten, die man an diesem Objekt gerade sammeln kann (Jahreszeit).
static func collect_items(state: GameState, kind: String) -> Array:
	if not ResourceConfig.action_fits(ResourceConfig.ACT_COLLECT, kind):
		return []
	return ResourceConfig.yields(ResourceConfig.ACT_COLLECT, kind, state.season()).keys()


## Alle Aktionen auf einem Feld fuer das Kontextmenue (Auswahl-Modus), auch
## die gerade nicht moeglichen mit Grund. Jeder Eintrag:
##   {"id": String, "text": String, "enabled": bool, "reason": String,
##    "action": ResourceConfig.ACT_* | "walk" | "village", "item": String, "target": String}
## Nur fuer den Spieler am Zug (player muss current_player sein, sonst alle aus).
static func actions_at(state: GameState, map: HexMap, objects: WorldObjects, player: int, cell: Vector2i) -> Array:
	var out: Array = []
	var my_turn := player == state.current_player
	var not_turn := "%s ist dran" % state.current()["name"]
	var me := state.players[player]
	# Hinlaufen
	if map.is_walkable(cell) and cell != me["pos"]:
		var e := {"id": "walk", "action": ResourceConfig.ACT_WALK, "item": "", "target": "",
			"text": "Hinlaufen", "enabled": false, "reason": ""}
		var plan := plan_route(state, map, player, cell)
		if plan.is_empty():
			e["reason"] = "Nicht erreichbar"
		else:
			var turns: int = plan["turns"]
			e["text"] = "Hinlaufen" if turns == 1 else "Hinlaufen (%d Runden)" % turns
			if not my_turn:
				e["reason"] = not_turn
			elif plan["segments"][0].is_empty():
				e["reason"] = "Keine Schritte mehr"
			else:
				e["enabled"] = true
		out.append(e)
	if objects == null:
		return out
	# Abbauen je Objekt auf dem Feld (Fischgrund auch vom Ufer aus)
	var seen_actions := {}
	for id in objects.ids_at(cell):
		var kind := objects.kind(id)
		if Villages.is_village(kind):
			var v := {"id": "village", "action": "village", "item": "", "target": id,
				"text": "Dorf besuchen (%s)" % Villages.animal(kind).get("village", "Dorf"), "enabled": true, "reason": ""}
			out.append(v)
			continue
		for action in [ResourceConfig.ACT_COLLECT, ResourceConfig.ACT_FELL, ResourceConfig.ACT_MINE, ResourceConfig.ACT_FISH]:
			if not ResourceConfig.action_fits(action, kind) or seen_actions.has(action):
				continue
			seen_actions[action] = true
			var items: Array = [""]
			if action == ResourceConfig.ACT_COLLECT:
				items = collect_items(state, kind)
				if items.is_empty():
					out.append({"id": "collect", "action": action, "item": "", "target": id,
						"text": "Sammeln", "enabled": false, "reason": "Jetzt gibt es hier nichts zu sammeln"})
					continue
			for item in items:
				var text: String = ACTION_TEXT[action]
				if item != "":
					text += " ▸ " + ResourceConfig.ITEM_NAMES.get(item, item)
				var e := {"id": action + ("_" + item if item != "" else ""), "action": action, "item": item,
					"target": id, "text": text, "enabled": false, "reason": ""}
				if not my_turn:
					e["reason"] = not_turn
				else:
					var r := make_action_at(state, map, objects, cell, action, item)
					if r.has("error"):
						e["reason"] = r["error"]
					else:
						e["enabled"] = true
				out.append(e)
	return out


const ACTION_TEXT := {
	ResourceConfig.ACT_COLLECT: "Sammeln",
	ResourceConfig.ACT_FELL: "Fällen",
	ResourceConfig.ACT_MINE: "Abbauen",
	ResourceConfig.ACT_FISH: "Fischen",
}


## Abgeleitete Werte eines Spielers (aus seinen Attributen).
static func steps_per_turn(state: GameState, player: int) -> int:
	return Attributes.steps_per_turn(state.players[player])


static func carry_limit(state: GameState, player: int) -> int:
	return Attributes.carry_limit(state.players[player])


static func sight_range(state: GameState, player: int) -> int:
	return Attributes.sight_range(state.players[player])


static func explore_range(state: GameState, player: int) -> int:
	return Attributes.explore_range(state.players[player])


## Spielt eine Liste von Zuegen auf einem Startstand nach. Bricht beim ersten
## ungueltigen Zug ab und gibt dann dessen Fehler zurueck.
static func replay(state: GameState, map: HexMap, moves: Array, objects: WorldObjects = null) -> String:
	for m in moves:
		var err := validate(state, map, m, objects)
		if err != "":
			return err
		apply(state, m)
	return ""


## Bringt einen Zug in eine einheitliche Form (JSON liefert Zahlen als float).
static func normalize_move(move: Dictionary) -> Dictionary:
	var m := {
		"type": str(move.get("type", "")),
		"player": int(move.get("player", -1)),
		"round": int(move.get("round", -1)),
	}
	if move.has("path"):
		var p := []
		for raw in move["path"]:
			var c := _cell(raw)
			p.append([c.x, c.y])
		m["path"] = p
	for key in ["action", "target", "kind", "name", "quest", "item"]:
		if move.has(key):
			m[key] = str(move[key])
	if move.has("pos"):
		var c := _cell(move["pos"])
		m["pos"] = [c.x, c.y]
	if move.has("cost"):
		m["cost"] = int(move["cost"])
	if m["type"] == TYPE_SET_GOAL:
		var raw = move.get("cell")
		if raw == null:
			m["cell"] = null
		else:
			var c := _cell(raw)
			m["cell"] = [c.x, c.y]
	return m


static func path_cells(move: Dictionary) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for raw in move.get("path", []):
		cells.append(_cell(raw))
	return cells


static func _cell(raw) -> Vector2i:
	if raw is Vector2i:
		return raw
	return Vector2i(int(raw[0]), int(raw[1]))

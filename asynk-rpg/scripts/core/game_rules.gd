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
##   {"type": "gift",     ..., "target": "x,y,V", "item": "obst", "amount": 1, "points": 3}
##   {"type": "trade",    ..., "target": "x,y,V", "index": 0}
##   {"type": "pickup",   ..., "target": "x,y,V"}      (Vorraete eines Verbuendeten)
##   {"type": "recruit",  ..., "target": "x,y,V"}      (Begleiter, ab "vertraut")
##   {"type": "dismiss",  "player": 0, "round": 2}     (Begleiter entlassen)
##   {"type": "store",    ..., "item": "holz", "amount": 3}  (Lager: + einlagern, - auslagern)
##   {"type": "offer",    ..., "to": 1, "give": {..}, "want": {..}, "give_map": "near", "want_map": ""}
##   {"type": "accept",   ..., "offer": "o3"}   /   {"type": "withdraw", ..., "offer": "o3"}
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

## Schritte des Standard-Charakters (Tests/alte Aufrufe). Im Spiel kommen die
## Schritte aus den Attributen (GameState.move_points).
const STEPS_PER_TURN := 6

const TYPE_MOVE := "move"
const TYPE_END_TURN := "end_turn"
const TYPE_HARVEST := "harvest"
const TYPE_JOIN := "join"
const TYPE_QUEST := "quest"
const TYPE_GIFT := "gift"
const TYPE_TRADE := "trade"
const TYPE_PICKUP := "pickup"
const TYPE_RECRUIT := "recruit"
const TYPE_DISMISS := "dismiss"
const TYPE_STORE := "store"
const TYPE_OFFER := "offer"
const TYPE_ACCEPT := "accept"
const TYPE_WITHDRAW := "withdraw"
## Zuege bei einem Tier-Stamm (Figur muss im oder am Dorf stehen, kostet keine Schritte).
const TRIBE_TYPES := [TYPE_QUEST, TYPE_GIFT, TYPE_TRADE, TYPE_PICKUP, TYPE_RECRUIT]
const TYPE_SET_GOAL := "set_goal"
## Besonderen Ort untersuchen (siehe Sites)
const TYPE_INVESTIGATE := "investigate"
const ACT_INVESTIGATE := "investigate"
## Fortschritt: Attributpunkt aus Erfahrung, Spezialisierung waehlen (siehe Specs)
const TYPE_BUILD := "build"  # Gebaeude im eigenen Lager (Feature "building")
const TYPE_CRAFT := "craft"  # Werkzeug ("tool"), Fahrzeug ("vehicle") oder Ausruestung ("gear", auch Feature "combat") (Feature "building")
const TYPE_VORRAT := "vorrat"  # Rohstoffe in den Wintervorrat eines Dorfs (nur Koop, siehe DorfVorrat)
const TYPE_PROJECT := "project"  # Rohstoffe in ein Dorf-Bauprojekt geben (Feature "building", siehe Projects)
const TYPE_TRAIN := "train"
const TYPE_CHOOSE_PATH := "choose_path"
## Teams: einladen, annehmen/ablehnen, verlassen.
const TYPE_TEAM_INVITE := "team_invite"
const TYPE_TEAM_ANSWER := "team_answer"
const TYPE_TEAM_LEAVE := "team_leave"
## Auftrag abgeben kostet einen Schritt
## Auftrag abgeben kostet eine Aktion (keinen Schritt).
const QUEST_ACTION_COST := 1
const NO_ACTIONS := "Keine Aktionen mehr übrig"
const MAX_PLAYERS := 20
## Umkreis einer fertigen Bruecke, in dem Fluss nur 1 Schritt kostet
const BRIDGE_RADIUS := 2


## Baut einen Bewegungszug fuer den aktuellen Spieler zum Zielfeld.
## Liefert {} wenn das Ziel nicht (mit den restlichen Schritten) erreichbar ist.
static func make_move_to(state: GameState, map: HexMap, target: Vector2i) -> Dictionary:
	var me := state.current()
	var cost := walk_cost(state, map)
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
## Steht auf dem Feld ein Tier-Dorf? (Dorf-IDs: "x,y,V")
static func is_village_cell(state: GameState, cell: Vector2i) -> bool:
	for id in state.villages:
		if WorldObjects.id_cell(id) == cell:
			return true
	return false


static func step_cost(state: GameState, map: HexMap, cell: Vector2i) -> int:
	return cost_func(state, map).call(cell)


static func cost_func(state: GameState, map: HexMap) -> Callable:
	var season := state.season()
	var winter := state.winter_level()
	var river := int(Specs.ability(state.current())["river_cost"])
	var wander := Specs.level(state, state.current_player, Specs.WANDERER)
	var weather := state.weather() if wander < 3 else Weather.SUN
	var me := state.current()
	var vehicles := not Vehicles.owned(me).is_empty()
	# Doerfer betritt man nicht: man besucht sie vom Nachbarfeld aus.
	var villages := {}
	for id in state.villages:
		villages[WorldObjects.id_cell(id)] = true
	var bruecken := state.bruecken.duplicate()
	return func(cell: Vector2i) -> int:
		if not map.is_walkable(cell) or villages.has(cell):
			return 0
		var kind := map.kind_at(cell)
		var cost := Terrain.move_cost(kind, season, winter)
		var frozen := Terrain.is_frozen(kind, season, winter)
		if vehicles:
			cost = Vehicles.boat_cost(me, cost, kind, frozen)
		if cost <= 0:
			return 0
		if not frozen:
			cost = maxi(1, cost + Weather.move_extra(weather, kind))
		if vehicles:
			cost = Vehicles.sled_cost(me, cost, weather, frozen)
		if river > 0 and kind == Terrain.RIVER:
			cost = mini(cost, river)  # Biber-Begleiter: Fluss kostet weniger
		if wander >= 1 and kind in Terrain.FOREST_KINDS:
			cost = maxi(1, cost - 1)  # Wanderer: Wald kostet weniger
		if kind == Terrain.RIVER and near_bridge(bruecken, cell):
			cost = 1  # Bruecke (Dorfprojekt): Fluss in der Naehe fuer alle 1 Schritt
		return cost


## Liegt das Feld hoechstens BRIDGE_RADIUS Felder von einer fertigen Bruecke entfernt?
static func near_bridge(bruecken: Array, cell: Vector2i) -> bool:
	for b in bruecken:
		if HexCoord.distance(b, cell) <= BRIDGE_RADIUS:
			return true
	return false


# ---------------------------------------------------------------- Gegner versperren Felder

## Ein Feld mit lebendem Gegner ist fuer Gehen, Wegplanung, Reichweite und KI
## vollstaendig gesperrt (kein Durchgehen). Im Engpass muss man den Gegner erst
## besiegen (Angriff vom Nachbarfeld) oder einen Verfolger weglocken (Combat.pursue).
## Alle Stellen (make_move_to, validate, plan_route, make_route_moves, reachable)
## nutzen walk_cost.
const ENEMY_BLOCKS := "Ein Gegner versperrt den Weg"


## Felder mit lebenden Gegnern: {Feld: true}.
static func enemy_cells(state: GameState) -> Dictionary:
	var out := {}
	for id in state.gegner:
		out[state.gegner[id]["cell"]] = true
	return out


## Gelaendekosten (cost_func) mit gesperrten Gegnerfeldern (0 = gesperrt).
static func walk_cost(state: GameState, map: HexMap) -> Callable:
	var base := cost_func(state, map)
	var enemies := enemy_cells(state)
	if enemies.is_empty():
		return base
	return func(cell: Vector2i) -> int:
		return 0 if enemies.has(cell) else int(base.call(cell))


## Felder, die der Spieler mit hoechstens steps Schritten erreicht (-1 = beliebig),
## Startfeld zuerst. Gleiche Regeln wie make_move_to (Gegnerfelder gesperrt).
static func reachable(state: GameState, map: HexMap, player: int, steps: int) -> Array[Vector2i]:
	return map.reachable(state.players[player]["pos"], state.occupied_cells(player), steps, walk_cost(state, map))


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
## item: nur Objekte, die diese Sorte hergeben (z. B. "erz" -> Erzader statt Stein).
static func find_target(state: GameState, objects: WorldObjects, cell: Vector2i, action: String, item := "") -> String:
	if objects == null:
		return ""
	for id in objects.ids_at(cell):
		var kind := objects.kind(id)
		if item != "" and not ResourceConfig.yields(action, kind, state.season()).has(item):
			continue
		if Terrain.is_water(kind) and (not Terrain.can_fish(kind, state.season(), state.winter_level())
				or Weather.blocks_fishing(state.weather(), kind)):
			continue
		if ResourceConfig.action_fits(action, kind) and not state.is_gone(id) 				and (action == ResourceConfig.ACT_FELL or state.resource_amount(id, kind) > 0):
			return id
	return ""


## Baut die Zuege fuer "mit Faehigkeit auf ein Feld tippen": falls noetig erst
## hinlaufen, dann abbauen. Liefert {"moves": [...]} oder {"error": "..."}.
static func make_action_at(state: GameState, map: HexMap, objects: WorldObjects, cell: Vector2i, action: String,
		item: String = "") -> Dictionary:
	if action == ACT_INVESTIGATE:
		return make_investigate_at(state, map, objects, cell)
	var target := find_target(state, objects, cell, action, item)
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
	if walk_steps > me["steps_left"]:
		return {"error": "Nicht genug Schritte zum Hinlaufen"}
	if me["actions_left"] < ResourceConfig.ACTION_COST:
		return {"error": NO_ACTIONS}
	var harvest := {"type": TYPE_HARVEST, "player": state.current_player, "round": state.round_number,
		"action": action, "target": target, "kind": objects.kind(target)}
	if action == ResourceConfig.ACT_FELL:
		harvest["regrow"] = fell_regrows(state, map, objects, target)
	# Sammeln: keine Sorte mehr waehlbar, der Ertrag wird gewuerfelt.
	# Abbau gegen den Stand NACH dem Hinlaufen pruefen (z. B. Tragegrenze).
	var after := state.duplicate_state()
	for m in moves:
		apply(after, m)
	var err := validate(after, map, harvest, objects)
	if err != "":
		return {"error": err}
	moves.append(harvest)
	return {"moves": moves}


## Besonderer Ort auf dem Feld ("" = keiner).
static func site_at(objects: WorldObjects, cell: Vector2i) -> String:
	if objects == null:
		return ""
	var id := WorldObjects.make_id(cell, WorldObjects.SLOT_SITE)
	return id if Sites.is_site(objects.kind(id)) else ""


## Hinlaufen (falls noetig) + Ort untersuchen, oder {"error": ...}.
static func make_investigate_at(state: GameState, map: HexMap, objects: WorldObjects, cell: Vector2i) -> Dictionary:
	var id := site_at(objects, cell)
	if id == "" or not Sites.is_known(state, state.current_player, id, objects.kind(id)):
		return {"error": "Hier gibt es nichts Besonderes"}
	if state.sites.has(id):
		return {"error": "Schon untersucht"}
	var moves: Array[Dictionary] = []
	var me := state.current()
	var walk := 0
	if me["pos"] != cell:
		var w := make_move_to(state, map, cell)
		if w.is_empty():
			return {"error": "Feld nicht erreichbar"}
		walk = w["cost"]
		moves.append(w)
	var site_cost := Sites.step_cost(state, state.current_player)
	if walk > me["steps_left"]:
		return {"error": "Nicht genug Schritte zum Hinlaufen"}
	if me["actions_left"] < site_cost:
		return {"error": "Untersuchen braucht %d Aktionen" % site_cost}
	moves.append({"type": TYPE_INVESTIGATE, "player": state.current_player, "round": state.round_number,
		"target": id, "kind": objects.kind(id)})
	return {"moves": moves}


## Attributpunkt aus Erfahrung (Spieler waehlt eins der beiden Attribute).
static func make_train(state: GameState, pair: String, attr: String) -> Dictionary:
	return {"type": TYPE_TRAIN, "player": state.current_player, "round": state.round_number, "pair": pair, "attr": attr}


static func make_choose_path(state: GameState, path_id: String) -> Dictionary:
	return {"type": TYPE_CHOOSE_PATH, "player": state.current_player, "round": state.round_number, "spec": path_id}


static func _validate_train(state: GameState, move: Dictionary) -> String:
	var me := state.players[int(move["player"])]
	var pair := str(move.get("pair", ""))
	var attr := str(move.get("attr", ""))
	if Specs.xp_cost(pair) <= 0 or not pair.split("+").has(attr):
		return "Ungültiges Attribut"
	if Specs.xp(me, pair) < Specs.xp_cost(pair):
		return "Noch nicht genug Erfahrung (%d/%d)" % [Specs.xp(me, pair), Specs.xp_cost(pair)]
	if int(me["char"]["attrs"].get(attr, 0)) >= int(Attributes.data().get("max", 10)):
		return "Schon am Höchstwert"
	return ""


static func _validate_investigate(state: GameState, move: Dictionary, objects: WorldObjects) -> String:
	if objects == null:
		return "Keine Kartenobjekte bekannt"
	var id := str(move.get("target", ""))
	var kind := objects.kind(id)
	if not Sites.is_site(kind) or str(move.get("kind", "")) != kind:
		return "Hier gibt es nichts Besonderes"
	var i := int(move["player"])
	if not Sites.is_known(state, i, id, kind):
		return "Diesen Ort kennst du nicht"
	if state.sites.has(id):
		return "Schon untersucht"
	var me := state.players[i]
	if me["pos"] != WorldObjects.id_cell(id):
		return "Geh zuerst hin"
	var found := Sites.find(state, id, kind)
	for item in found.get("items", {}):
		if int(me["inv"].get(item, 0)) + int(found["items"][item]) > state.carry_limit(i):
			return "Dafür ist dein Inventar zu voll (%s)" % ResourceConfig.ITEM_NAMES.get(item, item)
	if me["actions_left"] < Sites.step_cost(state, i):
		return "Untersuchen braucht %d Aktionen" % Sites.step_cost(state, i)
	return ""


## Wer zuerst kommt: Fund ins Gepaeck (bis zur Tragegrenze), Karte aufdecken.
static func _apply_investigate(state: GameState, m: Dictionary) -> void:
	var i: int = m["player"]
	var me := state.players[i]
	me["actions_left"] -= Sites.step_cost(state, i)
	state.sites[m["target"]] = me["id"]
	Specs.add_xp(me, "per+int", 10)
	var f := Sites.find(state, m["target"], m["kind"])
	for item in f["items"]:
		me["inv"][item] = mini(me["inv"][item] + int(f["items"][item]), state.carry_limit(i))
	if not f["reveal"].is_empty():
		state.reveal_area(i, f["reveal"][0], f["reveal"][1])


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


## Zug beenden fuer einen bestimmten Spieler (Zuguhr, KI im Team).
static func make_end_turn_for(state: GameState, player: int) -> Dictionary:
	return {"type": TYPE_END_TURN, "player": player, "round": state.round_number}


static func make_team_invite(state: GameState, to: int) -> Dictionary:
	return {"type": TYPE_TEAM_INVITE, "player": state.current_player, "round": state.round_number, "to": to}


static func make_team_answer(state: GameState, from: int, accept: bool) -> Dictionary:
	return {"type": TYPE_TEAM_ANSWER, "player": state.current_player, "round": state.round_number,
		"from": from, "accept": accept}


static func make_team_leave(state: GameState) -> Dictionary:
	return {"type": TYPE_TEAM_LEAVE, "player": state.current_player, "round": state.round_number}


static func _validate_team(state: GameState, move: Dictionary, player: int) -> String:
	var n := state.players.size()
	match move.get("type"):
		TYPE_TEAM_INVITE:
			var to := int(move.get("to", -1))
			if to < 0 or to >= n or to == player:
				return "Ungültiger Spieler"
			if state.same_team(player, to):
				return "Ihr seid schon in einem Team"
			if state.team_invites.has([player, to]):
				return "Schon eingeladen"
			return ""
		TYPE_TEAM_ANSWER:
			var from := int(move.get("from", -1))
			if not state.team_invites.has([from, player]):
				return "Diese Einladung gibt es nicht (mehr)"
			return ""
		TYPE_TEAM_LEAVE:
			return "" if state.team_of(player) != "" else "Du bist in keinem Team"
	return "Unbekannter Zugtyp"


static func _apply_team(state: GameState, m: Dictionary) -> void:
	var p: int = m["player"]
	match m["type"]:
		TYPE_TEAM_INVITE:
			state.team_invites.append([p, int(m["to"])])
		TYPE_TEAM_ANSWER:
			var from := int(m["from"])
			state.team_invites.erase([from, p])
			if not bool(m.get("accept", false)):
				return
			var before := state.active_players()
			_leave_team(state, p)
			var t := state.team_of(from)
			if t == "":
				t = state.free_team_name()
				state.players[from]["team"] = t
			state.players[p]["team"] = t
			# Wer mitten im Zug dazukommt, ist fuer diesen Zug fertig (kein Doppelzug).
			for i in state.group(state.turn_player):
				if not before.has(i):
					state.players[i]["done"] = true
		TYPE_TEAM_LEAVE:
			var g := state.group(p)
			_leave_team(state, p)
			if p == state.turn_player and g.size() > 1:
				g.erase(p)
				state.turn_player = g.min()
			state.players[p]["done"] = true
			state.players[p]["steps_left"] = 0
			state.players[p]["actions_left"] = 0
			_maybe_advance(state)


## Spieler verlaesst sein Team; bleibt nur einer uebrig, loest es sich auf.
static func _leave_team(state: GameState, p: int) -> void:
	var t := state.team_of(p)
	if t == "":
		return
	state.players[p]["team"] = ""
	var rest := []
	for i in state.players.size():
		if state.team_of(i) == t:
			rest.append(i)
	if rest.size() == 1:
		state.players[rest[0]]["team"] = ""


## Zug eines Spielers beenden; sind alle der Gruppe fertig, ist die naechste dran.
static func _end_turn(state: GameState, p: int) -> void:
	var me := state.players[p]
	me["steps_left"] = 0
	me["actions_left"] = 0
	me["done"] = true
	_maybe_advance(state)


## Naechste Gruppe an den Zug bringen, wenn die aktuelle fertig ist. Eine
## Gruppe (Team) ist an der Stelle ihres ersten Mitglieds dran.
static func _maybe_advance(state: GameState) -> void:
	if not state.active_players().is_empty():
		return
	var old := state.turn_player
	var n := state.players.size()
	var next := old
	for step in range(1, n + 1):
		var c := (old + step) % n
		if state.group(c).min() == c:
			next = c
			break
	if next <= old:
		var length := int(state.settings.get("season_length", 0))
		if state.season() >= 0 and Terrain.season_for(state.round_number + 1, length) != state.season():
			Diplomacy.season_ends(state)  # noch in der alten Jahreszeit auswerten
		state.round_number += 1
		Buildings.produce(state)  # Gebaeude liefern jede neue Runde
		Combat.pursue(state, state.map)  # Verfolger gehen 1 Feld auf Spieler zu
	state.turn_player = next
	for i in state.group(next):
		state.players[i]["done"] = false
		state.refill(i)
		# Was der Spieler jetzt (neues Wetter, andere Zuege) sieht, merken.
		state.reveal(i, state.players[i]["pos"])


## Gibt "" zurueck, wenn der Zug erlaubt ist, sonst eine Fehlermeldung.
## objects wird nur fuer Abbau-Zuege gebraucht.
static func validate(state: GameState, map: HexMap, move: Dictionary, objects: WorldObjects = null) -> String:
	if check_winner(state)["over"]:
		return "Das Spiel ist vorbei"
	# Zugtypen abgeschalteter Module (z. B. Kampf) gibt es in diesem Modus nicht.
	var feature: String = Combat.MOVE_FEATURES.get(move.get("type"), "")
	if feature != "" and not has_feature(state, feature):
		return "%s ist in diesem Spielmodus aus" % FEATURE_NAMES.get(feature, feature)
	if move.get("type") in [TYPE_BUILD, TYPE_PROJECT] and not has_feature(state, "building"):
		return "Bauen ist in diesem Spielmodus aus"
	if move.get("type") == TYPE_CRAFT and not has_feature(state, "building"):
		if move.has("vehicle"):
			return "Fahrzeuge bauen ist in diesem Spielmodus aus"
		if move.has("gear"):
			return "Ausrüstung herstellen ist in diesem Spielmodus aus"
		return "Werkzeuge herstellen ist in diesem Spielmodus aus"
	if move.get("type") == TYPE_CRAFT and move.has("gear") and not has_feature(state, "combat"):
		return "Kampf ist in diesem Spielmodus aus"
	if move.get("type") == TYPE_JOIN:
		return _validate_join(state, map, move)
	var player := int(move.get("player", -1))
	if not state.is_active(player):
		return "Spieler %d ist nicht am Zug" % (player + 1)
	if int(move.get("round", -1)) != state.round_number:
		return "Zug gehoert zu Runde %s, aktuell ist Runde %d" % [move.get("round"), state.round_number]
	# Waehrend der Pruefung handelt der Spieler des Zugs (wichtig im Team-Zug).
	var prev := state.actor
	state.actor = player
	var err := _validate_typed(state, map, move, objects, player)
	state.actor = prev
	return err


static func _validate_typed(state: GameState, map: HexMap, move: Dictionary, objects: WorldObjects, player: int) -> String:
	match move.get("type"):
		TYPE_END_TURN:
			return ""
		TYPE_TEAM_INVITE, TYPE_TEAM_ANSWER, TYPE_TEAM_LEAVE:
			return _validate_team(state, move, player)
		TYPE_MOVE:
			var path: Array = move.get("path", [])
			if path.is_empty():
				return "Leerer Weg"
			var me := state.players[player]
			var blocked := state.occupied_cells(player)
			var prev: Vector2i = me["pos"]
			var total := 0
			var cost := walk_cost(state, map)
			var enemies := enemy_cells(state)
			for raw in path:
				var c := _cell(raw)
				if not map.are_neighbors(prev, c):
					return "Weg springt von %s nach %s" % [prev, c]
				var step: int = cost.call(c)
				if step <= 0:
					return ENEMY_BLOCKS if enemies.has(c) else _blocked_reason(state, map, c)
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
		TYPE_INVESTIGATE:
			return _validate_investigate(state, move, objects)
		TYPE_TRAIN:
			return _validate_train(state, move)
		TYPE_BUILD:
			return Buildings.validate(state, move, player)
		TYPE_CRAFT:
			if move.has("vehicle"):
				return Vehicles.validate(state, move, player)
			if move.has("gear"):
				return Equipment.validate(state, move, player)
			return Crafting.validate(state, move, player)
		TYPE_PROJECT:
			return Projects.validate(state, map, move, objects, player)
		TYPE_VORRAT:
			return DorfVorrat.validate(state, map, move, player)
		TYPE_CHOOSE_PATH:
			return Specs.unlock_reason(state, player, str(move.get("spec", "")))
		TYPE_QUEST:
			return _validate_quest(state, map, move, objects)
		TYPE_GIFT, TYPE_TRADE, TYPE_PICKUP, TYPE_RECRUIT:
			return _validate_tribe(state, map, move, objects)
		TYPE_DISMISS:
			return "" if not state.players[player].get("companion", {}).is_empty() else "Du hast keinen Begleiter"
		TYPE_STORE:
			return _validate_store(state, move)
		TYPE_OFFER:
			return Trade.validate_offer(state, move)
		TYPE_ACCEPT:
			return Trade.validate_accept(state, move)
		TYPE_WITHDRAW:
			return Trade.validate_withdraw(state, move)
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
static func make_join(state: GameState, player_name: String, pos: Vector2i, character := {}) -> Dictionary:
	return {"type": TYPE_JOIN, "player": state.players.size(), "round": state.round_number,
		"name": player_name, "pos": [pos.x, pos.y], "char": Attributes.normalize_char(character)}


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
	if me["actions_left"] < QUEST_ACTION_COST:
		return NO_ACTIONS
	return ""


## Was von der Belohnung wegen der Tragegrenze verloren ginge ({item: n}).
static func quest_overflow(state: GameState, player: int, q: Dictionary) -> Dictionary:
	var me := state.players[player]
	var limit := state.carry_limit(player)
	var lost := {}
	for item in q.get("reward", {}):
		var have: int = me["inv"][item] - int(q.get("want", {}).get(item, 0))
		var over: int = have + int(q["reward"][item]) - limit
		if over > 0:
			lost[item] = over
	return lost


## Zug bei einem Tier-Stamm bauen (fuer den aktuellen Spieler).
static func make_tribe_move(state: GameState, objects: WorldObjects, type: String, village_id: String, extra := {}) -> Dictionary:
	var m := {"type": type, "player": state.current_player, "round": state.round_number, "target": village_id}
	m.merge(extra, true)
	if type == TYPE_GIFT:
		var kind := objects.kind(village_id)
		m["points"] = Diplomacy.gift_points(state, state.current_player, village_id, kind, str(m.get("item", "")), int(m.get("amount", 1)))
	return m


static func _validate_tribe(state: GameState, map: HexMap, move: Dictionary, objects: WorldObjects) -> String:
	var target := str(move.get("target", ""))
	var kind := objects.kind(target) if objects else ""
	if not Villages.is_village(kind):
		return "Hier ist kein Dorf"
	var i := int(move["player"])
	var me := state.players[i]
	if not work_cells(state, map, target).has(me["pos"]):
		return "Geh näher ans Dorf heran"
	var rel := Diplomacy.relation(state, i, target, kind)
	match move["type"]:
		TYPE_GIFT:
			var item := str(move.get("item", ""))
			var amount := int(move.get("amount", 0))
			if not me["inv"].has(item) or amount < 1 or me["inv"][item] < amount:
				return "Davon hast du nicht genug"
			if int(move.get("points", -1)) != Diplomacy.gift_points(state, i, target, kind, item, amount):
				return "Geschenkwert passt nicht"
		TYPE_TRADE:
			if rel < Diplomacy.FRIENDLY:
				return "Handel erst ab „freundlich“"
			var list := Diplomacy.trades(kind)
			var idx := int(move.get("index", -1))
			if idx < 0 or idx >= list.size():
				return "Diesen Handel gibt es nicht"
			var t: Dictionary = list[idx]
			for item in t["give"]:
				if me["inv"].get(item, 0) < int(t["give"][item]):
					return "Dir fehlt: %s" % Villages.items_text(t["give"])
			for item in t["get"]:
				if int(me["inv"].get(item, 0)) - int(t["give"].get(item, 0)) + int(t["get"][item]) > state.carry_limit(i):
					return "Handel passt nicht ins Inventar (%s)" % ResourceConfig.ITEM_NAMES.get(item, item)
		TYPE_PICKUP:
			if rel < Diplomacy.ALLIED:
				return "Vorräte gibt es nur bei Verbündeten"
			if Diplomacy.pending_stock(state, i, target, kind).is_empty():
				return "Noch nichts abzuholen"
			for item in Diplomacy.pending_stock(state, i, target, kind):
				if int(me["inv"].get(item, 0)) + int(Diplomacy.pending_stock(state, i, target, kind)[item]) > state.carry_limit(i):
					return "Das passt nicht ins Inventar (%s)" % ResourceConfig.ITEM_NAMES.get(item, item)
		TYPE_RECRUIT:
			var warden := Specs.level(state, i, Specs.WARDEN)
			if rel < (Diplomacy.FRIENDLY if warden >= 2 else Diplomacy.TRUSTED):
				return "Ein Begleiter schließt sich erst ab „%s“ an" % ("befreundet" if warden >= 2 else "vertraut")
			if not me.get("companion", {}).is_empty() and (warden < 3 or not me.get("companion2", {}).is_empty()):
				return "Du hast schon %s" % ("zwei Begleiter" if warden >= 3 else "einen Begleiter")
			for comp in Specs.companions(me):
				if comp.get("village", "") == target:
					return "Von diesem Stamm begleitet dich schon jemand"
	return ""


static func _validate_store(state: GameState, move: Dictionary) -> String:
	var me := state.players[int(move["player"])]
	if me["pos"] != me["camp"]:
		return "Das geht nur im eigenen Lager"
	var item := str(move.get("item", ""))
	var amount := int(move.get("amount", 0))
	if not me["inv"].has(item) or amount == 0:
		return "Ungültige Menge"
	if amount > 0 and me["inv"][item] < amount:
		return "So viel hast du nicht dabei"
	if amount < 0 and me["store"][item] < -amount:
		return "So viel liegt nicht im Lager"
	if amount < 0 and me["inv"][item] - amount > state.carry_limit(int(move["player"])):
		return "So viel kannst du nicht tragen"
	return ""


## Waechst ein gefaellter Baum nach? Nur im Wald und nur, wenn in der Naehe
## (gleiches Feld oder Nachbarfeld) noch ein lebender Baum steht.
static func fell_regrows(state: GameState, map: HexMap, objects: WorldObjects, target: String) -> bool:
	var cell := WorldObjects.id_cell(target)
	if not Terrain.FOREST_KINDS.has(map.kind_at(cell)):
		return false
	for c in HexCoord.area(cell, 1):
		for id in objects.ids_at(c):
			if id != target and ResourceConfig.is_tree(objects.kind(id)) and not state.is_gone(id):
				return true
	return false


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
	if Weather.blocks_fishing(state.weather(), kind):
		return "Dürre – der Teich ist fast ausgetrocknet"
	if action == ResourceConfig.ACT_FELL and bool(move.get("regrow", false)) != fell_regrows(state, map, objects, target):
		return "Nachwachsen passt nicht zur Karte"
	if me["actions_left"] < ResourceConfig.ACTION_COST:
		return NO_ACTIONS
	if state.is_gone(target):
		return _nothing_here(action)
	if action != ResourceConfig.ACT_FELL and state.resource_amount(target, kind) <= 0:
		return "Leer, wächst in einigen Runden nach" if ResourceConfig.regrows(kind) else "Leer"
	var y := ResourceConfig.yields(action, kind, state.season())
	if move.has("item") and action == ResourceConfig.ACT_COLLECT:
		var item := str(move["item"])
		if not y.has(item):
			return "%s gibt es hier gerade nicht" % ResourceConfig.ITEM_NAMES.get(item, item)
	var room := false
	for item in y:
		if me["inv"][item] < state.carry_limit(int(move["player"])):
			room = true
	if not room:
		return "Du kannst nicht mehr tragen (max. %d)" % state.carry_limit(int(move["player"]))
	return ""


## Fuehrt einen (vorher validierten) Zug auf dem Spielstand aus.
static func apply(state: GameState, move: Dictionary) -> void:
	var m := normalize_move(move)
	var prev := state.actor
	if m["type"] != TYPE_JOIN:
		state.actor = int(m["player"])
	_apply_typed(state, m)
	state.actor = prev
	state.history.append(m)


static func _apply_typed(state: GameState, m: Dictionary) -> void:
	match m["type"]:
		TYPE_TEAM_INVITE, TYPE_TEAM_ANSWER, TYPE_TEAM_LEAVE:
			_apply_team(state, m)
		TYPE_MOVE:
			var me := state.players[m["player"]]
			me["pos"] = _cell(m["path"][-1])
			var walked: int = int(m["cost"]) if m.has("cost") else m["path"].size()
			me["steps_left"] -= walked
			var known_before: int = state.explored.get(me["id"], {}).size()
			for raw in m["path"]:
				state.reveal(m["player"], _cell(raw))
			# Erfahrung: Laufen, volle Last tragen, Neues entdecken
			Specs.add_xp(me, "end+dex", walked)
			var limit := state.carry_limit(m["player"])
			if me["inv"].values().any(func(n): return int(n) >= limit):
				Specs.add_xp(me, "str+end", walked)
			Specs.add_xp(me, "per+int", state.explored.get(me["id"], {}).size() - known_before)
			if me.get("goal") != null and me["goal"] == me["pos"]:
				me["goal"] = null  # Ziel erreicht
		TYPE_SET_GOAL:
			state.players[m["player"]]["goal"] = null if m["cell"] == null else _cell(m["cell"])
		TYPE_HARVEST:
			_apply_harvest(state, m)
		TYPE_INVESTIGATE:
			_apply_investigate(state, m)
		TYPE_BUILD:
			Buildings.apply_build(state, m)
		TYPE_CRAFT:
			if m.has("vehicle"):
				Vehicles.apply_craft(state, m)
			elif m.has("gear"):
				Equipment.apply_craft(state, m)
			else:
				Crafting.apply_craft(state, m)
		TYPE_PROJECT:
			Projects.apply_contribute(state, m)
		TYPE_VORRAT:
			DorfVorrat.apply_store(state, m)
		TYPE_TRAIN:
			var me := state.players[m["player"]]
			me["xp"][m["pair"]] = Specs.xp(me, m["pair"]) - Specs.xp_cost(m["pair"])
			me["char"]["attrs"][m["attr"]] = int(me["char"]["attrs"][m["attr"]]) + 1
		TYPE_CHOOSE_PATH:
			var me := state.players[m["player"]]
			if not me.has("paths"):
				me["paths"] = []
			me["paths"].append(m["spec"])
		TYPE_GIFT, TYPE_TRADE, TYPE_PICKUP, TYPE_RECRUIT:
			_apply_tribe(state, m)
		TYPE_DISMISS:
			var me := state.players[m["player"]]
			var target: String = m.get("target", "")
			if target != "" and me.get("companion", {}).get("village", "") == target:
				me["companion"] = me.get("companion2", {})
				me["companion2"] = {}
			elif not me.get("companion2", {}).is_empty():
				me["companion2"] = {}
			else:
				me["companion"] = {}
		TYPE_STORE:
			var me := state.players[m["player"]]
			me["inv"][m["item"]] -= m["amount"]
			me["store"][m["item"]] += m["amount"]
		TYPE_OFFER:
			Trade.apply_offer(state, m)
		TYPE_ACCEPT:
			Trade.apply_accept(state, m)
		TYPE_WITHDRAW:
			Trade.apply_withdraw(state, m)
		Combat.TYPE_ATTACK:
			Combat.apply(state, m)  # legt das Ergebnis in m["kampf"] ab
		TYPE_QUEST:
			var me := state.players[m["player"]]
			me["actions_left"] -= QUEST_ACTION_COST
			Specs.add_xp(me, "cha+wil", 3)
			var q := Villages.quest_by_id(m["quest"])
			for item in q.get("want", {}):
				me["inv"][item] -= q["want"][item]
			for item in q.get("reward", {}):
				me["inv"][item] = mini(me["inv"][item] + q["reward"][item], state.carry_limit(m["player"]))
			me["quests"].append(m["quest"])
			var vkind: String = state.villages.get(m["target"], "")
			if vkind != "":
				Diplomacy.add_relation(state, m["player"], m["target"], vkind, Diplomacy.quest_points(state, m["player"]))
		TYPE_JOIN:
			state.players.append(GameState.make_player(state.players.size(), m["name"], _cell(m["pos"]), m.get("char", {})))
			state.reveal(state.players.size() - 1, _cell(m["pos"]))
		TYPE_END_TURN:
			_end_turn(state, int(m["player"]))


## Zufall fuers Sammeln: fest aus Kartenseed, Runde, Spieler, Ziel, Vorrat und
## uebrigen Aktionen (nicht aus der Zugliste), damit Host und Clients (und Wiederholungen) gleich wuerfeln.
static func harvest_rng(state: GameState, m: Dictionary) -> RandomNumberGenerator:
	var me := state.players[int(m["player"])]
	var target := str(m["target"])
	var key := "%d|%d|%d|%s|%s|%d|%d" % [int(state.settings.get("map", {}).get("seed", 0)), state.round_number,
		int(m["player"]), target, str(m["action"]), state.resource_amount(target, str(m["kind"])),
		int(me["actions_left"])]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	return rng


## Die Objektart steckt in der ID nicht drin, deshalb wird sie beim Erzeugen des
## Zugs mitgespeichert ("kind"), damit apply() ohne WorldObjects auskommt.
static func _apply_harvest(state: GameState, m: Dictionary) -> void:
	var me := state.players[m["player"]]
	var kind: String = m["kind"]
	var target: String = m["target"]
	me["actions_left"] -= ResourceConfig.ACTION_COST
	Specs.add_xp(me, "str+dex", 2 if m["action"] == ResourceConfig.ACT_FELL else 1)
	# Ertrag wuerfeln (auf allen Geraeten gleich, siehe harvest_rng). Eine
	# gewaehlte Sorte ("item", alte Zuege) zaehlt nicht mehr: Baeume geben zufaellig.
	var y := ResourceConfig.roll(m["action"], kind, state.season(), harvest_rng(state, m))
	# Begleiter-Faehigkeit: z. B. Hase +1 Kraeuter, Igel +1 Obst – nur wenn diese
	# Sorte gerade herauskam; Dachs +1 Stein beim Abbauen, Biber +1 Holz beim Faellen.
	var extra: Dictionary = Specs.ability(me)["yield"].get(m["action"], {})
	for item in extra:
		if y.has(item):
			y[item] = int(y[item]) + int(extra[item])
	var got := {}
	for item in y:
		var before_n: int = me["inv"][item]
		me["inv"][item] = mini(me["inv"][item] + y[item], state.carry_limit(m["player"]))
		got[item] = int(y[item])
		if me["inv"][item] - before_n < got[item]:
			got[item] = me["inv"][item] - before_n
	# Werkzeug (Werkstatt): +1 des ergiebigsten Rohstoffs, ohne Zufall.
	var bonus := Crafting.use_tool(state, int(m["player"]), str(m["action"]), y)
	if bonus != "":
		got[bonus] = int(got.get(bonus, 0)) + 1
	# Fuer die Anzeige (Schrift ueber dem Kopf): was wirklich dazukam.
	m["got"] = got
	if m["action"] == ResourceConfig.ACT_FELL:
		state.resources[target] = {"amount": 0, "since": state.round_number, "gone": true,
			"regrow": bool(m.get("regrow", false))}
		return
	var before := state.resource_amount(target, kind)
	var left := before - 1
	var gone: bool = left <= 0 and not ResourceConfig.regrows(kind)
	# Angefangenes Nachwachsen nicht verlieren: Teilfortschritt mitnehmen
	# (nur solange der Vorrat nicht schon voll war).
	var since := state.round_number
	var old: Dictionary = state.resources.get(target, {})
	if ResourceConfig.regrows(kind) and not old.is_empty() and not old["gone"] and before < ResourceConfig.stock(kind):
		since -= (state.round_number - int(old["since"])) % ResourceConfig.REGROW_ROUNDS
	state.resources[target] = {"amount": left, "since": since, "gone": gone}


static func _apply_tribe(state: GameState, m: Dictionary) -> void:
	var i: int = m["player"]
	var me := state.players[i]
	var target: String = m["target"]
	var kind: String = state.villages.get(target, "")
	match m["type"]:
		TYPE_GIFT:
			var item: String = m["item"]
			me["inv"][item] -= m["amount"]
			# Beduerfnis der Jahreszeit mitzaehlen
			var want := Diplomacy.need(state, kind)
			if want.has(item):
				var pid: String = me["id"]
				if not state.needs_done.has(pid):
					state.needs_done[pid] = {}
				var entry: Dictionary = state.needs_done[pid].get(target, {})
				if entry.get("key", "") != Diplomacy.need_key(state):
					entry = {"key": Diplomacy.need_key(state), "items": {}}
				entry["items"][item] = int(entry["items"].get(item, 0)) + m["amount"]
				state.needs_done[pid][target] = entry
			Diplomacy.add_relation(state, i, target, kind, m["points"])
			Specs.add_xp(me, "cha+wil", 1)
		TYPE_TRADE:
			var t: Dictionary = Diplomacy.trades(kind)[m["index"]]
			for item in t["give"]:
				me["inv"][item] -= int(t["give"][item])
			for item in t["get"]:
				me["inv"][item] = mini(me["inv"][item] + int(t["get"][item]), state.carry_limit(i))
			Diplomacy.add_relation(state, i, target, kind, Buildings.trade_points(me))  # Handelsplatz: doppelt
			Specs.add_xp(me, "cha+wil", 1)
		TYPE_PICKUP:
			var stock := Diplomacy.pending_stock(state, i, target, kind)
			for item in stock:
				me["inv"][item] = mini(me["inv"][item] + stock[item], state.carry_limit(i))
			state.alliances[me["id"]][target] = state.round_number
		TYPE_RECRUIT:
			var comp := {"species": Villages.species_of(kind), "village": target}
			if me.get("companion", {}).is_empty():
				me["companion"] = comp
			else:
				me["companion2"] = comp  # Wildnishueter Stufe 3
			Specs.add_xp(me, "cha+wil", 2)
			state.reveal(i, me["pos"])  # Sicht kann wachsen (Rabe, Fuchs, Eule)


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
##
## Nebel: Der Weg fuehrt nur durch erkundete Felder klug ans Ziel. Liegt das
## Ziel im Nebel, geht es bis zum Rand des Erkundeten klug und ab dort gerade
## (man weiss ja nicht, was kommt). Fuer die Vorschau kostet jedes Nebelfeld
## 1 Schritt (real = false); mit real = true zaehlen die echten Kosten und der
## Weg endet vor dem ersten unpassierbaren Nebelfeld ("blocked": true).
static func plan_route(state: GameState, map: HexMap, player: int, target: Vector2i, real: bool = false) -> Dictionary:
	var me := state.players[player]
	var start: Vector2i = me["pos"]
	if target == start or not map.is_walkable(target):
		return {}
	var true_cost := walk_cost(state, map)
	var occupied := state.occupied_cells(player)
	if occupied.has(target):
		return {}
	var known := func(c: Vector2i) -> int:
		return true_cost.call(c) if state.is_explored(player, c) else 0
	var blocked := false
	var path: Array[Vector2i] = []
	if state.is_explored(player, target):
		path = _find_known(map, start, target, occupied, known, true_cost)
	else:
		# Gerade Linie zum Ziel; der erkundete Anfang wird klug gelaufen.
		var line := Sight.line(start, target)
		var k := 1
		while k < line.size() and state.is_explored(player, line[k]):
			k += 1
		var entry := k - 1
		var head: Array[Vector2i] = []
		while entry > 0:
			head = _find_known(map, start, line[entry], occupied, known, true_cost)
			if not head.is_empty():
				break
			entry -= 1
		path = head
		for i in range(entry + 1, line.size()):
			var c: Vector2i = line[i]
			if not map.is_walkable(c):
				blocked = true
				break
			var explored := state.is_explored(player, c)
			if (explored or real) and true_cost.call(c) <= 0:
				if explored and not real:
					return {}  # bekanntes Hindernis auf der Linie
				blocked = true
				break
			path.append(c)
	if path.is_empty():
		return {"blocked": true} if blocked else {}
	var cost := true_cost
	if not real:
		cost = func(c: Vector2i) -> int:
			return true_cost.call(c) if state.is_explored(player, c) else 1
	var full := state.move_points(player)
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
	return {"path": path, "segments": segments, "turns": segments.size(), "cost": total, "blocked": blocked}


## Kluger Weg nur ueber erkundete Felder; geht das nicht, ueber alle.
## Erst mit allen Figuren als Hindernis, sonst ohne (dann zaehlen sie nur jetzt).
static func _find_known(map: HexMap, from: Vector2i, to: Vector2i, occupied: Array, known: Callable,
		true_cost: Callable) -> Array[Vector2i]:
	for cost in [known, true_cost]:
		var path := map.find_path(from, to, occupied, -1, cost)
		if path.is_empty():
			path = map.find_path(from, to, [], -1, cost)
		if not path.is_empty():
			return path
	var empty: Array[Vector2i] = []
	return empty


## Zuege fuer "zum Ziel laufen": im ersten Zug so weit es geht, und das Ziel
## merken, falls es nicht in diesem Zug erreicht wird. {"moves": [...]} oder {"error": ...}.
static func make_route_moves(state: GameState, map: HexMap, target: Vector2i) -> Dictionary:
	var plan := plan_route(state, map, state.current_player, target, true)
	var me := state.current()
	if plan.get("path", []).is_empty():
		if plan.get("blocked", false):
			if me.get("goal") != null:
				return {"moves": [make_set_goal(state, null)], "turns": 0, "blocked": true}
			return {"error": "Weg versperrt"}
		return {"error": "Feld nicht erreichbar"}
	var moves: Array[Dictionary] = []
	if plan["blocked"]:
		# Hindernis im Nebel: bis davor laufen, Ziel aufgeben.
		if me.get("goal") != null and not plan["segments"][0].is_empty():
			moves.append(make_set_goal(state, null))
	elif plan["turns"] > 1 and me.get("goal") != target:
		moves.append(make_set_goal(state, target))
	var seg: Array = plan["segments"][0]
	if not seg.is_empty():
		var p := []
		for c in seg:
			p.append([c.x, c.y])
		moves.append({"type": TYPE_MOVE, "player": state.current_player, "round": state.round_number,
			"path": p, "cost": map.path_cost(seg, walk_cost(state, map))})
	if moves.is_empty():
		return {"error": "Keine Schritte mehr – nächste Runde weiter"}
	return {"moves": moves, "turns": plan["turns"]}


const FEATURE_NAMES := {"combat": "Kampf", "building": "Bauen", "seasons": "Jahreszeiten"}


## Ist ein Modus-Feature an? (siehe GameModes; fehlt es, ist es aus)
static func has_feature(state: GameState, feature: String) -> bool:
	return bool(state.settings.get("features", {}).get(feature, false))


## Ist das Spiel vorbei? Liefert
##   {"over": bool, "winner": Spielerindex oder -1, "team": bool (alle gewinnen),
##    "draw": bool, "lost": bool (alle verlieren), "reason": String}
## Siegtyp "gegner" (Abenteuer) zusaetzlich "platz": {Spielerindex: Platz} (siehe _finish_placed).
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
			if int(best["score"]) >= target and not best["tie"]:
				res["over"] = true
				res["winner"] = best["index"]
				res["reason"] = "%s hat %d Ruf erreicht" % [winner_label(state, best["index"]), target]
			elif limit_reached:
				_finish_ranked(res, state, best, "meisten Ruf")
		"coop":
			var target := int(win.get("target", 6))
			var total := 0
			for p in state.players:
				total += GameModes.ruf(p)
			var end := GameModes.first_winter_end(int(state.settings.get("season_length", 0)))
			# Wintervorraete (DorfVorrat): so viele Doerfer muessen gedeckt sein (0 = alte Staende).
			var need_v := DorfVorrat.required(state)
			var have_v := DorfVorrat.covered_count(state)
			if total >= target and have_v >= need_v:
				res["over"] = true
				res["team"] = true
				if need_v > 0:
					res["reason"] = "Gemeinsam %d Aufträge erledigt und %d Dörfer versorgt – alle gewinnen!" % [target, need_v]
				else:
					res["reason"] = "Gemeinsam %d Aufträge erledigt – alle gewinnen!" % target
			elif (end > 0 and state.round_number > end) or limit_reached:
				res["over"] = true
				res["lost"] = true
				if need_v > 0:
					res["reason"] = "Der Winter ist vorbei – %d von %d Aufträgen, %d von %d Dörfern versorgt." % [mini(total, target), target, have_v, need_v]
				else:
					res["reason"] = "Der Winter ist vorbei – nur %d von %d Aufträgen geschafft." % [total, target]
		"gegner":
			# Vorbei, wenn alle Gegner besiegt sind (mindestens einer muss besiegt
			# worden sein, sonst endet eine Partie ohne Gegner sofort) oder beim
			# Rundenlimit. Ergebnis ist eine Platzierung nach Siegen (_finish_placed).
			var won := 0
			for p in state.players:
				won += GameModes.siege(p)
			if state.gegner.is_empty() and won > 0:
				_finish_placed(res, state, func(p): return GameModes.siege(p), "Alle Gegner besiegt")
			elif limit_reached:
				_finish_placed(res, state, func(p): return GameModes.siege(p), "Rundenlimit erreicht")
		_:
			# "points" und alle anderen mit Rundenlimit: Punkte entscheiden.
			if limit_reached:
				_finish_ranked(res, state, _best_player(state, func(p): return GameModes.points(p)), "meisten Punkte")
	return res


## Bester Spieler bzw. bestes Team (Teams zaehlen gemeinsam: Summe der Mitglieder).
## index = erstes Mitglied der besten Gruppe, score = deren Wert.
static func _best_player(state: GameState, score: Callable) -> Dictionary:
	var best := -1
	var best_score := 0
	var tie := false
	for i in state.players.size():
		var g := state.group(i)
		if g.min() != i:
			continue
		var a := 0
		for j in g:
			a += int(score.call(state.players[j]))
		if best < 0 or a > best_score:
			best = i
			best_score = a
			tie = false
		elif a == best_score:
			tie = true
	return {"index": maxi(0, best), "tie": tie, "score": best_score}


## Platzierung nach Wert (absteigend), Teams zaehlen gemeinsam: {Spielerindex: Platz}.
## Gleicher Wert = gleicher Platz, der naechste Platz zaehlt die Gruppen davor
## (z. B. 3, 3, 1 Siege -> Platz 1, 1, 3). Mitglieder eines Teams teilen den Platz.
static func placement(state: GameState, score: Callable) -> Dictionary:
	var groups := {}  # erstes Mitglied -> Wert der Gruppe
	for i in state.players.size():
		var g := state.group(i)
		if g.min() != i:
			continue
		var a := 0
		for j in g:
			a += int(score.call(state.players[j]))
		groups[i] = a
	var out := {}
	for i in state.players.size():
		var mine := int(groups[state.group(i).min()])
		var place := 1
		for k in groups:
			if int(groups[k]) > mine:
				place += 1
		out[i] = place
	return out


## Ende mit Platzierung: res["platz"] = {Spielerindex: Platz}. Steht genau eine
## Gruppe auf Platz 1, ist sie winner; teilen sich mehrere Platz 1, gewinnen sie
## gemeinsam (team = true, winner = erster davon, draw = false).
static func _finish_placed(res: Dictionary, state: GameState, score: Callable, lead: String) -> void:
	var platz := placement(state, score)
	res["over"] = true
	res["platz"] = platz
	var firsts := []
	for i in platz:
		if int(platz[i]) == 1 and state.group(i).min() == i:
			firsts.append(i)
	res["winner"] = int(firsts[0])
	res["team"] = firsts.size() > 1
	var names := []
	for i in firsts:
		names.append(winner_label(state, i))
	if firsts.size() > 1:
		res["reason"] = "%s – gemeinsam auf Platz 1: %s" % [lead, ", ".join(names)]
	else:
		res["reason"] = "%s – %s hat die meisten Siege" % [lead, names[0]]


## "Name" oder "Team A (Name, Name)".
static func winner_label(state: GameState, i: int) -> String:
	var g := state.group(i)
	if g.size() <= 1:
		return state.players[i]["name"]
	var names := []
	for j in g:
		names.append(state.players[j]["name"])
	return "Team %s (%s)" % [state.team_of(i), ", ".join(names)]


static func _finish_ranked(res: Dictionary, state: GameState, best: Dictionary, what: String) -> void:
	res["over"] = true
	if best["tie"]:
		res["draw"] = true
		res["reason"] = "Rundenlimit erreicht – Gleichstand"
	else:
		res["winner"] = best["index"]
		res["reason"] = "Rundenlimit erreicht – %s hat die %s" % [winner_label(state, best["index"]), what]


## Erkundet = schon einmal in Sichtweite gewesen (Nebel des Krieges, GameState.explored).
static func is_explored(state: GameState, player: int, cell: Vector2i) -> bool:
	return state.is_explored(player, cell)


## Liegt das Feld gerade in Erkundungsweite (aktueller Bestand sichtbar)?
static func in_explore_range(state: GameState, player: int, cell: Vector2i) -> bool:
	return state.visible_now(player).has(cell)


## Was ein Objekt fuer die Anzeige ist: "wood", "stone", "fish" oder "".
static func resource_icon(kind: String) -> String:
	if ResourceConfig.is_tree(kind):
		return "wood"
	if kind == ResourceConfig.KIND_STONE:
		return "stone"
	if kind == ResourceConfig.KIND_PUDDLE or Terrain.is_water(kind):
		return "fish"
	if kind == ResourceConfig.KIND_REEDS:
		return "reeds"
	return ""


## Was der Spieler ueber dieses Objekt weiss (fuer die Ressourcen-Pips).
## {} = nichts, sonst {"icon", "max", "filled", "known"} (known = aktueller Bestand bekannt).
static func resource_info(state: GameState, player: int, id: String, kind: String) -> Dictionary:
	return resource_info_seen(state, player, id, kind, state.visible_now(player))


## Wie resource_info, mit schon berechneter Sicht (visible_now), damit die
## Anzeige sie nicht fuer jedes Objekt neu ausrechnet. Ausserhalb der Sicht
## gilt der zuletzt gesehene Stand.
static func resource_info_seen(state: GameState, player: int, id: String, kind: String, vis: Dictionary) -> Dictionary:
	var icon := resource_icon(kind)
	if icon == "":
		return {}
	var cell := WorldObjects.id_cell(id)
	var near := vis.has(cell)
	if not near and (icon == "fish" and kind != ResourceConfig.KIND_PUDDLE or not is_explored(state, player, cell)):
		return {}
	if (state.is_gone(id) if near else state.remembered_gone(player, id)):
		return {}
	var full := ResourceConfig.stock(kind)
	var amount := state.resource_amount(id, kind) if near else state.remembered_amount(player, id, kind)
	return {"icon": icon, "max": full, "filled": amount, "known": near}


## Sorten, die man an diesem Objekt gerade sammeln kann (Jahreszeit).
static func collect_items(state: GameState, kind: String) -> Array:
	if not ResourceConfig.action_fits(ResourceConfig.ACT_COLLECT, kind):
		return []
	return ResourceConfig.yields(ResourceConfig.ACT_COLLECT, kind, state.season()).keys()


## Menue-Eintrag fuer Werkzeug ("tool") oder Fahrzeug ("vehicle") herstellen.
static func _craft_entry(state: GameState, player: int, my_turn: bool, not_turn: String, field: String, id: String, text: String, move: Dictionary) -> Dictionary:
	var e := {"id": "craft_" + id, "action": "craft", "item": field, "target": id,
		"text": text, "enabled": false, "reason": ""}
	if not my_turn:
		e["reason"] = not_turn
	else:
		e["reason"] = validate(state, null, move)
		e["enabled"] = e["reason"] == ""
	return e


## Menue-Eintraege "Fuer das Dorf bauen" (ein Eintrag je moegliches Projekt,
## bei laufendem Projekt nur dieses). Beitrag: erster fehlender Rohstoff, den der
## Spieler hat, in der Menge, die passt.
static func _project_entries(state: GameState, map: HexMap, objects: WorldObjects, player: int, my_turn: bool, not_turn: String, village: String, kind: String) -> Array:
	var out: Array = []
	if not has_feature(state, "building"):
		return out
	var entry := Projects.active(state, village)
	var ids: Array = [str(entry["project"])] if not entry.is_empty() else Projects.for_kind(kind)
	var me := state.players[player]
	for pid in ids:
		var cur := entry if not entry.is_empty() else {"project": pid, "contrib": {}}
		var rest := Projects.remaining(state, village, cur)
		var item := ""
		var amount := 1
		for it in rest:
			if item == "":
				item = it  # Ersatz: fehlt alles, steht der Grund fuer den ersten
			if int(me["inv"].get(it, 0)) > 0:
				item = it
				amount = mini(int(me["inv"][it]), int(rest[it]))
				break
		var e := {"id": "project_" + pid, "action": "project", "item": item, "target": village,
			"project": pid, "amount": amount,
			"text": "Für das Dorf bauen (%s)" % Projects.info(pid)["name"], "enabled": false, "reason": ""}
		if not my_turn:
			e["reason"] = not_turn
		elif item == "":
			e["reason"] = "Das Projekt ist schon bezahlt"
		else:
			e["reason"] = validate(state, map, Projects.make_contribute(state, village, item, amount, pid), objects)
			e["enabled"] = e["reason"] == ""
		out.append(e)
	return out


## Menue-Eintrag "Fuer den Winter einlagern" (nur Koop, {} sonst): erster fehlender
## Rohstoff, den der Spieler hat, in der Menge, die passt. Eintrag:
## {"id": "vorrat", "action": "vorrat", "item", "target": Dorf-ID, "amount", ...}
static func _vorrat_entry(state: GameState, map: HexMap, player: int, my_turn: bool, not_turn: String, village: String) -> Dictionary:
	if not DorfVorrat.is_on(state) or not state.villages.has(village):
		return {}
	var rest := DorfVorrat.missing(state, village)
	var me := state.players[player]
	var item := ""
	var amount := 1
	for it in rest:
		if item == "":
			item = it
		if int(me["inv"].get(it, 0)) > 0:
			item = it
			amount = mini(int(me["inv"][it]), int(rest[it]))
			break
	var e := {"id": "vorrat", "action": "vorrat", "item": item, "target": village, "amount": amount,
		"text": "Für den Winter einlagern", "enabled": false, "reason": ""}
	if rest.is_empty():
		e["reason"] = "Der Wintervorrat ist voll"
	elif not my_turn:
		e["reason"] = not_turn
	else:
		e["text"] = "Für den Winter einlagern (%s)" % Villages.items_text({item: amount})
		e["reason"] = validate(state, map, DorfVorrat.make_store(state, village, item, amount))
		e["enabled"] = e["reason"] == ""
	return e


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
	# Hinlaufen (nicht auf ein Dorf: das besucht man vom Nachbarfeld aus)
	if map.is_walkable(cell) and cell != me["pos"] and not is_village_cell(state, cell):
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
	# Gebaeude im eigenen Lager (nur mit Feature "building").
	if cell == me["camp"] and has_feature(state, "building"):
		for id in Buildings.ORDER:
			var b := Buildings.info(id)
			var e := {"id": "build_" + id, "action": "build", "item": "", "target": id,
				"text": "Bauen: %s (%s)" % [b["name"], Buildings.cost_text(id)], "enabled": false, "reason": ""}
			if not my_turn:
				e["reason"] = not_turn
			else:
				e["reason"] = Buildings.validate(state, Buildings.make_build(state, id), player)
				e["enabled"] = e["reason"] == ""
			out.append(e)
		# Werkzeuge und Fahrzeuge (nur mit Werkstatt im Menue).
		if Buildings.owned(me).has(Buildings.WERKSTATT):
			for id in Crafting.ORDER:
				out.append(_craft_entry(state, player, my_turn, not_turn, "tool", id,
					"Werkzeug: %s (%s)" % [Crafting.info(id)["name"], Crafting.cost_text(id)], Crafting.make_craft(state, id)))
			for id in Vehicles.ORDER:
				out.append(_craft_entry(state, player, my_turn, not_turn, "vehicle", id,
					"Fahrzeug: %s (%s)" % [Vehicles.info(id)["name"], Vehicles.cost_text(id)], Vehicles.make_craft(state, id)))
		# Ausruestung (nur mit Kampf): Speer braucht die Werkstatt (Grund im Eintrag).
		if has_feature(state, "combat"):
			for id in Equipment.ORDER:
				out.append(_craft_entry(state, player, my_turn, not_turn, "gear", id,
					"Ausrüstung: %s (%s)" % [Equipment.info(id)["name"], Equipment.cost_text(id)], Equipment.make_craft(state, id)))
	# Angriff auf einen erkundeten Gegner auf diesem Feld (nur mit Feature "combat").
	if has_feature(state, "combat"):
		var foe := Combat.enemy_at(state, cell)
		if foe != "" and state.is_explored(player, cell):
			var e := {"id": "attack", "action": Combat.TYPE_ATTACK, "item": "", "target": foe,
				"text": "Angreifen (%s)" % Combat.info(str(state.gegner[foe]["kind"])).get("name", "Gegner"),
				"enabled": false, "reason": ""}
			if not my_turn:
				e["reason"] = not_turn
			else:
				e["reason"] = validate(state, map, Combat.make_attack(state, foe))
				e["enabled"] = e["reason"] == ""
			out.append(e)
	if objects == null:
		return out
	# Abbauen je Objekt auf dem Feld (Fischgrund auch vom Ufer aus). Jedes
	# Objekt einzeln mit seiner Sorte, damit z. B. Stein UND Erzader auf einem
	# Feld oder Baum UND Kraeuter beide im Menue stehen.
	var seen := {}
	for id in objects.ids_at(cell):
		var kind := objects.kind(id)
		if Sites.is_site(kind):
			if not Sites.is_known(state, player, id, kind):
				continue
			var e := {"id": "investigate", "action": ACT_INVESTIGATE, "item": "", "target": id,
				"text": "Untersuchen (%s)" % Sites.site_name(kind), "enabled": false, "reason": ""}
			if state.sites.has(id):
				e["reason"] = "Schon untersucht"
			elif not my_turn:
				e["reason"] = not_turn
			else:
				var plan := make_investigate_at(state, map, objects, cell)
				e["reason"] = plan.get("error", "")
				e["enabled"] = e["reason"] == ""
			out.append(e)
			continue
		if Villages.is_village(kind):
			var v := {"id": "village", "action": "village", "item": "", "target": id,
				"text": "Dorf besuchen (%s)" % Villages.animal(kind).get("village", "Dorf"), "enabled": true, "reason": ""}
			out.append(v)
			out.append_array(_project_entries(state, map, objects, player, my_turn, not_turn, id, kind))
			var vorrat := _vorrat_entry(state, map, player, my_turn, not_turn, id)
			if not vorrat.is_empty():
				out.append(vorrat)
			continue
		for action in [ResourceConfig.ACT_COLLECT, ResourceConfig.ACT_FELL, ResourceConfig.ACT_MINE, ResourceConfig.ACT_FISH]:
			if not ResourceConfig.action_fits(action, kind):
				continue
			# Sorten dieses Objekts: Sammeln je nach Jahreszeit, Abbauen/Fischen
			# was es hergibt (Stein, Erz, Seltenes, Fisch), Faellen ohne Sorte.
			var items: Array = [""]
			var hint := ""
			if action == ResourceConfig.ACT_COLLECT:
				# Keine Sortenwahl mehr: der Ertrag wird gewuerfelt.
				var possible := collect_items(state, kind)
				var names: Array = []
				for it in possible:
					names.append(ResourceConfig.ITEM_NAMES.get(it, it))
				hint = "/".join(names)
				if possible.is_empty():
					if not seen.has("collect_none"):
						seen["collect_none"] = true
						out.append({"id": "collect", "action": action, "item": "", "target": id,
							"text": "Sammeln", "enabled": false, "reason": "Jetzt gibt es hier nichts zu sammeln"})
					continue
			elif action == ResourceConfig.ACT_MINE or action == ResourceConfig.ACT_FISH:
				items = ResourceConfig.yields(action, kind, state.season()).keys()
			for item in items:
				var key: String = action + "_" + item + "_" + hint
				if seen.has(key):
					continue  # gleiche Aktion+Sorte nur einmal (z. B. zwei Baeume)
				seen[key] = true
				var text: String = ACTION_TEXT[action]
				if item != "":
					text += " ▸ " + ResourceConfig.ITEM_NAMES.get(item, item)
				elif hint != "":
					text += " ▸ " + hint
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
	return state.move_points(player)


static func carry_limit(state: GameState, player: int) -> int:
	return state.carry_limit(player)


static func sight_range(state: GameState, player: int) -> int:
	return state.sight_range(player)


## Erkundungsweite = Sichtweite: dort sieht man den aktuellen Bestand der
## Rohstoffe (Hoehen verdecken, siehe Sight).
static func explore_range(state: GameState, player: int) -> int:
	return state.sight_range(player)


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
	for key in ["action", "target", "kind", "name", "quest", "item", "offer", "give_map", "want_map", "pair", "attr", "spec", "building", "tool", "vehicle", "gear", "village", "project"]:
		if move.has(key):
			m[key] = str(move[key])
	if move.has("pos"):
		var c := _cell(move["pos"])
		m["pos"] = [c.x, c.y]
	for key in ["give", "want"]:
		if move.has(key) and move[key] is Dictionary:
			var items := {}
			for item in move[key]:
				items[str(item)] = int(move[key][item])
			m[key] = items
	for key in ["cost", "amount", "points", "index", "to", "from"]:
		if move.has(key):
			m[key] = int(move[key])
	if move.has("regrow"):
		m["regrow"] = bool(move["regrow"])
	if move.has("accept"):
		m["accept"] = bool(move["accept"])
	if move.has("char") and move["char"] is Dictionary:
		m["char"] = Attributes.normalize_char(move["char"])
	if move.has("cost"):
		m["cost"] = int(move["cost"])
	if move.has("kampf"):
		m["kampf"] = Combat.normalize_result(move["kampf"])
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

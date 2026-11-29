extends SceneTree
## Tests fuer die reine Spiellogik (ohne Grafik). Ausfuehren mit:
##   godot --headless --path asynk-rpg -s res://tests/test_rules.gd
## Beendet sich mit Code 0, wenn alles passt, sonst 1.

var _failures := 0
var _checks := 0


func _init() -> void:
	test_pathfinding()
	test_move_and_turn_order()
	test_invalid_moves()
	test_serialization_and_replay()
	test_harvest()
	test_harvest_limits_and_regrow()
	test_reachable()
	test_simple_ai()
	test_join()
	test_terrain_and_seasons()
	test_water_rules()
	test_map_gen()
	test_villages()
	test_web_server()
	test_ui_scale()
	test_attributes()
	test_routes()
	test_exploration()
	test_resource_pips()
	test_actions_and_collect_item()
	test_modes()
	print("%d Checks, %d Fehler" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func check(cond: bool, what: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("FEHLER: ", what)


## Kleine Karte: Rechteck 0..5 x 0..5 ohne das Feld (2,2).
func small_map() -> HexMap:
	var cells := []
	for x in 6:
		for y in 6:
			if Vector2i(x, y) != Vector2i(2, 2):
				cells.append(Vector2i(x, y))
	return HexMap.from_cells(cells)


func new_state() -> GameState:
	return GameState.new_game(["A", "B"], [Vector2i(0, 0), Vector2i(5, 5)], GameRules.STEPS_PER_TURN, "test")


func test_pathfinding() -> void:
	var m := small_map()
	var p := m.find_path(Vector2i(0, 0), Vector2i(3, 3))
	check(p.size() == 3 or p.size() == 4, "Weg (0,0)->(3,3) hat sinnvolle Laenge: %s" % [p])
	check(not p.has(Vector2i(2, 2)), "Weg meidet Loch (2,2)")
	check(p[-1] == Vector2i(3, 3), "Weg endet am Ziel")
	var prev := Vector2i(0, 0)
	for c in p:
		check(m.are_neighbors(prev, c), "Schritte sind Nachbarn")
		prev = c
	check(m.find_path(Vector2i(0, 0), Vector2i(9, 9)).is_empty(), "Kein Weg ausserhalb der Karte")
	check(m.find_path(Vector2i(0, 0), Vector2i(1, 0), [Vector2i(1, 0)]).is_empty(), "Besetztes Ziel nicht erreichbar")
	check(m.find_path(Vector2i(0, 0), Vector2i(5, 5), [], 2).is_empty(), "max_steps begrenzt die Suche")


func test_move_and_turn_order() -> void:
	var m := small_map()
	var s := new_state()
	check(s.current_player == 0 and s.current()["steps_left"] == 4, "A beginnt mit 4 Schritten")
	var mv := GameRules.make_move_to(s, m, Vector2i(2, 0))
	check(not mv.is_empty(), "A kann 2 Felder weit gehen")
	check(GameRules.validate(s, m, mv) == "", "Zug ist gueltig")
	GameRules.apply(s, mv)
	check(s.players[0]["pos"] == Vector2i(2, 0), "A steht auf (2,0)")
	check(s.players[0]["steps_left"] == 2, "A hat noch 2 Schritte")
	check(GameRules.make_move_to(s, m, Vector2i(5, 0)).is_empty(), "3 Felder geht nicht mehr")
	GameRules.apply(s, GameRules.make_end_turn(s))
	check(s.current_player == 1 and s.round_number == 1, "B ist dran, noch Runde 1")
	check(s.players[1]["steps_left"] == 4 and s.players[0]["steps_left"] == 0, "Schritte wurden weitergegeben")
	GameRules.apply(s, GameRules.make_end_turn(s))
	check(s.current_player == 0 and s.round_number == 2, "Wieder A, Runde 2")
	check(s.history.size() == 3, "3 Zuege im Verlauf")


func test_invalid_moves() -> void:
	var m := small_map()
	var s := new_state()
	var wrong_player := {"type": "end_turn", "player": 1, "round": 1}
	check(GameRules.validate(s, m, wrong_player) != "", "B darf nicht ziehen, wenn A dran ist")
	var jump := {"type": "move", "player": 0, "round": 1, "path": [[3, 0]]}
	check(GameRules.validate(s, m, jump) != "", "Springen ist verboten")
	var hole := {"type": "move", "player": 0, "round": 1, "path": [[1, 1], [2, 2]]}
	check(GameRules.validate(s, m, hole) != "", "Loch ist nicht begehbar")
	var too_far := {"type": "move", "player": 0, "round": 1, "path": [[1, 0], [2, 0], [3, 0], [4, 0], [5, 0]]}
	check(GameRules.validate(s, m, too_far) != "", "Mehr als 4 Schritte verboten")
	var old_round := {"type": "end_turn", "player": 0, "round": 7}
	check(GameRules.validate(s, m, old_round) != "", "Zug aus falscher Runde verboten")
	s.players[1]["pos"] = Vector2i(1, 0)
	var onto := {"type": "move", "player": 0, "round": 1, "path": [[1, 0]]}
	check(GameRules.validate(s, m, onto) != "", "Feld mit Figur ist besetzt")


func test_serialization_and_replay() -> void:
	var m := small_map()
	var s := new_state()
	var start_json := s.to_json()
	GameRules.apply(s, GameRules.make_move_to(s, m, Vector2i(1, 1)))
	GameRules.apply(s, GameRules.make_end_turn(s))
	GameRules.apply(s, GameRules.make_move_to(s, m, Vector2i(4, 4)))

	# Rundreise durch JSON-Text, wie spaeter ueber eine Drive-Datei.
	var text := s.to_json()
	var back := GameState.from_json(text)
	check(back != null, "JSON laesst sich wieder einlesen")
	check(back.to_dict() == s.to_dict(), "Spielstand ueberlebt JSON unveraendert")
	check(back.players[1]["pos"] == Vector2i(4, 4), "Position korrekt gelesen")

	# Nur die Zugliste verschicken und auf dem Startstand nachspielen.
	var moves = JSON.parse_string(JSON.stringify(s.history))
	var replayed := GameState.from_json(start_json)
	check(GameRules.replay(replayed, m, moves) == "", "Zuege lassen sich nachspielen")
	check(replayed.to_dict() == s.to_dict(), "Nachgespielter Stand ist identisch")
	check(GameRules.replay(GameState.from_json(start_json), m, [moves[2]]) != "", "Zug in falscher Reihenfolge wird abgelehnt")


## Objekte auf der kleinen Karte: Apfelbaum + Stein auf (1,0), Pfuetze auf (0,1).
func small_objects() -> WorldObjects:
	return WorldObjects.from_dict({
		"1,0,L": ResourceConfig.KIND_TREE_APPLE,
		"1,0,R": ResourceConfig.KIND_STONE,
		"0,1,T": ResourceConfig.KIND_PUDDLE,
	})


func run_action(s: GameState, m: HexMap, o: WorldObjects, cell: Vector2i, action: String) -> String:
	var plan := GameRules.make_action_at(s, m, o, cell, action)
	if plan.has("error"):
		return plan["error"]
	for mv in plan["moves"]:
		var err := GameRules.validate(s, m, mv, o)
		if err != "":
			return err
		GameRules.apply(s, mv)
	return ""


func test_harvest() -> void:
	var m := small_map()
	var o := small_objects()
	var s := new_state()
	# Hinlaufen (1 Schritt) + Sammeln (1 Schritt) am Apfelbaum.
	check(run_action(s, m, o, Vector2i(1, 0), ResourceConfig.ACT_COLLECT) == "", "Sammeln am Apfelbaum geht")
	var inv: Dictionary = s.current()["inv"]
	check(inv[ResourceConfig.AESTE] == 1 and inv[ResourceConfig.OBST] == 1, "Sammeln gibt Ast + Obst")
	check(s.current()["steps_left"] == 2, "Laufen + Sammeln kostet 2 Schritte")
	check(s.resource_amount("1,0,L", ResourceConfig.KIND_TREE_APPLE) == 2, "Vorrat sinkt auf 2")
	# Stein abbauen auf demselben Feld (kein Laufen).
	check(run_action(s, m, o, Vector2i(1, 0), ResourceConfig.ACT_MINE) == "", "Mine geht")
	check(s.current()["inv"][ResourceConfig.STEIN] == 1, "Mine gibt Stein")
	# Faellen: Holz, Baum weg.
	check(run_action(s, m, o, Vector2i(1, 0), ResourceConfig.ACT_FELL) == "", "Faellen geht")
	check(s.current()["inv"][ResourceConfig.HOLZ] == ResourceConfig.FELL_WOOD, "Faellen gibt Holz")
	check(s.is_gone("1,0,L"), "Baum ist nach dem Faellen weg")
	check(run_action(s, m, o, Vector2i(1, 0), ResourceConfig.ACT_COLLECT) != "", "Gefaellter Baum: kein Sammeln mehr")
	check(s.current()["steps_left"] == 0, "Alle Schritte verbraucht")
	# Falsche Faehigkeit / leeres Feld
	var s2 := new_state()
	check(run_action(s2, m, o, Vector2i(0, 1), ResourceConfig.ACT_MINE) != "", "Keine Steine auf der Pfuetze")
	check(run_action(s2, m, o, Vector2i(3, 3), ResourceConfig.ACT_COLLECT) != "", "Nichts zu sammeln auf leerem Feld")
	check(run_action(s2, m, o, Vector2i(0, 1), ResourceConfig.ACT_FISH) == "", "Fischen auf Pfuetze geht")
	check(run_action(s2, m, o, Vector2i(0, 1), ResourceConfig.ACT_FISH) != "", "Pfuetze ist nach 1 Fisch leer")
	# Gefaelschter Zug: falsche Objektart
	var fake := {"type": GameRules.TYPE_HARVEST, "player": 0, "round": 1, "action": ResourceConfig.ACT_MINE,
		"target": "0,0,L", "kind": ResourceConfig.KIND_STONE}
	check(GameRules.validate(new_state(), m, fake, o) != "", "Abbau ohne Objekt wird abgelehnt")
	# Spielstand mit Rohstoffen ueberlebt JSON
	var copy := GameState.from_json(s.to_json())
	check(copy.is_gone("1,0,L") and copy.players[0]["inv"][ResourceConfig.HOLZ] == ResourceConfig.FELL_WOOD,
		"Rohstoffe und Vorrat werden gespeichert")
	var old_save := GameState.from_dict({"players": [{"id": "p1", "name": "A", "pos": [0, 0], "steps_left": 4}]})
	check(old_save.players[0]["inv"][ResourceConfig.HOLZ] == 0, "Alter Spielstand ohne Inventar laedt")


func end_turns(s: GameState, n: int) -> void:
	for i in n:
		GameRules.apply(s, GameRules.make_end_turn(s))


func test_harvest_limits_and_regrow() -> void:
	var m := small_map()
	var o := small_objects()
	var s := new_state()
	# Stein 3x abbauen -> weg, waechst nicht nach.
	s.players[0]["pos"] = Vector2i(1, 0)
	for i in 3:
		s.players[0]["steps_left"] = 4
		check(run_action(s, m, o, Vector2i(1, 0), ResourceConfig.ACT_MINE) == "", "Stein abbauen %d" % (i + 1))
	check(s.is_gone("1,0,R"), "Leerer Steinhaufen verschwindet")
	end_turns(s, 2 * ResourceConfig.REGROW_ROUNDS * 2)
	check(s.is_gone("1,0,R"), "Stein waechst nicht nach")
	# Baum leer sammeln, dann waechst er nach.
	var t := new_state()
	t.players[0]["pos"] = Vector2i(1, 0)
	for i in 3:
		t.players[0]["steps_left"] = 4
		run_action(t, m, o, Vector2i(1, 0), ResourceConfig.ACT_COLLECT)
	check(t.resource_amount("1,0,L", ResourceConfig.KIND_TREE_APPLE) == 0, "Baum leer gesammelt")
	check(run_action(t, m, o, Vector2i(1, 0), ResourceConfig.ACT_COLLECT) != "", "Leerer Baum: nichts zu sammeln")
	end_turns(t, 2 * ResourceConfig.REGROW_ROUNDS)  # 2 Spieler -> REGROW_ROUNDS Runden
	check(t.resource_amount("1,0,L", ResourceConfig.KIND_TREE_APPLE) == 1, "Baum waechst nach %d Runden um 1 nach" % ResourceConfig.REGROW_ROUNDS)
	end_turns(t, 2 * ResourceConfig.REGROW_ROUNDS * 10)
	check(t.resource_amount("1,0,L", ResourceConfig.KIND_TREE_APPLE) == 3, "Nachwachsen hoert beim Startvorrat auf")
	# Tragegrenze
	var u := new_state()
	u.players[0]["pos"] = Vector2i(1, 0)
	u.players[0]["inv"][ResourceConfig.STEIN] = ResourceConfig.CARRY_LIMIT
	check(run_action(u, m, o, Vector2i(1, 0), ResourceConfig.ACT_MINE).begins_with("Du kannst nicht mehr tragen"), "Tragegrenze greift")
	u.players[0]["inv"][ResourceConfig.AESTE] = ResourceConfig.CARRY_LIMIT
	check(run_action(u, m, o, Vector2i(1, 0), ResourceConfig.ACT_COLLECT) == "", "Sammeln geht, solange Obst noch Platz hat")
	check(u.players[0]["inv"][ResourceConfig.AESTE] == ResourceConfig.CARRY_LIMIT, "Aeste bleiben bei der Grenze")


func test_reachable() -> void:
	var m := small_map()
	var cells := m.reachable(Vector2i(0, 0), [], 1)
	check(cells[0] == Vector2i(0, 0), "reachable: Startfeld zuerst")
	check(cells.size() == 1 + m.neighbors(Vector2i(0, 0)).size(), "reachable(1): Start + Nachbarn")
	check(not m.reachable(Vector2i(0, 0)).has(Vector2i(2, 2)), "reachable: Loch ist nicht dabei")
	check(m.reachable(Vector2i(0, 0)).size() == m.cell_count(), "reachable: ganze Karte zusammenhaengend")


func test_simple_ai() -> void:
	var m := small_map()
	var o := small_objects()
	var s := new_state()
	# Die KI spielt einen ganzen Zug: sammelt, bis die Schritte alle sind.
	var rounds := 0
	while rounds < 10:
		rounds += 1
		var moves := SimpleAI.next_moves(s, m, o)
		if moves.is_empty():
			break
		for mv in moves:
			check(GameRules.validate(s, m, mv, o) == "", "KI-Zug ist gueltig: %s" % mv)
			check(mv.get("action", "") != ResourceConfig.ACT_FELL, "KI faellt keine Baeume")
			GameRules.apply(s, mv)
	check(s.current()["steps_left"] < ResourceConfig.ACTION_STEP_COST, "KI hat ihre Schritte genutzt")
	var total := 0
	for item in s.current()["inv"]:
		total += s.current()["inv"][item]
	check(total > 0, "KI hat etwas gesammelt (%d)" % total)
	for id in s.resources:
		check(not s.resources[id]["gone"] or o.kind(id) == ResourceConfig.KIND_STONE or o.kind(id) == ResourceConfig.KIND_PUDDLE,
			"KI hat keinen Baum gefaellt (%s)" % id)
	# Nichts in Reichweite: leere Liste
	var lonely := GameState.new_game(["A", "B"], [Vector2i(5, 0), Vector2i(5, 5)], GameRules.STEPS_PER_TURN, "test")
	var nothing := WorldObjects.from_dict({})
	check(SimpleAI.next_moves(lonely, m, nothing).is_empty(), "KI ohne Rohstoffe: Zug beenden")


func test_join() -> void:
	var m := small_map()
	var s := new_state()
	var join := GameRules.make_join(s, "Neu", Vector2i(3, 3))
	check(GameRules.validate(s, m, join) == "", "Neuer Spieler darf einsteigen")
	GameRules.apply(s, join)
	check(s.players.size() == 3 and s.players[2]["name"] == "Neu" and s.players[2]["pos"] == Vector2i(3, 3), "Neuer Spieler am Ende")
	check(GameRules.validate(s, m, GameRules.make_join(s, "X", Vector2i(3, 3))) != "", "Besetztes Startfeld abgelehnt")
	check(GameRules.validate(s, m, GameRules.make_join(s, "", Vector2i(4, 4))) != "", "Leerer Name abgelehnt")
	check(GameState.from_json(s.to_json()).players.size() == 3, "Neuer Spieler ueberlebt JSON")


func test_terrain_and_seasons() -> void:
	check(Terrain.season_for(1, 10) == Terrain.SPRING and Terrain.season_for(11, 10) == Terrain.SUMMER, "Fruehling, dann Sommer")
	check(Terrain.season_for(31, 10) == Terrain.WINTER and Terrain.season_for(41, 10) == Terrain.SPRING, "Winter, dann wieder Fruehling")
	check(Terrain.year_for(41, 10) == 1, "Nach 4 Jahreszeiten: Jahr 2")
	check(Terrain.season_for(5, 0) == -1, "Ohne Laenge keine Jahreszeiten")
	check(Terrain.move_cost(Terrain.RIVER, Terrain.SPRING, 0) == 2, "Fluss kostet 2")
	check(Terrain.move_cost(Terrain.LAKE, Terrain.SUMMER, 0) == 3, "See im Sommer: schwimmen (3)")
	check(Terrain.move_cost(Terrain.LAKE, Terrain.AUTUMN, 0) == 0, "See im Herbst: zu kalt")
	check(Terrain.move_cost(Terrain.DEEP, Terrain.SUMMER, 0) == 0, "Tiefes Meer nie")
	check(Terrain.move_cost(Terrain.POND, Terrain.WINTER, 0) == 1, "Milder Winter: Teich gefroren")
	check(Terrain.move_cost(Terrain.LAKE, Terrain.WINTER, 0) == 0, "Milder Winter: See offen")
	check(Terrain.move_cost(Terrain.LAKE, Terrain.WINTER, 1) == 1, "Normaler Winter: See gefroren")
	check(Terrain.move_cost(Terrain.SHALLOW, Terrain.WINTER, 2) == 1, "Harter Winter: seichtes Meer gefroren")
	check(Terrain.move_cost(Terrain.OCEAN, Terrain.WINTER, 2) == 0, "Ozean friert nie")
	var w1 := Terrain.winter_level_for(5, 0)
	check(w1 == Terrain.winter_level_for(5, 0), "Winterhaerte ist aus dem Seed reproduzierbar")
	# Sammeln je Jahreszeit
	var m := small_map()
	var o := small_objects()
	for case in [[1, ResourceConfig.LAUB], [11, ResourceConfig.OBST], [21, ResourceConfig.LAUB], [31, ""]]:
		var s := GameState.new_game(["A", "B"], [Vector2i(1, 0), Vector2i(5, 5)], GameRules.STEPS_PER_TURN, "t",
			{"season_length": 10})
		s.round_number = case[0]
		for mv in s.history:
			pass
		check(run_action(s, m, o, Vector2i(1, 0), ResourceConfig.ACT_COLLECT) == "", "Sammeln in Runde %d" % case[0])
		var inv: Dictionary = s.current()["inv"]
		check(inv[ResourceConfig.AESTE] == 1, "Immer ein Ast (Runde %d)" % case[0])
		var extra := 0
		for item in [ResourceConfig.LAUB, ResourceConfig.OBST]:
			extra += inv[item]
		if case[1] == "":
			check(extra == 0, "Winter: nur Aeste")
		else:
			check(inv[case[1]] == 1, "Runde %d gibt %s" % [case[0], case[1]])


## Karte: Reihe Wiese - Fluss - Wiese, darunter ein See.
func water_map() -> HexMap:
	var types := {}
	for x in 6:
		for y in 6:
			types[Vector2i(x, y)] = Terrain.GRASS
	types[Vector2i(2, 0)] = Terrain.RIVER
	types[Vector2i(3, 3)] = Terrain.LAKE
	types[Vector2i(5, 5)] = Terrain.DEEP
	return HexMap.from_types(types)


func test_water_rules() -> void:
	var m := water_map()
	var o := WorldObjects.from_dict({"3,3,W": Terrain.LAKE})
	# Fluss kostet 2 Schritte
	var s := GameState.new_game(["A", "B"], [Vector2i(1, 0), Vector2i(0, 5)], GameRules.STEPS_PER_TURN, "t", {"season_length": 10})
	var mv := GameRules.make_move_to(s, m, Vector2i(2, 0))
	check(not mv.is_empty() and mv["cost"] == 2, "Weg in den Fluss kostet 2")
	GameRules.apply(s, mv)
	check(s.current()["steps_left"] == GameRules.STEPS_PER_TURN - 2, "2 Schritte abgezogen")
	var fake := mv.duplicate()
	fake["cost"] = 1
	var s2 := GameState.new_game(["A", "B"], [Vector2i(1, 0), Vector2i(0, 5)], GameRules.STEPS_PER_TURN, "t", {"season_length": 10})
	check(GameRules.validate(s2, m, fake) != "", "Gefaelschte Schrittkosten abgelehnt")
	# See im Fruehling nicht betretbar, im Sommer schwimmend
	var spring := GameState.new_game(["A", "B"], [Vector2i(3, 2), Vector2i(0, 5)], GameRules.STEPS_PER_TURN, "t", {"season_length": 10})
	check(GameRules.make_move_to(spring, m, Vector2i(3, 3)).is_empty(), "Fruehling: kein Schwimmen")
	var summer := spring.duplicate_state()
	summer.round_number = 11
	var swim := GameRules.make_move_to(summer, m, Vector2i(3, 3))
	check(not swim.is_empty() and swim["cost"] == Terrain.SWIM_COST, "Sommer: Schwimmen kostet 3")
	# Fischen vom Ufer (Nachbarfeld), ohne Hinlaufen
	var plan := GameRules.make_action_at(spring, m, o, Vector2i(3, 3), ResourceConfig.ACT_FISH)
	check(not plan.has("error") and plan["moves"].size() == 1, "Fischen vom Ufer aus: nur der Abbau-Zug")
	for x in plan.get("moves", []):
		GameRules.apply(spring, x)
	check(spring.current()["inv"][ResourceConfig.FISCH] == 1, "Fisch aus dem See")
	# Von weiter weg: erst ans Ufer laufen
	var far := GameState.new_game(["A", "B"], [Vector2i(0, 3), Vector2i(0, 5)], GameRules.STEPS_PER_TURN, "t", {"season_length": 10})
	plan = GameRules.make_action_at(far, m, o, Vector2i(3, 3), ResourceConfig.ACT_FISH)
	check(not plan.has("error") and plan["moves"].size() == 2, "Erst ans Ufer laufen, dann fischen")
	if not plan.has("error"):
		var walk_end := GameRules.path_cells(plan["moves"][0])[-1]
		check(m.are_neighbors(walk_end, Vector2i(3, 3)), "Ziel ist ein Uferfeld")
	# Zugefroren: kein Fischen (normaler oder harter Winter friert Seen)
	var winter := GameState.new_game(["A", "B"], [Vector2i(3, 2), Vector2i(0, 5)], GameRules.STEPS_PER_TURN, "t",
		{"season_length": 10, "map": {"seed": _seed_with_winter(1)}})
	winter.round_number = 31
	check(winter.winter_level() >= 1, "Testwinter ist mindestens normal")
	check(GameRules.make_action_at(winter, m, o, Vector2i(3, 3), ResourceConfig.ACT_FISH).has("error"), "Gefrorener See: kein Fisch")
	check(not GameRules.make_move_to(winter, m, Vector2i(3, 3)).is_empty(), "Uebers Eis laufen geht")


func _seed_with_winter(min_level: int) -> int:
	for seed_value in range(1, 200):
		if Terrain.winter_level_for(seed_value, 0) >= min_level:
			return seed_value
	return 1


func test_map_gen() -> void:
	for preset in ["continents", "islands", "pangaea", "inland", "coast"]:
		var settings := {"preset": preset, "size": "small", "seed": 99}
		var a := MapGen.generate(settings)
		var b := MapGen.generate(settings)
		check(a["types"].size() == 40 * 40, "%s: 40x40 Felder" % preset)
		check(a["types"] == b["types"] and a["objects"] == b["objects"], "%s: gleicher Seed = gleiche Karte" % preset)
		check(a["types"].get(a["start"]) == Terrain.GRASS, "%s: Start auf Wiese" % preset)
		var kinds := {}
		for c in a["types"]:
			kinds[a["types"][c]] = true
		check(kinds.has(Terrain.GRASS) and (kinds.has(Terrain.OCEAN) or kinds.has(Terrain.LAKE) or kinds.has(Terrain.DEEP)),
			"%s: Land und Wasser" % preset)
		for c in a["flow"]:
			check(HexMap.NEIGHBOR_OFFSETS.has(a["flow"][c] - c), "%s: Fluss fliesst zum Nachbarn" % preset)
			break
	var c1 := MapGen.generate({"preset": "continents", "size": "small", "seed": 1})
	var c2 := MapGen.generate({"preset": "continents", "size": "small", "seed": 2})
	check(c1["types"] != c2["types"], "Anderer Seed = andere Karte")
	check(MapGen.generate({"preset": "continents", "size": "medium", "seed": 1})["types"].size() == 70 * 70, "Mittel = 70x70")


func test_villages() -> void:
	var m := small_map()
	var o := WorldObjects.from_dict({"3,3,V": "village_fuchs"})
	var s := GameState.new_game(["A", "B"], [Vector2i(3, 4), Vector2i(0, 0)], GameRules.STEPS_PER_TURN, "t")
	check(Villages.current_quest(s, "village_fuchs", 0)["id"] == "fuchs_1", "Erster Auftrag des Fuchses")
	var mv := GameRules.make_quest(s, o, "3,3,V")
	check(GameRules.validate(s, m, mv, o) != "", "Ohne Aeste kein Abgeben")
	s.players[0]["inv"][ResourceConfig.AESTE] = 3
	check(GameRules.validate(s, m, mv, o) == "", "Mit 3 Aesten neben dem Dorf: abgeben geht")
	GameRules.apply(s, mv)
	var inv: Dictionary = s.players[0]["inv"]
	check(inv[ResourceConfig.AESTE] == 0 and inv[ResourceConfig.OBST] == 2, "Aeste weg, 2 Obst Belohnung")
	check(s.players[0]["steps_left"] == GameRules.STEPS_PER_TURN, "Abgeben kostet keine Schritte")
	check(Villages.current_quest(s, "village_fuchs", 0)["id"] == "fuchs_2", "Danach der zweite Auftrag")
	check(GameRules.validate(s, m, mv, o) != "", "Erledigten Auftrag nicht nochmal abgeben")
	check(GameState.from_json(s.to_json()).players[0]["quests"] == ["fuchs_1"], "Erledigte Auftraege im Spielstand")
	var far := GameState.new_game(["A", "B"], [Vector2i(0, 0), Vector2i(5, 5)], GameRules.STEPS_PER_TURN, "t")
	far.players[0]["inv"][ResourceConfig.AESTE] = 3
	check(GameRules.validate(far, m, GameRules.make_quest(far, o, "3,3,V"), o) != "", "Zu weit weg vom Dorf")
	# Generierte Karten haben Doerfer
	var gen := MapGen.generate({"preset": "pangaea", "size": "medium", "seed": 5})
	var villages := 0
	for id in gen["objects"]:
		if Villages.is_village(gen["objects"][id]):
			villages += 1
			check(gen["types"][WorldObjects.id_cell(id)] == Terrain.GRASS, "Dorf steht auf Wiese")
	check(villages >= 2, "Generierte Karte hat Doerfer (%d)" % villages)


## Laedt eine Datei per HTTP(S) vom WebServer (blockierend). "" bei Fehler.
func http_get(port: int, file: String, tls: TLSOptions = null) -> String:
	var http := HTTPClient.new()
	if http.connect_to_host("127.0.0.1", port, tls) != OK:
		return ""
	var deadline := Time.get_ticks_msec() + 8000
	while http.get_status() in [HTTPClient.STATUS_CONNECTING, HTTPClient.STATUS_RESOLVING] \
			and Time.get_ticks_msec() < deadline:
		http.poll()
		OS.delay_msec(5)
	if http.get_status() != HTTPClient.STATUS_CONNECTED:
		return ""
	http.request(HTTPClient.METHOD_GET, "/" + file, [])
	while http.get_status() == HTTPClient.STATUS_REQUESTING and Time.get_ticks_msec() < deadline:
		http.poll()
		OS.delay_msec(5)
	if not http.has_response() or http.get_response_code() != 200:
		return ""
	var body := PackedByteArray()
	while http.get_status() == HTTPClient.STATUS_BODY and Time.get_ticks_msec() < deadline:
		http.poll()
		var chunk := http.read_response_body_chunk()
		if chunk.is_empty():
			OS.delay_msec(2)
		body.append_array(chunk)
	http.close()
	return body.get_string_from_utf8()


func test_web_server() -> void:
	var dir := ProjectSettings.globalize_path("user://test_web")
	DirAccess.make_dir_recursive_absolute(dir)
	var big := "x".repeat(300000)  # mehrere Chunks
	var f := FileAccess.open(dir.path_join("index.html"), FileAccess.WRITE)
	f.store_string(big)
	f.close()
	var server := WebServer.new()
	check(server.start(dir, 48080) == "", "WebServer startet")
	# Eine haengende Verbindung (schickt nie eine Anfrage) darf andere nicht blockieren.
	var idle := StreamPeerTCP.new()
	idle.connect_to_host("127.0.0.1", server.port)
	idle.poll()
	OS.delay_msec(50)
	check(http_get(server.port, "index.html") == big, "Grosse Datei trotz haengender Verbindung geladen")
	check(http_get(server.port, "fehlt.js") == "", "Unbekannte Datei: kein Inhalt")
	check(http_get(server.port, "..%2Fx") == "", "Kein Zugriff ausserhalb des Ordners")
	var t := Time.get_ticks_msec()
	server.stop()
	check(Time.get_ticks_msec() - t < 2000, "stop() haengt nicht")
	idle.disconnect_from_host()
	# HTTPS mit selbst signiertem Zertifikat
	var crypto := Crypto.new()
	var key := crypto.generate_rsa(2048)
	var cert := crypto.generate_self_signed_certificate(key, "CN=test", "20250101000000", "20350101000000")
	check(server.start(dir, 48080, TLSOptions.server(key, cert)) == "", "HTTPS-WebServer startet")
	check(http_get(server.port, "index.html", TLSOptions.client_unsafe(cert)) == big, "Datei per HTTPS geladen")
	server.stop()
	# Netz-JSON ist kompakt, Speicherdatei eingerueckt
	var s := new_state()
	check(not s.to_json(false).contains("\t") and s.to_json().contains("\t"),"to_json(false) ohne Einrueckung")
	check(LanDiscovery.url_host("fe80::1") == "[fe80::1]" and LanDiscovery.url_host("192.168.1.2") == "192.168.1.2", "IPv6 in Klammern")


func test_ui_scale() -> void:
	var ui := preload("res://scripts/ui/ui_scale.gd")
	# PC, 96 dpi, Fenster 1280x720: 1 Basis-Pixel = 1 Pixel
	check(is_equal_approx(ui.compute(Vector2(1280, 720), 96, "pc"), 1.0), "PC 96 dpi -> 1.0")
	# 4K-Monitor mit 150 % Windows-Skalierung: 1.5, also nicht winzig
	check(is_equal_approx(ui.compute(Vector2(3840, 2160), 144, "pc"), 1.5), "4K/150 %% -> 1.5")
	# Grosser Monitor, Vollbild 1440p bei 96 dpi: bleibt 1.0 (nicht riesig)
	check(is_equal_approx(ui.compute(Vector2(2560, 1440), 96, "pc"), 1.0), "1440p 96 dpi -> 1.0")
	# Handy quer 2400x1080, 420 dpi: physisch 2.6, Menues muessen passen -> 2.0
	var phone := ui.compute(Vector2(2400, 1080), 420, "android")
	check(is_equal_approx(phone, 2.0), "Handy quer -> 2.0 (%s)" % phone)
	check(1080.0 / phone >= ui.MIN_SHORT - 0.1, "Handy: mindestens 540 Basis-Pixel hoch")
	# Hochkant gleich gross
	check(is_equal_approx(ui.compute(Vector2(1080, 2400), 420, "android"), phone), "Handy hochkant wie quer")
	# Tablet 2560x1600, 320 dpi: 2.0
	check(is_equal_approx(ui.compute(Vector2(2560, 1600), 320, "android"), 2.0), "Tablet -> 2.0")
	# Eigene Stufe wirkt mit
	check(is_equal_approx(ui.compute(Vector2(1280, 720), 96, "pc", 1.5), 1.5), "Stufe 150 Prozent")
	check(ui.compute(Vector2(100, 100), 96, "pc") >= 0.25, "Nie kleiner als 0.25")


func test_attributes() -> void:
	var s := new_state()
	var p: Dictionary = s.players[0]
	check(p["attr"] == Attributes.defaults(), "Neue Spieler haben Start-Attribute")
	check(Attributes.steps_per_turn(p) == GameRules.STEPS_PER_TURN, "Startwerte: 4 Schritte wie bisher")
	check(Attributes.carry_limit(p) == ResourceConfig.CARRY_LIMIT, "Startwerte: Traglimit 10 wie bisher")
	check(Attributes.sight_range(p) == 4 and Attributes.explore_range(p) == 2, "Sicht 4, Erkundung 2")
	# Erkundung nie groesser als die halbe Sichtweite
	for sicht in range(1, 6):
		for wahr in range(1, 6):
			var q := {"attr": {"sicht": sicht, "wahrnehmung": wahr}}
			check(Attributes.explore_range(q) <= Attributes.sight_range(q) / 2,
				"Erkundung <= Sicht/2 (S%d W%d)" % [sicht, wahr])
	check(Attributes.explore_range({"attr": {"sicht": 5, "wahrnehmung": 5}}) == 3, "S5 W5 -> Erkundung 3")
	check(Attributes.explore_range({"attr": {"sicht": 1, "wahrnehmung": 5}}) == 1, "S1 begrenzt Erkundung auf 1")
	# Ausdauer -> Schritte beim Zugbeginn
	s.players[1]["attr"]["ausdauer"] = 4
	GameRules.apply(s, GameRules.make_end_turn(s))
	check(s.players[1]["steps_left"] == 6, "Ausdauer 4 -> 6 Schritte")
	# Staerke -> Traglimit
	s.players[1]["attr"]["staerke"] = 1
	check(GameRules.carry_limit(s, 1) == 8, "Staerke 1 -> Traglimit 8")
	# Speichern/Laden, alte Staende ohne attr
	s.players[1]["attr"]["geschick"] = 5
	var back := GameState.from_json(s.to_json())
	check(back.players[1]["attr"]["geschick"] == 5 and back.players[1]["attr"]["ausdauer"] == 4, "Attribute im Spielstand")
	var old := s.to_dict()
	old["version"] = 3
	for op in old["players"]:
		op.erase("attr")
	var migrated := GameState.from_dict(old)
	check(migrated.players[1]["attr"] == Attributes.defaults(), "Alter Spielstand (v3): Start-Attribute")
	check(Attributes.read({"sicht": 99, "staerke": -3})["sicht"] == 5 and Attributes.read({"staerke": -3})["staerke"] == 1, "Werte auf 1-5 begrenzt")
	# Geschick: +1 beim Sammeln/Fischen ab 4, nicht beim Faellen
	check(Attributes.harvest_bonus({"attr": {"geschick": 4}}, ResourceConfig.ACT_FISH) == 1, "Geschick 4: +1 Fisch")
	check(Attributes.harvest_bonus({"attr": {"geschick": 3}}, ResourceConfig.ACT_FISH) == 0, "Geschick 3: kein Bonus")
	check(Attributes.harvest_bonus({"attr": {"geschick": 5}}, ResourceConfig.ACT_FELL) == 0, "Faellen ohne Bonus")
	# Join bekommt Start-Attribute
	var m := small_map()
	var j := GameRules.make_join(s, "Mia", Vector2i(3, 0))
	check(GameRules.validate(s, m, j) == "", "Join gueltig")
	GameRules.apply(s, j)
	check(s.players[-1]["attr"] == Attributes.defaults(), "Neuer Spieler hat Start-Attribute")


## Lange Karte 0..11 x 0..2 (fuer Wege ueber mehrere Runden).
func long_map(types: Dictionary = {}) -> HexMap:
	var t := {}
	for x in 12:
		for y in 3:
			t[Vector2i(x, y)] = Terrain.GRASS
	for c in types:
		t[c] = types[c]
	return HexMap.from_types(t)


func test_routes() -> void:
	var m := long_map()
	var s := GameState.new_game(["A", "B"], [Vector2i(0, 1), Vector2i(11, 0)], GameRules.STEPS_PER_TURN, "t")
	var target := Vector2i(10, 1)
	var plan := GameRules.plan_route(s, m, 0, target)
	check(not plan.is_empty(), "Weg ueber mehrere Runden gefunden")
	check(plan["cost"] == plan["path"].size(), "Wiese: 1 Schritt je Feld")
	check(plan["turns"] == ceili(plan["cost"] / 4.0), "Rundenzahl = Kosten / 4 (%d)" % plan["turns"])
	check(plan["segments"][0].size() == 4, "Erster Zug: 4 Felder")
	var n := 0
	for seg in plan["segments"]:
		n += seg.size()
	check(n == plan["path"].size() and plan["segments"][-1][-1] == target, "Segmente ergeben den Weg")
	# Weniger Schritte uebrig -> erstes Segment kuerzer
	s.players[0]["steps_left"] = 1
	var p1 := GameRules.plan_route(s, m, 0, target)
	check(p1["segments"][0].size() == 1, "Mit 1 Schritt: erstes Segment 1 Feld")
	s.players[0]["steps_left"] = 0
	var p0 := GameRules.plan_route(s, m, 0, target)
	check(p0["segments"][0].is_empty() and p0["turns"] == plan["turns"] + 1, "Ohne Schritte: erst naechste Runde")
	s.players[0]["steps_left"] = 4
	# Teure Felder (Kosten 2) verlaengern die Reise
	var river := {}
	for y in 3:
		river[Vector2i(5, y)] = Terrain.RIVER
	var m2 := long_map(river)
	var p2 := GameRules.plan_route(s, m2, 0, target)
	var river_cost := Terrain.move_cost(Terrain.RIVER, -1, 0)
	if river_cost > 0:
		check(p2["cost"] == plan["cost"] - 1 + river_cost, "Flussfeld kostet %d" % river_cost)
		var seg_ok := true
		for seg in p2["segments"]:
			if m2.path_cost(seg, GameRules.cost_func(s, m2)) > 4:
				seg_ok = false
		check(seg_ok, "Kein Segment ueber 4 Schritte")
	# Unerreichbar: Wand aus tiefem Wasser
	var wall := {}
	for y in 3:
		wall[Vector2i(6, y)] = Terrain.DEEP
	check(GameRules.plan_route(s, long_map(wall), 0, target).is_empty(), "Hinter tiefem Wasser: unerreichbar")
	check(GameRules.plan_route(s, m, 0, Vector2i(11, 0)).is_empty(), "Feld eines anderen Spielers: kein Ziel")
	# Andere Figur im Weg: nur im ersten Zug ein Hindernis
	var s3 := GameState.new_game(["A", "B"], [Vector2i(0, 1), Vector2i(6, 1)], GameRules.STEPS_PER_TURN, "t")
	var narrow := {}
	for x in 12:
		narrow[Vector2i(x, 0)] = Terrain.DEEP
		narrow[Vector2i(x, 2)] = Terrain.DEEP
	var p3 := GameRules.plan_route(s3, long_map(narrow), 0, target)
	check(not p3.is_empty() and p3["path"].has(Vector2i(6, 1)), "Spaeter durch das Feld der anderen Figur")

	# set_goal: validate/apply/replay, Ziel wird beim Ankommen geloescht
	var s4 := GameState.new_game(["A", "B"], [Vector2i(0, 1), Vector2i(11, 0)], GameRules.STEPS_PER_TURN, "t")
	var start := s4.duplicate_state()
	var r := GameRules.make_route_moves(s4, m, target)
	check(r.has("moves") and r["moves"][0]["type"] == GameRules.TYPE_SET_GOAL, "Fernes Ziel: erst set_goal")
	check(r["moves"].size() == 2 and r["moves"][1]["type"] == GameRules.TYPE_MOVE, "dann erstes Stueck laufen")
	for mv in r["moves"]:
		check(GameRules.validate(s4, m, mv) == "", "Route-Zug gueltig")
		GameRules.apply(s4, mv)
	check(s4.players[0]["goal"] == target and s4.players[0]["steps_left"] == 0, "Ziel gemerkt, Schritte verbraucht")
	check(GameRules.validate(s4, m, GameRules.make_set_goal(s4, Vector2i(5, 9))) != "", "Ziel ausserhalb der Karte abgelehnt")
	check(GameState.from_json(s4.to_json()).players[0]["goal"] == target, "Ziel im Spielstand")
	var rep := start.duplicate_state()
	check(GameRules.replay(rep, m, s4.history) == "" and rep.players[0]["goal"] == target, "Replay ergibt dasselbe Ziel")
	# Weiterlaufen ueber die Runden bis zum Ziel
	var guard := 0
	while s4.players[0]["goal"] != null and guard < 20:
		guard += 1
		GameRules.apply(s4, GameRules.make_end_turn(s4))  # A -> B
		GameRules.apply(s4, GameRules.make_end_turn(s4))  # B -> A
		var cont := GameRules.make_route_moves(s4, m, s4.players[0]["goal"])
		check(cont.has("moves"), "Weiterlaufen moeglich")
		if not cont.has("moves"):
			break
		for mv in cont["moves"]:
			GameRules.apply(s4, mv)
	check(s4.players[0]["pos"] == target and s4.players[0]["goal"] == null, "Am Ziel angekommen, Ziel geloescht")
	# Loeschen per set_goal null
	GameRules.apply(s4, GameRules.make_set_goal(s4, Vector2i(3, 1)))
	GameRules.apply(s4, GameRules.make_set_goal(s4, null))
	check(s4.players[0]["goal"] == null, "set_goal null loescht das Ziel")
	# Nahes Ziel: kein set_goal
	var near := GameRules.make_route_moves(s4, m, s4.players[0]["pos"] + Vector2i(-1, 0))
	check(near.has("moves") and near["moves"].size() == 1, "Nahes Ziel: nur laufen")
	# KI folgt dem Ziel
	var s5 := GameState.new_game(["A", "B"], [Vector2i(0, 1), Vector2i(11, 0)], GameRules.STEPS_PER_TURN, "t")
	s5.players[0]["goal"] = target
	var ai := SimpleAI.next_moves(s5, m, WorldObjects.from_dict({}))
	check(not ai.is_empty() and ai[-1]["type"] == GameRules.TYPE_MOVE, "KI laeuft Richtung Ziel")


func test_exploration() -> void:
	# Hex-Abstand passt zu den Nachbarn
	for o in HexMap.NEIGHBOR_OFFSETS:
		check(HexMap.distance(Vector2i(3, 3), Vector2i(3, 3) + o) == 1, "Nachbar hat Abstand 1")
	check(HexMap.distance(Vector2i(0, 0), Vector2i(2, 2)) == 2 and HexMap.distance(Vector2i(0, 0), Vector2i(2, -1)) == 3, "Abstand diagonal")
	check(HexMap.cells_within(Vector2i(5, 5), 1).size() == 7 and HexMap.cells_within(Vector2i(5, 5), 2).size() == 19, "Umkreis 1 = 7, 2 = 19 Felder")
	var m := long_map()
	var s := GameState.new_game(["A", "B"], [Vector2i(0, 1), Vector2i(11, 0)], GameRules.STEPS_PER_TURN, "t")
	var start := s.duplicate_state()
	var r := Attributes.explore_range(s.players[0])
	check(GameRules.is_explored(s, 0, Vector2i(0, 1)) and GameRules.is_explored(s, 0, Vector2i(2, 1)), "Start: Umgebung erkundet")
	check(not GameRules.is_explored(s, 0, Vector2i(5, 1)), "Ferne Felder unbekannt")
	var before: int = s.players[0]["explored"].size()
	var mv := GameRules.make_move_to(s, m, Vector2i(4, 1))
	GameRules.apply(s, mv)
	check(s.players[0]["explored"].size() > before, "Erkundung waechst beim Laufen")
	check(GameRules.is_explored(s, 0, Vector2i(6, 1)) and not GameRules.is_explored(s, 0, Vector2i(7, 1)), "Nur im Radius %d" % r)
	var ok := true
	for c in s.players[0]["explored"]:
		var near := false
		for pos in [Vector2i(0, 1)] + GameRules.path_cells(mv):
			if HexMap.distance(pos, c) <= r:
				near = true
		if not near:
			ok = false
	check(ok, "Alle erkundeten Felder lagen im Radius eines besuchten Feldes")
	check(GameRules.in_explore_range(s, 0, Vector2i(5, 1)) and not GameRules.in_explore_range(s, 0, Vector2i(1, 1)), "Aktuelle Erkundungsweite")
	check(not s.players[1]["explored"].has(Vector2i(4, 1)), "Spieler 2 hat eigene Erkundung")
	# Speichern/Laden und Replay ergeben dieselbe Menge
	var back := GameState.from_json(s.to_json())
	check(back.players[0]["explored"].keys().size() == s.players[0]["explored"].size(), "Erkundung im Spielstand")
	var rep := start.duplicate_state()
	check(GameRules.replay(rep, m, s.history) == "", "Replay ok")
	check(rep.players[0]["explored"].keys() == s.players[0]["explored"].keys(), "Replay ergibt dieselbe Erkundung")
	# Nebel nur mit Feature
	check(s.players[0]["seen"].is_empty(), "Ohne Nebel-Feature keine Sicht-Felder")
	var fog := GameState.new_game(["A"], [Vector2i(0, 1)], 4, "t", {"features": {"fog": true}})
	check(fog.players[0]["seen"].size() == HexMap.cells_within(Vector2i(0, 1), 4).size(), "Nebel: Sichtweite 4 aufgedeckt")
	# Alter Spielstand ohne explored
	var old := s.to_dict()
	for op in old["players"]:
		op.erase("explored")
	var mig := GameState.from_dict(old)
	check(GameRules.is_explored(mig, 0, mig.players[0]["pos"]), "Alter Stand: Erkundung ab aktueller Position")
	# Join erkundet seine Startumgebung
	var j := GameRules.make_join(s, "Mia", Vector2i(8, 2))
	GameRules.apply(s, j)
	check(GameRules.is_explored(s, 2, Vector2i(8, 2)), "Neuer Spieler kennt seine Umgebung")


func test_resource_pips() -> void:
	var s := GameState.new_game(["A", "B"], [Vector2i(0, 1), Vector2i(11, 0)], GameRules.STEPS_PER_TURN, "t")
	var near_tree := WorldObjects.make_id(Vector2i(1, 1), WorldObjects.SLOT_LEFT)
	var far_tree := WorldObjects.make_id(Vector2i(8, 1), WorldObjects.SLOT_LEFT)
	var tk := ResourceConfig.KIND_TREE_APPLE
	s.resources[near_tree] = {"amount": 1, "since": 1, "gone": false}
	var i1 := GameRules.resource_info(s, 0, near_tree, tk)
	check(i1["known"] and i1["filled"] == 1 and i1["max"] == ResourceConfig.stock(tk), "In Erkundungsweite: aktueller Bestand (1 von 3)")
	check(GameRules.resource_info(s, 0, far_tree, tk).is_empty(), "Nie erkundet: nichts")
	# Weglaufen: Baum bleibt bekannt, aber nur mit Hoechstmenge
	s.players[0]["pos"] = Vector2i(6, 1)
	var i2 := GameRules.resource_info(s, 0, near_tree, tk)
	check(not i2.is_empty() and not i2["known"] and i2["max"] == 3, "Erkundet, ausser Reichweite: graue Pips mit Maximum")
	check(GameRules.resource_info(s, 1, near_tree, tk).is_empty(), "Anderer Spieler kennt den Baum nicht")
	var water := WorldObjects.make_id(Vector2i(0, 0), WorldObjects.SLOT_WATER)
	check(GameRules.resource_info(s, 0, water, Terrain.LAKE).is_empty(), "Fischgrund ausser Reichweite: nichts")
	s.players[0]["pos"] = Vector2i(0, 1)
	check(GameRules.resource_info(s, 0, water, Terrain.LAKE)["icon"] == "fish", "Fischgrund in Reichweite: Fisch")
	s.resources[near_tree] = {"amount": 0, "since": 1, "gone": true}
	check(GameRules.resource_info(s, 0, near_tree, tk).is_empty(), "Gefaellter Baum: nichts")


func _entry(list: Array, id: String) -> Dictionary:
	for e in list:
		if e["id"] == id:
			return e
	return {}


func test_actions_and_collect_item() -> void:
	var m := small_map()
	var o := small_objects()
	o.set_kind("4,4,V", "village_fuchs")
	var s := new_state()  # ohne Jahreszeiten: Apfelbaum gibt Aeste + Obst
	# Baum + Stein auf (1,0), Spieler steht auf (0,0)
	var a := GameRules.actions_at(s, m, o, 0, Vector2i(1, 0))
	check(_entry(a, "walk")["enabled"] and _entry(a, "walk")["text"] == "Hinlaufen", "Baumfeld: Hinlaufen")
	check(_entry(a, "collect_aeste")["enabled"] and _entry(a, "collect_obst")["enabled"], "Sammeln ▸ Äste und ▸ Obst")
	check(_entry(a, "fell")["enabled"] and _entry(a, "mine")["enabled"], "Fällen und Abbauen")
	check(_entry(a, "fish").is_empty(), "Kein Fischen am Baum")
	# Wasser/Pfuetze
	var w := GameRules.actions_at(s, m, o, 0, Vector2i(0, 1))
	check(_entry(w, "fish")["enabled"] and _entry(w, "collect_aeste").is_empty(), "Pfütze: nur Fischen")
	# Leeres Feld: nur Hinlaufen
	var e := GameRules.actions_at(s, m, o, 0, Vector2i(3, 3))
	check(e.size() == 1 and e[0]["id"] == "walk", "Leeres Feld: nur Hinlaufen")
	# Dorf
	var v := GameRules.actions_at(s, m, o, 0, Vector2i(4, 4))
	check(_entry(v, "village")["enabled"] and _entry(v, "village")["text"].contains("Fuchsbau"), "Dorf besuchen")
	# Ausgegraut mit Grund
	s.players[0]["steps_left"] = 0
	var g := GameRules.actions_at(s, m, o, 0, Vector2i(1, 0))
	check(not _entry(g, "collect_aeste")["enabled"] and _entry(g, "collect_aeste")["reason"] != "", "Ohne Schritte ausgegraut: " + str(_entry(g, "collect_aeste")["reason"]))
	check(not _entry(g, "walk")["enabled"] and _entry(g, "walk")["reason"] == "Keine Schritte mehr", "Hinlaufen ohne Schritte ausgegraut")
	var other := GameRules.actions_at(s, m, o, 1, Vector2i(1, 0))
	check(not _entry(other, "fell")["enabled"] and _entry(other, "fell")["reason"].contains("dran"), "Nicht am Zug: ausgegraut")
	var far := GameRules.actions_at(new_state(), m, o, 0, Vector2i(5, 4))
	check(_entry(far, "walk")["text"].contains("Runden"), "Fernes Feld: Hinlaufen mit Rundenzahl")
	# Jahreszeit: im Winter nichts zu sammeln ausser Aesten, Obst nur im Sommer
	var winter := GameState.new_game(["A", "B"], [Vector2i(0, 0), Vector2i(5, 5)], 4, "t", {"season_length": 1})
	winter.round_number = 4  # Winter
	var wa := GameRules.actions_at(winter, m, o, 0, Vector2i(1, 0))
	check(_entry(wa, "collect_obst").is_empty() and not _entry(wa, "collect_aeste").is_empty(), "Winter: nur Äste")

	# collect mit item: genau 1 Stueck, Bestand -1
	var s2 := new_state()
	var plan := GameRules.make_action_at(s2, m, o, Vector2i(1, 0), ResourceConfig.ACT_COLLECT, ResourceConfig.OBST)
	for mv in plan["moves"]:
		check(GameRules.validate(s2, m, mv, o) == "", "Sammel-Zug gültig")
		GameRules.apply(s2, mv)
	var inv: Dictionary = s2.players[0]["inv"]
	check(inv[ResourceConfig.OBST] == 1 and inv[ResourceConfig.AESTE] == 0, "Sammeln ▸ Obst: genau 1 Obst")
	check(s2.resource_amount("1,0,L", ResourceConfig.KIND_TREE_APPLE) == 2, "Bestand -1")
	check(s2.players[0]["steps_left"] == 2, "1 Schritt Laufen + 1 Schritt Sammeln")
	# Sorte ausserhalb der Saison abgelehnt
	var bad := {"type": GameRules.TYPE_HARVEST, "player": 0, "round": winter.round_number, "action": ResourceConfig.ACT_COLLECT,
		"target": "1,0,L", "kind": ResourceConfig.KIND_TREE_APPLE, "item": ResourceConfig.OBST}
	winter.players[0]["pos"] = Vector2i(1, 0)
	check(GameRules.validate(winter, m, bad, o) != "", "Obst im Winter abgelehnt")
	# Volles Traglimit fuer die Sorte
	s2.players[0]["inv"][ResourceConfig.OBST] = Attributes.carry_limit(s2.players[0])
	var full := GameRules.make_action_at(s2, m, o, Vector2i(1, 0), ResourceConfig.ACT_COLLECT, ResourceConfig.OBST)
	check(full.has("error"), "Obst voll: abgelehnt")
	check(not GameRules.make_action_at(s2, m, o, Vector2i(1, 0), ResourceConfig.ACT_COLLECT, ResourceConfig.AESTE).has("error"), "Äste gehen noch")
	# Alter Sammel-Zug ohne item: Replay wie frueher (Ast + Obst)
	var s3 := new_state()
	var old_moves: Array = GameRules.make_action_at(s3, m, o, Vector2i(1, 0), ResourceConfig.ACT_COLLECT)["moves"]
	check(not old_moves[-1].has("item"), "Ohne Sorte: alter Zug")
	var s4 := new_state()
	check(GameRules.replay(s4, m, old_moves, o) == "", "Replay alter Sammel-Zug")
	check(s4.players[0]["inv"][ResourceConfig.AESTE] == 1 and s4.players[0]["inv"][ResourceConfig.OBST] == 1, "Alter Zug gibt Ast + Obst")
	check(GameState.from_json(s2.to_json()).history[-1].get("item") == ResourceConfig.OBST, "item im Spielstand")
	# KI waehlt Sorte nach Auftrag (Fuchs will Aeste)
	var s5 := new_state()
	check(SimpleAI.wanted_item(s5, o, Vector2i(1, 0)) == ResourceConfig.AESTE, "KI sammelt Äste für den Fuchs-Auftrag")


func test_modes() -> void:
	var m := small_map()
	# Settings je Modus
	for id in GameModes.ORDER:
		var st := GameModes.settings_for(id)
		check(st["mode"] == id and st.has("features") and st.has("win"), "Settings fuer %s" % id)
	check(GameModes.settings_for(GameModes.ABENTEUER)["features"]["combat"], "Abenteuer: Kampf an")
	check(not GameModes.settings_for(GameModes.AUFBAU)["features"]["combat"], "Aufbau: Kampf aus")
	check(not GameModes.settings_for(GameModes.ABENTEUER, {"combat": false})["features"]["combat"], "Kampf im Abenteuer abschaltbar")
	check(GameModes.settings_for(GameModes.FREI, {"seasons": false}, 10)["season_length"] == 0, "Jahreszeiten aus -> season_length 0")
	check(GameModes.settings_for(GameModes.KOOP_WINTER, {"seasons": false}, 10)["season_length"] == 10, "Koop braucht Jahreszeiten")
	check(GameModes.settings_for(GameModes.RENNEN, {"round_limit": 0})["win"]["rounds"] == 20, "Rennen braucht ein Rundenlimit")
	check(GameModes.settings_for("gibtsnicht")["mode"] == GameModes.FREI, "Unbekannter Modus -> Frei")
	# Gate: attack je Modus
	for id in GameModes.ORDER:
		var s := GameState.new_game(["A", "B"], [Vector2i(0, 0), Vector2i(5, 5)], 4, "t", GameModes.settings_for(id))
		var atk := {"type": Combat.TYPE_ATTACK, "player": 0, "round": 1, "target": "p2"}
		var err := GameRules.validate(s, m, atk)
		if GameRules.has_feature(s, "combat"):
			check(not err.contains("aus"), "%s: Angriff nicht vom Gate abgelehnt" % id)
		else:
			check(err.contains("Kampf ist in diesem Spielmodus aus"), "%s: Gate lehnt Angriff ab (%s)" % [id, err])
	# Alter Spielstand v3 laedt als Frei
	var old := new_state().to_dict()
	old["version"] = 3
	old["settings"] = {"season_length": 5}
	var loaded := GameState.from_dict(old)
	check(loaded.settings["mode"] == GameModes.FREI and loaded.settings["win"]["type"] == "none", "v3 -> Frei ohne Ziel")
	check(loaded.settings["season_length"] == 5 and loaded.settings["features"]["seasons"], "v3 behaelt Jahreszeiten")
	check(not GameRules.check_winner(loaded)["over"], "Frei: nie vorbei")
	# check_winner: Aufbau (Ruf)
	var a := GameState.new_game(["A", "B"], [Vector2i(0, 0), Vector2i(5, 5)], 4, "t", GameModes.settings_for(GameModes.AUFBAU))
	check(not GameRules.check_winner(a)["over"], "Aufbau: am Anfang nicht vorbei")
	a.players[1]["quests"] = ["q1", "q2", "q3", "q4", "q5"]
	var ra := GameRules.check_winner(a)
	check(ra["over"] and ra["winner"] == 1, "Aufbau: 5 Ruf gewinnt (%s)" % ra["reason"])
	check(GameRules.validate(a, m, GameRules.make_end_turn(a)) == "Das Spiel ist vorbei", "Nach Spielende keine Zuege mehr")
	# Rennen: nach dem Limit gewinnt der mit den meisten Punkten
	var r := GameState.new_game(["A", "B"], [Vector2i(0, 0), Vector2i(5, 5)], 4, "t", GameModes.settings_for(GameModes.RENNEN, {"round_limit": 10}))
	r.players[0]["inv"][ResourceConfig.HOLZ] = 3
	r.players[1]["quests"] = ["q1"]
	check(not GameRules.check_winner(r)["over"], "Rennen: vor dem Limit nicht vorbei")
	r.round_number = 11
	var rr := GameRules.check_winner(r)
	check(rr["over"] and rr["winner"] == 1, "Rennen: 5 Punkte (Auftrag) schlagen 3 Holz")
	r.players[0]["inv"][ResourceConfig.HOLZ] = 5
	check(GameRules.check_winner(r)["draw"], "Rennen: Gleichstand")
	# Koop: gemeinsam genug Auftraege vor Winterende
	var k := GameState.new_game(["A", "B"], [Vector2i(0, 0), Vector2i(5, 5)], 4, "t", GameModes.settings_for(GameModes.KOOP_WINTER, {}, 2))
	check(not GameRules.check_winner(k)["over"], "Koop: am Anfang nicht vorbei")
	k.players[0]["quests"] = ["a", "b", "c"]
	k.players[1]["quests"] = ["d", "e", "f"]
	var rk := GameRules.check_winner(k)
	check(rk["over"] and rk["team"], "Koop: 6 Auftraege zusammen -> alle gewinnen")
	k.players[1]["quests"] = ["d"]
	k.round_number = GameModes.first_winter_end(2) + 1
	var lk := GameRules.check_winner(k)
	check(lk["over"] and lk["lost"], "Koop: Winter vorbei ohne genug Auftraege -> verloren")
	check(Terrain.season_for(GameModes.first_winter_end(2), 2) == Terrain.WINTER and Terrain.season_for(GameModes.first_winter_end(2) + 1, 2) == Terrain.SPRING, "Winterende richtig berechnet")
	# Abenteuer: kein Ziel
	var ab := GameState.new_game(["A", "B"], [Vector2i(0, 0), Vector2i(5, 5)], 4, "t", GameModes.settings_for(GameModes.ABENTEUER))
	check(not GameRules.check_winner(ab)["over"] and GameRules.has_feature(ab, "combat"), "Abenteuer: Kampf an, kein Ziel")
	check(GameState.from_json(ab.to_json()).settings["mode"] == GameModes.ABENTEUER, "Modus im Spielstand")

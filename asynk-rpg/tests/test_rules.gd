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
	test_hex_coord()
	test_attributes()
	test_diplomacy()
	test_land_and_forest()
	test_weather()
	test_player_trade()
	test_tile_info()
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
	u.players[0]["inv"][ResourceConfig.STEIN] = u.carry_limit(0)
	check(run_action(u, m, o, Vector2i(1, 0), ResourceConfig.ACT_MINE).begins_with("Du kannst nicht mehr tragen"), "Tragegrenze greift")
	u.players[0]["inv"][ResourceConfig.AESTE] = u.carry_limit(0)
	check(run_action(u, m, o, Vector2i(1, 0), ResourceConfig.ACT_COLLECT) == "", "Sammeln geht, solange Obst noch Platz hat")
	check(u.players[0]["inv"][ResourceConfig.AESTE] == u.carry_limit(0), "Aeste bleiben bei der Grenze")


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
			check(not Terrain.is_water(gen["types"][WorldObjects.id_cell(id)]), "Dorf steht auf festem Land")
	check(villages >= 2, "Generierte Karte hat Doerfer (%d)" % villages)


func test_hex_coord() -> void:
	check(HexCoord.distance(Vector2i(0, 0), Vector2i(1, 1)) == 1, "Nachbar (1,1) hat Abstand 1")
	check(HexCoord.distance(Vector2i(0, 0), Vector2i(1, -1)) == 2, "(1,-1) ist kein Nachbar: Abstand 2")
	for o in HexMap.NEIGHBOR_OFFSETS:
		check(HexCoord.distance(Vector2i(3, 3), Vector2i(3, 3) + o) == 1, "Alle 6 Nachbarn haben Abstand 1 (%s)" % o)
	check(HexCoord.ring(Vector2i(0, 0), 1).size() == 6 and HexCoord.ring(Vector2i(0, 0), 2).size() == 12, "Ringe: 6, 12 Felder")
	check(HexCoord.area(Vector2i(0, 0), 2).size() == 19, "Umkreis 2: 19 Felder")
	check(HexCoord.from_cube(HexCoord.to_cube(Vector2i(5, -3))) == Vector2i(5, -3), "Kubisch hin und zurueck")


func test_attributes() -> void:
	check(Attributes.all_pairs().size() == 21, "21 Attribut-Paare")
	var c := Attributes.default_char("fuchs")
	check(Attributes.validate_creation(c) == "", "Standard-Charakter ist gueltig")
	check(Attributes.move_points(c) == GameRules.STEPS_PER_TURN, "Standard: %d Schritte" % GameRules.STEPS_PER_TURN)
	check(Attributes.value(c, "per") == int(c["attrs"]["per"]) + 1, "Fuchs: +1 Wahrnehmung")
	var fast := Attributes.normalize_char({"species": "hase", "attrs": {"str": 3, "end": 7, "per": 3, "dex": 7, "cha": 3, "int": 3, "wil": 3}})
	check(Attributes.validate_creation(fast) == "", "Schneller Hase gueltig")
	check(Attributes.move_points(fast) == 2 + (7 + 8) / 4, "Bewegung = 2 + (END+DEX)/4 (Hase +1 DEX)")
	check(Attributes.carry_limit(fast) == 4 + 3 + 7, "Tragen = 4 + STR + END")
	var cheat := Attributes.normalize_char({"species": "baer", "attrs": {"str": 10, "end": 10, "per": 3, "dex": 3, "cha": 3, "int": 3, "wil": 3}})
	check(Attributes.validate_creation(cheat) != "", "Zu hohe Startwerte abgelehnt")
	var s := GameState.new_game(["A", "B"], [Vector2i(0, 0), Vector2i(5, 5)], 0, "t", {}, [fast, c])
	check(s.players[0]["steps_left"] == Attributes.move_points(fast), "Erster Spieler startet mit seinen Schritten")
	GameRules.apply(s, GameRules.make_end_turn(s))
	check(s.players[1]["steps_left"] == Attributes.move_points(c), "Naechster Spieler bekommt seine eigenen Schritte")
	check(GameState.from_json(s.to_json()).players[0]["char"] == s.players[0]["char"], "Charakter ueberlebt JSON")
	s.players[0]["companion"] = {"species": "baer"}
	check(s.carry_limit(0) == Attributes.carry_limit(fast) + 5, "Baer-Begleiter: +5 Tragen")


func tribe_state(round_number: int) -> GameState:
	var s := GameState.new_game(["A", "B"], [Vector2i(3, 4), Vector2i(0, 0)], 0, "t", {"season_length": 10})
	s.round_number = round_number
	s.villages = {"3,3,V": "village_baer_0"}
	return s


func tribe_do(s: GameState, m: HexMap, o: WorldObjects, type: String, extra := {}) -> String:
	var mv := GameRules.make_tribe_move(s, o, type, "3,3,V", extra)
	var err := GameRules.validate(s, m, mv, o)
	if err == "":
		GameRules.apply(s, mv)
	return err


func test_diplomacy() -> void:
	var m := small_map()
	var o := WorldObjects.from_dict({"3,3,V": "village_baer_0"})
	var info := Villages.animal("village_baer_0")
	check(info["species"] == "baer" and info["village"] != "" and info["name"] != "", "Stamm hat Namen, Dorf und Anfuehrer")
	check(Villages.animal("village_baer_1")["village"] != info["village"], "Zweiter Baerenstamm heisst anders")
	var s := tribe_state(1)
	check(Diplomacy.relation(s, 0, "3,3,V", "village_baer_0") == 0, "Fremde Art: Beziehung 0")
	s.players[1]["char"]["species"] = "baer"
	check(Diplomacy.relation(s, 1, "3,3,V", "village_baer_0") == Diplomacy.SAME_SPECIES_BONUS, "Eigene Art: Startbonus")
	# Geschenk: Baer mag Fisch (3 Punkte je Stueck)
	s.players[0]["inv"]["fisch"] = 5
	check(tribe_do(s, m, o, GameRules.TYPE_GIFT, {"item": "fisch", "amount": 1}) == "", "Geschenk geht")
	check(Diplomacy.relation(s, 0, "3,3,V", "village_baer_0") == 3, "Fisch bringt 3 Punkte")
	check(s.players[0]["inv"]["fisch"] == 4, "Fisch ist weg")
	check(tribe_do(s, m, o, GameRules.TYPE_TRADE, {"index": 0}) != "", "Handel erst ab freundlich")
	check(tribe_do(s, m, o, GameRules.TYPE_RECRUIT) != "", "Begleiter erst ab vertraut")
	# Herbst: Baer braucht 3 Fisch -> zaehlt doppelt
	var a := tribe_state(21)
	a.players[0]["inv"]["fisch"] = 5
	check(Diplomacy.need(a, "village_baer_0") == {"fisch": 3}, "Herbst-Beduerfnis: 3 Fisch")
	tribe_do(a, m, o, GameRules.TYPE_GIFT, {"item": "fisch", "amount": 2})
	check(Diplomacy.relation(a, 0, "3,3,V", "village_baer_0") == 12, "Gebrauchter Fisch zaehlt doppelt (12)")
	check(not Diplomacy.need_fulfilled(a, 0, "3,3,V", "village_baer_0"), "2 von 3 geliefert")
	tribe_do(a, m, o, GameRules.TYPE_GIFT, {"item": "fisch", "amount": 2})
	check(Diplomacy.need_fulfilled(a, 0, "3,3,V", "village_baer_0"), "Beduerfnis erfuellt")
	check(Diplomacy.relation(a, 0, "3,3,V", "village_baer_0") == 12 + 9, "Rest: 1 gebraucht (6) + 1 normal (3)")
	# Handel ab freundlich
	Diplomacy.set_relation(a, 0, "3,3,V", 25)
	a.players[0]["inv"]["fisch"] = 2
	check(tribe_do(a, m, o, GameRules.TYPE_TRADE, {"index": 0}) == "", "Handel ab freundlich")
	check(a.players[0]["inv"]["fisch"] == 0 and a.players[0]["inv"]["holz"] == 3, "2 Fisch gegen 3 Holz")
	# Begleiter ab vertraut, nur einer
	Diplomacy.set_relation(a, 0, "3,3,V", 55)
	var carry_before := a.carry_limit(0)
	check(tribe_do(a, m, o, GameRules.TYPE_RECRUIT) == "", "Begleiter ab vertraut")
	check(a.players[0]["companion"]["species"] == "baer" and a.carry_limit(0) == carry_before + 5, "Baer-Begleiter traegt mit")
	check(tribe_do(a, m, o, GameRules.TYPE_RECRUIT) != "", "Nur ein Begleiter pro Spieler")
	var dismiss := {"type": GameRules.TYPE_DISMISS, "player": 0, "round": a.round_number}
	check(GameRules.validate(a, m, dismiss, o) == "", "Begleiter entlassen geht")
	GameRules.apply(a, dismiss)
	check(a.players[0]["companion"].is_empty(), "Begleiter ist weg")
	# Verbuendet: Vorraete
	var b := tribe_state(1)
	Diplomacy.set_relation(b, 0, "3,3,V", 80)
	check(tribe_do(b, m, o, GameRules.TYPE_PICKUP) != "", "Direkt nach dem Buendnis: noch nichts da")
	end_turns(b, 8)  # 2 Spieler -> 4 Runden
	check(Diplomacy.pending_stock(b, 0, "3,3,V", "village_baer_0") == {"holz": 4}, "Baer produziert 1 Holz pro Runde")
	b.players[0]["steps_left"] = 4
	check(tribe_do(b, m, o, GameRules.TYPE_PICKUP) == "", "Abholen geht")
	check(b.players[0]["inv"]["holz"] == 4 and Diplomacy.pending_stock(b, 0, "3,3,V", "village_baer_0").is_empty(), "Holz abgeholt, Lager leer")
	# Nicht erfuelltes Beduerfnis: befreundeter Stamm ist enttaeuscht
	var c := tribe_state(21)
	Diplomacy.set_relation(c, 0, "3,3,V", 30)
	while c.season() == Terrain.AUTUMN:
		GameRules.apply(c, GameRules.make_end_turn(c))
	check(Diplomacy.relation(c, 0, "3,3,V", "village_baer_0") == 30 - Diplomacy.NEED_PENALTY, "Herbst ohne Fisch: -%d" % Diplomacy.NEED_PENALTY)
	check(GameState.from_json(a.to_json()).relations == a.relations, "Beziehungen ueberleben JSON")
	# Nebel des Krieges
	var f := tribe_state(1)
	check(f.is_explored(0, Vector2i(3, 4)) and not f.is_explored(0, Vector2i(30, 30)), "Start aufgedeckt, Fernes nicht")
	GameRules.apply(f, GameRules.make_move_to(f, m, Vector2i(5, 5)))
	check(f.is_explored(0, Vector2i(5, 5) + Vector2i(1, 1) * f.sight_range(0)), "Laufen deckt Sichtweite auf")


## Kleine Karte mit Wald (Spalte x=1..2), Huegel, Gebirge.
func land_map() -> HexMap:
	var types := {}
	for x in 6:
		for y in 6:
			types[Vector2i(x, y)] = Terrain.GRASS
	types[Vector2i(1, 1)] = Terrain.FOREST
	types[Vector2i(2, 1)] = Terrain.FOREST
	types[Vector2i(4, 4)] = Terrain.MOUNTAIN
	types[Vector2i(3, 4)] = Terrain.HILLS
	return HexMap.from_types(types)


func test_land_and_forest() -> void:
	check(Terrain.move_cost(Terrain.FOREST, 0, 0) == 2 and Terrain.move_cost(Terrain.DENSE_FOREST, 0, 0) == 3, "Wald 2, dichter Wald 3")
	check(Terrain.move_cost(Terrain.MOUNTAIN, 1, 0) == 3 and Terrain.move_cost(Terrain.HILLS, 1, 0) == 2, "Gebirge 3, Huegel 2")
	check(Terrain.move_cost(Terrain.SWAMP, Terrain.WINTER, 1) == 1, "Gefrorener Sumpf: 1")
	var m := land_map()
	var o := WorldObjects.from_dict({"1,1,L": "tree_apple", "2,1,L": "tree_blossom", "4,4,R": "ore",
		"4,4,L": "crystal", "0,4,L": "herbs", "0,5,L": "reeds", "5,0,L": "tree_bare"})
	var s := GameState.new_game(["A", "B"], [Vector2i(0, 4), Vector2i(5, 5)], 0, "t", {"season_length": 10})
	check(run_action(s, m, o, Vector2i(0, 4), ResourceConfig.ACT_COLLECT) == "", "Kraeuter sammeln")
	check(s.current()["inv"]["kraeuter"] == 1 and s.current()["inv"]["aeste"] == 0, "Kraeuter geben nur Kraeuter")
	var s2 := GameState.new_game(["A", "B"], [Vector2i(4, 4), Vector2i(5, 5)], 0, "t", {"season_length": 10})
	var ore_move := GameRules.make_action_at(s2, m, o, Vector2i(4, 4), ResourceConfig.ACT_MINE)
	for mv in ore_move.get("moves", []):
		GameRules.apply(s2, mv)
	check(s2.current()["inv"]["erz"] == 1 or s2.current()["inv"]["selten"] == 1, "Im Gebirge: Erz oder Seltenes")
	# Wald waechst nach, solange noch ein Baum steht
	var f := GameState.new_game(["A", "B"], [Vector2i(1, 1), Vector2i(5, 5)], 0, "t", {"season_length": 10})
	var plan := GameRules.make_action_at(f, m, o, Vector2i(1, 1), ResourceConfig.ACT_FELL)
	check(not plan.has("error") and plan["moves"][-1]["regrow"] == true, "Waldbaum mit Nachbar waechst nach")
	for mv in plan["moves"]:
		GameRules.apply(f, mv)
	check(f.is_gone("1,1,L"), "Gefaellt")
	f.players[0]["pos"] = Vector2i(2, 1)
	f.players[0]["steps_left"] = 4
	var last := GameRules.make_action_at(f, m, o, Vector2i(2, 1), ResourceConfig.ACT_FELL)
	check(not last.has("error") and last["moves"][-1]["regrow"] == false, "Letzter Baum des Waldes: waechst nicht nach (Warnung)")
	for mv in last["moves"]:
		GameRules.apply(f, mv)
	f.round_number += ResourceConfig.FOREST_REGROW_ROUNDS
	check(not f.is_gone("1,1,L") and f.resource_amount("1,1,L", "tree_apple") == ResourceConfig.STOCK["tree_apple"], "Erster Baum ist nachgewachsen")
	check(f.is_gone("2,1,L"), "Letzter Baum bleibt weg")
	check(GameState.from_json(f.to_json()).is_gone("2,1,L"), "Nachwachsen ueberlebt JSON")
	var single := GameState.new_game(["A", "B"], [Vector2i(5, 0), Vector2i(5, 5)], 0, "t", {"season_length": 10})
	var lone := GameRules.make_action_at(single, m, o, Vector2i(5, 0), ResourceConfig.ACT_FELL)
	check(lone["moves"][-1]["regrow"] == false, "Einzelbaum auf der Wiese waechst nie nach")
	# Lager am Startfeld
	var l := GameState.new_game(["A", "B"], [Vector2i(0, 0), Vector2i(5, 5)], 0, "t")
	l.players[0]["inv"]["holz"] = 5
	var put := {"type": GameRules.TYPE_STORE, "player": 0, "round": 1, "item": "holz", "amount": 4}
	check(GameRules.validate(l, m, put, o) == "", "Einlagern im Lager")
	GameRules.apply(l, put)
	check(l.players[0]["inv"]["holz"] == 1 and l.players[0]["store"]["holz"] == 4, "4 Holz im Lager")
	var take := {"type": GameRules.TYPE_STORE, "player": 0, "round": 1, "item": "holz", "amount": -5}
	check(GameRules.validate(l, m, take, o) != "", "Mehr auslagern als da ist: nein")
	l.players[0]["pos"] = Vector2i(1, 0)
	check(GameRules.validate(l, m, put, o) != "", "Nur im eigenen Lager")
	check(GameState.from_json(l.to_json()).players[0]["store"]["holz"] == 4, "Lager ueberlebt JSON")


func test_weather() -> void:
	check(Weather.for_round(5, 3, 10) == Weather.for_round(5, 3, 10), "Wetter aus dem Seed reproduzierbar")
	check(Weather.for_round(5, 3, 10) == Weather.for_round(5, 4, 10), "Wetter haelt zwei Runden")
	check(Weather.for_round(5, 3, 0) == "", "Ohne Jahreszeiten kein Wetter")
	var winter_kinds := {}
	for r in range(31, 41):
		winter_kinds[Weather.for_round(7, r, 10)] = true
	check(not winter_kinds.has(Weather.RAIN) and not winter_kinds.has(Weather.DROUGHT), "Im Winter kein Regen/keine Duerre")
	check(Weather.move_extra(Weather.BLIZZARD, Terrain.MOUNTAIN) == 2 and Weather.move_extra(Weather.BLIZZARD, Terrain.GRASS) == 1,
		"Schneesturm: Gebirge +2, Wiese +1")
	check(Weather.move_extra(Weather.SNOW, Terrain.GRASS) == 0 and Weather.move_extra(Weather.SNOW, Terrain.FOREST) == 1,
		"Schnee: Wiese normal, Wald +1")
	check(Weather.move_extra(Weather.DROUGHT, Terrain.RIVER) == -1, "Duerre: Fluss leichter")
	check(Weather.sight_mod(Weather.FOG) == -2, "Nebel: Sicht -2")
	# Wirkung im Spielstand: Runde mit Nebel suchen, Sicht sinkt (mindestens 1)
	var s := GameState.new_game(["A", "B"], [Vector2i(0, 0), Vector2i(5, 5)], 0, "t", {"season_length": 10, "map": {"seed": 3}})
	var clear := -1
	var foggy := -1
	for r in range(1, 41):
		s.round_number = r
		if s.weather() == Weather.FOG and foggy < 0:
			foggy = s.sight_range(0)
		if s.weather() == Weather.SUN and clear < 0:
			clear = s.sight_range(0)
	check(foggy >= 1 and (clear < 0 or foggy <= clear), "Nebel verringert die Sicht (%d statt %d)" % [foggy, clear])
	check(s.forecast() != "" , "Vorhersage gibt ein Wetter")


func test_player_trade() -> void:
	var m := small_map()
	var s := GameState.new_game(["A", "B"], [Vector2i(0, 0), Vector2i(5, 5)], 0, "t")
	s.players[0]["inv"]["holz"] = 4
	s.players[1]["inv"]["fisch"] = 3
	# A bietet 3 Holz + Karte der Umgebung gegen 2 Fisch
	var offer := Trade.make_offer(s, 1, {"holz": 3}, {"fisch": 2}, Trade.MAP_NEAR, Trade.MAP_NONE)
	check(GameRules.validate(s, m, offer) == "", "Angebot machen geht")
	check(GameRules.validate(s, m, Trade.make_offer(s, 0, {"holz": 1}, {})) != "", "Nicht an sich selbst")
	check(GameRules.validate(s, m, Trade.make_offer(s, 1, {"holz": 9}, {})) != "", "Nicht mehr anbieten als man hat")
	check(GameRules.validate(s, m, Trade.make_offer(s, 1, {}, {})) != "", "Leeres Angebot abgelehnt")
	GameRules.apply(s, offer)
	check(s.offers.size() == 1 and s.offers[0]["id"] == "o1", "Angebot liegt offen")
	var id: String = s.offers[0]["id"]
	var accept := {"type": GameRules.TYPE_ACCEPT, "player": 0, "round": s.round_number, "offer": id}
	check(GameRules.validate(s, m, accept) != "", "Nur der Empfaenger kann annehmen")
	check(not s.is_explored(1, Vector2i(0, 0)), "B kennt A's Gegend noch nicht")
	check(Trade.new_cells(s, 0, 1, Trade.MAP_NEAR) > 0, "Karte bringt B neue Felder")
	GameRules.apply(s, GameRules.make_end_turn(s))  # B ist dran
	accept["player"] = 1
	accept["round"] = s.round_number
	check(GameRules.validate(s, m, accept) == "", "B kann annehmen")
	GameRules.apply(s, accept)
	check(s.players[0]["inv"]["holz"] == 1 and s.players[1]["inv"]["holz"] == 3, "Holz gewechselt")
	check(s.players[1]["inv"]["fisch"] == 1 and s.players[0]["inv"]["fisch"] == 2, "Fisch gewechselt")
	check(s.is_explored(1, Vector2i(0, 0)), "B kennt jetzt A's Gegend (Karte gehandelt)")
	check(s.offers.is_empty(), "Angebot erledigt")
	# Angebot, das beim Annehmen nicht mehr erfuellbar ist
	var t := GameState.new_game(["A", "B"], [Vector2i(0, 0), Vector2i(5, 5)], 0, "t")
	t.players[0]["inv"]["stein"] = 2
	GameRules.apply(t, Trade.make_offer(t, 1, {"stein": 2}, {}, Trade.MAP_NONE, Trade.MAP_ALL))
	t.players[0]["inv"]["stein"] = 0
	GameRules.apply(t, GameRules.make_end_turn(t))
	var acc := {"type": GameRules.TYPE_ACCEPT, "player": 1, "round": t.round_number, "offer": "o1"}
	check(GameRules.validate(t, m, acc) != "", "Geber hat die Steine nicht mehr: nicht annehmbar")
	var no := {"type": GameRules.TYPE_WITHDRAW, "player": 1, "round": t.round_number, "offer": "o1"}
	check(GameRules.validate(t, m, no) == "", "Ablehnen geht")
	GameRules.apply(t, no)
	check(t.offers.is_empty(), "Abgelehnt = weg")
	check(GameState.from_json(s.to_json()).offer_seq == 1, "Angebotszaehler ueberlebt JSON")
	# KI nimmt faire Angebote an, unfaire nicht
	var k := GameState.new_game(["A", "KI"], [Vector2i(0, 0), Vector2i(5, 5)], 0, "t")
	k.players[0]["inv"]["obst"] = 3
	k.players[1]["inv"]["stein"] = 3
	GameRules.apply(k, Trade.make_offer(k, 1, {"obst": 2}, {"stein": 1}))
	GameRules.apply(k, Trade.make_offer(k, 1, {"obst": 1}, {"stein": 3}))
	GameRules.apply(k, GameRules.make_end_turn(k))
	var r1 := SimpleAI.offer_reply(k)
	check(r1["type"] == GameRules.TYPE_ACCEPT, "KI nimmt faires Angebot an")
	GameRules.apply(k, r1)
	var r2 := SimpleAI.offer_reply(k)
	check(r2["type"] == GameRules.TYPE_WITHDRAW, "KI lehnt unfaires Angebot ab")


func test_tile_info() -> void:
	var m := land_map()
	var o := WorldObjects.from_dict({"1,1,L": "tree_apple", "4,4,R": "ore", "0,4,L": "herbs"})
	var s := GameState.new_game(["A", "B"], [Vector2i(0, 0), Vector2i(5, 5)], 0, "t")
	var text := TileInfo.describe(s, m, o, Vector2i(1, 1), -1)
	check(text.contains("Wald") and text.contains("2 Schritte"), "Info: Gelaende und Schritte (%s)" % text.get_slice("
", 0))
	check(text.contains("Apfelbaum: 3/3") and text.contains("Sammeln: Äste + Obst"), "Info: Baum mit Vorrat und Ertrag")
	check(TileInfo.describe(s, m, o, Vector2i(4, 4), -1).contains("Erzader: 3/3"), "Info: Erz")
	check(TileInfo.describe(s, m, o, Vector2i(4, 4), 0) == "Unerkundet", "Info: Unerkundetes bleibt verborgen")
	check(TileInfo.describe(s, m, o, Vector2i(0, 0), -1).contains("Lager von A"), "Info: Lager")
	s.resources["1,1,L"] = {"amount": 1, "since": 1, "gone": false}
	check(TileInfo.describe(s, m, o, Vector2i(1, 1), -1).contains("1/3 · +1 in"), "Info: Nachwachsen")
	s.resources["1,1,L"] = {"amount": 0, "since": 1, "gone": true, "regrow": true}
	check(TileInfo.describe(s, m, o, Vector2i(1, 1), -1).contains("wächst in 8 Runden nach"), "Info: gefaellter Waldbaum")

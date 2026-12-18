extends SceneTree
## Tests fuer die reine Spiellogik (ohne Grafik). Ausfuehren mit:
##   godot --headless --path asynk-rpg -s res://tests/test_rules.gd
## Beendet sich mit Code 0, wenn alles passt, sonst 1.

var _failures := 0
var _checks := 0


func _init() -> void:
	test_pathfinding()
	test_teams()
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
	test_village_blocked()
	test_web_server()
	test_ui_scale()
	test_routes()
	test_exploration()
	test_sight_heights()
	test_fog_routes()
	test_sites()
	test_phase21_fixes()
	test_progress()
	test_resource_pips()
	test_actions_and_collect_item()
	test_modes()
	test_merge_migration()
	test_buildings()
	test_werkstatt()
	test_fahrzeuge()
	test_projekte()
	test_kampf()
	test_menue_eintraege()
	test_bruecke()
	test_regeln_v2()
	test_ausbau()
	test_drive_game()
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


func test_teams() -> void:
	var m := small_map()
	var s := GameState.new_game(["A", "B", "C"], [Vector2i(0, 0), Vector2i(1, 1), Vector2i(3, 3)], GameRules.STEPS_PER_TURN, "test")
	# A laedt C ein, C nimmt in seinem Zug an.
	var inv := GameRules.make_team_invite(s, 2)
	check(GameRules.validate(s, m, inv) == "", "Einladen geht")
	GameRules.apply(s, inv)
	check(GameRules.validate(s, m, inv) != "", "Doppelt einladen nicht")
	for i in 2:
		GameRules.apply(s, GameRules.make_end_turn(s))
	check(s.turn_player == 2, "C ist dran")
	var ans := GameRules.make_team_answer(s, 0, true)
	check(GameRules.validate(s, m, ans) == "", "Annehmen geht")
	GameRules.apply(s, ans)
	check(s.team_of(0) == "A" and s.team_of(2) == "A", "A und C bilden Team A")
	check(s.team_invites.is_empty(), "Einladung erledigt")
	check(not s.is_active(0), "A ist mitten in Cs Zug fertig (kein Doppelzug)")
	GameRules.apply(s, GameRules.make_end_turn(s))
	# Neue Runde: Team A (A und C) zieht gemeinsam, dann B.
	check(s.round_number == 2 and s.turn_player == 0, "Runde 2 beginnt mit Team A")
	check(s.is_active(0) and s.is_active(2) and not s.is_active(1), "A und C gleichzeitig dran, B nicht")
	check(s.players[2]["steps_left"] > 0 and s.players[2]["actions_left"] > 0, "C hat Schritte und Aktionen")
	# C zieht, obwohl A der Zughalter ist.
	var c_move := {"type": GameRules.TYPE_MOVE, "player": 2, "round": 2, "path": [[3, 2]]}
	check(GameRules.validate(s, m, c_move) == "", "C darf im Team-Zug laufen: " + GameRules.validate(s, m, c_move))
	GameRules.apply(s, c_move)
	check(s.players[2]["pos"] == Vector2i(3, 2) and s.turn_player == 0, "C ist gelaufen, A bleibt Zughalter")
	check(s.current_player == 0, "Ohne actor ist der Zughalter der aktuelle Spieler")
	# Teammitglieder duerfen aufs selbe Feld, Fremde nicht.
	s.players[2]["pos"] = Vector2i(1, 0)
	check(not s.occupied_cells(0).has(Vector2i(1, 0)), "Teammitglied blockiert kein Feld")
	check(s.occupied_cells(0).has(Vector2i(1, 1)), "Gegner blockiert sein Feld")
	# Geteilte Sicht
	s.explored[s.players[2]["id"]]["9,9"] = 1
	check(s.is_explored(0, Vector2i(9, 9)) and not s.is_explored(1, Vector2i(9, 9)), "Team teilt die Sicht")
	# A beendet, Team noch nicht fertig; C beendet -> B ist dran.
	GameRules.apply(s, GameRules.make_end_turn_for(s, 0))
	check(s.turn_player == 0 and s.is_active(2) and not s.is_active(0), "A fertig, C noch dran")
	GameRules.apply(s, GameRules.make_end_turn_for(s, 2))
	check(s.turn_player == 1 and s.is_active(1), "Dann ist B dran")
	GameRules.apply(s, GameRules.make_end_turn(s))
	check(s.round_number == 3 and s.turn_player == 0, "Runde 3, wieder Team A")
	# Spielstand mit Team ueberlebt JSON
	var r := GameState.from_json(s.to_json())
	check(r.team_of(2) == "A" and r.is_active(2), "Team und Zugstatus im Spielstand")
	# Verlassen beendet den eigenen Zug und loest das Zweier-Team auf.
	s.actor = 2
	var leave := GameRules.make_team_leave(s)
	s.actor = -1
	check(GameRules.validate(s, m, leave) == "", "Verlassen geht")
	GameRules.apply(s, leave)
	check(s.team_of(0) == "" and s.team_of(2) == "", "Team aufgeloest")
	check(s.is_active(0) and not s.is_active(2), "A zieht allein weiter")
	# Gemeinsamer Sieg: Punkte zaehlen fuers Team
	var w := GameState.new_game(["A", "B", "C"], [Vector2i(0, 0), Vector2i(1, 1), Vector2i(3, 3)], GameRules.STEPS_PER_TURN, "test")
	w.settings["win"] = {"type": "points", "rounds": 1}
	w.players[0]["team"] = "A"
	w.players[2]["team"] = "A"
	w.players[1]["inv"][ResourceConfig.HOLZ] = 5
	w.players[0]["inv"][ResourceConfig.HOLZ] = 3
	w.players[2]["inv"][ResourceConfig.HOLZ] = 3
	w.round_number = 2
	var res := GameRules.check_winner(w)
	check(res["over"] and res["winner"] == 0 and res["reason"].contains("Team A"), "Team gewinnt mit 6 gegen 5: " + str(res))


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
	check(s.current_player == 0 and s.current()["steps_left"] == GameRules.STEPS_PER_TURN, "A beginnt mit 6 Schritten")
	s.players[0]["steps_left"] = 4
	var mv := GameRules.make_move_to(s, m, Vector2i(2, 0))
	check(not mv.is_empty(), "A kann 2 Felder weit gehen")
	check(GameRules.validate(s, m, mv) == "", "Zug ist gueltig")
	GameRules.apply(s, mv)
	check(s.players[0]["pos"] == Vector2i(2, 0), "A steht auf (2,0)")
	check(s.players[0]["steps_left"] == 2, "A hat noch 2 Schritte")
	check(GameRules.make_move_to(s, m, Vector2i(5, 0)).is_empty(), "3 Felder geht nicht mehr")
	GameRules.apply(s, GameRules.make_end_turn(s))
	check(s.current_player == 1 and s.round_number == 1, "B ist dran, noch Runde 1")
	check(s.players[1]["steps_left"] == GameRules.STEPS_PER_TURN and s.players[0]["steps_left"] == 0, "Schritte wurden weitergegeben")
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
	s.players[0]["steps_left"] = 4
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
	s.current()["actions_left"] = 3
	# Hinlaufen (1 Schritt) + Sammeln (1 Aktion) am Apfelbaum.
	check(run_action(s, m, o, Vector2i(1, 0), ResourceConfig.ACT_COLLECT) == "", "Sammeln am Apfelbaum geht")
	var inv: Dictionary = s.current()["inv"]
	check(inv[ResourceConfig.AESTE] + inv[ResourceConfig.LAUB] + inv[ResourceConfig.OBST] == 1, "Sammeln gibt eine Sorte")
	check(s.current()["steps_left"] == GameRules.STEPS_PER_TURN - 1 and s.current()["actions_left"] == 2,
		"Laufen kostet 1 Schritt, Sammeln 1 Aktion")
	check(s.resource_amount("1,0,L", ResourceConfig.KIND_TREE_APPLE) == 2, "Vorrat sinkt auf 2")
	# Stein abbauen auf demselben Feld (kein Laufen).
	check(run_action(s, m, o, Vector2i(1, 0), ResourceConfig.ACT_MINE) == "", "Mine geht")
	check(s.current()["inv"][ResourceConfig.STEIN] == 1, "Mine gibt Stein")
	# Faellen: Holz, Baum weg.
	check(run_action(s, m, o, Vector2i(1, 0), ResourceConfig.ACT_FELL) == "", "Faellen geht")
	check(s.current()["inv"][ResourceConfig.HOLZ] == ResourceConfig.FELL_WOOD, "Faellen gibt Holz")
	check(s.is_gone("1,0,L"), "Baum ist nach dem Faellen weg")
	check(run_action(s, m, o, Vector2i(1, 0), ResourceConfig.ACT_COLLECT) != "", "Gefaellter Baum: kein Sammeln mehr")
	check(s.current()["steps_left"] == GameRules.STEPS_PER_TURN - 1 and s.current()["actions_left"] == 0, "1 Schritt, 3 Aktionen verbraucht")
	check(run_action(s, m, o, Vector2i(1, 0), ResourceConfig.ACT_MINE) == GameRules.NO_ACTIONS, "Ohne Aktionen kein Abbauen")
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
	check(s.current()["actions_left"] < ResourceConfig.ACTION_COST or s.current()["steps_left"] <= 0, "KI hat ihre Schritte/Aktionen genutzt")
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
	for case in [[1, ResourceConfig.OBST], [11, ResourceConfig.OBST], [21, ResourceConfig.LAUB], [31, ""]]:
		var s := GameState.new_game(["A", "B"], [Vector2i(1, 0), Vector2i(5, 5)], GameRules.STEPS_PER_TURN, "t",
			{"season_length": 10})
		s.round_number = case[0]
		for mv in s.history:
			pass
		check(run_action(s, m, o, Vector2i(1, 0), ResourceConfig.ACT_COLLECT) == "", "Sammeln in Runde %d" % case[0])
		var inv: Dictionary = s.current()["inv"]
		var got: int = inv[ResourceConfig.AESTE] + inv[ResourceConfig.LAUB] + inv[ResourceConfig.OBST]
		check(got == 1, "Genau eine Sorte (Runde %d)" % case[0])
		if case[1] == "":
			check(inv[ResourceConfig.AESTE] == 1, "Winter: nur Aeste")
		else:
			var possible := ResourceConfig.yields(ResourceConfig.ACT_COLLECT, ResourceConfig.KIND_TREE_APPLE, s.season())
			check(possible.has(case[1]) and possible.has(ResourceConfig.AESTE), "Runde %d: %s moeglich" % [case[0], case[1]])
			if case[0] == 21:
				check(not possible.has(ResourceConfig.OBST), "Herbst: kein Obst")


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
	check(s.players[0]["steps_left"] == GameRules.STEPS_PER_TURN and s.players[0]["actions_left"] == s.action_points(0) - GameRules.QUEST_ACTION_COST,
		"Abgeben kostet 1 Aktion, keinen Schritt")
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
	check(Attributes.move_points(fast) == ((2 + (7 + 8) / 4) * 3 + 1) / 2, "Bewegung = (2 + (END+DEX)/4) x 1,5 (Hase +1 DEX)")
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
	var o := WorldObjects.from_dict({"1,1,L": "tree_apple", "2,1,L": "tree_blossom", "4,4,R": "stone",
		"0,5,L": "reeds", "5,0,L": "tree_bare"})
	var s := GameState.new_game(["A", "B"], [Vector2i(0, 5), Vector2i(5, 5)], 0, "t", {"season_length": 10})
	check(run_action(s, m, o, Vector2i(0, 5), ResourceConfig.ACT_COLLECT) == "", "Schilf sammeln")
	check(s.current()["inv"]["fasern"] == 1 and s.current()["inv"]["aeste"] == 0, "Schilf gibt Fasern")
	var s2 := GameState.new_game(["A", "B"], [Vector2i(4, 4), Vector2i(5, 5)], 0, "t", {"season_length": 10})
	var ore_move := GameRules.make_action_at(s2, m, o, Vector2i(4, 4), ResourceConfig.ACT_MINE)
	for mv in ore_move.get("moves", []):
		GameRules.apply(s2, mv)
	check(s2.current()["inv"]["stein"] == 1, "Im Gebirge: Stein abbauen")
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
	s.explored[s.players[1]["id"]] = {"4,4": 1}  # B kennt nur das eigene Feld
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
	var o := WorldObjects.from_dict({"1,1,L": "tree_apple", "4,4,R": "stone", "0,4,L": "reeds"})
	var s := GameState.new_game(["A", "B"], [Vector2i(0, 0), Vector2i(5, 5)], 0, "t")
	var text := TileInfo.describe(s, m, o, Vector2i(1, 1), -1)
	check(text.contains("Wald") and text.contains("2 Schritte"), "Info: Gelaende und Schritte (%s)" % text.get_slice("
", 0))
	check(text.contains("Apfelbaum: 3/3") and text.contains("Sammeln: Äste / Laub / Obst (selten: Kräuter, Seltenes)"), "Info: Baum mit Vorrat und Ertrag")
	check(TileInfo.describe(s, m, o, Vector2i(4, 4), -1).contains("Abbauen: Stein (selten: Erz, Seltenes)"), "Info: Stein mit Erz-Fund")
	s.explored[s.players[0]["id"]] = {"0,0": 1}
	check(TileInfo.describe(s, m, o, Vector2i(4, 4), 0) == "Unerkundet", "Info: Unerkundetes bleibt verborgen")
	check(TileInfo.describe(s, m, o, Vector2i(0, 0), -1).contains("Lager von A"), "Info: Lager")
	s.resources["1,1,L"] = {"amount": 1, "since": 1, "gone": false}
	check(TileInfo.describe(s, m, o, Vector2i(1, 1), -1).contains("1/3 · +1 in"), "Info: Nachwachsen")
	s.resources["1,1,L"] = {"amount": 0, "since": 1, "gone": true, "regrow": true}
	check(TileInfo.describe(s, m, o, Vector2i(1, 1), -1).contains("wächst in 8 Runden nach"), "Info: gefaellter Waldbaum")


## Doerfer betritt man nicht; man besucht sie vom Nachbarfeld aus.
func test_village_blocked() -> void:
	var m := land_map()
	var s := GameState.new_game(["A"], [Vector2i(0, 0)], 0, "t")
	s.villages["2,0,V"] = "village_fuchs_1"
	check(GameRules.is_village_cell(s, Vector2i(2, 0)), "Dorf-Feld erkannt")
	check(GameRules.step_cost(s, m, Vector2i(2, 0)) == 0, "Dorf-Feld ist nicht begehbar")
	check(GameRules.make_move_to(s, m, Vector2i(2, 0)).is_empty(), "Kein Zug aufs Dorf")
	var ids: Array = []
	for e in GameRules.actions_at(s, m, null, 0, Vector2i(2, 0)):
		ids.append(e["id"])
	check(not ids.has("walk"), "Kein 'Hinlaufen' aufs Dorf")
	var o := WorldObjects.from_dict({"2,0,V": "village_fuchs_1"})
	check(not GameRules.work_cells(s, m, "2,0,V").has(Vector2i(2, 0)), "Besuchen nur vom Nachbarfeld")
	check(not GameRules.work_cells(s, m, "2,0,V").is_empty() and o.kind("2,0,V") != "", "Nachbarfelder vorhanden")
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
	var full := GameRules.STEPS_PER_TURN
	check(plan["turns"] == ceili(plan["cost"] / float(full)), "Rundenzahl = Kosten / %d (%d)" % [full, plan["turns"]])
	check(plan["segments"][0].size() == full, "Erster Zug: %d Felder" % full)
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
			if m2.path_cost(seg, GameRules.cost_func(s, m2)) > GameRules.STEPS_PER_TURN:
				seg_ok = false
		check(seg_ok, "Kein Segment ueber %d Schritte" % GameRules.STEPS_PER_TURN)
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
	# HexMap.distance passt zu HexCoord (Nebel/Sicht nutzen HexCoord)
	for c in [Vector2i(0, 0), Vector2i(2, 2), Vector2i(2, -1), Vector2i(-3, 1), Vector2i(4, 7)]:
		check(HexMap.distance(Vector2i(0, 0), c) == HexCoord.distance(Vector2i(0, 0), c), "Abstand wie HexCoord: %s" % c)
	check(HexMap.cells_within(Vector2i(5, 5), 2).size() == HexCoord.area(Vector2i(5, 5), 2).size(), "Umkreis wie HexCoord")
	var s := GameState.new_game(["A", "B"], [Vector2i(0, 1), Vector2i(11, 0)], 0, "t")
	var sight := s.sight_range(0)
	var r := GameRules.explore_range(s, 0)
	check(r == sight, "Erkundungsweite = Sichtweite (%d)" % sight)
	check(GameRules.is_explored(s, 0, Vector2i(0, 1)), "Startfeld ist erkundet (Nebel)")
	check(GameRules.in_explore_range(s, 0, Vector2i(0, 1) + Vector2i(r, 0)) and not GameRules.in_explore_range(s, 0, Vector2i(0, 1) + Vector2i(r + 1, 0)), "Erkundungsweite um die Figur")


func test_sight_heights() -> void:
	# Huegel auf (3,1) verdeckt die Ebene dahinter, den Berg (5,1) nicht.
	var m := long_map({Vector2i(3, 1): Terrain.HILLS, Vector2i(5, 1): Terrain.MOUNTAIN})
	var from := Vector2i(0, 1)
	check(Sight.line(from, Vector2i(4, 1)) == [from, Vector2i(1, 1), Vector2i(2, 1), Vector2i(3, 1), Vector2i(4, 1)], "Linie entlang der Reihe")
	check(Sight.can_see(m, from, Vector2i(3, 1), 6), "Huegel selbst sichtbar")
	check(not Sight.can_see(m, from, Vector2i(4, 1), 6), "Ebene hinter dem Huegel verdeckt")
	check(Sight.can_see(m, from, Vector2i(5, 1), 6), "Berg hinter dem Huegel sichtbar")
	check(not Sight.can_see(m, from, Vector2i(7, 1), 6), "Hinter dem Berg verdeckt")
	# Vom Huegel aus weiter (+1), aber nur auf Tieferes
	var hm := long_map({Vector2i(0, 1): Terrain.HILLS})
	check(Sight.can_see(hm, from, Vector2i(7, 1), 6) and not Sight.can_see(hm, from, Vector2i(8, 1), 6), "Vom Huegel 1 Feld weiter")
	var bm := long_map({Vector2i(0, 1): Terrain.MOUNTAIN})
	check(Sight.can_see(bm, from, Vector2i(8, 1), 6) and not Sight.can_see(bm, from, Vector2i(9, 1), 6), "Vom Berg 2 Felder weiter")
	# Wald verdeckt (Baeume), auf dem Huegel schaut man drueber
	var wm := long_map({Vector2i(2, 1): Terrain.FOREST})
	check(not Sight.can_see(wm, from, Vector2i(4, 1), 6), "Wald verdeckt die Ebene dahinter")
	wm = long_map({Vector2i(2, 1): Terrain.FOREST, Vector2i(0, 1): Terrain.HILLS})
	check(Sight.can_see(wm, from, Vector2i(4, 1), 6), "Vom Huegel ueber den Wald")
	# Aufdecken im Spiel nutzt die Hoehen
	var s := GameState.new_game(["A", "B"], [from, Vector2i(11, 0)], 0, "t", {}, [], m)
	check(s.is_explored(0, Vector2i(3, 1)) and not s.is_explored(0, Vector2i(4, 1)), "Aufdecken: hinter dem Huegel bleibt Nebel")
	check(s.duplicate_state().map == m, "Kopie behaelt die Karte")
	# Sicht doppelt, Bewegung x1,5
	var c := Attributes.normalize_char({})
	check(Attributes.sight_range(c) == 2 * Attributes.effect(c, "sight"), "Sicht = 2 x Attributwert")


func test_fog_routes() -> void:
	var m := long_map({Vector2i(6, 1): Terrain.OCEAN})
	var s := GameState.new_game(["A", "B"], [Vector2i(0, 1), Vector2i(11, 0)], 0, "t")
	s.explored[s.players[0]["id"]] = {"0,1": 1, "1,1": 1, "2,1": 1, "1,0": 1, "0,0": 1}
	var target := Vector2i(10, 1)
	var plan := GameRules.plan_route(s, m, 0, target)
	var straight := Sight.line(Vector2i(0, 1), target).slice(1)
	check(not plan.is_empty() and plan["path"] == straight, "Ins Unerkundete: gerade Linie")
	check(not plan["blocked"], "Vorschau kennt das Wasser im Nebel nicht")
	var r := GameRules.make_route_moves(s, m, target)
	var mv: Dictionary = r["moves"][-1]
	check(mv["type"] == GameRules.TYPE_MOVE and mv["path"][-1] == [5, 1], "Laeuft bis vor das Wasser")
	check(r["moves"].size() == 1, "Kein Ziel gemerkt, wenn der Weg versperrt ist")
	# Mit gemerktem Ziel: wird beim Hindernis geloescht
	GameRules.apply(s, GameRules.make_set_goal(s, target))
	var r2 := GameRules.make_route_moves(s, m, target)
	check(r2["moves"][0]["type"] == GameRules.TYPE_SET_GOAL and r2["moves"][0]["cell"] == null, "Ziel wird aufgegeben")
	# Erkundetes Ziel: kluger Weg um das Wasser herum
	s.explored[s.players[0]["id"]] = {}
	for x in 12:
		for y in 3:
			s.explored[s.players[0]["id"]]["%d,%d" % [x, y]] = 1
	var known := GameRules.plan_route(s, m, 0, target)
	check(not known.is_empty() and not known["path"].has(Vector2i(6, 1)), "Erkundet: Weg um das Wasser")


func test_sites() -> void:
	# Anzahl: 2-3 je 1600 Felder
	var ok := true
	for seed_value in 20:
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		var n := Sites.count_for(1600, rng)
		var big := Sites.count_for(4900, rng)
		if n < 2 or n > 3 or big < 6 or big > 9:
			ok = false
	check(ok, "Orte: 2-3 je 1600 Felder")
	var gen := MapGen.generate({"preset": MapGen.PRESET_CONTINENTS, "size": "small", "seed": 42})
	var placed := []
	for id in gen["objects"]:
		if Sites.is_site(gen["objects"][id]):
			placed.append(WorldObjects.id_cell(id))
	check(placed.size() >= 2 and placed.size() <= 3, "Kleine Karte (40x40): %d Orte" % placed.size())
	var spaced := true
	for a in placed:
		for b in placed:
			if a != b and HexCoord.distance(a, b) < Sites.MIN_GAP:
				spaced = false
	check(spaced, "Orte mit Abstand zueinander")

	# Untersuchen: wer zuerst kommt
	var m := small_map()
	var o := small_objects()
	var spring := WorldObjects.make_id(Vector2i(3, 0), WorldObjects.SLOT_SITE)
	o.set_kind(spring, Sites.SPRING)
	var s := new_state()
	var a := GameRules.actions_at(s, m, o, 0, Vector2i(3, 0))
	check(_entry(a, "investigate")["enabled"], "Menue: Untersuchen")
	var plan := GameRules.make_investigate_at(s, m, o, Vector2i(3, 0))
	check(not plan.has("error") and plan["moves"][-1]["type"] == GameRules.TYPE_INVESTIGATE, "Hinlaufen + Untersuchen")
	for mv in plan.get("moves", []):
		check(GameRules.validate(s, m, mv, o) == "", "Zug gueltig: %s" % mv["type"])
		GameRules.apply(s, mv)
	var f := Sites.find(s, spring, Sites.SPRING)
	check(s.players[0]["inv"][ResourceConfig.KRAEUTER] == f["items"][ResourceConfig.KRAEUTER], "Fund im Gepaeck")
	check(s.sites.get(spring) == s.players[0]["id"], "Ort gehoert dem Finder")
	check(s.players[0]["steps_left"] == GameRules.STEPS_PER_TURN - 3 and s.players[0]["actions_left"] == s.action_points(0) - Sites.STEP_COST,
		"Untersuchen kostet %d Aktionen" % Sites.STEP_COST)
	check(Sites.find(s, spring, Sites.SPRING) == f, "Fund ist fest (gleich auf allen Geraeten)")
	check(GameState.from_json(s.to_json()).sites == s.sites, "Untersuchte Orte ueberleben JSON")
	GameRules.apply(s, GameRules.make_end_turn(s))
	s.players[1]["pos"] = Vector2i(3, 0)
	s.reveal(1, Vector2i(3, 0))
	var again := {"type": GameRules.TYPE_INVESTIGATE, "player": 1, "round": s.round_number, "target": spring, "kind": Sites.SPRING}
	check(GameRules.validate(s, m, again, o) == "Schon untersucht", "Zweiter Spieler bekommt nichts mehr")
	check(not _entry(GameRules.actions_at(s, m, o, 1, Vector2i(3, 0)), "investigate")["enabled"], "Menue: schon untersucht")
	check(TileInfo.describe(s, m, o, Vector2i(3, 0), 1).contains("schon untersucht von A"), "Info nennt den Finder")

	# Verborgene Orte nur mit genug Gespuer (PER + INT)
	var hidden := ""
	for x in 40:
		var id := WorldObjects.make_id(Vector2i(x, 0), WorldObjects.SLOT_SITE)
		if Sites.is_hidden(id, Sites.RUIN):
			hidden = id
			break
	check(hidden != "", "Es gibt verborgene Ruinen")
	var t := new_state()
	t.reveal_area(0, WorldObjects.id_cell(hidden), 1)
	t.players[0]["char"]["attrs"]["per"] = 3
	t.players[0]["char"]["attrs"]["int"] = 3
	check(not Sites.is_known(t, 0, hidden, Sites.RUIN), "Verborgen: mit wenig Gespuer unsichtbar")
	t.players[0]["char"]["attrs"]["per"] = 6
	t.players[0]["char"]["attrs"]["int"] = 6
	check(Sites.is_known(t, 0, hidden, Sites.RUIN), "Verborgen: mit PER+INT >= %d sichtbar" % Sites.HIDDEN_SENSE)
	check(not Sites.is_hidden(spring, Sites.SPRING), "Quellen sind nie verborgen")

	# Steinkreis deckt die weite Gegend auf
	var lm := long_map({Vector2i(3, 1): Terrain.HILLS})
	var lo := WorldObjects.from_dict({"3,1,S": Sites.STONES})
	var u := GameState.new_game(["A", "B"], [Vector2i(0, 1), Vector2i(11, 0)], 0, "t", {}, [], lm)
	check(not u.is_explored(0, Vector2i(11, 2)), "Ferne Ecke noch unerkundet")
	for mv in GameRules.make_investigate_at(u, lm, lo, Vector2i(3, 1)).get("moves", []):
		GameRules.apply(u, mv)
	check(u.sites.has("3,1,S") and u.is_explored(0, Vector2i(11, 2)), "Steinkreis: Aussicht deckt auf")


func _set_attrs(s: GameState, i: int, attrs: Dictionary) -> void:
	for a in attrs:
		s.players[i]["char"]["attrs"][a] = attrs[a]


func test_progress() -> void:
	# Erfahrung: Laufen und Abbauen
	var m := small_map()
	var o := small_objects()
	var s := new_state()
	GameRules.apply(s, GameRules.make_move_to(s, m, Vector2i(2, 0)))
	check(Specs.xp(s.players[0], "end+dex") == 2, "Laufen: 2 Erfahrung auf END+DEX")
	check(run_action(s, m, o, Vector2i(1, 0), ResourceConfig.ACT_MINE) == "", "Abbauen geht")
	check(Specs.xp(s.players[0], "str+dex") == 1, "Abbauen: Erfahrung auf STR+DEX")
	# Attributpunkt
	var cost := Specs.xp_cost("end+dex")
	var train := GameRules.make_train(s, "end+dex", "end")
	check(GameRules.validate(s, m, train) != "", "Zu wenig Erfahrung: kein Punkt")
	check(GameRules.validate(s, m, GameRules.make_train(s, "end+dex", "str")) != "", "Nur Attribute des Paars")
	s.players[0]["xp"]["end+dex"] = cost + 3
	check(Specs.ready_pairs(s.players[0]).has("end+dex"), "Punkt bereit")
	var end_before: int = s.players[0]["char"]["attrs"]["end"]
	check(GameRules.validate(s, m, train) == "", "Mit voller Erfahrung: Punkt verteilen")
	GameRules.apply(s, train)
	check(s.players[0]["char"]["attrs"]["end"] == end_before + 1 and Specs.xp(s.players[0], "end+dex") == 3, "+1 END, Rest-Erfahrung bleibt")

	# Pfad waehlen: Wanderer braucht END+DEX >= 9 und 300 erkundete Felder
	var t := new_state()
	_set_attrs(t, 0, {"end": 5, "dex": 4})
	check(Specs.unlock_reason(t, 0, Specs.WANDERER) != "", "Wanderer: noch zu wenig erkundet")
	for x in 30:
		for y in 10:
			t.explored[t.players[0]["id"]]["%d,%d" % [x + 100, y]] = 1
	check(Specs.unlock_reason(t, 0, Specs.WANDERER) == "", "Wanderer: wählbar")
	var steps_before := t.move_points(0)
	var choose := GameRules.make_choose_path(t, Specs.WANDERER)
	check(GameRules.validate(t, m, choose) == "", "Pfad wählen gültig")
	GameRules.apply(t, choose)
	check(Specs.level(t, 0, Specs.WANDERER) == 1, "Wanderer Stufe 1")
	check(GameRules.validate(t, m, choose) != "", "Pfad nicht doppelt")
	var lm := land_map()
	check(GameRules.cost_func(t, lm).call(Vector2i(1, 1)) == 1, "Wanderer 1: Wald kostet 1 statt 2")
	_set_attrs(t, 0, {"end": 6, "dex": 5})
	check(Specs.level(t, 0, Specs.WANDERER) == 2 and t.move_points(0) > steps_before, "Wanderer 2: +1 Schritt")
	t.players[0]["paths"].append(Specs.DIPLOMAT)
	check(Specs.unlock_reason(t, 0, Specs.SAGE).begins_with("Höchstens"), "Höchstens 2 Pfade")
	var back := GameState.from_json(t.to_json())
	check(back.players[0]["paths"] == t.players[0]["paths"] and back.players[0]["xp"] == t.players[0]["xp"], "Pfade und Erfahrung ueberleben JSON")

	# Diplomat: Geschenke staerker
	var d := new_state()
	var plain := Diplomacy.gift_points(d, 0, "3,3,V", "village_fuchs", ResourceConfig.HOLZ, 4)
	d.players[0]["paths"] = [Specs.DIPLOMAT]
	_set_attrs(d, 0, {"cha": 5, "wil": 4})
	check(Diplomacy.gift_points(d, 0, "3,3,V", "village_fuchs", ResourceConfig.HOLZ, 4) > plain, "Diplomat: Geschenke +25 %")

	# Wildnishueter Stufe 3: zweiter Begleiter, Faehigkeiten zusammen
	var w := new_state()
	w.players[0]["paths"] = [Specs.WARDEN]
	_set_attrs(w, 0, {"per": 6, "wil": 7})
	check(Specs.level(w, 0, Specs.WARDEN) == 3, "Wildnishüter Stufe 3")
	var carry0 := w.carry_limit(0)
	w.villages = {"3,3,V": "village_fuchs", "4,4,V": "village_dachs"}
	GameRules.apply(w, {"type": GameRules.TYPE_RECRUIT, "player": 0, "round": 1, "target": "3,3,V"})
	GameRules.apply(w, {"type": GameRules.TYPE_RECRUIT, "player": 0, "round": 1, "target": "4,4,V"})
	check(Specs.companions(w.players[0]).size() == 2, "Zwei Begleiter")
	check(w.carry_limit(0) > carry0, "Begleiter + Wildnishüter: mehr Tragen")
	GameRules.apply(w, {"type": GameRules.TYPE_DISMISS, "player": 0, "round": 1, "target": "3,3,V"})
	check(w.players[0]["companion"].get("village") == "4,4,V" and w.players[0]["companion2"].is_empty(), "Gezielt entlassen")

	# Wissender Stufe 3: Untersuchen kostet 1 Schritt
	var g := new_state()
	g.players[0]["paths"] = [Specs.SAGE]
	_set_attrs(g, 0, {"int": 7, "wil": 7})
	check(Sites.step_cost(g, 0) == 1, "Wissender 3: Untersuchen kostet 1 Schritt")


func test_phase21_fixes() -> void:
	# Nachwachsen behaelt den Teilfortschritt
	var s := new_state()
	var tree := "1,0,L"
	s.round_number = 3
	s.resources[tree] = {"amount": 1, "since": 1, "gone": false}
	GameRules.apply(s, {"type": GameRules.TYPE_HARVEST, "player": 0, "round": 3, "action": ResourceConfig.ACT_COLLECT,
		"target": tree, "kind": ResourceConfig.KIND_TREE_APPLE, "item": ResourceConfig.OBST})
	check(s.resource_amount(tree, ResourceConfig.KIND_TREE_APPLE) == 0, "Abgesammelt")
	s.round_number = 1 + ResourceConfig.REGROW_ROUNDS
	check(s.resource_amount(tree, ResourceConfig.KIND_TREE_APPLE) == 1, "Teilfortschritt bleibt: waechst nach %d Runden ab dem alten Stand" % ResourceConfig.REGROW_ROUNDS)
	# Belohnung ueber dem Traglimit wird gemeldet
	var q := Villages.quest_by_id("fuchs_1")
	var limit := s.carry_limit(0)
	s.players[0]["inv"][ResourceConfig.OBST] = limit - 1
	check(GameRules.quest_overflow(s, 0, q) == {ResourceConfig.OBST: 1}, "Warnung: 1 Obst ginge verloren")
	s.players[0]["inv"][ResourceConfig.OBST] = 0
	check(GameRules.quest_overflow(s, 0, q).is_empty(), "Keine Warnung mit Platz")


func test_resource_pips() -> void:
	var s := GameState.new_game(["A", "B"], [Vector2i(0, 1), Vector2i(11, 0)], GameRules.STEPS_PER_TURN, "t")
	var near_tree := WorldObjects.make_id(Vector2i(1, 1), WorldObjects.SLOT_LEFT)
	var far_tree := WorldObjects.make_id(Vector2i(8, 1), WorldObjects.SLOT_LEFT)
	var tk := ResourceConfig.KIND_TREE_APPLE
	s.resources[near_tree] = {"amount": 1, "since": 1, "gone": false}
	var i1 := GameRules.resource_info(s, 0, near_tree, tk)
	check(i1["known"] and i1["filled"] == 1 and i1["max"] == ResourceConfig.stock(tk), "In Erkundungsweite: aktueller Bestand (1 von 3)")
	check(GameRules.resource_info(s, 0, far_tree, tk).is_empty(), "Nie erkundet: nichts")
	# Weglaufen: Baum bleibt bekannt, mit dem zuletzt gesehenen Stand
	# (beim Aufdecken war er noch unberuehrt = voll)
	s.players[0]["pos"] = Vector2i(9, 1)
	var i2 := GameRules.resource_info(s, 0, near_tree, tk)
	check(not i2.is_empty() and not i2["known"] and i2["max"] == 3 and i2["filled"] == 3, "Ausser Sicht: zuletzt gesehen (voll)")
	s.reveal(0, Vector2i(0, 1))  # wieder hingeschaut: Bestand 1 gemerkt
	s.resources[near_tree] = {"amount": 0, "since": 1, "gone": false}  # danach leer gesammelt
	var i3 := GameRules.resource_info(s, 0, near_tree, tk)
	check(not i3["known"] and i3["filled"] == 1, "Ausser Sicht: letzter Stand 1, nicht der aktuelle")
	s.resources[near_tree] = {"amount": 1, "since": 1, "gone": false}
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
	var s := new_state()  # ohne Jahreszeiten: Apfelbaum gibt Aeste, Laub oder Obst
	# Baum + Stein auf (1,0), Spieler steht auf (0,0)
	var a := GameRules.actions_at(s, m, o, 0, Vector2i(1, 0))
	check(_entry(a, "walk")["enabled"] and _entry(a, "walk")["text"] == "Hinlaufen", "Baumfeld: Hinlaufen")
	check(_entry(a, "collect")["enabled"] and _entry(a, "collect")["text"].contains("Obst"), "Ein Eintrag Sammeln (Äste/Laub/Obst)")
	check(_entry(a, "collect_aeste").is_empty(), "Keine Sortenwahl mehr beim Sammeln")
	check(_entry(a, "fell")["enabled"] and _entry(a, "mine_stein")["enabled"], "Fällen und Abbauen ▸ Stein")
	check(_entry(a, "fish_fisch").is_empty(), "Kein Fischen am Baum")
	var w := GameRules.actions_at(s, m, o, 0, Vector2i(0, 1))
	check(_entry(w, "fish_fisch")["enabled"] and _entry(w, "collect").is_empty(), "Pfütze: nur Fischen")
	var e := GameRules.actions_at(s, m, o, 0, Vector2i(3, 3))
	check(e.size() == 1 and e[0]["id"] == "walk", "Leeres Feld: nur Hinlaufen")
	var v := GameRules.actions_at(s, m, o, 0, Vector2i(4, 4))
	check(_entry(v, "village")["enabled"] and _entry(v, "village")["text"].contains("Fuchsbau"), "Dorf besuchen")
	s.players[0]["steps_left"] = 0
	var g := GameRules.actions_at(s, m, o, 0, Vector2i(1, 0))
	check(not _entry(g, "collect")["enabled"] and _entry(g, "collect")["reason"] != "", "Ohne Schritte ausgegraut: " + str(_entry(g, "collect")["reason"]))
	check(not _entry(g, "walk")["enabled"] and _entry(g, "walk")["reason"] == "Keine Schritte mehr", "Hinlaufen ohne Schritte ausgegraut")
	var other := GameRules.actions_at(s, m, o, 1, Vector2i(1, 0))
	check(not _entry(other, "fell")["enabled"] and _entry(other, "fell")["reason"].contains("dran"), "Nicht am Zug: ausgegraut")
	var fs := new_state()
	fs.players[0]["steps_left"] = 1
	var far := GameRules.actions_at(fs, m, o, 0, Vector2i(5, 4))
	check(_entry(far, "walk")["text"].contains("Runden"), "Fernes Feld: Hinlaufen mit Rundenzahl")
	# Winter: nur Aeste
	var winter := GameState.new_game(["A", "B"], [Vector2i(0, 0), Vector2i(5, 5)], 4, "t", {"season_length": 1})
	winter.round_number = 4
	var wa := GameRules.actions_at(winter, m, o, 0, Vector2i(1, 0))
	check(_entry(wa, "collect")["text"] == "Sammeln ▸ Äste", "Winter: nur Äste")

	# Keine Vorkommen mehr fuer Erz/Kraeuter/Seltenes; Schilf bleibt
	check(not ResourceConfig.action_fits(ResourceConfig.ACT_MINE, "ore"), "Erzader gibt es nicht mehr")
	check(not ResourceConfig.action_fits(ResourceConfig.ACT_COLLECT, "herbs"), "Kräuter-Vorkommen gibt es nicht mehr")
	check(not ResourceConfig.action_fits(ResourceConfig.ACT_MINE, "crystal"), "Kristall gibt es nicht mehr")
	var lm := land_map()
	var lo := WorldObjects.from_dict({"3,4,R": "stone", "0,4,L": "reeds"})
	var ls := GameState.new_game(["A", "B"], [Vector2i(3, 3), Vector2i(5, 5)], 0, "t")
	check(not _entry(GameRules.actions_at(ls, lm, lo, 0, Vector2i(0, 4)), "collect").is_empty(), "Schilf: Sammeln")
	check(_entry(GameRules.actions_at(ls, lm, lo, 0, Vector2i(3, 4)), "mine_erz").is_empty(), "Kein Abbauen ▸ Erz")

	# Sammeln: genau eine Sorte, Bestand -1, Zufall ist fest (gleiches Ergebnis bei gleichem Stand)
	var s2 := new_state()
	var plan := GameRules.make_action_at(s2, m, o, Vector2i(1, 0), ResourceConfig.ACT_COLLECT)
	check(not plan["moves"][-1].has("item"), "Sammel-Zug ohne Sorte")
	var twin := s2.duplicate_state()
	for mv in plan["moves"]:
		check(GameRules.validate(s2, m, mv, o) == "", "Sammel-Zug gültig")
		GameRules.apply(s2, mv)
		GameRules.apply(twin, mv)
	var inv: Dictionary = s2.players[0]["inv"]
	var main: int = inv[ResourceConfig.AESTE] + inv[ResourceConfig.LAUB] + inv[ResourceConfig.OBST]
	check(main == 1, "Baum gibt genau ein Stück Äste/Laub/Obst")
	check(inv == twin.players[0]["inv"], "Gleicher Stand -> gleicher Ertrag (Host = Client)")
	check(s2.history[-1].has("got"), "Ertrag fuer die Anzeige im Zug")
	check(s2.resource_amount("1,0,L", ResourceConfig.KIND_TREE_APPLE) == 2, "Bestand -1")
	check(s2.players[0]["steps_left"] == GameRules.STEPS_PER_TURN - 1, "1 Schritt Laufen, Sammeln kostet eine Aktion")
	var rt := GameState.from_json(s2.to_json())
	check(rt.players[0]["inv"] == inv, "Spielstand gleich nach Laden")
	# Obst ausserhalb der Saison abgelehnt (alte Zuege mit Sorte)
	var bad := {"type": GameRules.TYPE_HARVEST, "player": 0, "round": winter.round_number, "action": ResourceConfig.ACT_COLLECT,
		"target": "1,0,L", "kind": ResourceConfig.KIND_TREE_APPLE, "item": ResourceConfig.OBST}
	winter.players[0]["pos"] = Vector2i(1, 0)
	check(GameRules.validate(winter, m, bad, o) != "", "Obst im Winter abgelehnt")

	# Wahrscheinlichkeiten (viele Wuerfe mit festem Seed)
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	var n := 4000
	var cnt := {}
	for i in n:
		var y := ResourceConfig.roll(ResourceConfig.ACT_COLLECT, ResourceConfig.KIND_TREE_APPLE, ResourceConfig.SEASON_SUMMER, rng)
		for it in y:
			cnt[it] = int(cnt.get(it, 0)) + 1
	var fruit := float(cnt.get("obst", 0)) / n
	check(fruit > 0.7 and fruit < 0.8, "Apfelbaum Sommer ~75 %% Obst (%.2f)" % fruit)
	check(absf(float(cnt.get("aeste", 0)) - float(cnt.get("laub", 0))) / n < 0.04, "Rest je zur Hälfte Äste/Laub")
	var spring_fruit := 0
	var autumn_fruit := 0
	for i in n:
		spring_fruit += int(ResourceConfig.roll(ResourceConfig.ACT_COLLECT, ResourceConfig.KIND_TREE_APPLE, ResourceConfig.SEASON_SPRING, rng).get("obst", 0))
		autumn_fruit += int(ResourceConfig.roll(ResourceConfig.ACT_COLLECT, ResourceConfig.KIND_TREE_APPLE, ResourceConfig.SEASON_AUTUMN, rng).get("obst", 0))
	check(float(spring_fruit) / n > 0.08 and float(spring_fruit) / n < 0.12, "Apfelbaum Frühling ~10 %% Obst (%.3f)" % (float(spring_fruit) / n))
	check(autumn_fruit == 0, "Apfelbaum Herbst: kein Obst")
	var herb := float(cnt.get("kraeuter", 0)) / n
	var rare := float(cnt.get("selten", 0)) / n
	check(herb > 0.08 and herb < 0.12, "Kräuter ~10 %% am Baum (%.3f)" % herb)
	check(rare > 0.035 and rare < 0.065, "Seltenes ~5 %% (%.3f)" % rare)
	cnt = {}
	for i in n:
		var y := ResourceConfig.roll(ResourceConfig.ACT_MINE, ResourceConfig.KIND_STONE, 0, rng)
		for it in y:
			cnt[it] = int(cnt.get(it, 0)) + 1
	check(cnt["stein"] == n, "Stein gibt immer Stein")
	var ore := float(cnt.get("erz", 0)) / n
	check(ore > 0.08 and ore < 0.12, "Erz ~10 %% an Stein (%.3f)" % ore)
	check(not cnt.has("kraeuter"), "Keine Kräuter an Stein")
	cnt = {}
	for i in n:
		var y := ResourceConfig.roll(ResourceConfig.ACT_COLLECT, ResourceConfig.KIND_TREE_BLOSSOM, 0, rng)
		for it in y:
			cnt[it] = int(cnt.get(it, 0)) + 1
	check(not cnt.has("obst") and cnt.has("aeste") and cnt.has("laub"), "Andere Bäume: Äste oder Laub")
	var fish := ResourceConfig.bonus_drops(ResourceConfig.ACT_FISH, "pond")
	var reeds := ResourceConfig.bonus_drops(ResourceConfig.ACT_COLLECT, ResourceConfig.KIND_REEDS)
	check(fish.has("selten") and reeds.has("selten") and not reeds.has("kraeuter"), "Fischen/Schilf: nur Seltenes als Fund")
	check(ResourceConfig.bonus_drops(ResourceConfig.ACT_FELL, ResourceConfig.KIND_TREE_APPLE).is_empty(), "Fällen ohne Zufallsfund")
	# Map-Generator legt keine Erz/Kristall/Kraeuter-Vorkommen mehr an
	var gen := MapGen.generate({"preset": "continents", "size": "small", "seed": 7})
	var bad_kinds := 0
	for id in gen["objects"]:
		if ["ore", "crystal", "herbs"].has(gen["objects"][id]):
			bad_kinds += 1
	check(bad_kinds == 0, "Karte ohne Erz/Kristall/Kräuter-Vorkommen")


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
	a.players[1]["quests"] = ["q1", "q2", "q3", "q4", "q5", "q6", "q7"]
	check(not GameRules.check_winner(a)["over"], "Aufbau: 7 Ruf reichen nicht (Ziel 8)")
	a.players[1]["quests"].append("q8")
	var ra := GameRules.check_winner(a)
	check(ra["over"] and ra["winner"] == 1, "Aufbau: 8 Ruf gewinnt (%s)" % ra["reason"])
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
	k.players[0]["quests"] = ["a", "b", "c", "g", "h"]
	k.players[1]["quests"] = ["d", "e", "f", "i", "j"]
	var rk := GameRules.check_winner(k)
	check(rk["over"] and rk["team"], "Koop: genug Auftraege zusammen (ohne Doerfer kein Vorrat noetig) -> alle gewinnen")
	k.players[1]["quests"] = ["d"]
	k.round_number = GameModes.first_winter_end(2) + 1
	var lk := GameRules.check_winner(k)
	check(lk["over"] and lk["lost"], "Koop: Winter vorbei ohne genug Auftraege -> verloren")
	check(Terrain.season_for(GameModes.first_winter_end(2), 2) == Terrain.WINTER and Terrain.season_for(GameModes.first_winter_end(2) + 1, 2) == Terrain.SPRING, "Winterende richtig berechnet")
	# Abenteuer: kein Ziel
	var ab := GameState.new_game(["A", "B"], [Vector2i(0, 0), Vector2i(5, 5)], 4, "t", GameModes.settings_for(GameModes.ABENTEUER))
	check(not GameRules.check_winner(ab)["over"] and GameRules.has_feature(ab, "combat"), "Abenteuer: Kampf an, kein Ziel")
	check(GameState.from_json(ab.to_json()).settings["mode"] == GameModes.ABENTEUER, "Modus im Spielstand")


## Gebaeude im eigenen Lager: Kosten, Aktion, Tragen, Ertrag je Runde, Modus-Schalter.
func test_buildings() -> void:
	var m := small_map()
	var b := GameState.new_game(["A", "B"], [Vector2i(0, 0), Vector2i(5, 5)], 0, "t", GameModes.settings_for(GameModes.AUFBAU))
	var build := {"type": GameRules.TYPE_BUILD, "player": 0, "round": b.round_number, "building": Buildings.LAGERHAUS}
	check(GameRules.validate(b, m, build) != "", "Ohne Rohstoffe kein Bau")
	b.players[0]["inv"]["holz"] = 4
	b.players[0]["inv"]["stein"] = 2
	var carry0 := b.carry_limit(0)
	check(GameRules.validate(b, m, build) == "", "Lagerhaus mit Rohstoffen im Lager erlaubt")
	var act0: int = b.players[0]["actions_left"]
	GameRules.apply(b, build)
	check(b.players[0]["inv"]["holz"] == 0 and b.players[0]["inv"]["stein"] == 0, "Bau kostet die Rohstoffe")
	check(b.players[0]["actions_left"] == act0 - 1, "Bau kostet eine Aktion")
	check(b.players[0]["bau"] == ["lagerhaus"], "Lagerhaus steht im Spielstand")
	check(b.carry_limit(0) == carry0 + 4, "Lagerhaus: +4 Tragen")
	check(GameRules.validate(b, m, build) != "", "Jedes Gebaeude nur einmal")
	b.players[0]["pos"] = Vector2i(1, 0)
	check(GameRules.validate(b, m, {"type": GameRules.TYPE_BUILD, "player": 0, "round": b.round_number,
		"building": Buildings.SAMMELSTATION}) != "", "Nur im eigenen Lager bauen")
	b.players[0]["pos"] = b.players[0]["camp"]
	var b2 := GameState.from_json(b.to_json())
	check(b2.players[0]["bau"] == ["lagerhaus"] and b2.carry_limit(0) == carry0 + 4, "Gebaeude ueberleben JSON")
	# Sammelstation liefert je Runde, nie ueber die Tragegrenze
	b.players[1]["bau"] = [Buildings.SAMMELSTATION]
	Buildings.produce(b)
	check(b.players[1]["inv"]["kraeuter"] == 1 and b.players[1]["inv"]["obst"] == 1, "Sammelstation: 1 Kraeuter, 1 Obst je Runde")
	b.players[1]["inv"]["kraeuter"] = b.carry_limit(1)
	Buildings.produce(b)
	check(b.players[1]["inv"]["kraeuter"] == b.carry_limit(1), "Ertrag bleibt an der Tragegrenze")
	# Modus ohne Bauen: Zug abgelehnt; Eintrag im Lager nur bei Bauen
	var frei := GameState.new_game(["A", "B"], [Vector2i(0, 0), Vector2i(5, 5)], 0, "t", GameModes.settings_for(GameModes.FREI))
	frei.players[0]["inv"]["holz"] = 9
	frei.players[0]["inv"]["stein"] = 9
	check(GameRules.validate(frei, m, {"type": GameRules.TYPE_BUILD, "player": 0, "round": frei.round_number,
		"building": Buildings.LAGERHAUS}) != "", "Im Modus Frei kein Bauen")
	var entries := GameRules.actions_at(b, m, null, 0, Vector2i(0, 0))
	var found := false
	for e in entries:
		if e["action"] == "build" and e["target"] == Buildings.SAMMELSTATION:
			found = true
	check(found, "Lager-Menue: Bauen-Eintrag")


## Werkstatt und Werkzeuge: Kosten, Werkstatt-/Lagerpflicht, Haltbarkeit, Bonus, JSON.
func test_werkstatt() -> void:
	var m := small_map()
	var b := GameState.new_game(["A", "B"], [Vector2i(0, 0), Vector2i(5, 5)], 0, "t", GameModes.settings_for(GameModes.AUFBAU))
	var me: Dictionary = b.players[0]
	me["actions_left"] = 5
	var ws := {"type": GameRules.TYPE_BUILD, "player": 0, "round": b.round_number, "building": Buildings.WERKSTATT}
	me["inv"]["holz"] = 4
	me["inv"]["stein"] = 2
	check(GameRules.validate(b, m, ws) != "", "Werkstatt: 4 Holz reichen nicht")
	var craft := Crafting.make_craft(b, Crafting.AXT)
	me["inv"]["holz"] = 8
	me["inv"]["stein"] = 3
	check(GameRules.validate(b, m, craft) == "Dafür brauchst du eine Werkstatt", "Ohne Werkstatt kein Werkzeug")
	check(GameRules.validate(b, m, ws) == "", "Werkstatt mit 5 Holz, 2 Stein erlaubt")
	GameRules.apply(b, ws)
	check(me["inv"]["holz"] == 3 and me["inv"]["stein"] == 1 and me["actions_left"] == 4, "Werkstatt kostet 5 Holz, 2 Stein, 1 Aktion")
	check(Buildings.owned(me).has(Buildings.WERKSTATT), "Werkstatt steht")
	me["pos"] = Vector2i(1, 0)
	check(GameRules.validate(b, m, craft) != "", "Werkzeug nur im eigenen Lager")
	me["pos"] = me["camp"]
	check(GameRules.validate(b, m, Crafting.make_craft(b, Crafting.SPITZHACKE)).begins_with("Dir fehlt"), "Spitzhacke: zu wenig Stein")
	check(GameRules.validate(b, m, Crafting.make_craft(b, "hammer")) != "", "Unbekanntes Werkzeug abgelehnt")
	check(GameRules.validate(b, m, craft) == "", "Axt herstellbar")
	GameRules.apply(b, JSON.parse_string(JSON.stringify(craft)))  # Zug wie aus dem Netz
	check(me["inv"]["holz"] == 0 and me["inv"]["stein"] == 0 and me["actions_left"] == 3, "Axt kostet 3 Holz, 1 Stein, 1 Aktion")
	check(me["werkzeug"] == {"axt": Crafting.USES}, "Axt mit 10 Nutzungen im Spielstand")
	me["inv"]["holz"] = 9
	me["inv"]["stein"] = 9
	check(GameRules.validate(b, m, craft) != "", "Axt nur einmal")
	me["actions_left"] = 0
	check(GameRules.validate(b, m, Crafting.make_craft(b, Crafting.SICHEL)) == GameRules.NO_ACTIONS, "Herstellen braucht eine Aktion")
	# JSON-Roundtrip und alter Stand ohne Werkzeuge
	var b2 := GameState.from_json(b.to_json())
	check(b2.players[0]["werkzeug"] == {"axt": Crafting.USES}, "Werkzeuge ueberleben JSON")
	var old := GameState.from_dict({"players": [{"id": "p1", "name": "A", "pos": [0, 0], "steps_left": 4}]})
	check(old.players[0]["werkzeug"] == {}, "Alter Stand: keine Werkzeuge")
	# Modus ohne Bauen
	var frei := GameState.new_game(["A", "B"], [Vector2i(0, 0), Vector2i(5, 5)], 0, "t", GameModes.settings_for(GameModes.FREI))
	frei.players[0]["bau"] = [Buildings.WERKSTATT]
	frei.players[0]["inv"]["holz"] = 9
	frei.players[0]["inv"]["stein"] = 9
	check(GameRules.validate(frei, m, Crafting.make_craft(frei, Crafting.AXT)) != "", "Im Modus Frei kein Herstellen")
	# Wirkung: Sammeln mit Sichel = gleicher Wurf wie ohne, +1 auf dieselbe Sorte
	var o := small_objects()
	var plain := new_state()
	var tool := new_state()
	tool.players[0]["werkzeug"] = {Crafting.SICHEL: Crafting.USES}
	check(run_action(plain, m, o, Vector2i(1, 0), ResourceConfig.ACT_COLLECT) == "", "Sammeln ohne Sichel")
	check(run_action(tool, m, o, Vector2i(1, 0), ResourceConfig.ACT_COLLECT) == "", "Sammeln mit Sichel")
	var same := true
	var diff := 0
	for item in plain.players[0]["inv"]:
		var d: int = int(tool.players[0]["inv"][item]) - int(plain.players[0]["inv"][item])
		diff += d
		if d != 0 and int(plain.players[0]["inv"][item]) == 0:
			same = false
	check(diff == 1 and same, "Sichel: +1 auf die gewuerfelte Sorte, Zufall unveraendert")
	check(tool.players[0]["werkzeug"][Crafting.SICHEL] == Crafting.USES - 1, "Sichel verliert 1 Nutzung")
	check(tool.resource_amount("1,0,L", ResourceConfig.KIND_TREE_APPLE) == plain.resource_amount("1,0,L", ResourceConfig.KIND_TREE_APPLE),
		"Vorrat sinkt nicht extra")
	# Spitzhacke: +1 Stein; letzte Nutzung entfernt das Werkzeug; andere Werkzeuge bleiben
	var s := new_state()
	s.players[0]["pos"] = Vector2i(1, 0)
	s.players[0]["werkzeug"] = {Crafting.SPITZHACKE: 1, Crafting.AXT: 4}
	check(run_action(s, m, o, Vector2i(1, 0), ResourceConfig.ACT_MINE) == "", "Abbauen mit Spitzhacke")
	check(s.players[0]["inv"][ResourceConfig.STEIN] == 2, "Spitzhacke: 2 Stein statt 1")
	check(s.players[0]["werkzeug"] == {Crafting.AXT: 4}, "Kaputte Spitzhacke weg, Axt unberuehrt")
	# Traglimit: kein Bonus ueber die Grenze, Nutzung trotzdem verbraucht
	var u := new_state()
	u.players[0]["pos"] = Vector2i(1, 0)
	u.players[0]["werkzeug"] = {Crafting.SPITZHACKE: 5}
	u.players[0]["inv"][ResourceConfig.STEIN] = u.carry_limit(0) - 1
	check(run_action(u, m, o, Vector2i(1, 0), ResourceConfig.ACT_MINE) == "", "Abbauen kurz vor der Grenze")
	check(u.players[0]["inv"][ResourceConfig.STEIN] == u.carry_limit(0), "Bonus nur mit Platz im Traglimit")
	check(u.players[0]["werkzeug"][Crafting.SPITZHACKE] == 4, "Nutzung auch ohne Platz verbraucht")


const PROJ_OBJECTS := {"3,3,V": "village_biber_0", "0,3,V": "village_dachs_0"}


## Spielstand im Aufbau-Modus mit n Spielern, alle am Biber-Dorf 3,3 mit Holz/Stein.
func proj_state(n: int, m: HexMap) -> GameState:
	var starts: Array[Vector2i] = [Vector2i(0, 0), Vector2i(5, 5), Vector2i(5, 0)]
	var s := GameState.new_game(["A", "B", "C"].slice(0, n), starts.slice(0, n), 0, "t", GameModes.settings_for(GameModes.AUFBAU))
	s.villages = PROJ_OBJECTS.duplicate()
	var cell: Vector2i = GameRules.work_cells(s, m, "3,3,V")[0]
	for p in s.players:
		p["pos"] = cell
		p["inv"]["holz"] = 9
		p["inv"]["stein"] = 9
	return s


func proj_do(s: GameState, m: HexMap, i: int, village: String, item: String, amount: int, project := "") -> String:
	s.current_player = i
	var mv := Projects.make_contribute(s, village, item, amount, project)
	var err := GameRules.validate(s, m, mv, WorldObjects.from_dict(PROJ_OBJECTS))
	if err == "":
		GameRules.apply(s, JSON.parse_string(JSON.stringify(mv)))  # Zug wie aus dem Netz
	return err


func test_projekte() -> void:
	var m := small_map()
	# 1 Spieler: Start, Beitrag, Grenzen, Fertigstellung
	var s := proj_state(1, m)
	var me: Dictionary = s.players[0]
	check(proj_do(s, m, 0, "3,3,V", "holz", 1) == "In diesem Dorf läuft kein Projekt", "Ohne Start kein Beitrag")
	check(proj_do(s, m, 0, "3,3,V", "stein", 1, Projects.STEINWEG) == "Dieses Projekt gibt es in diesem Dorf nicht",
		"Steinweg nicht beim Biber-Dorf")
	check(proj_do(s, m, 0, "3,3,V", "holz", 1, "turm") == "Unbekanntes Projekt", "Unbekanntes Projekt abgelehnt")
	me["pos"] = Vector2i(0, 0)
	check(proj_do(s, m, 0, "3,3,V", "holz", 1, Projects.BRUECKE) == "Geh näher ans Dorf heran", "Nur am Dorf")
	me["pos"] = GameRules.work_cells(s, m, "3,3,V")[0]
	check(proj_do(s, m, 0, "3,3,V", "holz", 7, Projects.BRUECKE).begins_with("Das Projekt braucht nur noch"),
		"Start: nicht mehr als die Kosten")
	check(proj_do(s, m, 0, "3,3,V", "holz", 3, Projects.BRUECKE) == "", "Bruecke gestartet")
	check(s.projekte.has("3,3,V") and s.projekte["3,3,V"]["project"] == Projects.BRUECKE, "Projekt am Dorf gebunden")
	check(me["inv"]["holz"] == 6, "Holz aus dem Inventar")
	check(Projects.remaining(s, "3,3,V") == {"holz": 3, "stein": 4}, "Restbedarf 3 Holz, 4 Stein")
	check(proj_do(s, m, 0, "3,3,V", "stein", 1, Projects.STEINWEG).begins_with("In diesem Dorf läuft schon ein Projekt"),
		"Nur ein Projekt je Dorf")
	check(proj_do(s, m, 0, "3,3,V", "holz", 4).begins_with("Das Projekt braucht nur noch"), "Restbedarf-Grenze")
	check(proj_do(s, m, 0, "3,3,V", "aeste", 1).begins_with("Das Projekt braucht kein"), "Unnoetiger Rohstoff abgelehnt")
	me["inv"]["stein"] = 2
	check(proj_do(s, m, 0, "3,3,V", "stein", 3) == "Davon hast du nicht genug", "Nicht mehr als im Inventar")
	me["inv"]["stein"] = 9
	check(proj_do(s, m, 0, "3,3,V", "holz", 3) == "", "Beitrag ohne Projekt-ID")
	check(proj_do(s, m, 0, "3,3,V", "stein", 3, Projects.BRUECKE) == "", "Beitrag mit gleicher Projekt-ID")
	check(s.projekte.has("3,3,V") and int(me.get("ruf_bonus", 0)) == 0, "Noch nicht fertig, noch kein Ruf")
	# JSON-Roundtrip mit laufendem Projekt
	var s2 := GameState.from_json(s.to_json())
	check(s2.projekte == s.projekte, "Projekt ueberlebt JSON")
	check(proj_do(s, m, 0, "3,3,V", "stein", 1) == "", "Letzter Stein")
	check(not s.projekte.has("3,3,V"), "Fertig: Dorf wieder frei")
	check(int(me["ruf_bonus"]) == 5 and GameModes.ruf(me) == 5, "1 Spieler: ganzer Topf 5 Ruf (Bruecke 10/2)")
	check(GameState.from_json(s.to_json()).players[0]["ruf_bonus"] == 5, "Ruf-Bonus ueberlebt JSON")
	check(proj_do(s, m, 0, "3,3,V", "holz", 1, Projects.BRUECKE) == "", "Nach Fertigstellung neues Projekt moeglich")
	var old := GameState.from_dict({"players": [{"id": "p1", "name": "A", "pos": [0, 0], "steps_left": 4}]})
	check(old.projekte == {} and old.players[0]["ruf_bonus"] == 0, "Alter Stand: keine Projekte, kein Ruf-Bonus")
	# Dachs-Dorf: Steinweg, nicht Bruecke
	var d := proj_state(1, m)
	d.players[0]["pos"] = GameRules.work_cells(d, m, "0,3,V")[0]
	check(proj_do(d, m, 0, "0,3,V", "holz", 1, Projects.BRUECKE) == "Dieses Projekt gibt es in diesem Dorf nicht",
		"Bruecke nicht beim Dachs-Dorf")
	check(proj_do(d, m, 0, "0,3,V", "stein", 8, Projects.STEINWEG) == "", "Steinweg in einem Zug")
	check(d.projekte.is_empty() and int(d.players[0]["ruf_bonus"]) == 4, "Steinweg fertig, Topf 4 Ruf")
	# 2 Spieler: 7 zu 3 -> Topf 5: je 1, Rest 3 nach Anteil abgerundet (2,1 / 0,9) -> 3 und 1, 1 verfaellt
	var t := proj_state(2, m)
	proj_do(t, m, 0, "3,3,V", "holz", 6, Projects.BRUECKE)
	proj_do(t, m, 0, "3,3,V", "stein", 1)
	check(proj_do(t, m, 1, "3,3,V", "stein", 3) == "", "Zweiter Spieler gibt dazu")
	check(t.projekte.is_empty(), "2 Spieler: fertig")
	check(int(t.players[0]["ruf_bonus"]) == 3 and int(t.players[1]["ruf_bonus"]) == 1, "2 Spieler 7:3 -> 3 und 1 Ruf")
	# 2 Spieler gleich: 5 zu 5 -> Topf 5: je 1 + 1 (1,5 abgerundet), 1 verfaellt
	var e := proj_state(2, m)
	proj_do(e, m, 0, "3,3,V", "holz", 5, Projects.BRUECKE)
	proj_do(e, m, 1, "3,3,V", "holz", 1)
	proj_do(e, m, 1, "3,3,V", "stein", 4)
	check(int(e.players[0]["ruf_bonus"]) == 2 and int(e.players[1]["ruf_bonus"]) == 2, "2 Spieler 5:5 -> je 2 Ruf")
	# 3 Spieler: 8:1:1 -> Topf 5: je 1, Rest 2 -> 1,6/0,2/0,2 -> 2, 1, 1 (1 verfaellt)
	var u := proj_state(3, m)
	proj_do(u, m, 0, "3,3,V", "holz", 6, Projects.BRUECKE)
	proj_do(u, m, 0, "3,3,V", "stein", 2)
	proj_do(u, m, 1, "3,3,V", "stein", 1)
	proj_do(u, m, 2, "3,3,V", "stein", 1)
	check(u.projekte.is_empty(), "3 Spieler: fertig")
	check([int(u.players[0]["ruf_bonus"]), int(u.players[1]["ruf_bonus"]), int(u.players[2]["ruf_bonus"])] == [2, 1, 1],
		"3 Spieler 8:1:1 -> 2, 1, 1 Ruf")
	# 3 Spieler, Steinweg (Topf 4): 2:3:3 -> je 1, Rest 1 nach Anteil ergibt 0 -> 1, 1, 1
	var g := proj_state(3, m)
	for p in g.players:
		p["pos"] = GameRules.work_cells(g, m, "0,3,V")[0]
	proj_do(g, m, 0, "0,3,V", "stein", 2, Projects.STEINWEG)
	proj_do(g, m, 1, "0,3,V", "stein", 3)
	proj_do(g, m, 2, "0,3,V", "stein", 3)
	check(g.projekte.is_empty(), "Steinweg mit 3 Spielern fertig")
	check([int(g.players[0]["ruf_bonus"]), int(g.players[1]["ruf_bonus"]), int(g.players[2]["ruf_bonus"])] == [1, 1, 1],
		"3 Spieler 2:3:3 -> 1, 1, 1 Ruf (Rest verfaellt)")
	# Unbeteiligte bekommen nichts
	check(Projects.distribute_ruf(g, {str(g.players[1]["id"]): {"stein": 8}}, {"stein": 8}) == {1: 4},
		"Nur Beteiligte: 1 Spieler -> ganzer Topf")
	# Aufbau-Sieg zaehlt den Ruf-Bonus mit
	var win := proj_state(2, m)
	win.players[0]["ruf_bonus"] = int(win.settings.get("win", {}).get("target", 5))
	check(GameRules.check_winner(win)["over"] and GameRules.check_winner(win)["winner"] == 0, "Ruf aus Projekten gewinnt im Aufbau")
	# Modus ohne Bauen
	var frei := GameState.new_game(["A", "B"], [Vector2i(0, 0), Vector2i(5, 5)], 0, "t", GameModes.settings_for(GameModes.FREI))
	frei.villages = PROJ_OBJECTS.duplicate()
	frei.players[0]["pos"] = GameRules.work_cells(frei, m, "3,3,V")[0]
	frei.players[0]["inv"]["holz"] = 9
	check(proj_do(frei, m, 0, "3,3,V", "holz", 1, Projects.BRUECKE) == "Bauen ist in diesem Spielmodus aus",
		"Im Modus Frei keine Projekte")


## Abenteuer-Stand auf der kleinen Karte (Seed waehlbar) mit einem Gegner neben Spieler A.
func kampf_state(seed_value: int, kind: String, hp: int, mode := GameModes.ABENTEUER) -> GameState:
	var settings := GameModes.settings_for(mode)
	settings["map"] = {"seed": seed_value}
	var s := GameState.new_game(["A", "B"], [Vector2i(0, 0), Vector2i(5, 5)], 0, "t", settings)
	s.gegner = {"g1": {"cell": Vector2i(1, 0), "kind": kind, "hp": hp, "max_hp": hp}}
	return s


func kampf_do(s: GameState, m: HexMap, target := "g1") -> String:
	var mv := Combat.make_attack(s, target)
	var err := GameRules.validate(s, m, mv)
	if err == "":
		GameRules.apply(s, JSON.parse_string(JSON.stringify(mv)))  # Zug wie aus dem Netz
	return err


func test_kampf() -> void:
	var m := small_map()
	# Feature aus: Angriff abgelehnt
	var frei := kampf_state(1, Combat.WOLF, 6, GameModes.FREI)
	check(kampf_do(frei, m) == "Kampf ist in diesem Spielmodus aus", "Kampf: Feature aus -> abgelehnt")
	check(frei.gegner["g1"]["hp"] == 6, "Kampf: abgelehnter Angriff aendert nichts")

	# Voraussetzungen: Gegner da, Nachbarfeld, erkundet, Aktionen
	var s := kampf_state(1, Combat.WOLF, 6)
	check(s.players[0]["lp"] == Combat.max_lp(s.players[0]["char"]) and s.players[0]["lp"] >= Combat.BASE_LP,
		"Kampf: LP beim Start gesetzt")
	check(kampf_do(s, m, "g9") == "Dort ist kein Gegner", "Kampf: unbekannte Gegner-ID abgelehnt")
	s.explored["p1"].erase("1,0")
	check(kampf_do(s, m) == "Dort ist es dir zu unbekannt", "Kampf: nicht erkundeter Gegner abgelehnt")
	s.explored["p1"]["1,0"] = 1
	s.gegner["g1"]["cell"] = Vector2i(3, 0)
	s.explored["p1"]["3,0"] = 1
	check(kampf_do(s, m).begins_with("Der Gegner ist zu weit weg"), "Kampf: nur vom Nachbarfeld")
	s.gegner["g1"]["cell"] = Vector2i(1, 0)
	s.players[0]["actions_left"] = 0
	check(kampf_do(s, m) == GameRules.NO_ACTIONS, "Kampf: ohne Aktion kein Angriff")
	s.players[0]["actions_left"] = 2
	s.current_player = 1
	var other := Combat.make_attack(s, "g1")
	s.current_player = 0
	check(GameRules.validate(s, m, other) != "", "Kampf: wer nicht am Zug ist, greift nicht an")
	var start := s.duplicate_state()
	check(kampf_do(s, m) == "", "Kampf: gueltiger Angriff")
	var r: Dictionary = s.history[-1].get("kampf", {})
	check(r.has("wurf") and int(r["wurf"]) >= 1 and int(r["wurf"]) <= 6, "Kampf: Wurf 1..6 im Zug vermerkt")
	check(s.players[0]["actions_left"] == 1, "Kampf: Angriff kostet 1 Aktion")
	check(s.gegner["g1"]["hp"] == 6 - int(r["schaden"]), "Kampf: Schaden am Gegner")
	check(s.players[0]["lp"] == Combat.max_lp(s.players[0]["char"]) - int(r["gegen_schaden"]), "Kampf: Gegenschlag trifft Spieler")
	check(Combat.result_text(s.history[-1]) != "", "Kampf: Ergebnistext fuers Protokoll")

	# Reproduzierbar: gleicher Stand, gleicher Zug -> gleiches Ergebnis; Replay gleich
	var twin := start.duplicate_state()
	kampf_do(twin, m)
	check(twin.to_dict() == s.to_dict(), "Kampf: zwei gleiche Laeufe wuerfeln gleich")
	var replayed := start.duplicate_state()
	check(GameRules.replay(replayed, m, JSON.parse_string(JSON.stringify(s.history.slice(start.history.size())))) == "",
		"Kampf: Zuege lassen sich nachspielen")
	check(replayed.to_dict() == s.to_dict(), "Kampf: Replay liefert gleichen Stand")
	# JSON-Rundreise (gegner, lp, Kampfergebnis)
	var back := GameState.from_json(s.to_json())
	var back_d := back.to_dict()
	var s_d := s.to_dict()
	back_d.erase("settings")  # map.seed kommt aus JSON als Kommazahl zurueck (unabhaengig vom Kampf)
	s_d.erase("settings")
	check(back_d == s_d, "Kampf: Stand ueberlebt JSON")
	check(back.gegner["g1"]["cell"] == Vector2i(1, 0) and back.players[0]["lp"] == s.players[0]["lp"], "Kampf: gegner/lp gelesen")
	var old := s.to_dict()
	old.erase("gegner")
	for p in old["players"]:
		p.erase("lp")
	var migrated := GameState.from_dict(old)
	check(migrated.gegner.is_empty() and migrated.players[0]["lp"] == Combat.max_lp(migrated.players[0]["char"]),
		"Kampf: alter Stand ohne gegner/lp -> leer/volle LP")

	# Gegner besiegt: weg, XP, Beute (bis zum Traglimit)
	var k := kampf_state(2, Combat.WOLF, 1)
	# Zweiter Gegner weit weg, damit das Abenteuer nach dem Sieg weiterlaeuft.
	k.gegner["g2"] = {"cell": Vector2i(5, 0), "kind": Combat.GEIST, "hp": 4, "max_hp": 4}
	_set_attrs(k, 0, {"str": 8})
	var limit := k.carry_limit(0)
	k.players[0]["inv"]["fasern"] = limit - 1
	k.players[0]["werkzeug"] = {Crafting.AXT: 1}
	var xp_before := Specs.xp(k.players[0], "str+end")
	check(kampf_do(k, m) == "", "Kampf: Angriff auf schwachen Wolf")
	var kr: Dictionary = k.history[-1]["kampf"]
	check(kr["gegner_besiegt"] and not k.gegner.has("g1"), "Kampf: besiegter Gegner verschwindet")
	check(Specs.xp(k.players[0], "str+end") == xp_before + Combat.KILL_XP, "Kampf: Erfahrung fuer Sieg")
	check(k.players[0]["inv"]["fasern"] == limit and kr["beute"]["fasern"] == 1, "Kampf: Beute gekappt am Traglimit")
	check(kr["waffe"] == Crafting.AXT and not k.players[0]["werkzeug"].has(Crafting.AXT), "Kampf: Axt hilft und nutzt sich ab")
	check(int(kr["gegen_wurf"]) == 0 and k.players[0]["lp"] == Combat.max_lp(k.players[0]["char"]), "Kampf: toter Gegner schlaegt nicht zurueck")
	check(kampf_do(k, m) == "Dort ist kein Gegner", "Kampf: besiegter Gegner nicht mehr angreifbar")

	# Spieler besiegt: zurueck ins Lager, LP 5, halbe Rohstoffe, Zug vorbei
	var lost: GameState = null
	for seed_value in range(1, 40):
		var d := kampf_state(seed_value, Combat.GEIST, 99)
		d.players[0]["pos"] = Vector2i(3, 3)
		d.gegner["g1"]["cell"] = Vector2i(4, 3)
		d.reveal(0, Vector2i(3, 3))
		d.players[0]["lp"] = 1
		d.players[0]["inv"]["holz"] = 5
		d.players[0]["inv"]["stein"] = 1
		if kampf_do(d, m) == "" and d.history[-1]["kampf"]["spieler_besiegt"]:
			lost = d
			break
	check(lost != null, "Kampf: Spieler kann unterliegen")
	if lost != null:
		var me := lost.players[0]
		check(me["pos"] == me["camp"] and me["lp"] == Combat.DEFEAT_LP, "Kampf: Besiegter im Lager mit 5 LP")
		check(me["inv"]["holz"] == 3 and me["inv"]["stein"] == 1, "Kampf: Haelfte jedes Rohstoffs verloren")
		check(me["steps_left"] == 0 and me["actions_left"] == 0, "Kampf: Zug endet nach Niederlage")
		check(lost.history[-1]["kampf"]["verlust"].get("holz", 0) == 2, "Kampf: Verlust im Zug vermerkt")
		check(lost.gegner.has("g1"), "Kampf: Gegner bleibt stehen")
		GameRules.apply(lost, GameRules.make_end_turn(lost))
		GameRules.apply(lost, GameRules.make_end_turn(lost))
		check(lost.players[0]["lp"] == Combat.max_lp(lost.players[0]["char"]), "Kampf: neue Runde -> LP wieder voll")

	# Platzierung: deterministisch, Abstand zu Lagern und zueinander, nicht auf gesperrte Felder
	var cells := []
	for x in 30:
		for y in 30:
			cells.append(Vector2i(x, y))
	var big := HexMap.from_cells(cells)
	var place_state := func(mode: String) -> GameState:
		var settings := GameModes.settings_for(mode)
		settings["map"] = {"seed": 11}
		return GameState.new_game(["A", "B"], [Vector2i(3, 3), Vector2i(25, 25)], 0, "t", settings)
	var p1: GameState = place_state.call(GameModes.ABENTEUER)
	var p2: GameState = place_state.call(GameModes.ABENTEUER)
	var blocked: Array = [Vector2i(15, 15), Vector2i(10, 20)]
	Combat.setup(p1, big, blocked)
	Combat.setup(p2, big, blocked)
	check(p1.gegner.size() >= Combat.MIN_ENEMIES, "Kampf: Gegner verteilt")
	check(Combat.gegner_to_dict(p1.gegner) == Combat.gegner_to_dict(p2.gegner), "Kampf: Verteilung deterministisch")
	var spaced := true
	var seen: Array[Vector2i] = []
	for id in p1.gegner:
		var e: Dictionary = p1.gegner[id]
		for p in p1.players:
			if HexMap.distance(e["cell"], p["camp"]) < Combat.CAMP_GAP:
				spaced = false
		for c in seen:
			if HexMap.distance(e["cell"], c) < Combat.ENEMY_GAP:
				spaced = false
		if blocked.has(e["cell"]) or not Combat.KINDS.has(e["kind"]) or e["hp"] != e["max_hp"]:
			spaced = false
		seen.append(e["cell"])
	check(spaced, "Kampf: Abstand zu Lagern/zueinander, nicht auf gesperrten Feldern")
	var p3: GameState = place_state.call(GameModes.FREI)
	Combat.setup(p3, big, blocked)
	check(p3.gegner.is_empty(), "Kampf: ohne Feature keine Gegner")


func test_fahrzeuge() -> void:
	var m := small_map()
	var b := GameState.new_game(["A", "B"], [Vector2i(0, 0), Vector2i(5, 5)], 0, "t", GameModes.settings_for(GameModes.AUFBAU))
	var me: Dictionary = b.players[0]
	me["actions_left"] = 5
	me["inv"]["holz"] = 9
	me["inv"]["aeste"] = 9
	me["inv"]["stein"] = 9
	var wagen := Vehicles.make_craft(b, Vehicles.BOLLERWAGEN)
	check(GameRules.validate(b, m, wagen) == "Dafür brauchst du eine Werkstatt", "Ohne Werkstatt kein Fahrzeug")
	me["bau"] = [Buildings.WERKSTATT]
	me["pos"] = Vector2i(1, 0)
	check(GameRules.validate(b, m, wagen) == "Fahrzeuge baust du nur im eigenen Lager", "Fahrzeug nur im eigenen Lager")
	me["pos"] = me["camp"]
	check(GameRules.validate(b, m, Vehicles.make_craft(b, "kutsche")) == "Unbekanntes Fahrzeug", "Unbekanntes Fahrzeug abgelehnt")
	me["inv"]["aeste"] = 1
	check(GameRules.validate(b, m, wagen).begins_with("Dir fehlt"), "Bollerwagen: 1 Ast reicht nicht")
	me["inv"]["holz"] = 4
	me["inv"]["aeste"] = 2
	var limit := b.carry_limit(0)
	check(GameRules.validate(b, m, wagen) == "", "Bollerwagen herstellbar")
	GameRules.apply(b, JSON.parse_string(JSON.stringify(wagen)))  # Zug wie aus dem Netz
	check(me["inv"]["holz"] == 0 and me["inv"]["aeste"] == 0 and me["actions_left"] == 4,
		"Bollerwagen kostet 4 Holz, 2 Aeste, 1 Aktion")
	check(me["fahrzeug"] == [Vehicles.BOLLERWAGEN], "Bollerwagen im Spielstand")
	check(b.carry_limit(0) == limit + 3, "Bollerwagen: +3 Tragen")
	check(me["werkzeug"] == {}, "Fahrzeug ist kein Werkzeug")
	me["inv"]["holz"] = 9
	me["inv"]["aeste"] = 9
	check(GameRules.validate(b, m, wagen) != "", "Bollerwagen nur einmal")
	me["inv"]["holz"] = 3
	me["inv"]["stein"] = 1
	GameRules.apply(b, Vehicles.make_craft(b, Vehicles.SCHLITTEN))
	check(me["inv"]["holz"] == 0 and me["inv"]["stein"] == 0 and me["actions_left"] == 3, "Schlitten kostet 3 Holz, 1 Stein")
	me["inv"]["holz"] = 5
	me["inv"]["aeste"] = 3
	var boot := Vehicles.make_craft(b, Vehicles.BOOT)
	check(GameRules.validate(b, m, boot) == "", "Boot herstellbar")
	GameRules.apply(b, boot)
	check(me["inv"]["holz"] == 0 and me["inv"]["aeste"] == 0 and me["actions_left"] == 2, "Boot kostet 5 Holz, 3 Aeste")
	check(me["fahrzeug"] == [Vehicles.BOLLERWAGEN, Vehicles.SCHLITTEN, Vehicles.BOOT], "Alle drei Fahrzeuge")
	me["actions_left"] = 0
	b.players[0]["fahrzeug"] = [Vehicles.BOLLERWAGEN]
	me["inv"]["holz"] = 9
	me["inv"]["stein"] = 9
	check(GameRules.validate(b, m, Vehicles.make_craft(b, Vehicles.SCHLITTEN)) == GameRules.NO_ACTIONS, "Fahrzeug braucht eine Aktion")
	b.players[0]["fahrzeug"] = [Vehicles.BOLLERWAGEN, Vehicles.SCHLITTEN, Vehicles.BOOT]
	# JSON-Roundtrip und alter Stand ohne Fahrzeuge
	var b2 := GameState.from_json(b.to_json())
	check(b2.players[0]["fahrzeug"] == [Vehicles.BOLLERWAGEN, Vehicles.SCHLITTEN, Vehicles.BOOT], "Fahrzeuge ueberleben JSON")
	check(b2.carry_limit(0) == b.carry_limit(0), "Tragen nach JSON gleich")
	var old := GameState.from_dict({"players": [{"id": "p1", "name": "A", "pos": [0, 0], "steps_left": 4}]})
	check(old.players[0]["fahrzeug"] == [], "Alter Stand: keine Fahrzeuge")
	# Modus ohne Bauen
	var frei := GameState.new_game(["A", "B"], [Vector2i(0, 0), Vector2i(5, 5)], 0, "t", GameModes.settings_for(GameModes.FREI))
	frei.players[0]["bau"] = [Buildings.WERKSTATT]
	frei.players[0]["inv"]["holz"] = 9
	frei.players[0]["inv"]["aeste"] = 9
	check(GameRules.validate(frei, m, Vehicles.make_craft(frei, Vehicles.BOOT)) == "Fahrzeuge bauen ist in diesem Spielmodus aus",
		"Im Modus Frei keine Fahrzeuge")
	# Schlitten: bei Schnee 1 Schritt weniger (nie unter 1), sonst unveraendert
	var types := {}
	for x in 6:
		for y in 6:
			types[Vector2i(x, y)] = Terrain.GRASS
	types[Vector2i(1, 0)] = Terrain.FOREST
	types[Vector2i(3, 3)] = Terrain.LAKE
	types[Vector2i(4, 3)] = Terrain.SHALLOW
	types[Vector2i(3, 4)] = Terrain.POND
	types[Vector2i(5, 5)] = Terrain.DEEP
	types[Vector2i(5, 4)] = Terrain.OCEAN
	var wm := HexMap.from_types(types)
	var snow := _round_with_weather(Weather.SNOW)
	var sun := _round_with_weather(Weather.SUN)
	check(snow[0] > 0 and sun[0] > 0, "Testwetter gefunden")
	var w := GameState.new_game(["A", "B"], [Vector2i(0, 0), Vector2i(0, 5)], GameRules.STEPS_PER_TURN, "t",
		{"season_length": 10, "map": {"seed": snow[0]}})
	w.round_number = snow[1]
	check(w.weather() == Weather.SNOW, "Es schneit")
	var forest_snow := GameRules.step_cost(w, wm, Vector2i(1, 0))
	var grass_snow := GameRules.step_cost(w, wm, Vector2i(0, 1))
	w.players[0]["fahrzeug"] = [Vehicles.SCHLITTEN]
	check(GameRules.step_cost(w, wm, Vector2i(1, 0)) == forest_snow - 1, "Schlitten: Wald im Schnee 1 weniger")
	check(GameRules.step_cost(w, wm, Vector2i(0, 1)) == maxi(1, grass_snow - 1), "Schlitten: Wiese nie unter 1")
	var mv := GameRules.make_move_to(w, wm, Vector2i(1, 0))
	check(not mv.is_empty() and int(mv["cost"]) == forest_snow - 1 and GameRules.validate(w, wm, mv) == "",
		"Zug mit Schlitten kostet weniger und ist gueltig")
	w.settings["map"]["seed"] = sun[0]
	w.round_number = sun[1]
	check(GameRules.step_cost(w, wm, Vector2i(1, 0)) == 2, "Schlitten ohne Schnee: Wald normal")
	var ice := GameState.new_game(["A", "B"], [Vector2i(3, 2), Vector2i(0, 5)], GameRules.STEPS_PER_TURN, "t",
		{"season_length": 10, "map": {"seed": _seed_with_winter(1)}})
	ice.round_number = 31
	ice.players[0]["fahrzeug"] = [Vehicles.SCHLITTEN]
	check(GameRules.step_cost(ice, wm, Vector2i(3, 3)) == 1, "Schlitten auf Eis: weiter 1 (nie unter 1)")
	# Boot: Teich, See, seichtes Meer ganzjaehrig; tiefes Meer und Ozean nie
	var spring := GameState.new_game(["A", "B"], [Vector2i(3, 2), Vector2i(0, 5)], GameRules.STEPS_PER_TURN, "t",
		{"season_length": 10})
	check(GameRules.step_cost(spring, wm, Vector2i(3, 3)) == 0, "Ohne Boot: See im Fruehling gesperrt")
	check(GameRules.make_move_to(spring, wm, Vector2i(3, 3)).is_empty(), "Ohne Boot kein Weg auf den See")
	var no_boat := GameRules.plan_route(spring, wm, 0, Vector2i(3, 3), true)
	check(no_boat.get("path", []).is_empty(), "Route ohne Boot: See nicht erreichbar")
	spring.players[0]["fahrzeug"] = [Vehicles.BOOT]
	for c in [Vector2i(3, 3), Vector2i(4, 3), Vector2i(3, 4)]:
		check(GameRules.step_cost(spring, wm, c) == Vehicles.BOAT_COST, "Boot: %s befahrbar" % Terrain.NAMES[wm.kind_at(c)])
	check(GameRules.step_cost(spring, wm, Vector2i(5, 5)) == 0 and GameRules.step_cost(spring, wm, Vector2i(5, 4)) == 0,
		"Boot: tiefes Meer und Ozean gesperrt")
	var row := GameRules.make_move_to(spring, wm, Vector2i(3, 3))
	check(not row.is_empty() and int(row["cost"]) == Vehicles.BOAT_COST and GameRules.validate(spring, wm, row) == "",
		"Mit Boot auf den See")
	var route := GameRules.plan_route(spring, wm, 0, Vector2i(4, 3), true)
	check(not route.get("path", []).is_empty() and not route["blocked"], "Route mit Boot uebers Wasser")
	spring.explored = {}
	var fog := GameRules.plan_route(spring, wm, 0, Vector2i(3, 4), true)
	check(not fog.get("path", []).is_empty() and not fog["blocked"], "Route im Nebel mit Boot nicht versperrt")
	check(not GameRules.plan_route(spring, wm, 0, Vector2i(3, 4)).is_empty(), "Vorschau im Nebel geht")
	check(GameRules.plan_route(spring, wm, 0, Vector2i(5, 5), true).get("path", []).is_empty() or
		GameRules.plan_route(spring, wm, 0, Vector2i(5, 5), true).get("blocked", false), "Tiefes Meer bleibt versperrt")
	var summer := spring.duplicate_state()
	summer.round_number = 11
	check(GameRules.step_cost(summer, wm, Vector2i(3, 3)) == Vehicles.BOAT_COST, "Sommer: Boot schneller als Schwimmen")
	summer.players[0]["fahrzeug"] = []
	check(GameRules.step_cost(summer, wm, Vector2i(3, 3)) == Terrain.SWIM_COST, "Sommer ohne Boot: Schwimmen")
	ice.players[0]["fahrzeug"] = [Vehicles.BOOT]
	check(GameRules.step_cost(ice, wm, Vector2i(3, 3)) == 1, "Boot auf Eis: normal 1")


## Erste [Seed, Runde] (Jahreszeiten 10 Runden) mit diesem Wetter, sonst [0, 0].
func _round_with_weather(weather: String) -> Array:
	for seed_value in range(1, 200):
		for r in range(1, 41):
			if Weather.for_round(seed_value, r, 10) == weather:
				return [seed_value, r]
	return [0, 0]


func test_merge_migration() -> void:
	# Spielstand ohne Nebel-Daten (z. B. aus dem Zweig ohne Nebel) bekommt die Umgebung aufgedeckt
	var s := GameState.new_game(["A", "B"], [Vector2i(0, 0), Vector2i(5, 5)], 0, "t")
	var d := s.to_dict()
	d.erase("explored")
	var back := GameState.from_dict(d)
	check(back.is_explored(0, Vector2i(0, 0)) and back.is_explored(1, Vector2i(5, 5)), "Alter Stand: Umgebung der Figuren aufgedeckt")
	check(back.players[0].has("goal") and back.players[0]["goal"] == null, "goal-Feld vorhanden")


## Kontextmenue im Lager: Werkzeug- und Bau-Eintraege mit Werkstatt und Rohstoffen.
func test_menue_eintraege() -> void:
	var m := small_map()
	var b := GameState.new_game(["A", "B"], [Vector2i(0, 0), Vector2i(5, 5)], 0, "t", GameModes.settings_for(GameModes.AUFBAU))
	var me: Dictionary = b.players[0]
	me["actions_left"] = 5
	me["inv"]["holz"] = 9
	me["inv"]["stein"] = 9
	me["inv"]["aeste"] = 9
	me["bau"] = [Buildings.WERKSTATT]
	var craft_ok := false
	var vehicle_ok := false
	var build_ok := false
	var no_reason := false
	for e in GameRules.actions_at(b, m, null, 0, me["camp"]):
		if e["action"] == "craft" and e["item"] == "tool" and e["target"] == Crafting.AXT and e["enabled"]:
			craft_ok = true
		if e["action"] == "craft" and e["item"] == "vehicle" and e["target"] == Vehicles.BOOT and e["enabled"]:
			vehicle_ok = true
		if e["action"] == "build" and e["target"] == Buildings.LAGERHAUS and e["enabled"]:
			build_ok = true
		if not e["enabled"] and e["reason"] == "":
			no_reason = true
	check(craft_ok, "Menue: Werkzeug-Eintrag (Axt) gefunden und aktiv")
	check(vehicle_ok, "Menue: Fahrzeug-Eintrag (Boot) gefunden und aktiv")
	check(build_ok, "Menue: Bau-Eintrag (Lagerhaus) gefunden und aktiv")
	check(not no_reason, "Menue: gesperrte Eintraege haben einen Grund")


## Bruecke (Dorfprojekt): Fluss in 2 Feldern Umkreis kostet fuer alle 1 Schritt.
func test_bruecke() -> void:
	var types := {}
	for x in [5, 6, 9]:
		for y in 3:
			types[Vector2i(x, y)] = Terrain.RIVER
	var m := long_map(types)
	var s := GameState.new_game(["A", "B"], [Vector2i(0, 1), Vector2i(11, 0)], GameRules.STEPS_PER_TURN, "t")
	var all_known := func(st: GameState) -> void:
		for p in st.players:
			var seen := {}
			for x in 12:
				for y in 3:
					seen["%d,%d" % [x, y]] = 1
			st.explored[p["id"]] = seen
	all_known.call(s)
	var base := GameRules.step_cost(s, m, Vector2i(5, 1))
	check(base > 1, "Ohne Bruecke: Fluss kostet mehr als 1 (%d)" % base)
	var target := Vector2i(11, 1)
	var p0 := GameRules.plan_route(s, m, 0, target)
	var fog := s.duplicate_state()
	fog.explored = {}
	var f0 := GameRules.plan_route(fog, m, 0, target, true)
	s.players[0]["pos"] = Vector2i(4, 1)
	var r0 := m.reachable(Vector2i(4, 1), [], 1, GameRules.cost_func(s, m))
	s.players[0]["pos"] = Vector2i(0, 1)
	# Bruecke bei (3,1): Spalte 5 (Abstand <= 2) billig, Spalte 6 (3) und 9 teuer
	s.bruecken.append(Vector2i(3, 1))
	var dists := {}
	var ok := true
	for c in types:
		var d := HexCoord.distance(Vector2i(3, 1), c)
		dists[d] = true
		if GameRules.step_cost(s, m, c) != (1 if d <= GameRules.BRIDGE_RADIUS else base):
			ok = false
	check(ok and dists.has(2) and dists.has(3), "Bruecke: Fluss bis Abstand 2 kostet 1, ab 3 wie vorher")
	check(GameRules.step_cost(s, m, Vector2i(4, 1)) == 1, "Bruecke aendert Nicht-Fluss nicht")
	s.current_player = 1
	check(GameRules.step_cost(s, m, Vector2i(5, 1)) == 1, "Bruecke gilt fuer alle Spieler")
	s.current_player = 0
	# Wegplanung (bekannt und Nebel), Reichweite
	var p1 := GameRules.plan_route(s, m, 0, target)
	check(not p0.is_empty() and p1["cost"] == p0["cost"] - (base - 1), "Wegplanung nutzt die Bruecke")
	var f1 := GameRules.plan_route(fog, m, 0, target, true)
	fog.bruecken.append(Vector2i(3, 1))
	var f2 := GameRules.plan_route(fog, m, 0, target, true)
	check(f1["cost"] == f0["cost"] and f2["cost"] == f0["cost"] - (base - 1), "Nebel-Weg (echte Kosten) nutzt die Bruecke")
	s.players[0]["pos"] = Vector2i(4, 1)
	var r1 := m.reachable(Vector2i(4, 1), [], 1, GameRules.cost_func(s, m))
	check(not r0.has(Vector2i(5, 1)) and r1.has(Vector2i(5, 1)), "Reichweite: Fluss mit Bruecke in 1 Schritt")
	# Zug: Pruefung, Anwendung, Replay
	s.players[0]["steps_left"] = 3
	var start := s.duplicate_state()
	var mv := GameRules.make_move_to(s, m, Vector2i(6, 1))
	check(not mv.is_empty() and int(mv["cost"]) == 1 + base, "Zug ueber Bruecken-Fluss: 1 + %d Schritte" % base)
	var bad := mv.duplicate(true)
	bad["cost"] = 2 * base
	check(GameRules.validate(s, m, bad) == "Schrittkosten passen nicht", "Alte Flusskosten im Zug abgelehnt")
	check(GameRules.validate(s, m, mv) == "", "Zug mit Bruecke gueltig")
	GameRules.apply(s, mv)
	check(s.players[0]["pos"] == Vector2i(6, 1) and s.players[0]["steps_left"] == 3 - (1 + base), "Zug angewendet")
	var rep := start.duplicate_state()
	check(GameRules.replay(rep, m, s.history) == "" and rep.players[0]["pos"] == Vector2i(6, 1), "Replay mit Bruecke")
	# JSON-Roundtrip, alter Stand
	check(GameState.from_json(s.to_json()).bruecken == s.bruecken, "Bruecken ueberleben JSON")
	check(GameState.from_dict({"players": [{"id": "p1", "name": "A", "pos": [0, 0], "steps_left": 4}]}).bruecken.is_empty(),
		"Alter Stand: keine Bruecken")
	# Fertiges Projekt traegt das Dorffeld ein (Steinweg nicht)
	var sm := small_map()
	var q := proj_state(1, sm)
	proj_do(q, sm, 0, "3,3,V", "holz", 6, Projects.BRUECKE)
	check(q.bruecken.is_empty(), "Laufendes Projekt: noch keine Bruecke")
	proj_do(q, sm, 0, "3,3,V", "stein", 4)
	check(q.projekte.is_empty() and q.bruecken.size() == 1 and q.bruecken[0] == Vector2i(3, 3), "Fertige Bruecke am Dorffeld")
	q.players[0]["pos"] = GameRules.work_cells(q, sm, "0,3,V")[0]
	proj_do(q, sm, 0, "0,3,V", "stein", 8, Projects.STEINWEG)
	check(q.bruecken.size() == 1, "Steinweg baut keine Bruecke")


## Regeln v2 (2026-12-18): Gegner sperren Felder (kein Durchgehen), Verfolger,
## Projekt-Stufen, Ruf-Topf mit Verfall, Aufbau-Ziel 8, Abenteuer mit Platzierung.
func test_regeln_v2() -> void:
	var all_known := func(st: GameState) -> void:
		for p in st.players:
			var seen := {}
			for x in 12:
				for y in 3:
					seen["%d,%d" % [x, y]] = 1
			st.explored[p["id"]] = seen
	var cells_of := func(mv: Dictionary) -> Array:
		var out := []
		for raw in mv.get("path", []):
			out.append(Vector2i(int(raw[0]), int(raw[1])))
		return out
	var enemy := Vector2i(3, 1)
	var target := Vector2i(6, 1)
	# --- Umweg: Gegner auf (3,1), (3,0) frei -> Weg geht aussen herum
	var um_map := long_map({Vector2i(3, 2): Terrain.OCEAN})
	var u := GameState.new_game(["A", "B"], [Vector2i(0, 1), Vector2i(11, 0)], GameRules.STEPS_PER_TURN, "t")
	all_known.call(u)
	check(GameRules.step_cost(u, um_map, Vector2i(3, 2)) == 0, "Testkarte: Meer gesperrt")
	u.gegner = {"g1": {"cell": enemy, "kind": Combat.GEIST, "hp": 4, "max_hp": 4}}
	u.players[0]["steps_left"] = 20
	var mv := GameRules.make_move_to(u, um_map, target)
	var path_cells: Array = cells_of.call(mv)
	check(not mv.is_empty() and not path_cells.has(enemy) and path_cells.has(Vector2i(3, 0)), "Umweg statt Gegnerfeld")
	var straight := {"type": GameRules.TYPE_MOVE, "player": 0, "round": u.round_number,
		"path": [[1, 1], [2, 1], [3, 1], [4, 1], [5, 1], [6, 1]], "cost": 6}
	check(GameRules.validate(u, um_map, straight) == GameRules.ENEMY_BLOCKS, "Gegnerfeld blockiert den Zug")
	check(GameRules.make_move_to(u, um_map, enemy).is_empty(), "Gegnerfeld ist kein Ziel")
	var up := GameRules.plan_route(u, um_map, 0, target)
	check(not up.is_empty() and not up["path"].has(enemy), "Wegplanung nimmt den Umweg")
	var r_um := GameRules.reachable(u, um_map, 0, 20)
	check(not r_um.has(enemy) and r_um.has(target) and r_um[0] == u.players[0]["pos"], "Reichweite ohne Gegnerfeld")
	# --- Engpass: Spalte 3 nur ueber das Gegnerfeld -> gesperrt, kein Durchgehen
	var eng_map := long_map({Vector2i(3, 0): Terrain.OCEAN, Vector2i(3, 2): Terrain.OCEAN})
	var e := u.duplicate_state()
	e.players[0]["steps_left"] = 20
	check(GameRules.make_move_to(e, eng_map, target).is_empty(), "Engpass: kein Durchgehen (make_move_to)")
	check(GameRules.validate(e, eng_map, straight) == GameRules.ENEMY_BLOCKS, "Engpass: Zug durch den Gegner abgelehnt")
	check(GameRules.plan_route(e, eng_map, 0, target).get("path", []).is_empty(), "Engpass: keine Wegplanung durch den Gegner")
	check(GameRules.plan_route(e, eng_map, 0, target, true).get("path", []).is_empty()
		and GameRules.make_route_moves(e, eng_map, target).has("error"), "Engpass: keine Route")
	var r_eng := GameRules.reachable(e, eng_map, 0, -1)
	var beyond := false
	for c in r_eng:
		if c.x >= 3:
			beyond = true
	check(not beyond, "Engpass: Reichweite endet vor dem Gegner")
	check(GameRules.validate(e, eng_map, {"type": GameRules.TYPE_MOVE, "player": 0, "round": e.round_number,
		"path": [[1, 1], [2, 1]], "cost": 2}) == "", "Diesseits des Engpasses normal laufen")
	# Besiegen macht das Feld frei (Angriff nur vom Nachbarfeld)
	var atk := e.duplicate_state()
	atk.settings = GameModes.settings_for(GameModes.ABENTEUER)
	atk.players[0]["pos"] = Vector2i(1, 1)
	check(Combat.validate(atk, eng_map, Combat.make_attack(atk, "g1")).begins_with("Der Gegner ist zu weit weg"),
		"Angriff nur vom Nachbarfeld")
	atk.players[0]["pos"] = Vector2i(2, 1)
	check(Combat.validate(atk, eng_map, Combat.make_attack(atk, "g1")) == "", "Angriff vom Nachbarfeld erlaubt")
	e.gegner.erase("g1")
	var free_mv := GameRules.make_move_to(e, eng_map, target)
	check(not free_mv.is_empty() and cells_of.call(free_mv).has(enemy), "Gegner besiegt: Engpass frei")
	check(GameRules.reachable(e, eng_map, 0, 20).has(target), "Gegner besiegt: Reichweite wieder frei")

	# --- Verfolger
	check(Combat.verhalten(Combat.WOLF) == Combat.VERFOLGER and Combat.verhalten(Combat.GEIST) == Combat.STATIONAER,
		"Wolf verfolgt, Geist bleibt stehen")
	var pm := long_map()
	var mk := func(a_pos: Vector2i, foes: Dictionary, mp: HexMap) -> GameState:
		var st := GameState.new_game(["A", "B"], [a_pos, Vector2i(11, 2)], 0, "t",
			GameModes.settings_for(GameModes.ABENTEUER), [], mp)
		st.gegner = foes
		return st
	var wolf := func(c: Vector2i) -> Dictionary: return {"cell": c, "kind": Combat.WOLF, "hp": 6, "max_hp": 6}
	var geist := func(c: Vector2i) -> Dictionary: return {"cell": c, "kind": Combat.GEIST, "hp": 4, "max_hp": 4}
	# Radius 3: 1 Feld naeher
	var v: GameState = mk.call(Vector2i(3, 1), {"g1": wolf.call(Vector2i(6, 1)), "g2": geist.call(Vector2i(3, 2))}, pm)
	check(HexMap.distance(Vector2i(3, 1), Vector2i(6, 1)) == 3, "Testaufbau: Abstand 3")
	var v2 := v.duplicate_state()
	Combat.pursue(v, pm)
	var w_cell: Vector2i = v.gegner["g1"]["cell"]
	check(HexMap.distance(w_cell, Vector2i(6, 1)) == 1 and HexMap.distance(w_cell, Vector2i(3, 1)) == 2,
		"Verfolger: 1 Feld auf den Spieler zu")
	check(v.gegner["g2"]["cell"] == Vector2i(3, 2), "Stationaerer Gegner bleibt stehen")
	Combat.pursue(v2, pm)
	check(v2.gegner["g1"]["cell"] == w_cell, "Verfolger: deterministisch")
	# Ausserhalb Radius 3: bleibt stehen
	var far: GameState = mk.call(Vector2i(0, 1), {"g1": wolf.call(Vector2i(6, 1))}, pm)
	Combat.pursue(far, pm)
	check(far.gegner["g1"]["cell"] == Vector2i(6, 1), "Verfolger: Spieler weiter als 3 -> bleibt stehen")
	# Schon daneben: bleibt stehen (greift nicht an)
	var adj: GameState = mk.call(Vector2i(5, 1), {"g1": wolf.call(Vector2i(6, 1))}, pm)
	var lp_before := int(adj.players[0]["lp"])
	Combat.pursue(adj, pm)
	check(adj.gegner["g1"]["cell"] == Vector2i(6, 1) and int(adj.players[0]["lp"]) == lp_before,
		"Verfolger daneben: bleibt stehen, kein Angriff")
	# Zielfeld-Regeln: alle naeheren Nachbarn gesperrt -> bleibt stehen
	var a_pos := Vector2i(4, 0)
	var w_pos := Vector2i(6, 1)
	var closer: Array[Vector2i] = []
	for n in pm.neighbors(w_pos):
		if HexMap.distance(n, a_pos) < HexMap.distance(w_pos, a_pos):
			closer.append(n)
	check(closer.size() == 2, "Testaufbau: zwei naehere Nachbarn")
	var water := {}
	for c in closer:
		water[c] = Terrain.OCEAN
	var wm := long_map(water)
	var ws: GameState = mk.call(a_pos, {"g1": wolf.call(w_pos)}, wm)
	Combat.pursue(ws, wm)
	check(ws.gegner["g1"]["cell"] == w_pos, "Verfolger: nicht ins Wasser")
	var foes := {"g1": wolf.call(w_pos)}
	for k in closer.size():
		foes["h%d" % k] = geist.call(closer[k])
	var gs: GameState = mk.call(a_pos, foes, pm)
	Combat.pursue(gs, pm)
	check(gs.gegner["g1"]["cell"] == w_pos, "Verfolger: nicht auf andere Gegner")
	var vs: GameState = mk.call(a_pos, {"g1": wolf.call(w_pos)}, pm)
	for c in closer:
		vs.villages["%d,%d,V" % [c.x, c.y]] = "village_biber_0"
	Combat.pursue(vs, pm)
	check(vs.gegner["g1"]["cell"] == w_pos, "Verfolger: nicht aufs Dorf")
	var ps: GameState = mk.call(a_pos, {"g1": wolf.call(w_pos)}, pm)
	ps.players[1]["pos"] = closer[0]
	for k in range(1, closer.size()):
		ps.gegner["h%d" % k] = geist.call(closer[k])
	Combat.pursue(ps, pm)
	check(ps.gegner["g1"]["cell"] == w_pos, "Verfolger: nicht auf Spieler")
	var open1: GameState = mk.call(a_pos, {"g1": wolf.call(w_pos)}, pm)
	for k in range(1, closer.size()):
		open1.gegner["h%d" % k] = geist.call(closer[k])
	Combat.pursue(open1, pm)
	check(open1.gegner["g1"]["cell"] == closer[0], "Verfolger: nimmt das freie naehere Feld")
	# Naechster Spieler, Gleichstand: kleinster Index
	var two: GameState = mk.call(Vector2i(4, 1), {"g1": wolf.call(Vector2i(6, 1))}, pm)
	two.players[1]["pos"] = Vector2i(8, 1)
	Combat.pursue(two, pm)
	check(HexMap.distance(two.gegner["g1"]["cell"], Vector2i(4, 1)) == 1, "Gleichstand: Spieler mit kleinerem Index")
	# Engpass weglocken: Wolf im Engpass (3,1), Spieler auf (1,1) -> nach dem Rundenwechsel frei
	var lure: GameState = mk.call(Vector2i(1, 1), {"g1": wolf.call(enemy)}, eng_map)
	all_known.call(lure)
	lure.players[0]["steps_left"] = 20
	check(GameRules.make_move_to(lure, eng_map, target).is_empty(), "Weglocken: vorher versperrt")
	var lure0 := lure.duplicate_state()
	for i in 2:
		GameRules.apply(lure, GameRules.make_end_turn(lure))
	check(lure.round_number == 2 and lure.gegner["g1"]["cell"] != enemy, "Rundenwechsel: Verfolger zieht los")
	check(HexMap.distance(lure.gegner["g1"]["cell"], Vector2i(1, 1)) == 1, "Verfolger steht jetzt neben dem Spieler")
	lure.players[0]["steps_left"] = 20
	check(not GameRules.make_move_to(lure, eng_map, target).is_empty(), "Weglocken: Engpass ist frei")
	check(GameRules.replay(lure0, eng_map, lure.history) == "" and lure0.gegner["g1"]["cell"] == lure.gegner["g1"]["cell"],
		"Verfolger-Bewegung nachspielbar")
	var only_turn: GameState = mk.call(Vector2i(1, 1), {"g1": wolf.call(enemy)}, eng_map)
	GameRules.apply(only_turn, GameRules.make_end_turn(only_turn))
	check(only_turn.gegner["g1"]["cell"] == enemy, "Kein Rundenwechsel: Verfolger wartet")
	var lj := GameState.from_json(lure.to_json())
	check(lj.gegner["g1"]["kind"] == Combat.WOLF and Combat.verhalten(lj.gegner["g1"]["kind"]) == Combat.VERFOLGER
		and lj.gegner["g1"]["cell"] == lure.gegner["g1"]["cell"], "Gegner-Art und Feld ueberleben JSON")

	# --- Projekt-Stufen: zweite Bruecke kostet mehr
	var sm := small_map()
	var q := proj_state(1, sm)
	q.players[0]["inv"]["holz"] = 30
	q.players[0]["inv"]["stein"] = 30
	check(Projects.cost_for(q, "3,3,V", Projects.BRUECKE) == {"holz": 6, "stein": 4}, "Stufe 0: Basiskosten")
	proj_do(q, sm, 0, "3,3,V", "holz", 6, Projects.BRUECKE)
	proj_do(q, sm, 0, "3,3,V", "stein", 4)
	check(q.projekte.is_empty() and Projects.stufe(q, "3,3,V") == 1 and q.projekt_stufe == {"3,3,V": 1}, "Fertig: Stufe 1")
	check(int(q.players[0]["ruf_bonus"]) == 5, "Erste Bruecke: Topf 5")
	check(Projects.cost_for(q, "3,3,V", Projects.BRUECKE) == {"holz": 12, "stein": 8}, "Zweite Bruecke: doppelte Kosten")
	check(Projects.cost_for(q, "0,3,V", Projects.STEINWEG) == {"stein": 8}, "Anderes Dorf: Stufe 0")
	check(proj_do(q, sm, 0, "3,3,V", "holz", 1, Projects.BRUECKE) == "", "Zweite Bruecke gestartet")
	check(Projects.remaining(q, "3,3,V") == {"holz": 11, "stein": 8}, "Restbedarf nach Stufe")
	check(proj_do(q, sm, 0, "3,3,V", "stein", 1, Projects.STEINWEG).begins_with("In diesem Dorf läuft schon ein Projekt"),
		"Weiter nur ein Projekt je Dorf")
	check(proj_do(q, sm, 0, "3,3,V", "stein", 9).begins_with("Das Projekt braucht nur noch"), "Grenze nach Stufe")
	var mid := GameState.from_json(q.to_json())
	check(mid.projekt_stufe == {"3,3,V": 1} and Projects.remaining(mid, "3,3,V") == {"holz": 11, "stein": 8},
		"Stufe ueberlebt JSON")
	var entries := GameRules.actions_at(q, sm, WorldObjects.from_dict(PROJ_OBJECTS), 0, Vector2i(3, 3))
	var shown := -1
	for en in entries:
		if str(en.get("id", "")) == "project_" + Projects.BRUECKE:
			shown = int(en["amount"])
	check(shown == 11, "Menue nutzt die gestuften Kosten (11 Holz)")
	proj_do(q, sm, 0, "3,3,V", "holz", 11)
	proj_do(q, sm, 0, "3,3,V", "stein", 8)
	check(q.projekte.is_empty() and Projects.stufe(q, "3,3,V") == 2, "Zweite Bruecke fertig: Stufe 2")
	check(q.bruecken.size() == 1, "Zweite Bruecke: Dorf nicht doppelt in der Liste")
	check(int(q.players[0]["ruf_bonus"]) == 5 + 10, "Zweite Bruecke: Topf 10 (20/2)")
	check(GameState.from_dict({"players": [{"id": "p1", "name": "A", "pos": [0, 0], "steps_left": 4}]}).projekt_stufe.is_empty(),
		"Alter Stand: keine Stufen")

	# --- Ruf-Topf: max(2, aufgerundet Kosten/2), mind. Beteiligte; je 1 + Anteil abgerundet, Rest verfaellt
	var r := proj_state(3, sm)
	var pid := func(i: int) -> String: return str(r.players[i]["id"])
	var bru := Projects.cost_for(r, "3,3,V", Projects.BRUECKE)
	var stw := Projects.cost_for(r, "0,3,V", Projects.STEINWEG)
	check(Projects.ruf_pool(bru, 1) == 5 and Projects.ruf_pool(stw, 1) == 4, "Topf: Bruecke 5, Steinweg 4")
	check(Projects.ruf_pool({"stein": 1}, 1) == 2 and Projects.ruf_pool({"stein": 3}, 1) == 2, "Topf: mindestens 2, aufgerundet")
	check(Projects.ruf_pool({"stein": 2}, 3) == 3, "Topf: auf Zahl der Beteiligten angehoben")
	var total_of := func(out: Dictionary) -> int:
		var t := 0
		for k in out:
			t += int(out[k])
		return t
	check(Projects.distribute_ruf(r, {pid.call(0): {"holz": 6, "stein": 4}}, bru) == {0: 5}, "Ein Beteiligter: ganzer Topf")
	var d2 := Projects.distribute_ruf(r, {pid.call(0): {"stein": 6}, pid.call(1): {"stein": 2}}, stw)
	check(d2 == {0: 2, 1: 1} and total_of.call(d2) == 3, "Steinweg 6:2 -> 2 und 1, 1 Ruf verfaellt")
	var d3 := Projects.distribute_ruf(r, {pid.call(0): {"holz": 8}, pid.call(1): {"stein": 1}, pid.call(2): {"stein": 1}},
		{"holz": 30, "stein": 10})
	check(d3 == {0: 14, 1: 2, 2: 2} and total_of.call(d3) == 18, "Topf 20, 8:1:1 -> 14, 2, 2 (2 verfallen)")
	var d4 := Projects.distribute_ruf(r, {pid.call(0): {"stein": 9}, pid.call(1): {"stein": 1}, pid.call(2): {"stein": 1}},
		{"stein": 2})
	check(d4 == {0: 1, 1: 1, 2: 1}, "Topf angehoben auf 3: jeder 1")
	var d5 := Projects.distribute_ruf(r, {pid.call(1): {"stein": 3}, pid.call(2): {"stein": 3}, pid.call(0): {"stein": 2}}, bru)
	check(d5 == {0: 1, 1: 1, 2: 1} and total_of.call(d5) == 3, "Bruecke 2:3:3 -> je 1 (mindestens 1, 2 verfallen)")
	check(Projects.distribute_ruf(r, {}, bru).is_empty(), "Ohne Beteiligte kein Ruf")

	# --- Aufbau: Ziel 8, alte Staende behalten ihr Ziel
	check(int(GameModes.settings_for(GameModes.AUFBAU)["win"]["target"]) == 8, "Aufbau: Ziel 8 Ruf")
	var a := proj_state(2, sm)
	a.players[0]["ruf_bonus"] = 7
	check(not GameRules.check_winner(a)["over"], "Aufbau: 7 Ruf reicht nicht")
	a.players[0]["ruf_bonus"] = 8
	var aw := GameRules.check_winner(a)
	check(aw["over"] and aw["winner"] == 0, "Aufbau: 8 Ruf gewinnt")
	var old_dict := a.to_dict()
	old_dict["settings"]["win"]["target"] = 5
	var old := GameState.from_json(JSON.stringify(old_dict))
	old.players[0]["ruf_bonus"] = 5
	check(int(old.settings["win"]["target"]) == 5 and GameRules.check_winner(old)["over"], "Alter Stand mit Ziel 5 laedt und gilt")

	# --- Abenteuer: Ende bei leerem state.gegner, Platzierung nach Siegen
	check(GameModes.settings_for(GameModes.ABENTEUER)["win"]["type"] == "gegner", "Abenteuer: Siegtyp gegner")
	var k: GameState = null
	for seed_value in range(1, 60):
		var t := kampf_state(seed_value, Combat.GEIST, 1)
		if kampf_do(t, sm) == "" and t.gegner.is_empty():
			k = t
			break
	check(k != null, "Abenteuer: ein Seed, bei dem der Angriff trifft")
	if k != null:
		check(GameModes.siege(k.players[0]) == 1, "Sieg gezaehlt")
		var kw := GameRules.check_winner(k)
		check(kw["over"] and kw["winner"] == 0 and not kw["draw"] and not kw["team"] and kw["platz"] == {0: 1, 1: 2},
			"Letzter Gegner besiegt: Spiel vorbei, A auf Platz 1")
		check(GameState.from_json(k.to_json()).players[0]["siege"] == 1, "Siege ueberleben JSON")
	var ab := kampf_state(1, Combat.WOLF, 6)
	check(not GameRules.check_winner(ab)["over"], "Abenteuer: Gegner uebrig -> weiter")
	ab.gegner = {}
	check(not GameRules.check_winner(ab)["over"], "Abenteuer: nie Gegner besiegt -> nicht vorbei")
	var three := GameState.new_game(["A", "B", "C"], [Vector2i(0, 0), Vector2i(5, 5), Vector2i(5, 0)], 0, "t",
		GameModes.settings_for(GameModes.ABENTEUER))
	three.gegner = {}
	three.players[0]["siege"] = 1
	three.players[1]["siege"] = 3
	three.players[2]["siege"] = 2
	var w1 := GameRules.check_winner(three)
	check(w1["over"] and w1["winner"] == 1 and not w1["team"] and not w1["draw"]
		and w1["platz"] == {0: 3, 1: 1, 2: 2} and str(w1["reason"]).begins_with("Alle Gegner besiegt"),
		"Platzierung 1/3/2 Siege -> Plaetze 3, 1, 2")
	three.players[0]["siege"] = 3
	three.players[2]["siege"] = 1
	var w2 := GameRules.check_winner(three)
	check(w2["over"] and w2["platz"] == {0: 1, 1: 1, 2: 3}, "Gleichstand 3/3/1 -> Plaetze 1, 1, 3")
	check(w2["team"] and not w2["draw"] and w2["winner"] == 0, "Mehrere auf Platz 1: gemeinsam gewonnen")
	three.players[2]["siege"] = 3
	check(GameRules.check_winner(three)["platz"] == {0: 1, 1: 1, 2: 1}, "Alle gleich: alle auf Platz 1")
	check(GameState.from_dict({"players": [{"id": "p1", "name": "A", "pos": [0, 0], "steps_left": 4}]}).players[0]["siege"] == 0,
		"Alter Stand: 0 Siege")
	# Andere Modi liefern keine Platzierung (unveraendert)
	check(not GameRules.check_winner(a).has("platz"), "Aufbau: keine Platzierung")


## Drive-Spiel: Zugfolge aus mehreren Dateien, KI-Zustaendigkeit, Lobby, Codes.
func test_drive_game() -> void:
	var mv := func(p: int, r: int) -> Dictionary: return {"type": GameRules.TYPE_END_TURN, "player": p, "round": r}
	var files := {
		"host": {"moves": [[0, mv.call(0, 1)], [3, mv.call(0, 2)]]},
		"gast": {"moves": [[1, mv.call(1, 1)], [2, mv.call(2, 1)]]},
	}
	var m := DriveGame.merge(files, 0)
	check(m["error"] == "" and m["moves"].size() == 4, "Merge: 4 Zuege lueckenlos")
	check(m["moves"][1][2] == "gast" and m["moves"][3][2] == "host", "Merge: Geraet je Zug")
	check(DriveGame.merge(files, 2)["moves"].size() == 2, "Merge ab Zug 2")
	files["gast"]["moves"].erase(files["gast"]["moves"][1])
	check(DriveGame.merge(files, 0)["moves"].size() == 2, "Luecke: nur bis Zug 1")
	files["gast"]["moves"].append([3, mv.call(1, 2)])
	check(DriveGame.merge(files, 0)["error"] != "", "Zwei verschiedene Zuege mit gleicher Nummer erkannt")
	files["gast"]["moves"][-1] = [3, mv.call(0, 2)]
	check(DriveGame.merge(files, 3)["error"] == "", "Gleicher Zug doppelt ist kein Fehler")
	# KI zieht das Geraet, das zuletzt gezogen hat (am Anfang der Host)
	check(DriveGame.runs_ai("", "h", 0, true) and not DriveGame.runs_ai("", "g", 0, false), "KI am Anfang: Host")
	check(DriveGame.runs_ai("g", "g", 5, false) and not DriveGame.runs_ai("g", "h", 5, true), "KI: letztes Geraet")
	# Lobby je Geraet
	var game := DriveGame.game_file("id1", "h", "Hanna", {"players": [
		{"name": "Hanna", "device": "h", "peer": 1, "ai": false, "connected": true},
		{"name": "Gast", "device": "g", "peer": 2, "ai": false, "connected": true},
		{"name": "KI 1", "device": "", "peer": 0, "ai": true, "connected": true}], "drive": {"x": 1}}, {}, null, [], [])
	check(not game["lobby"].has("drive") and not game["lobby"]["players"][0].has("peer"), "Spieldatei ohne Geraete-Felder")
	var l := DriveGame.local_lobby(game, "g")
	check(int(l["players"][0]["peer"]) == 2 and int(l["players"][1]["peer"]) == 1 and int(l["players"][2]["peer"]) == 0,
		"Lokale Lobby: eigener Spieler peer 1, fremder 2, KI 0")
	check(DriveGame.check_file(game, DriveGame.KIND_GAME) == "", "Spieldatei erkannt")
	check(DriveGame.check_file(game, DriveGame.KIND_MOVES) != "", "Spieldatei ist kein Antwortcode")
	var answer := DriveGame.moves_file("id2", "g", "Gast", {}, [], [])
	check(DriveGame.check_file(answer, DriveGame.KIND_MOVES, "id1") != "", "Antwortcode eines anderen Spiels abgelehnt")
	check(DriveGame.check_file(null, DriveGame.KIND_GAME) != "", "Leere Datei abgelehnt")
	check(DriveGame.start_problem({"players": [{"name": "A"}]}) != "", "Drive: mind. 2 Spieler")
	check(DriveGame.start_problem({"players": [{"name": "A"}, {"name": "B", "team": "A"}]}) == "", "Drive: Teams erlaubt")
	check(DriveGame.start_problem({"players": [{"name": "A"}, {"name": "B"}]}) == "", "Drive: 2 Spieler ok")
	# Pruefsumme unabhaengig von Speichern/Laden
	var s := new_state()
	var reloaded := GameState.from_json(s.to_json())
	check(DriveGame.state_hash(s) == DriveGame.state_hash(reloaded), "Pruefsumme gleich nach Speichern/Laden")
	s.players[0]["steps_left"] = 0
	check(DriveGame.state_hash(s) != DriveGame.state_hash(reloaded), "Pruefsumme erkennt Unterschied")
	# Lokaler Speicher: anlegen, lesen, Version aendert sich
	var dir := "user://test_drive_backend"
	var b := DriveLocalBackend.new(dir)
	var id := b.create("x.json", {"a": 1})
	check(id != "" and b.read(id)["a"] == 1, "Lokaler Speicher: anlegen + lesen")
	var v1 := b.version(id)
	b.write(id, {"a": 2})
	check(b.version(id) != v1 and b.read(id)["a"] == 2, "Lokaler Speicher: neue Version nach Schreiben")
	check(b.read("gibtsnicht") == null and b.version("gibtsnicht") == "", "Lokaler Speicher: unbekannte ID")
	DirAccess.remove_absolute(dir.path_join(id + ".json"))
	# Verschluesselung: Schluessel steht nur im Einladungscode
	var key := DriveGame.new_key()
	var code := DriveGame.invite("1AbC_d-9", key)
	check(DriveGame.split_invite(code) == ["1AbC_d-9", key] and DriveGame.split_invite("abc") == ["abc", ""], "Einladungscode zerlegen")
	var plain := DriveGame.moves_file("g1", "dev", "Gast", {}, [[0, mv.call(0, 1)]], [1, "h"])
	var sealed := DriveGame.seal(plain, key)
	check(not sealed.has("moves") and not JSON.stringify(sealed).contains("Gast") and sealed["kind"] == DriveGame.KIND_MOVES,
		"Verschluesselt: nur Art/Spiel/Geraet lesbar")
	var opened = DriveGame.unseal(sealed, key)
	check(opened is Dictionary and opened["name"] == "Gast" and opened["moves"].size() == 1 and opened["game"] == "g1", "Entschluesseln")
	check(DriveGame.unseal(sealed, DriveGame.new_key()) == null and DriveGame.unseal(sealed, "") == null, "Falscher/fehlender Schluessel")
	check(DriveGame.unseal(plain, key) == plain, "Unverschluesselte Datei bleibt lesbar")
	# Host vertritt einen Abwesenden: seine Zuege gelten, die alten des Gasts verfallen
	var tk := {
		"host": {"moves": [[0, mv.call(0, 1)], [1, mv.call(1, 1)], [2, mv.call(2, 1)]]},
		"gast": {"moves": [[1, {"type": GameRules.TYPE_END_TURN, "player": 1, "round": 9}], [2, mv.call(1, 9)], [5, mv.call(1, 2)]]},
	}
	var tm := DriveGame.merge(tk, 0, "host")
	check(tm["error"] == "" and tm["moves"].size() == 3 and tm["moves"][1][2] == "host", "Host-Zuege gelten")
	check(tm["overridden"] == {"gast": 1}, "Gast ab Zug 1 verdraengt (auch spaetere)")
	check(DriveGame.merge(tk, 0)["error"] != "", "Ohne Host-Vorrang: Fehler")


## Ausbau: neue Gebaeude, Kampf-Ausruestung, Koop-Wintervorraete, KI-Verhalten, JSON.
func test_ausbau() -> void:
	var m := small_map()
	var vobj := WorldObjects.from_dict(PROJ_OBJECTS)
	# --- Gebaeude
	for id in [Buildings.HANDELSPLATZ, Buildings.BIBLIOTHEK, Buildings.STERNWARTE]:
		check(Buildings.ORDER.has(id) and not Buildings.info(id)["cost"].is_empty(), "Ausbau: %s im Bau-Menue" % id)
	var b := GameState.new_game(["A", "B"], [Vector2i(0, 0), Vector2i(5, 5)], 0, "t", GameModes.settings_for(GameModes.AUFBAU, {}, 10))
	b.players[0]["inv"]["holz"] = 9
	b.players[0]["inv"]["stein"] = 9
	b.players[0]["inv"]["fasern"] = 2
	b.players[0]["actions_left"] = 3
	var hp := Buildings.make_build(b, Buildings.HANDELSPLATZ)
	check(GameRules.validate(b, m, hp) == "", "Ausbau: Handelsplatz baubar")
	GameRules.apply(b, hp)
	check(b.players[0]["inv"]["fasern"] == 0 and Buildings.has(b.players[0], Buildings.HANDELSPLATZ), "Ausbau: Handelsplatz kostet und steht")
	check(GameRules.validate(b, m, Buildings.make_build(b, Buildings.HANDELSPLATZ)) != "", "Ausbau: Handelsplatz nur einmal")
	# Handel mit Dorf: doppelte Beziehungspunkte
	var tr := func(with_hp: bool) -> int:
		var s := GameState.new_game(["A", "B"], [Vector2i(0, 0), Vector2i(5, 5)], 0, "t", GameModes.settings_for(GameModes.AUFBAU))
		s.villages = PROJ_OBJECTS.duplicate()
		s.players[0]["pos"] = GameRules.work_cells(s, m, "3,3,V")[0]
		s.players[0]["inv"]["stein"] = 2
		if with_hp:
			s.players[0]["bau"] = [Buildings.HANDELSPLATZ]
		Diplomacy.set_relation(s, 0, "3,3,V", 30)
		var mv := GameRules.make_tribe_move(s, vobj, GameRules.TYPE_TRADE, "3,3,V", {"index": 0})
		if GameRules.validate(s, m, mv, vobj) != "":
			return -99
		GameRules.apply(s, mv)
		return Diplomacy.relation(s, 0, "3,3,V", "village_biber_0") - 30
	check(int(tr.call(false)) == Diplomacy.TRADE_POINTS and int(tr.call(true)) == 2 * Diplomacy.TRADE_POINTS,
		"Ausbau: Handelsplatz verdoppelt Handelspunkte")
	# Bibliothek: +50 % Erfahrung, aufgerundet
	var xp_p := {"bau": [Buildings.BIBLIOTHEK], "xp": {}}
	Specs.add_xp(xp_p, "str+end", 3)
	check(Specs.xp(xp_p, "str+end") == 5, "Ausbau: Bibliothek 3 -> 5 Erfahrung")
	var xp_q := {"bau": [], "xp": {}}
	Specs.add_xp(xp_q, "str+end", 3)
	check(Specs.xp(xp_q, "str+end") == 3, "Ausbau: ohne Bibliothek normale Erfahrung")
	# Sternwarte: Sicht +1, Wetter der naechsten Runde
	var sight0 := b.sight_range(0)
	check(Buildings.forecast_weather(b, 0) == "", "Ausbau: ohne Sternwarte keine Vorhersage")
	b.players[0]["bau"].append(Buildings.STERNWARTE)
	check(b.sight_range(0) == sight0 + 1, "Ausbau: Sternwarte +1 Sicht")
	check(Buildings.forecast_weather(b, 0) == b.weather_in(b.round_number + 1) and Buildings.forecast_weather(b, 0) != "",
		"Ausbau: Sternwarte sagt Wetter der naechsten Runde")
	var b2 := GameState.from_json(b.to_json())
	check(b2.players[0]["bau"] == b.players[0]["bau"] and b2.sight_range(0) == sight0 + 1, "Ausbau: Gebaeude ueberleben JSON")

	# --- Ausruestung
	var ab := kampf_state(3, Combat.GEIST, 99)
	var me: Dictionary = ab.players[0]
	me["inv"]["holz"] = 9
	me["inv"]["stein"] = 9
	me["inv"]["fasern"] = 9
	me["actions_left"] = 5
	check(GameRules.validate(ab, m, Equipment.make_craft(ab, Equipment.SPEER)) == "Dafür brauchst du eine Werkstatt", "Ausbau: Speer braucht Werkstatt")
	var fell := Equipment.make_craft(ab, Equipment.FELLRUESTUNG)
	check(GameRules.validate(ab, m, fell) == "", "Ausbau: Fellruestung ohne Werkstatt im Lager")
	GameRules.apply(ab, JSON.parse_string(JSON.stringify(fell)))
	check(me["inv"]["fasern"] == 5 and me["inv"]["holz"] == 8 and Equipment.has(me, Equipment.FELLRUESTUNG), "Ausbau: Fellruestung kostet und gehoert dir")
	check(GameRules.validate(ab, m, fell) != "", "Ausbau: Fellruestung nur einmal")
	me["bau"] = [Buildings.WERKSTATT]
	var speer := Equipment.make_craft(ab, Equipment.SPEER)
	check(GameRules.validate(ab, m, speer) == "", "Ausbau: Speer mit Werkstatt")
	GameRules.apply(ab, speer)
	check(int(Equipment.owned(me)[Equipment.SPEER]) == Equipment.SPEER_USES, "Ausbau: Speer hat 10 Nutzungen")
	var aufbau := GameState.new_game(["A", "B"], [Vector2i(0, 0), Vector2i(5, 5)], 0, "t", GameModes.settings_for(GameModes.AUFBAU))
	aufbau.players[0]["inv"]["fasern"] = 9
	aufbau.players[0]["inv"]["holz"] = 9
	check(GameRules.validate(aufbau, m, Equipment.make_craft(aufbau, Equipment.FELLRUESTUNG)) == "Kampf ist in diesem Spielmodus aus",
		"Ausbau: ohne Kampf keine Ausruestung")
	var frei := GameState.new_game(["A", "B"], [Vector2i(0, 0), Vector2i(5, 5)], 0, "t", GameModes.settings_for(GameModes.FREI))
	check(GameRules.validate(frei, m, Equipment.make_craft(frei, Equipment.FELLRUESTUNG)) == "Ausrüstung herstellen ist in diesem Spielmodus aus",
		"Ausbau: ohne Bauen keine Ausruestung")
	check(GameRules.normalize_move({"type": "craft", "player": 0.0, "round": 1.0, "gear": "speer"})["gear"] == "speer", "Ausbau: normalize_move behaelt gear")
	var gear_menu := 0
	for e in GameRules.actions_at(ab, m, null, 0, me["camp"]):
		if e["action"] == "craft" and e["item"] == "gear":
			gear_menu += 1
	check(gear_menu == Equipment.ORDER.size(), "Ausbau: Ausruestung im Lager-Menue")
	# Kampf: Speer schlaegt Axt (+2 statt +1), nur der Speer nutzt sich ab
	me["werkzeug"] = {Crafting.AXT: 10}
	me["pos"] = me["camp"]
	check(kampf_do(ab, m) == "", "Ausbau: Angriff mit Speer")
	var kr: Dictionary = ab.history[-1]["kampf"]
	check(kr["waffe"] == Equipment.SPEER and int(kr["bonus"]) == Combat.attr_bonus(me["char"], "str") + 2, "Ausbau: Speer gibt +2")
	check(int(me["ausruestung"][Equipment.SPEER]) == 9 and int(me["werkzeug"][Crafting.AXT]) == 10, "Ausbau: nur Speer verliert Nutzung")
	# Fellruestung: Gegenschlag 1 schwaecher
	var armored := false
	for sd in range(1, 60):
		var f := kampf_state(sd, Combat.GEIST, 99)
		f.players[0]["ausruestung"] = {Equipment.FELLRUESTUNG: 1}
		if kampf_do(f, m) == "" and f.history[-1]["kampf"]["gegen_treffer"]:
			armored = int(f.history[-1]["kampf"]["gegen_schaden"]) == int(Combat.info(Combat.GEIST)["angriff"]) - 1 \
				and f.players[0]["ausruestung"].has(Equipment.FELLRUESTUNG)
			break
	check(armored, "Ausbau: Fellruestung -1 Schaden, bleibt erhalten")
	# JSON und alte Staende
	var ab2 := GameState.from_json(ab.to_json())
	check(ab2.players[0]["ausruestung"] == me["ausruestung"], "Ausbau: Ausruestung ueberlebt JSON")
	var old := ab.to_dict()
	old["players"][0].erase("ausruestung")
	old.erase("dorf_vorrat")
	var old_s := GameState.from_dict(JSON.parse_string(JSON.stringify(old)))
	check(old_s.players[0]["ausruestung"] == {} and old_s.dorf_vorrat == {}, "Ausbau: alter Stand ohne neue Felder laedt")

	# --- Koop-Wintervorraete
	check(GameModes.settings_for(GameModes.KOOP_WINTER)["win"]["vorrat"] == 2, "Koop: 2 Doerfer muessen versorgt sein")
	var k := GameState.new_game(["A", "B"], [Vector2i(0, 0), Vector2i(5, 5)], 0, "t", GameModes.settings_for(GameModes.KOOP_WINTER, {}, 2))
	k.villages = PROJ_OBJECTS.duplicate()
	var kp: Dictionary = k.players[0]
	kp["pos"] = GameRules.work_cells(k, m, "3,3,V")[0]
	kp["inv"]["aeste"] = 20
	kp["inv"]["laub"] = 20
	kp["inv"]["holz"] = 5
	var biber_need := DorfVorrat.winter_need("village_biber_0")
	var dachs_need := DorfVorrat.winter_need("village_dachs_0")
	check(biber_need == {"aeste": 4 * DorfVorrat.WINTER_FACTOR}, "Koop: Biber ohne Winterbeduerfnis -> fruehestes Beduerfnis")
	check(dachs_need == {"laub": 3 * DorfVorrat.WINTER_FACTOR}, "Koop: Dachs-Winterbeduerfnis")
	check(GameRules.validate(k, m, DorfVorrat.make_store(k, "3,3,V", "holz", 1)).begins_with("Das Dorf braucht für den Winter kein"), "Koop: nur Benoetigtes einlagern")
	check(GameRules.validate(k, m, DorfVorrat.make_store(k, "3,3,V", "aeste", 99)) != "", "Koop: nicht mehr als man hat")
	check(GameRules.validate(k, m, DorfVorrat.make_store(k, "0,3,V", "laub", 1)) == "Geh näher ans Dorf heran", "Koop: nur am Dorf")
	var need_a: int = biber_need["aeste"]
	check(GameRules.validate(k, m, DorfVorrat.make_store(k, "3,3,V", "aeste", need_a + 1)).begins_with("Das Dorf braucht nur noch"), "Koop: nicht mehr als noetig")
	var vmenu := false
	for e in GameRules.actions_at(k, m, vobj, 0, Vector2i(3, 3)):
		if e["action"] == "vorrat" and e["enabled"] and e["item"] == "aeste":
			vmenu = true
	check(vmenu, "Koop: Einlagern im Dorf-Menue")
	GameRules.apply(k, JSON.parse_string(JSON.stringify(DorfVorrat.make_store(k, "3,3,V", "aeste", need_a))))
	check(kp["inv"]["aeste"] == 20 - need_a and DorfVorrat.covered(k, "3,3,V") and DorfVorrat.covered_count(k) == 1, "Koop: Biber versorgt")
	var target: int = k.settings["win"]["target"]
	var qs := []
	for n in target:
		qs.append("q%d" % n)
	kp["quests"] = qs
	check(not GameRules.check_winner(k)["over"], "Koop: genug Auftraege, aber erst 1 von 2 Doerfern -> noch nicht gewonnen")
	var k2 := GameState.from_json(k.to_json())
	check(k2.dorf_vorrat == k.dorf_vorrat and k2.dorf_vorrat["3,3,V"]["aeste"] is int, "Koop: Vorraete ueberleben JSON")
	kp["pos"] = GameRules.work_cells(k, m, "0,3,V")[0]
	GameRules.apply(k, DorfVorrat.make_store(k, "0,3,V", "laub", int(dachs_need["laub"])))
	var kw := GameRules.check_winner(k)
	check(kw["over"] and kw["team"] and not kw["lost"], "Koop: Auftraege + 2 Doerfer versorgt -> alle gewinnen")
	# Weniger Doerfer als 2: alle muessen versorgt sein
	var k1 := GameState.new_game(["A", "B"], [Vector2i(0, 0), Vector2i(5, 5)], 0, "t", GameModes.settings_for(GameModes.KOOP_WINTER, {}, 2))
	k1.villages = {"3,3,V": "village_biber_0"}
	k1.players[0]["quests"] = qs.duplicate()
	check(DorfVorrat.required(k1) == 1 and not GameRules.check_winner(k1)["over"], "Koop: 1 Dorf -> dieses muss versorgt sein")
	k1.dorf_vorrat = {"3,3,V": biber_need.duplicate()}
	check(GameRules.check_winner(k1)["over"], "Koop: einziges Dorf versorgt -> gewonnen")
	k1.dorf_vorrat = {}
	k1.round_number = GameModes.first_winter_end(2) + 1
	var kl := GameRules.check_winner(k1)
	check(kl["over"] and kl["lost"], "Koop: Winterende ohne Vorrat -> alle verlieren")
	# Alte Koop-Staende ohne "vorrat": nur Auftraege zaehlen
	var ko := GameState.new_game(["A", "B"], [Vector2i(0, 0), Vector2i(5, 5)], 0, "t", GameModes.settings_for(GameModes.KOOP_WINTER, {}, 2))
	ko.settings["win"].erase("vorrat")
	ko.villages = PROJ_OBJECTS.duplicate()
	ko.players[0]["quests"] = qs.duplicate()
	check(GameRules.check_winner(ko)["over"], "Koop: alter Stand ohne Vorrats-Ziel unveraendert")
	var na := GameState.new_game(["A", "B"], [Vector2i(0, 0), Vector2i(5, 5)], 0, "t", GameModes.settings_for(GameModes.AUFBAU))
	na.villages = PROJ_OBJECTS.duplicate()
	na.players[0]["pos"] = GameRules.work_cells(na, m, "3,3,V")[0]
	na.players[0]["inv"]["aeste"] = 5
	check(GameRules.validate(na, m, DorfVorrat.make_store(na, "3,3,V", "aeste", 1)) == "Dorf-Vorräte gibt es nur im Koop-Modus", "Koop: Vorrat nur im Koop")

	# --- KI
	var ka := kampf_state(1, Combat.WOLF, 6)
	var ai := SimpleAI.next_moves(ka, m, small_objects())
	check(ai.size() == 1 and ai[0]["type"] == Combat.TYPE_ATTACK, "KI: greift angrenzenden Gegner an (LP hoch)")
	check(SimpleAI.next_moves(ka.duplicate_state(), m, small_objects()) == ai, "KI: deterministisch")
	var kb := kampf_state(1, Combat.WOLF, 6)
	kb.players[0]["lp"] = 2 * int(Combat.info(Combat.WOLF)["angriff"])
	var ai_b := SimpleAI.next_moves(kb, m, small_objects())
	check(ai_b.is_empty() or ai_b[0]["type"] != Combat.TYPE_ATTACK, "KI: greift mit niedrigen LP nicht an")
	var kc := kampf_state(1, Combat.WOLF, 6)
	kc.explored["p1"].erase("1,0")
	var ai_c := SimpleAI.next_moves(kc, m, small_objects())
	check(ai_c.is_empty() or ai_c[0]["type"] != Combat.TYPE_ATTACK, "KI: greift Unerkundetes nicht an")
	var kd := kampf_state(1, Combat.WOLF, 6, GameModes.AUFBAU)
	var ai_d := SimpleAI.next_moves(kd, m, small_objects())
	check(ai_d.is_empty() or ai_d[0]["type"] != Combat.TYPE_ATTACK, "KI: ohne Kampf-Modus kein Angriff")
	# Verfolger meiden bei niedrigen LP
	var ke := kampf_state(1, Combat.WOLF, 6)
	ke.gegner["g1"]["cell"] = Vector2i(2, 0)
	ke.players[0]["lp"] = 3
	var danger := SimpleAI.danger_cells(ke)
	check(danger.has(Vector2i(1, 0)) and danger.has(Vector2i(2, 0)), "KI: Felder neben Verfolger sind gefaehrlich")
	var safe := true
	for step in 6:
		var mvs := SimpleAI.next_moves(ke, m, small_objects())
		if mvs.is_empty():
			break
		for mv in mvs:
			check(GameRules.validate(ke, m, mv, small_objects()) == "", "KI (LP niedrig): Zug gueltig")
			if mv["type"] == GameRules.TYPE_MOVE and danger.has(GameRules.path_cells(mv)[-1]):
				safe = false
			GameRules.apply(ke, mv)
	check(safe, "KI: geht mit niedrigen LP nicht neben Verfolger")
	# Bauen im Lager in fester Reihenfolge
	var kf := GameState.new_game(["A", "B"], [Vector2i(0, 0), Vector2i(5, 5)], 0, "t", GameModes.settings_for(GameModes.AUFBAU))
	kf.players[0]["inv"]["holz"] = 9
	kf.players[0]["inv"]["stein"] = 9
	kf.players[0]["actions_left"] = 5
	var built := []
	for step in 4:
		var mvs := SimpleAI.next_moves(kf, m, WorldObjects.from_dict({}))
		if mvs.is_empty() or mvs[0]["type"] != GameRules.TYPE_BUILD and mvs[0]["type"] != GameRules.TYPE_CRAFT:
			break
		check(GameRules.validate(kf, m, mvs[0]) == "", "KI: Bauzug gueltig")
		built.append(str(mvs[0].get("building", mvs[0].get("tool", ""))))
		GameRules.apply(kf, mvs[0])
	check(built.slice(0, 2) == [Buildings.LAGERHAUS, Buildings.WERKSTATT], "KI: baut Lagerhaus, dann Werkstatt (%s)" % [built])
	# Dorfprojekt: am Dorf mit Material beitragen
	var kg := proj_state(1, m)
	var ai_g := SimpleAI.next_moves(kg, m, vobj)
	check(ai_g.size() == 1 and ai_g[0]["type"] == GameRules.TYPE_PROJECT and GameRules.validate(kg, m, ai_g[0], vobj) == "",
		"KI: traegt am Dorf zum Projekt bei")
	# Koop: KI lagert ein
	var kh := GameState.new_game(["A", "B"], [Vector2i(0, 0), Vector2i(5, 5)], 0, "t", GameModes.settings_for(GameModes.KOOP_WINTER, {}, 2))
	kh.villages = PROJ_OBJECTS.duplicate()
	kh.players[0]["pos"] = GameRules.work_cells(kh, m, "3,3,V")[0]
	kh.players[0]["inv"]["aeste"] = 3
	kh.players[0]["actions_left"] = 0
	var ai_h := SimpleAI.next_moves(kh, m, vobj)
	check(ai_h.size() == 1 and ai_h[0]["type"] == GameRules.TYPE_VORRAT and int(ai_h[0]["amount"]) == 3, "KI: lagert im Koop ein")

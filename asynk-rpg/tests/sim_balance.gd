extends SceneTree
## Balancing-Simulation: KI-Spieler (SimpleAI) spielen je Modus mehrere Partien
## auf generierten Karten bis zum Spielende oder MAX_ROUNDS. Ausfuehren mit:
##   godot --headless --path asynk-rpg -s res://tests/sim_balance.gd
## Ausgabe: je Partie eine Zeile, je Modus eine Zusammenfassung. Kein Test (immer Code 0).

const MODES := [GameModes.AUFBAU, GameModes.ABENTEUER, GameModes.KOOP_WINTER]
const SEEDS := [11, 22, 33, 44, 55, 66]
const MAX_ROUNDS := 120
const SEASON_LENGTH := 10
const MAP_SIZE := "small"
## Sicherung gegen Endlosschleifen: so viele KI-Aufrufe je Spieler und Zug.
const MAX_CALLS := 60


func _init() -> void:
	var t0 := Time.get_ticks_msec()
	for mode in MODES:
		var ended := 0
		var rounds_sum := 0
		var won := 0
		var lost := 0
		var builds := 0
		var defeats := 0
		var invalid := 0
		for k in SEEDS.size():
			var n_players := 2 + k % 3  # 2, 3, 4 Spieler
			var r := play(mode, SEEDS[k], n_players)
			print("%-12s seed %3d  %d Sp.  %s" % [mode, SEEDS[k], n_players, r["line"]])
			if r["over"]:
				ended += 1
				rounds_sum += int(r["rounds"])
			won += 1 if r["team_won"] else 0
			lost += 1 if r["lost"] else 0
			builds += int(r["builds"])
			defeats += int(r["defeats"])
			invalid += int(r["invalid"])
		print("== %s: Ende %d/%d, Runden im Schnitt %s, Koop gewonnen %d / verloren %d, Gebaeude %d, LP-Niederlagen %d, ungueltige KI-Zuege %d" % [
			mode, ended, SEEDS.size(), ("%.1f" % (float(rounds_sum) / ended)) if ended > 0 else "-", won, lost, builds, defeats, invalid])
	print("Dauer: %.1f s" % ((Time.get_ticks_msec() - t0) / 1000.0))
	quit(0)


## Eine Partie: Startaufbau wie GameSession.new_game, dann KI-Zuege.
func play(mode: String, seed_value: int, n_players: int) -> Dictionary:
	var settings := GameModes.settings_for(mode, {}, SEASON_LENGTH)
	settings["map"] = {"preset": MapGen.PRESET_CONTINENTS, "size": MAP_SIZE, "seed": seed_value}
	var gen := MapGen.generate(settings["map"])
	var map := HexMap.from_types(gen["types"], gen["flow"])
	var objects := WorldObjects.from_dict(gen["objects"])
	var names := []
	for i in n_players:
		names.append("KI%d" % (i + 1))
	var state := GameState.new_game(names, start_cells(map, gen["start"], n_players), GameRules.STEPS_PER_TURN,
		"sim", settings, [], map)
	for id in objects.ids():
		if Villages.is_village(objects.kind(id)):
			state.villages[id] = objects.kind(id)
	var blocked: Array = []
	for id in objects.ids():
		if WorldObjects.id_slot(id) in [WorldObjects.SLOT_VILLAGE, WorldObjects.SLOT_SITE]:
			blocked.append(WorldObjects.id_cell(id))
	Combat.setup(state, map, blocked)
	var enemies0 := state.gegner.size()
	var invalid := 0
	var res := GameRules.check_winner(state)
	while not res["over"] and state.round_number <= MAX_ROUNDS:
		var active := state.active_players()
		if active.is_empty():
			break
		var ai: int = active[0]
		state.actor = ai
		var calls := 0
		while calls < MAX_CALLS and state.is_active(ai):
			calls += 1
			var moves := SimpleAI.next_moves(state, map, objects)
			if moves.is_empty():
				break
			var ok := true
			for m in moves:
				var err := GameRules.validate(state, map, m, objects)
				if err != "":
					invalid += 1
					if invalid <= 5:
						printerr("Ungueltiger KI-Zug (%s): %s" % [err, m])
					ok = false
					break
				GameRules.apply(state, m)
			if not ok or GameRules.check_winner(state)["over"]:
				break
		if GameRules.check_winner(state)["over"]:
			break
		if state.is_active(ai):
			GameRules.apply(state, GameRules.make_end_turn_for(state, ai))
		state.actor = -1
		res = GameRules.check_winner(state)
	res = GameRules.check_winner(state)
	# Auswertung
	var defeats := 0
	for m in state.history:
		if m.get("kampf", {}).get("spieler_besiegt", false):
			defeats += 1
	var builds := 0
	var per := []
	for p in state.players:
		builds += p.get("bau", []).size()
		per.append("%s R%d S%d B%d Q%d" % [p["name"], GameModes.ruf(p), GameModes.siege(p), p.get("bau", []).size(),
			p.get("quests", []).size()])
	var extra := ""
	if mode == GameModes.ABENTEUER:
		extra = " Gegner %d->%d" % [enemies0, state.gegner.size()]
	if mode == GameModes.KOOP_WINTER:
		extra = " Doerfer %d, versorgt %d/%d" % [state.villages.size(), DorfVorrat.covered_count(state), DorfVorrat.required(state)]
	var line := "%s Runde %3d%s | %s | %s" % ["ENDE" if res["over"] else "offen", state.round_number, extra,
		", ".join(per), res.get("reason", "")]
	return {"over": res["over"], "rounds": state.round_number, "team_won": res["over"] and res.get("team", false) and mode == GameModes.KOOP_WINTER,
		"lost": res.get("lost", false), "builds": builds, "defeats": defeats, "invalid": invalid, "line": line}


## Startfelder wie GameSession.pick_start_cells: Startfeld, dann nicht benachbarte Landfelder.
func start_cells(map: HexMap, start: Vector2i, n: int) -> Array:
	var cells: Array = [start]
	for c in map.reachable(start):
		if cells.size() >= n:
			break
		var free := map.is_land(c)
		for other in cells:
			if other == c or map.are_neighbors(other, c):
				free = false
				break
		if free:
			cells.append(c)
	return cells

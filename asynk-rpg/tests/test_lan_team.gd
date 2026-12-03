extends Node
## LAN-Test fuer Teams: Host und Client waehlen in der Lobby dasselbe Team und
## ziehen dann gleichzeitig. Start mit tests/run_lan_team_test.sh.

var _failures := 0
var _role := ""


func check(cond: bool, what: String) -> void:
	if not cond:
		_failures += 1
		printerr("[%s] FEHLER: %s" % [_role, what])
	else:
		print("[%s] ok: %s" % [_role, what])


func _ready() -> void:
	get_tree().current_scene = null
	SaveStore.dir = "user://test_saves_lan_team"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--role="):
			_role = arg.substr(7)
	if _role == "host":
		await _host()
	elif _role == "client":
		await _client()
	print("[%s] Team-LAN-Test: %s" % [_role, "OK" if _failures == 0 else "%d Fehler" % _failures])
	Net.leave()
	get_tree().quit(1 if _failures > 0 else 0)


func wait_until(cond: Callable, timeout: float) -> bool:
	var end := Time.get_ticks_msec() + int(timeout * 1000.0)
	while Time.get_ticks_msec() < end:
		if cond.call():
			return true
		await get_tree().process_frame
	return cond.call()


func state() -> GameState:
	return Net.session.state if Net.session else null


func step_target(s: GameState, i: int) -> Vector2i:
	for c in Net.session.map.neighbors(s.players[i]["pos"]):
		if not s.occupied_cells(i).has(c) and GameRules.step_cost(s, Net.session.map, c) == 1:
			return c
	return s.players[i]["pos"]


func summary(s: GameState) -> String:
	var parts := ["r%d t%d" % [s.round_number, s.turn_player]]
	for p in s.players:
		parts.append("%s@%s s%d d%s %s" % [p["name"], p["pos"], p["steps_left"], p["done"], p["team"]])
	return " | ".join(parts)


func _host() -> void:
	Net.device_id = "team-host"
	check(Net.host_game("Hosti") == "", "Host eroeffnet")
	check(await wait_until(func(): return Net.players().size() == 2, 30.0), "Client in der Lobby")
	Net.set_team(0, "A")
	check(await wait_until(func(): return Net.player_entry(1).get("team", "") == "A" and Net.can_start(), 15.0),
		"Client ist in Team A und bereit")
	Net.set_map({"preset": "continents", "size": "small", "seed": 77})
	Net.start_game()
	check(await wait_until(func(): return state() != null, 10.0), "Host im Spiel")
	var s := state()
	check(s.team_of(0) == "A" and s.team_of(1) == "A", "Team A im Spielstand")
	check(s.is_active(0) and s.is_active(1), "Beide duerfen gleichzeitig ziehen")
	check(s.current_player == 0, "Host handelt fuer Spieler 1")
	await get_tree().create_timer(1.0).timeout
	var before: Vector2i = s.players[0]["pos"]
	check(Net.session.request_move_to(step_target(s, 0)), "Host zieht")
	check(await wait_until(func(): return s.players[1]["done"], 20.0), "Client hat gezogen und ist fertig")
	check(s.players[0]["pos"] != before, "Hostzug ausgefuehrt")
	check(s.turn_player == 0 and s.round_number == 1, "Team-Zug laeuft noch (Host nicht fertig)")
	check(Net.session.request_end_turn(), "Host beendet")
	check(s.round_number == 2 and s.is_active(0) and s.is_active(1), "Runde 2, Team wieder gemeinsam dran")
	await get_tree().create_timer(2.0).timeout
	print("SUMMARY:", summary(s))
	await get_tree().create_timer(2.0).timeout


func _client() -> void:
	Net.device_id = "team-client"
	Net.discovery.start_search()
	check(await wait_until(func(): return not Net.discovery.host_list().is_empty(), 20.0), "Host gefunden")
	if Net.discovery.host_list().is_empty():
		return
	var ip: String = Net.discovery.host_list()[0]["ip"]
	Net.discovery.stop_search()
	check(Net.join(ip, "Cli") == "", "Beitreten")
	check(await wait_until(func(): return Net.players().size() == 2 and Net.controls(1), 10.0), "In der Lobby")
	Net.set_team(1, "A")
	await get_tree().create_timer(0.5).timeout
	Net.set_ready(1, true)
	check(await wait_until(func(): return state() != null, 30.0), "Spiel gestartet")
	if state() == null:
		return
	var s := state()
	check(s.is_active(1) and s.current_player == 1, "Client handelt gleichzeitig fuer Spieler 2")
	var before: Vector2i = s.players[1]["pos"]
	check(Net.session.request_move_to(step_target(s, 1)), "Client zieht, obwohl der Host auch dran ist")
	check(await wait_until(func(): return s.players[1]["pos"] != before, 5.0), "Host hat den Clientzug ausgefuehrt")
	check(Net.session.request_end_turn(), "Client ist fertig")
	check(await wait_until(func(): return s.players[1]["done"], 5.0), "Fertig-Haken angekommen")
	check(not Net.session.request_move_to(step_target(s, 1)), "Fertig: keine Zuege mehr")
	check(await wait_until(func(): return s.round_number == 2, 20.0), "Runde 2")
	check(s.is_active(1) and s.current_player == 1, "Wieder gemeinsam dran")
	await get_tree().create_timer(2.0).timeout
	print("SUMMARY:", summary(s))

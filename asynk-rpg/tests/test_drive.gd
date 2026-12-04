extends Node
## Drive-Integrationstest mit zwei Godot-Prozessen (Host + Gast), die ueber
## einen gemeinsamen Ordner spielen (DriveLocalBackend statt Google Drive).
## Beide zusammen starten (tests/run_drive_test.sh macht das):
##   ASYNK_DRIVE_DIR=<ordner> godot --headless --path asynk-rpg res://tests/test_drive.tscn -- --role=host
##   ASYNK_DRIVE_DIR=<ordner> godot --headless --path asynk-rpg res://tests/test_drive.tscn -- --role=guest
## Codes tauschen die Prozesse ueber invite.txt / answer.txt im Ordner aus.
##
## Ablauf: Host eroeffnet, Gast tritt bei (Antwortcode), Host nimmt ihn auf und
## fuegt eine KI hinzu, startet. Runde 1: Host zieht + beendet, Gast holt den
## Zug, zieht + beendet, die KI zieht auf dem Geraet des Gasts. Runde 2 ebenso,
## dazwischen beendet der Gast die App und setzt den Spielstand fort.
## Am Ende vergleicht das Skript beide Spielstaende.

## Abfrage-Takt; echtes Google drosselt bei zu schnellem Abfragen.
var _poll := 0.5
var _failures := 0
var _role := ""
var _dir := ""


func check(cond: bool, what: String) -> void:
	if not cond:
		_failures += 1
		printerr("[%s] FEHLER: %s" % [_role, what])
	else:
		print("[%s] ok: %s" % [_role, what])


func _ready() -> void:
	get_tree().current_scene = null
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--role="):
			_role = arg.substr(7)
	_dir = OS.get_environment("ASYNK_DRIVE_DIR")
	SaveStore.dir = "user://test_saves_drive_" + _role
	SaveStore.clear_all()
	Net.save_setting("drive_join", {})
	Drive.poll_seconds = 0.5
	if OS.get_environment("ASYNK_DRIVE_REAL") != "":
		_use_real_google()
	elif OS.get_environment("ASYNK_GOOGLE_API") != "":
		await _login_google()
	else:
		Drive.use_backend(DriveLocalBackend.new(_dir))
	if _dir == "":
		check(false, "ASYNK_DRIVE_DIR fehlt")
	elif OS.get_environment("ASYNK_DRIVE_TEAM") != "" and _role == "host":
		await _host_team()
	elif OS.get_environment("ASYNK_DRIVE_TEAM") != "" and _role == "guest":
		await _guest_team()
	elif _role == "host":
		await _host()
	elif _role == "guest":
		await _guest()
	else:
		check(false, "--role=host oder --role=guest fehlt")
	print("[%s] Drive-Test: %s" % [_role, "OK" if _failures == 0 else "%d Fehler" % _failures])
	Net.leave()
	get_tree().quit(1 if _failures > 0 else 0)


## Google-Weg gegen den nachgebauten Server (tests/fake_google.py): Geraete-
## Anmeldung wie in der App, danach laeuft alles ueber DriveRestBackend.
func _login_google() -> void:
	Drive.auth.config = {"api_key": "test-api-key", "client_id": "test-client.apps.googleusercontent.com",
		"client_secret": "test-secret", "web_client_id": ""}
	var tokens := "user://test_drive_auth_%s.cfg" % _role
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tokens))
	Drive.auth.use_tokens(tokens)
	check(Drive.auth.is_configured() and not Drive.auth.is_logged_in(), "Google: eingerichtet, nicht angemeldet")
	var b := Drive.backend(Drive.BACKEND_GOOGLE)
	check(b is DriveRestBackend and not b.can_write(), "Google-Speicher braucht Anmeldung")
	var got_code := [""]
	Drive.auth.login_code.connect(func(code, _url): got_code[0] = code)
	var done := []
	Drive.auth.login_finished.connect(func(ok, msg): done.append([ok, msg]))
	Drive.auth.start_login()
	check(await wait_until(func(): return not done.is_empty(), 20.0), "Anmeldung abgeschlossen")
	check(got_code[0] != "", "Geraete-Code angezeigt")
	check(not done.is_empty() and done[0][0], "Mit Google angemeldet")
	check(Drive.auth.is_logged_in() and b.can_write(), "Schreiben erlaubt")
	Drive.use_backend(b)


## ASYNK_DRIVE_REAL=1: echtes Google mit drive_config.json und der Anmeldung
## aus tests/drive_smoke.gd (user://drive_auth.cfg); beide Prozesse nutzen sie.
func _use_real_google() -> void:
	_poll = 3.0
	Drive.poll_seconds = _poll
	var tokens := "user://test_drive_auth_%s.cfg" % _role
	DirAccess.copy_absolute(ProjectSettings.globalize_path("user://drive_auth.cfg"), ProjectSettings.globalize_path(tokens))
	Drive.auth.use_tokens(tokens)
	var b := Drive.backend(Drive.BACKEND_GOOGLE)
	check(Drive.auth.is_configured() and Drive.auth.is_logged_in() and b.can_write(),
		"Echtes Google: eingerichtet und angemeldet (vorher tests/drive_smoke.gd laufen lassen)")
	Drive.use_backend(b)


func wait_until(cond: Callable, timeout: float) -> bool:
	var end := Time.get_ticks_msec() + int(timeout * 1000.0)
	while Time.get_ticks_msec() < end:
		if cond.call():
			return true
		await get_tree().process_frame
	return cond.call()


func state() -> GameState:
	return Net.session.state if Net.session and is_instance_valid(Net.session) else null


func _write(file: String, text: String) -> void:
	var f := FileAccess.open(_dir.path_join(file), FileAccess.WRITE)
	f.store_string(text)


func _read(file: String) -> String:
	var p := _dir.path_join(file)
	return FileAccess.get_file_as_string(p).strip_edges() if FileAccess.file_exists(p) else ""


func summary(s: GameState) -> String:
	var parts := ["r%d t%d h%d" % [s.round_number, s.turn_player, s.history.size()]]
	for p in s.players:
		parts.append("%s@%s s%d" % [p["name"], p["pos"], p["steps_left"]])
	return " | ".join(parts) + " | " + DriveGame.state_hash(s)


## Einen Schritt gehen (falls moeglich) und den Zug beenden.
func play_turn(who: String) -> void:
	var s := state()
	var me := s.current()
	for c in Net.session.map.neighbors(me["pos"]):
		if not s.occupied_cells(s.current_player).has(c) and GameRules.step_cost(s, Net.session.map, c) == 1:
			Net.session.request_move_to(c)
			break
	check(Net.session.request_end_turn(), "%s beendet den Zug (Runde %d)" % [who, s.round_number])


# ---------------------------------------------------------------- Host

func _host() -> void:
	Net.device_id = "dev-host"
	check(await Drive.host_new("Hanna") == "", "Host eroeffnet ein Drive-Spiel")
	var code := Drive.invite_code()
	check(code != "", "Einladungscode da")
	_write("invite.txt", code)
	check(not Net.can_start(), "Allein kann man nicht starten")
	check(await wait_until(func(): return _read("answer.txt") != "", 30.0), "Antwortcode vom Gast")
	check(await Drive.add_answer("Unsinn") != "", "Falscher Antwortcode abgelehnt")
	check(await Drive.add_answer(code) != "", "Einladungscode ist kein Antwortcode")
	check(await Drive.add_answer(_read("answer.txt")) == "", "Gast aufgenommen")
	check(await Drive.add_answer(_read("answer.txt")) != "", "Gast nicht doppelt")
	Net.add_ai_player()
	Net.set_map({"preset": "continents", "size": "small", "seed": 77})
	check(Net.players().size() == 3 and Net.controls(0) and not Net.controls(1), "Lobby: Hanna (hier), Gast (fern), KI")
	check(Net.can_start(), "Start moeglich")
	Drive.set_deadline(12)
	check(Drive.deadline_hours() == 12, "Frist 12 Stunden")
	check(Drive.invite_code().contains("."), "Einladungscode enthaelt den Schluessel")
	Net.start_game()
	check(await wait_until(func(): return state() != null, 10.0), "Host im Spiel")
	if state() == null:
		return
	await get_tree().create_timer(0.5).timeout
	play_turn("Hanna")
	check(await wait_until(func(): return state().round_number == 2 and state().current_player == 0, 60.0),
		"Gast und KI haben gezogen -> Runde 2, Hanna dran")
	var ai_moves := 0
	for m in state().history:
		if int(m["player"]) == 2:
			ai_moves += 1
	check(ai_moves >= 1, "KI-Zuege angekommen (%d)" % ai_moves)
	play_turn("Hanna")
	check(await wait_until(func(): return state().round_number == 3 and state().current_player == 0, 90.0),
		"Runde 2 fertig (Gast nach Neustart) -> Runde 3")
	check(not Drive.status.contains("weicht ab"), "Keine Abweichung gemeldet (%s)" % Drive.status)
	# Runde 3: Hanna zieht; der Gast zieht "heimlich" (Host fragt nicht ab), der
	# Host laesst trotzdem die KI uebernehmen -> Host-Zuege gelten, Gast rollt zurueck.
	await get_tree().create_timer(0.5).timeout
	play_turn("Hanna")
	await get_tree().create_timer(1.0).timeout  # hochladen
	Drive.poll_seconds = 1000.0
	Drive._poll_left = 1000.0
	_write("host_r3.txt", "1")
	check(await wait_until(func(): return _read("guest_moved.txt") != "", 60.0), "Gast hat in Runde 3 gezogen")
	check(state().current_player == 1 and Drive.can_take_over(), "Host kann vertreten (Gast dran)")
	check(not Drive.deadline_passed(), "Frist noch nicht um")
	check(Drive.deadline_passed(Time.get_unix_time_from_system() + 13 * 3600), "Nach 13 Stunden ist die Frist um")
	Drive.take_over()
	check(await wait_until(func(): return state().round_number == 4 and state().current_player == 0, 30.0),
		"KI hat fuer den Gast und fuer sich gezogen -> Runde 4")
	check(not Net.is_ai(1) and int(Drive.meta().get("takeover", -1)) == -1, "Vertretung beendet, Gast wieder Mensch")
	Drive.poll_seconds = _poll
	Drive._poll_left = 0.0
	await _uploaded()
	check(state().round_number == 4 and state().current_player == 0, "Veraltete Gast-Zuege nicht uebernommen")
	check(await wait_until(func(): return _read("guest_done.txt") != "", 30.0), "Gast hat zurueckgerollt")
	await get_tree().create_timer(1.0).timeout
	_write("state_%s.json" % _role, JSON.stringify(state().to_dict(), "	", true))
	print("SUMMARY:", summary(state()))


# ---------------------------------------------------------------- Gast

func _guest() -> void:
	Net.device_id = "dev-guest"
	check(await wait_until(func(): return _read("invite.txt") != "", 30.0), "Einladungscode vom Host")
	var info = await Drive.read_invite(_read("invite.txt"))
	check(info is Dictionary and info.get("name", "") == "Hanna", "Einladung lesbar (Host Hanna)")
	var res := await Drive.join(_read("invite.txt"), "Gast")
	check(res.has("code"), "Zugdatei angelegt")
	if not res.has("code"):
		return
	_write("answer.txt", res["code"])
	var started := false
	var end := Time.get_ticks_msec() + 60000
	while Time.get_ticks_msec() < end:
		var r := await Drive.join_poll()
		if r["state"] == "started":
			started = true
			break
		if r["state"] == "error":
			check(false, "Beitritt: " + r["text"])
			return
		await get_tree().create_timer(0.3).timeout
	check(started, "Spiel gestartet")
	check(await wait_until(func(): return state() != null, 10.0), "Gast im Spiel")
	if state() == null:
		return
	check(Net.controls(1) and not Net.controls(0) and Net.is_ai(2), "Gast steuert nur Spieler 2")
	check(not Net.session.request_end_turn(), "Gast darf nicht fuer Hanna beenden")
	var fog := FogView.new()
	check(state().current_player == 0 and fog.viewer(state()) == 1, "Nebel: Gast sieht nur seine eigene Sicht, nicht die von Hanna")
	fog.free()
	check(await wait_until(func(): return state().current_player == 1, 30.0), "Hannas Zug angekommen")
	await get_tree().create_timer(0.3).timeout
	play_turn("Gast")
	check(await wait_until(func(): return state().round_number == 2 and state().current_player == 0, 30.0),
		"KI hat auf dem Geraet des Gasts gezogen")
	# App beenden und spaeter weiterspielen (Spielstand fortsetzen)
	await get_tree().create_timer(1.5).timeout  # Hochladen abwarten
	var save_id: String = Net.lobby["id"]
	Glob.go_to_menu()
	await get_tree().create_timer(0.5).timeout
	check(not Drive.is_active(), "Drive aus im Menue")
	check(Net.load_local(save_id) == "", "Drive-Spielstand fortsetzen")
	check(await wait_until(func(): return state() != null, 10.0), "wieder im Spiel")
	check(Drive.is_active() and Net.controls(1) and not Net.controls(0), "Fortgesetzt als Drive-Spiel")
	check(await wait_until(func(): return state().round_number == 2 and state().current_player == 1, 30.0),
		"Hannas zweiter Zug angekommen")
	await get_tree().create_timer(0.3).timeout
	play_turn("Gast")
	check(await wait_until(func(): return state().round_number == 3 and state().current_player == 0, 30.0),
		"Runde 3")
	await _uploaded()
	check(not Drive.status.contains("weicht ab"), "Keine Abweichung gemeldet (%s)" % Drive.status)
	# Runde 3: ziehen, aber nicht beenden; der Host vertritt uns inzwischen.
	check(await wait_until(func(): return _read("host_r3.txt") != "" and state().current_player == 1, 60.0), "Runde 3: Gast dran")
	await get_tree().create_timer(0.3).timeout
	var s := state()
	var moved := false
	for c in Net.session.map.neighbors(s.current()["pos"]):
		if not s.occupied_cells(1).has(c) and GameRules.step_cost(s, Net.session.map, c) == 1:
			moved = Net.session.request_move_to(c)
			break
	check(moved, "Gast zieht einen Schritt")
	await get_tree().create_timer(3.0).timeout  # hochladen
	_write("guest_moved.txt", "1")
	check(await wait_until(func(): return state().round_number == 4 and state().current_player == 0, 60.0),
		"Zurueckgerollt: KI-Zug des Hosts gilt -> Runde 4")
	var stale := 0
	for e in Drive.meta()["mine"]:
		if int(e[1]["round"]) == 3:
			stale += 1
	check(stale == 0, "Eigene Zuege aus Runde 3 verworfen")
	await _uploaded()
	_write("guest_done.txt", "1")
	_write("state_%s.json" % _role, JSON.stringify(state().to_dict(), "	", true))
	print("SUMMARY:", summary(state()))


# ------------------------------------------------------------ Team (nacheinander)
## ASYNK_DRIVE_TEAM=1: Hanna (Host) und Gast in Team A, dazu eine KI. Im Team-Zug
## zieht zuerst Hanna, dann der Gast; erst danach die KI (auf dem Geraet des Gasts).

func _team_turn_done(who: String) -> void:
	var s := state()
	for c in Net.session.map.neighbors(s.current()["pos"]):
		if not s.occupied_cells(s.current_player).has(c) and GameRules.step_cost(s, Net.session.map, c) == 1:
			Net.session.request_move_to(c)
			break
	check(Net.session.request_end_turn(), "%s beendet seinen Teil (Runde %d)" % [who, s.round_number])


func _host_team() -> void:
	Net.device_id = "dev-host"
	check(await Drive.host_new("Hanna") == "", "Host eroeffnet")
	_write("invite.txt", Drive.invite_code())
	check(await wait_until(func(): return _read("answer.txt") != "", 30.0), "Antwortcode")
	check(await Drive.add_answer(_read("answer.txt")) == "", "Gast aufgenommen")
	Net.add_ai_player()
	Net.set_map({"preset": "continents", "size": "small", "seed": 78})
	Net.set_team(0, "A")
	Net.set_team(1, "A")
	check(Net.can_start(), "Team-Spiel kann starten")
	Net.start_game()
	check(await wait_until(func(): return state() != null, 10.0), "Host im Spiel")
	if state() == null:
		return
	check(Array(state().group(0)) == [0, 1], "Hanna und Gast im Team")
	await get_tree().create_timer(0.5).timeout
	for r in [1, 2]:
		check(await wait_until(func(): return state().round_number == r and DriveGame.drive_actor(state()) == 0, 60.0),
			"Runde %d: Hanna zuerst" % r)
		_team_turn_done("Hanna")
		check(not Net.session.request_end_turn(), "Hanna ist fertig, darf nicht nochmal")
	check(await wait_until(func(): return state().round_number == 3 and DriveGame.drive_actor(state()) == 0, 60.0),
		"Gast und KI fertig -> Runde 3")
	await get_tree().create_timer(1.0).timeout
	print("SUMMARY:", summary(state()))


func _guest_team() -> void:
	Net.device_id = "dev-guest"
	check(await wait_until(func(): return _read("invite.txt") != "", 30.0), "Einladungscode")
	var res := await Drive.join(_read("invite.txt"), "Gast")
	if not res.has("code"):
		check(false, "Beitritt")
		return
	_write("answer.txt", res["code"])
	var end := Time.get_ticks_msec() + 60000
	while Time.get_ticks_msec() < end and state() == null:
		var r := await Drive.join_poll()
		if r["state"] == "started":
			break
		await get_tree().create_timer(0.3).timeout
	check(await wait_until(func(): return state() != null, 10.0), "Gast im Spiel")
	if state() == null:
		return
	check(state().active_players().has(1), "Team-Zug: Gast gehoert zum aktiven Team")
	check(not Net.session.request_end_turn(), "Gast muss warten, bis Hanna fertig ist")
	for r in [1, 2]:
		check(await wait_until(func(): return state().round_number == r and DriveGame.drive_actor(state()) == 1, 60.0),
			"Runde %d: Hanna fertig, Gast dran" % r)
		await get_tree().create_timer(0.3).timeout
		_team_turn_done("Gast")
	check(await wait_until(func(): return state().round_number == 3 and DriveGame.drive_actor(state()) == 0, 60.0),
		"KI hat gezogen -> Runde 3")
	await _uploaded()
	print("SUMMARY:", summary(state()))


## Warten, bis der letzte eigene Zug hochgeladen ist (echtes Google braucht dafuer Sekunden).
func _uploaded() -> void:
	await get_tree().create_timer(2.0).timeout
	await wait_until(func(): return not Drive._uploading and not Drive.meta().get("dirty", false), 30.0)

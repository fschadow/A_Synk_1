extends Node
## Autoload "Drive": asynchrones Spiel ueber Google Drive (oder einen lokalen
## Testordner). Datenformat und Regeln siehe DriveGame.
##
## Ablauf:
## - Host: host_new() legt die Spieldatei an; ihr Code geht an die Mitspieler.
##   Antwortcodes der Mitspieler traegt er mit add_answer() ein, dann startet er.
## - Mitspieler: join() liest die Spieldatei, legt die eigene Zugdatei an und
##   zeigt den Antwortcode. join_poll() wartet, bis der Host gestartet hat.
## - Im Spiel ist jedes Geraet lokal Autoritaet (Net LOCAL). Eigene Zuege
##   landen in der eigenen Datei (hochladen kurz nach dem Zug und beim
##   Zugwechsel), fremde holt sync_now() (alle POLL_SECONDS und per Knopf) und
##   spielt sie mit GameSession.try_submit nach.
## Zustand des Spiels steht in Net.lobby["drive"] und wird mit dem Spielstand
## gespeichert: {"role", "backend", "game", "game_file", "my_file",
##  "files": {Geraet: Datei-ID}, "applied", "last_device", "mine": [[seq, Zug]],
##  "dirty", "started"}

signal status_changed(text: String)

const POLL_SECONDS := 20.0
const UPLOAD_DELAY := 2.0
const BACKEND_GOOGLE := "google"
const BACKEND_LOCAL := "local"
## Laufender Beitritt (Neustart der App ueberlebt): Einstellung "drive_join".
const JOIN_SETTING := "drive_join"

var auth: DriveAuth
var client: DriveClient
var status := ""
## Abstand der Abfragen (Tests verkuerzen ihn).
var poll_seconds := POLL_SECONDS
## Zuletzt gelesene Dateien anderer Geraete: Datei-ID -> {"version", "data"}.
var _cache := {}
var _session: GameSession
var _remote := false
var _remote_device := ""
var _busy := false
var _poll_left := 0.0
var _upload_left := -1.0
var _uploading := false
var _backend_override: DriveBackend


func _ready() -> void:
	auth = DriveAuth.new()
	add_child(auth)
	client = DriveClient.new()
	add_child(client)
	Net.lobby_changed.connect(_on_lobby_changed)


# ------------------------------------------------------------------ Abfragen

func is_active() -> bool:
	return Net.is_active() and Net.lobby.has("drive")


func meta() -> Dictionary:
	return Net.lobby.get("drive", {})


func is_host() -> bool:
	return is_active() and meta().get("role", "") == "host"


## Welcher Speicher: Google, wenn eingerichtet, sonst der lokale Testordner
## (oder was der Spieler im Drive-Menue gewaehlt hat).
func backend_kind() -> String:
	var k := str(Net.load_setting("drive_backend", ""))
	if k == BACKEND_GOOGLE or k == BACKEND_LOCAL:
		return k
	return BACKEND_GOOGLE if auth.is_configured() else BACKEND_LOCAL


func set_backend_kind(kind: String) -> void:
	Net.save_setting("drive_backend", kind)


func backend(kind := "") -> DriveBackend:
	if _backend_override:
		return _backend_override
	if kind == "":
		kind = str(meta().get("backend", backend_kind())) if is_active() else backend_kind()
	if kind == BACKEND_LOCAL:
		return DriveLocalBackend.new()
	return DriveRestBackend.new(client, auth)


## Fuer Tests: festen Speicher benutzen.
func use_backend(b: DriveBackend) -> void:
	_backend_override = b


func may_run_ai() -> bool:
	var m := meta()
	if m.get("role", "") == "host" and int(m.get("takeover", -1)) >= 0:
		return true
	return DriveGame.runs_ai(str(m.get("last_device", "")), Net.device_id, int(m.get("applied", 0)),
		m.get("role", "") == "host")


## Darf player jetzt ziehen? (Team-Zug nacheinander, siehe DriveGame.drive_actor)
func may_act(state: GameState, player: int) -> bool:
	return not is_active() or DriveGame.drive_actor(state) == player


func can_start() -> bool:
	return is_host() and not Net.lobby["running"] and DriveGame.start_problem(Net.lobby) == "" \
		and str(meta().get("game_file", "")) != ""


func start_problem() -> String:
	return DriveGame.start_problem(Net.lobby)


func invite_code() -> String:
	var id := str(meta().get("game_file", ""))
	return DriveGame.invite(id, str(meta().get("key", ""))) if id != "" else ""


func _key() -> String:
	return str(meta().get("key", ""))


func answer_code() -> String:
	var j = Net.load_setting(JOIN_SETTING, {})
	return str(j.get("my_file", "")) if j is Dictionary else ""


## Wartender Beitritt ({"game_file", "my_file", "game", "name", "backend"} oder {}).
func pending_join() -> Dictionary:
	var j = Net.load_setting(JOIN_SETTING, {})
	return j if j is Dictionary else {}


func _set_status(text: String) -> void:
	status = text
	status_changed.emit(text)


# --------------------------------------------------------------------- Host

## Neues Drive-Spiel eroeffnen (Lobby wie lokal, dazu die Spieldatei).
## Liefert "" oder einen Fehler.
func host_new(player_name: String) -> String:
	var kind := backend_kind()
	var b := backend(kind)
	if not b.can_write():
		return "Erst bei Google anmelden." if kind == BACKEND_GOOGLE else "Speicher nicht beschreibbar."
	Net.start_local(player_name)
	Net.lobby["turn_time"] = 0
	Net.lobby["drive"] = {"role": "host", "backend": kind, "game": Net.lobby["id"], "game_file": "",
		"my_file": "", "files": {}, "applied": 0, "last_device": "", "mine": [], "dirty": false, "started": false,
		"key": DriveGame.new_key()}
	_set_status("Spieldatei wird angelegt …")
	var id: String = await b.create("asynk_%s.json" % Net.lobby["id"], DriveGame.seal(_host_file(), _key()))
	if id == "":
		Net.leave()
		return "Spieldatei konnte nicht angelegt werden: " + b.last_error
	var m := meta()
	m["game_file"] = id
	m["my_file"] = id
	m["files"] = {Net.device_id: id}
	await _upload()
	_set_status("Einladungscode bereit.")
	Net.lobby_changed.emit()
	return ""


## Antwortcode eines Mitspielers eintragen. Liefert "" oder einen Fehler.
func add_answer(code: String) -> String:
	code = code.strip_edges()
	if not is_host() or Net.lobby["running"]:
		return "Nur der Host kann vor dem Start Mitspieler aufnehmen."
	if code == "":
		return "Bitte den Antwortcode eingeben."
	var data = DriveGame.unseal(await backend().read(code), _key())
	var err := DriveGame.check_file(data, DriveGame.KIND_MOVES, str(meta()["game"]))
	if err != "":
		return err if data != null else "Antwortcode nicht gefunden: " + backend().last_error
	var device := str(data.get("device", ""))
	var files: Dictionary = meta()["files"]
	if files.has(device):
		return "%s ist schon dabei." % str(data.get("name", "Spieler"))
	files[device] = code
	Net.add_remote_player(str(data.get("name", "Spieler")), device, data.get("char", {}))
	await _upload()
	return ""


func _host_file() -> Dictionary:
	var m := meta()
	var start = m.get("start_state")
	return DriveGame.game_file(str(m["game"]), Net.device_id, _my_name(), Net.lobby, m.get("files", {}),
		start, m.get("mine", []), m.get("check", []))


func _my_name() -> String:
	for p in Net.players():
		if str(p.get("device", "")) == Net.device_id and not p["ai"]:
			return str(p["name"])
	return str(Net.load_setting("name", "Spieler"))


func _on_lobby_changed() -> void:
	# Host: Lobby-Aenderungen (Einstellungen, KI) fuer die Mitspieler hochladen.
	if is_host() and not Net.lobby["running"] and str(meta().get("game_file", "")) != "":
		meta()["dirty"] = true
		if _upload_left < 0.0:
			_upload_left = UPLOAD_DELAY


# --------------------------------------------------------------- Mitspieler

## Spieldatei zu einem Einladungscode lesen: Dictionary oder Fehlertext (String).
func read_invite(code: String) -> Variant:
	var b := backend(backend_kind())
	var parts := DriveGame.split_invite(code)
	var raw = await b.read(parts[0])
	if raw == null:
		return "Einladungscode nicht gefunden: " + b.last_error
	var data = DriveGame.unseal(raw, parts[1])
	if data == null:
		return "Einladungscode unvollständig (Schlüssel fehlt oder falsch)."
	var err := DriveGame.check_file(data, DriveGame.KIND_GAME)
	return err if err != "" else data


## Beitreten: eigene Zugdatei anlegen. Liefert {"code": Antwortcode} oder {"error"}.
func join(code: String, player_name: String) -> Dictionary:
	code = code.strip_edges()
	var kind := backend_kind()
	var b := backend(kind)
	if not b.can_write():
		return {"error": "Erst bei Google anmelden."}
	var game = await read_invite(code)
	if game is String:
		return {"error": game}
	var gid := str(game["game"])
	var parts := DriveGame.split_invite(code)
	var data := DriveGame.seal(DriveGame.moves_file(gid, Net.device_id, player_name, Net.saved_char(), [], []), parts[1])
	var id: String = await b.create("asynk_%s_%s.json" % [gid, Net.device_id.left(8)], data)
	if id == "":
		return {"error": "Zugdatei konnte nicht angelegt werden: " + b.last_error}
	Net.save_setting(JOIN_SETTING, {"game_file": parts[0], "key": parts[1], "my_file": id, "game": gid, "name": player_name,
		"backend": kind, "host": str(game.get("name", ""))})
	return {"code": id}


func cancel_join() -> void:
	Net.save_setting(JOIN_SETTING, {})


## Wartender Beitritt: Spieldatei pruefen. Liefert {"state": "waiting"|"accepted"|
## "started"|"error", "text", "players": [Namen]}. Bei "started" geht es ins Spiel.
func join_poll() -> Dictionary:
	var j := pending_join()
	if j.is_empty():
		return {"state": "error", "text": "Kein Beitritt offen."}
	var b := backend(str(j.get("backend", backend_kind())))
	var game = DriveGame.unseal(await b.read(str(j["game_file"])), str(j.get("key", "")))
	var err := DriveGame.check_file(game, DriveGame.KIND_GAME, str(j["game"]))
	if err != "":
		return {"state": "error", "text": err if game != null else "Spieldatei nicht erreichbar: " + b.last_error}
	var names := []
	var accepted := false
	for p in game["lobby"].get("players", []):
		names.append(str(p.get("name", "?")))
		if str(p.get("device", "")) == Net.device_id:
			accepted = true
	if not accepted:
		return {"state": "waiting", "text": "Warte, bis %s deinen Antwortcode einträgt." % str(game.get("name", "der Host")),
			"players": names}
	if game.get("start") == null:
		return {"state": "accepted", "text": "Du bist dabei. Warte auf den Start.", "players": names}
	var start := GameState.from_dict(game["start"])
	if start == null:
		return {"state": "error", "text": "Startstand kaputt."}
	var l := DriveGame.local_lobby(game, Net.device_id)
	l["drive"] = {"role": "guest", "backend": str(j.get("backend", backend_kind())), "game": str(j["game"]),
		"game_file": str(j["game_file"]), "my_file": str(j["my_file"]), "files": game.get("files", {}).duplicate(),
		"applied": 0, "last_device": "", "mine": [], "dirty": false, "started": true, "key": str(j.get("key", ""))}
	cancel_join()
	_cache.clear()
	Net.start_drive(l, start)
	return {"state": "started", "text": "Spiel startet …", "players": names}


# ------------------------------------------------------------------ Im Spiel

func attach(s: GameSession) -> void:
	detach()
	_session = s
	_cache.clear()
	s.move_accepted.connect(_on_move_accepted)
	s.move_applied.connect(_on_move_applied)
	s.turn_started.connect(_on_turn_started)
	var m := meta()
	if m.get("role", "") == "host" and not m.get("started", false):
		# Startstand einmal festhalten, alle Mitspieler beginnen damit.
		m["start_state"] = s.state.to_dict()
		m["started"] = true
		m["applied"] = 0
		m["dirty"] = true
	_poll_left = 0.0
	if m.get("dirty", false):
		_upload_left = 0.0
	_set_status("Drive verbunden.")


func detach() -> void:
	if _session and is_instance_valid(_session):
		for pair in [[_session.move_accepted, _on_move_accepted], [_session.move_applied, _on_move_applied],
				[_session.turn_started, _on_turn_started]]:
			if pair[0].is_connected(pair[1]):
				pair[0].disconnect(pair[1])
	_session = null
	_upload_left = -1.0
	_cache.clear()


func _on_move_accepted(move: Dictionary) -> void:
	if _remote or not is_active():
		return
	var m := meta()
	m["mine"].append(DriveGame.entry(int(m["applied"]), move))
	m["dirty"] = true
	if _upload_left < 0.0:
		_upload_left = UPLOAD_DELAY


func _on_move_applied(_move: Dictionary, state: GameState) -> void:
	if not is_active():
		return
	var m := meta()
	m["applied"] = int(m["applied"]) + 1
	m["last_device"] = _remote_device if _remote else Net.device_id
	# Team-Zug: naechstes Mitglied auf einem anderen Geraet -> gleich hochladen.
	if not _remote and m.get("dirty", false) and not Net.controls(DriveGame.drive_actor(state)):
		_upload_left = 0.0
	if is_host():
		var t := int(m.get("takeover", -1))
		if t >= 0 and not state.active_players().has(t):
			_end_takeover()


func _on_turn_started(player: int, state: GameState) -> void:
	if is_host():
		var m := meta()
		# Wann der Host diesen Zug zuerst gesehen hat (fuer die Frist).
		var seen: Dictionary = m.get("turn_seen", {})
		if int(seen.get("seq", -1)) != int(m["applied"]):
			m["turn_seen"] = {"seq": int(m["applied"]), "at": Time.get_unix_time_from_system()}
		var t := int(m.get("takeover", -1))
		if t >= 0 and not state.active_players().has(t):
			_end_takeover()
	# Zug geht an ein anderes Geraet: sofort hochladen, damit es weitergehen kann.
	if is_active() and meta().get("dirty", false) and not Net.controls(player) \
			and not (Net.is_ai(player) and may_run_ai()):
		_upload_left = 0.0
	var who := DriveGame.drive_actor(state) if is_active() else player
	if is_active() and not Net.controls(who) and not Net.is_ai(who):
		_set_status("Warte auf %s …" % state.players[who]["name"])


func _process(delta: float) -> void:
	if not is_active() or _session == null:
		if _upload_left >= 0.0 and is_host() and not Net.lobby["running"]:
			_upload_left -= delta
			if _upload_left <= 0.0:
				_upload_left = -1.0
				_upload()
		return
	if _upload_left >= 0.0:
		_upload_left -= delta
		if _upload_left <= 0.0:
			_upload_left = -1.0
			_upload()
	_poll_left -= delta
	if _poll_left <= 0.0:
		_poll_left = poll_seconds
		_poll()


func _poll() -> void:
	await sync_now()
	if deadline_passed():
		take_over()


## Eigene Datei hochladen (wenn sich etwas geaendert hat).
func _upload() -> bool:
	if not is_active():
		return false
	if _uploading:
		# Laeuft schon: gleich danach noch einmal (neuer Zug kam dazu).
		_upload_left = 0.5
		return false
	var m := meta()
	if str(m.get("my_file", "")) == "":
		return false
	_uploading = true
	if _session and _session.state and m.get("started", false):
		m["check"] = [int(m["applied"]), DriveGame.state_hash(_session.state)]
	var data: Dictionary
	if m["role"] == "host":
		data = _host_file()
	else:
		data = DriveGame.moves_file(str(m["game"]), Net.device_id, _my_name(), Net.saved_char(),
			m["mine"], m.get("check", []))
	m["dirty"] = false
	var b := backend()
	var ok: bool = await b.write(str(m["my_file"]), DriveGame.seal(data, _key()))
	_uploading = false
	if not is_active():
		return false
	if not ok:
		m["dirty"] = true
		_upload_left = 5.0
		_set_status("Hochladen fehlgeschlagen, neuer Versuch gleich: " + b.last_error)
		return false
	if _session:
		_session.save_now()
		_set_status("Zug hochgeladen.")
	return true


# ------------------------------------------------- Frist und KI-Vertretung

## Frist pro Zug in Stunden (0 = keine). Danach laesst der Host die KI den
## Zug des abwesenden Spielers spielen.
const DEADLINES := [0, 12, 24, 48, 72]


func deadline_hours() -> int:
	return int(Net.lobby.get("drive_deadline", 0))


func set_deadline(hours: int) -> void:
	if is_host() and not Net.lobby["running"]:
		Net.lobby["drive_deadline"] = hours
		Net.lobby_changed.emit()


## Wartet das Spiel auf einen anderen Menschen, den der Host vertreten lassen kann?
func can_take_over() -> bool:
	if not is_host() or _session == null or _session.state == null or int(meta().get("takeover", -1)) >= 0:
		return false
	var p := DriveGame.drive_actor(_session.state)
	return not Net.controls(p) and not Net.is_ai(p)


## Ist die Frist fuer den aktuellen Zug abgelaufen? now = Unix-Zeit (Tests).
func deadline_passed(now := -1.0) -> bool:
	if deadline_hours() <= 0 or not can_take_over():
		return false
	var seen: Dictionary = meta().get("turn_seen", {})
	if int(seen.get("seq", -1)) != int(meta()["applied"]):
		return false
	if now < 0.0:
		now = Time.get_unix_time_from_system()
	return now - float(seen.get("at", now)) >= deadline_hours() * 3600.0


## Host: die KI spielt den Zug des Spielers, der dran ist (nur diesen Zug).
## Zieht der Spieler spaeter doch noch, gelten die Zuege des Hosts; sein Geraet
## rollt zurueck (siehe _rollback).
func take_over() -> void:
	if not can_take_over():
		return
	var p := DriveGame.drive_actor(_session.state)
	meta()["takeover"] = p
	Net.players()[p]["ai"] = true
	_set_status("KI übernimmt den Zug von %s." % _session.state.players[p]["name"])
	Net.lobby_changed.emit()


func _end_takeover() -> void:
	var t := int(meta().get("takeover", -1))
	meta()["takeover"] = -1
	if t >= 0 and t < Net.players().size():
		Net.players()[t]["ai"] = false
		Net.lobby_changed.emit()


## Fremde Dateien abfragen und neue Zuege nachspielen. Liefert die Zahl der
## nachgespielten Zuege (-1 = Fehler, siehe status).
func sync_now() -> int:
	if not is_active() or _session == null or _busy:
		return 0
	_busy = true
	var n: int = await _sync()
	_busy = false
	if n >= 0 and meta().get("dirty", false):
		await _upload()
	return n


func _sync() -> int:
	var m := meta()
	var b := backend()
	var files: Dictionary = m.get("files", {})
	var contents := {}
	for device in files:
		if device == Net.device_id:
			continue
		var id := str(files[device])
		var v: String = await b.version(id)
		if not is_active():
			return 0
		if v == "":
			_set_status("Datei von %s nicht erreichbar: %s" % [_name_of(device), b.last_error])
			return -1
		var cached: Dictionary = _cache.get(id, {})
		if cached.get("version", "") != v:
			var data = DriveGame.unseal(await b.read(id), _key())
			if not is_active():
				return 0
			if data == null:
				_set_status("Datei von %s nicht lesbar: %s" % [_name_of(device), b.last_error])
				return -1
			cached = {"version": v, "data": data}
			_cache[id] = cached
		contents[device] = cached["data"]
	var host_dev := _host_device()
	if m["role"] != "host" and contents.has(host_dev):
		var back := _rollback_seq(contents[host_dev])
		if back >= 0:
			return _rollback(back, contents, host_dev)
	# Eigene Zuege mitgeben: beim Host verdraengen sie veraltete Zuege eines
	# vertretenen Spielers.
	var all := contents.duplicate()
	all[Net.device_id] = {"moves": m["mine"]}
	var merged := DriveGame.merge(all, int(m["applied"]), host_dev)
	if merged["error"] != "":
		_set_status("Drive-Fehler: " + merged["error"])
		return -1
	var checks := DriveGame.checks(contents)
	_compare(checks)
	var n := 0
	for e in merged["moves"]:
		_remote = true
		_remote_device = str(e[2])
		var err := _session.try_submit(e[1])
		_remote = false
		_remote_device = ""
		if err != "":
			_set_status("Zug %d von %s passt nicht: %s" % [int(e[0]), _name_of(str(e[2])), err])
			return -1
		n += 1
		_compare(checks)
	if n > 0:
		_session.update_actor()
		_set_status("%d neue Züge geladen." % n)
	else:
		var st := _session.state
		var cur := DriveGame.drive_actor(st)
		if not Net.controls(cur):
			var who := str(st.players[cur].get("name", "?"))
			var when := Time.get_time_string_from_system().left(5)
			_set_status("Warte auf %s … (zuletzt geprüft %s)" % [who, when])
	return n


func _host_device() -> String:
	var files: Dictionary = meta().get("files", {})
	for d in files:
		if str(files[d]) == str(meta().get("game_file", "")):
			return str(d)
	return ""


## Erste eigene Zugnummer, die der Host anders hat (er hat uns vertreten), sonst -1.
func _rollback_seq(host_data: Dictionary) -> int:
	var host := {}
	for e in host_data.get("moves", []):
		if e is Array and e.size() >= 2 and e[1] is Dictionary:
			host[int(e[0])] = GameRules.normalize_move(e[1])
	var first := -1
	for e in meta()["mine"]:
		var seq := int(e[0])
		if host.has(seq) and host[seq] != GameRules.normalize_move(e[1]) and (first < 0 or seq < first):
			first = seq
	return first


## Eigene Zuege ab seq verwerfen und den Stand aus Startstand + allen gueltigen
## Zuegen neu aufbauen (der Host hat diesen Zug inzwischen von der KI spielen lassen).
func _rollback(seq: int, contents: Dictionary, host_dev: String) -> int:
	var m := meta()
	var start = contents[host_dev].get("start")
	if not start is Dictionary:
		_set_status("Drive-Fehler: Startstand fehlt.")
		return -1
	var kept := []
	for e in m["mine"]:
		if int(e[0]) < seq:
			kept.append(e)
	m["mine"] = kept
	var all := contents.duplicate()
	all[Net.device_id] = {"moves": kept}
	var merged := DriveGame.merge(all, 0, host_dev)
	m["applied"] = 0
	m["last_device"] = ""
	_remote = true
	_session.load_state(GameState.from_dict(start))
	var n := 0
	for e in merged["moves"]:
		_remote_device = str(e[2])
		var err := _session.try_submit(e[1])
		if err != "":
			_remote = false
			_set_status("Drive-Fehler beim Neuaufbau (Zug %d): %s" % [int(e[0]), err])
			return -1
		n += 1
	_remote = false
	_remote_device = ""
	m["dirty"] = true
	_session.update_actor()
	_session.save_now()
	_set_status("Frist abgelaufen: dein Zug wurde von der KI gespielt.")
	return n


## Pruefsummen anderer Geraete mit dem eigenen Stand vergleichen.
func _compare(checks: Dictionary) -> void:
	var applied := int(meta()["applied"])
	if checks.has(applied):
		var mine := DriveGame.state_hash(_session.state)
		if mine != checks[applied][0]:
			_set_status("Achtung: Spielstand weicht von %s ab (Zug %d)." % [_name_of(checks[applied][1]), applied])
			push_warning("Drive: Pruefsumme weicht ab bei Zug %d" % applied)


func _name_of(device: String) -> String:
	for p in Net.players():
		if str(p.get("device", "")) == device and not p["ai"]:
			return str(p["name"])
	return "Mitspieler"

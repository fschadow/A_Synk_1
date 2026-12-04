extends Node
## Lobby und Mehrspieler (Autoload "Net").
##
## Jedes Spiel mit Lobby laeuft ueber diesen Knoten:
## - LOCAL: Einzelspieler/Hotseat auf diesem Geraet (kein Netzwerk).
## - HOST:  dieses Geraet eroeffnet ein LAN-Spiel.
## - CLIENT: dieses Geraet ist einem LAN-Spiel beigetreten.
## LOCAL und HOST sind "Autoritaet": nur dort wird der Spielstand wirklich
## geaendert. Clients schicken Zug-WUENSCHE, der Host prueft (gehoert die Figur
## diesem Geraet? ist der Zug erlaubt?), fuehrt aus und schickt die Zuege an
## alle. Beim (Wieder-)Beitreten gibt es den ganzen Spielstand.
##
## Die Lobby gehoert NICHT zum GameState:
##   {"id", "lan": bool, "running": bool, "resume": bool,
##    "turn_time": Sekunden (0 = aus), "season_length": Runden,
##    "mode": Spielmodus (GameModes), "mode_options": {combat, seasons, round_limit},
##    "map": {"preset", "size", "seed"},
##    "players": [{"name", "device", "orig", "peer", "ai", "connected", "new"?}]}
## device = Geraet, das den Spieler gerade steuert; orig = Geraet, dem der
## Spieler urspruenglich gehoert (hat Vorrang, wenn es wiederkommt).
## Ein Geraet kann mehrere Spieler steuern (Hotseat), KI-Spieler haben peer 0.
##
## Verbindung: verschluesselter WebSocket (wss://<host>:PORT, selbst signiertes
## Zertifikat), damit Apps UND Browser mitspielen
## koennen. Ein Host auf dem PC liefert ausserdem die Browser-Version aus
## (WebServer, https://<host>:WEB_PORT). Browser verlangen fuer Godot-Seiten
## HTTPS; das Zertifikat muss man im Browser einmal bestaetigen. Die Browser-Version tritt dem Spiel
## des Rechners bei, von dem sie geladen wurde, und kann selbst nicht hosten.

signal lobby_changed
## Text fuer das Menue ("Verbinde ...", Fehler).
signal status_changed(text: String)
## Client: der Host hat uns in die Lobby aufgenommen.
signal joined
## Client im laufenden Spiel: Platz waehlen (frei oder neu einsteigen).
signal choose_slot
signal clock_changed

enum Mode {OFF, LOCAL, HOST, CLIENT}

const PORT := 47000
const DISCOVERY_PORT := 47001
const WEB_PORT := 8080
## Spielport; fuer Tests per Umgebungsvariable ASYNK_PORT aenderbar (dann
## Suche auf ASYNK_PORT + 1), damit sie neben einem laufenden Spiel gehen.
static var game_port: int = int(OS.get_environment("ASYNK_PORT")) if OS.get_environment("ASYNK_PORT").is_valid_int() else PORT
const MAX_PLAYERS := 20
const PROTOCOL := 13
## Auswahl fuer die Zugzeit in Sekunden (0 = ohne Zeitlimit).
const TURN_TIMES := [0, 30, 60, 120, 300]
## Auswahl: nach so vielen Runden beginnt die naechste Jahreszeit.
const SEASON_LENGTHS := [5, 10, 15, 20, 30]
const DEFAULT_SEASON_LENGTH := 10
const SETTINGS := "user://settings.cfg"
const DEVICE_FILE := "user://device_id.txt"
const CONNECT_TIMEOUT := 8.0
## Verbindung im Spiel verloren (z. B. App minimiert): so lange neu versuchen.
const RECONNECT_INTERVAL := 4.0
const RECONNECT_GIVE_UP := 180.0
## So lange wird erst der alte Host versucht, bevor ein anderes Geraet uebernimmt.
const HOST_GRACE := 7.0
const TLS_KEY := "user://lan_tls.key"
const TLS_CERT := "user://lan_tls.crt"
## Puffer der WebSocket-Verbindung je Richtung. Ein ganzer Spielstand (mit
## langer Zugliste) geht als eine Nachricht raus und muss hineinpassen.
const WS_BUFFER := 4 * 1024 * 1024

var mode := Mode.OFF
var lobby := {}
## Bleibt fuer dieses Geraet immer gleich, damit man nach einem Abbruch
## seine Figur zurueckbekommt.
var device_id := ""
## Letzte Fehlermeldung, die das Menue anzeigen soll.
var last_error := ""
var discovery: LanDiscovery
var director: TurnDirector
var session: GameSession
var web_server := WebServer.new()
## Erzeugt beim ersten Start im Hintergrund das TLS-Zertifikat (RSA dauert).
var _tls_thread: Thread

## Spielstand fuer den Wechsel in die Spielszene (vom Host bekommen bzw. geladen).
var _start_state: GameState
## Zuege, die ankommen, waehrend die Spielszene noch laedt.
var _buffer: Array = []
var _pending_name := ""
var _pending_ip := ""
## peer -> {"device", "name"}
var _peer_devices := {}
var _clock_end_ms := 0
var _clock_left := 0.0
var _clock_running := false
var _reconnecting := false
var _reconnect_until_ms := 0
var _reconnect_start_ms := 0
var _reconnect_try := 0
## Geraet, das den Host uebernimmt, wenn der Host wegfaellt ("" = keins).
var _successor := ""
var _old_host_device := ""
var _orphan_check := 0.0


func _ready() -> void:
	device_id = _load_device_id()
	lobby = _empty_lobby()
	discovery = LanDiscovery.new()
	discovery.port = DISCOVERY_PORT if game_port == PORT else game_port + 1
	add_child(discovery)
	director = TurnDirector.new()
	add_child(director)
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	if not is_web() and not (FileAccess.file_exists(TLS_KEY) and FileAccess.file_exists(TLS_CERT)):
		_tls_thread = Thread.new()
		_tls_thread.start(_tls_load_or_create)


## Android: nach dem Zurueckholen pruefen, ob die Verbindung noch steht, und
## den Stand neu holen (waehrend der Pause liefen keine Nachrichten ein).
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED:
		_check_connection(true)
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_check_connection(false)


func _exit_tree() -> void:
	web_server.stop()
	_wait_tls_thread()


# ---------------------------------------------------------------- Abfragen

## Spielversion aus den Projekteinstellungen.
static func game_version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "?"))


## Fuer Menue und Lobby: Version und Netz-Protokoll (beides muss im LAN passen).
static func version_text() -> String:
	return "Version %s · Netz %d" % [game_version(), PROTOCOL]


## Laeuft das Spiel im Browser?
static func is_web() -> bool:
	return OS.has_feature("web")


## Browser-Version: Rechner, von dem die Seite geladen wurde ("" sonst).
static func web_origin_host() -> String:
	if not is_web():
		return ""
	var host = JavaScriptBridge.eval("window.location.hostname", true)
	return str(host) if host != null else ""


## Adressen, unter denen Browser das Spiel oeffnen koennen ([] = kein Webserver).
func web_urls() -> Array:
	if not web_server.is_running():
		return []
	return LanDiscovery.local_ipv4().map(func(ip): return "https://%s:%d" % [ip, web_server.port])


## TLS fuer Host (WebSocket + Webserver): selbst signiertes Zertifikat, wird
## einmal erzeugt und gespeichert, damit Browser es nur einmal bestaetigen muessen.
## Laeuft die Erzeugung noch im Hintergrund, wird auf sie gewartet.
func tls_server_options() -> TLSOptions:
	_wait_tls_thread()
	return _tls_load_or_create()


func _wait_tls_thread() -> void:
	if _tls_thread:
		_tls_thread.wait_to_finish()
		_tls_thread = null


static func _tls_load_or_create() -> TLSOptions:
	var key := CryptoKey.new()
	var cert := X509Certificate.new()
	if key.load(TLS_KEY) != OK or cert.load(TLS_CERT) != OK:
		var crypto := Crypto.new()
		key = crypto.generate_rsa(2048)
		cert = crypto.generate_self_signed_certificate(key, "CN=AsynkRPG LAN,O=AsynkRPG,C=DE",
				"20250101000000", "20350101000000")
		key.save(TLS_KEY)
		cert.save(TLS_CERT)
	return TLSOptions.server(key, cert)


## Ordner mit der Browser-Version: neben der .exe ("web"); beim Entwickeln
## (Editor-Build) zusaetzlich builds/web im Repo.
static func web_folder() -> String:
	var dirs := [OS.get_executable_path().get_base_dir().path_join("web")]
	if OS.has_feature("editor"):
		dirs.append(ProjectSettings.globalize_path("res://").path_join("../builds/web").simplify_path())
	for dir in dirs:
		if FileAccess.file_exists(dir.path_join("index.html")):
			return dir
	return ""


## Browser: Hinweis, das Zertifikat des Spiel-Ports einmal zu bestaetigen
## (Firefox merkt sich das je Port).
static func cert_hint(ip: String) -> String:
	if not is_web() or ip == "":
		return ""
	return "\nFalls es nicht klappt: https://%s:%d im Browser öffnen, Warnung bestätigen und erneut beitreten." % [
		LanDiscovery.url_host(ip), game_port]


static func _new_ws_peer() -> WebSocketMultiplayerPeer:
	var peer := WebSocketMultiplayerPeer.new()
	peer.inbound_buffer_size = WS_BUFFER
	peer.outbound_buffer_size = WS_BUFFER
	return peer


## Irgendein Spiel mit Lobby (lokal oder LAN).
func is_active() -> bool:
	return mode != Mode.OFF


func is_networked() -> bool:
	return mode == Mode.HOST or mode == Mode.CLIENT


## Mitspieler an anderen Geraeten (LAN oder Drive): jedes Geraet zeigt nur
## die Sicht seiner eigenen Spieler, nie die des Spielers am Zug.
func has_remote_players() -> bool:
	return is_networked() or Drive.is_active()


func is_local() -> bool:
	return mode == Mode.LOCAL


func is_host() -> bool:
	return mode == Mode.HOST


func is_client() -> bool:
	return mode == Mode.CLIENT


## Aendert dieses Geraet den Spielstand selbst (lokal oder als Host)?
func is_authority() -> bool:
	return mode == Mode.LOCAL or mode == Mode.HOST


func my_peer() -> int:
	return multiplayer.get_unique_id() if is_networked() else 1


func players() -> Array:
	return lobby.get("players", [])


func player_entry(index: int) -> Dictionary:
	var list := players()
	return list[index] if index >= 0 and index < list.size() else {}


## Darf DIESES Geraet den Spieler gerade steuern?
func controls(index: int) -> bool:
	if not is_active():
		return true
	var p := player_entry(index)
	return not p.is_empty() and int(p["peer"]) == my_peer() and not p["ai"] and p["connected"]


## Eigener Spieler fuer Anzeigen und Knoepfe: der Spieler am Zug, wenn dieses
## Geraet ihn steuert, sonst der erste eigene Spieler (LAN: nie ein fremder).
func viewer(state: GameState) -> int:
	if controls(state.current_player):
		return state.current_player
	for i in state.players.size():
		if controls(i):
			return i
	return state.current_player


## Client: Verbindung zum Host ist weg und wird gerade neu aufgebaut.
func is_reconnecting() -> bool:
	return _reconnecting


func is_ai(index: int) -> bool:
	var p := player_entry(index)
	return is_active() and not p.is_empty() and p["ai"]


## Spiel steht still: der Spieler, der dran ist, hat keine Verbindung und
## keine KI vertritt ihn. Der Host entscheidet dann (warten oder KI).
func is_paused(state: GameState) -> bool:
	if not is_networked() or state == null or not lobby.get("running", false):
		return false
	return waiting_player(state) >= 0


## Erster Spieler, der jetzt ziehen duerfte, aber keine Verbindung hat und
## nicht von der KI vertreten wird (-1 = keiner).
func waiting_player(state: GameState) -> int:
	if state == null:
		return -1
	for i in state.active_players():
		var p := player_entry(i)
		if not p.is_empty() and not p["connected"] and not p["ai"]:
			return i
	return -1


## Wer an diesem Geraet gerade handelt: der erste eigene Spieler, der ziehen
## darf (-1 = keiner, dann gilt der Zughalter).
func pick_actor(state: GameState) -> int:
	for i in state.active_players():
		if controls(i):
			return i
	return -1


## Wie viele Spieler steuert dieses Geraet (fuer den Hotseat-Uebergabe-Bildschirm)?
func local_player_count() -> int:
	var n := 0
	for i in players().size():
		if controls(i):
			n += 1
	return n


func turn_time() -> int:
	return int(lobby.get("turn_time", 0))


func game_mode() -> String:
	return str(lobby.get("mode", GameModes.FREI))


func mode_options() -> Dictionary:
	var o := GameModes.default_options(game_mode())
	o.merge(lobby.get("mode_options", {}), true)
	return o


func season_length() -> int:
	return int(lobby.get("season_length", DEFAULT_SEASON_LENGTH))


## Restzeit des aktuellen Zuges in Sekunden, -1 ohne Zeitlimit.
func time_left() -> float:
	if turn_time() <= 0:
		return -1.0
	if _clock_running:
		return maxf(0.0, (_clock_end_ms - Time.get_ticks_msec()) / 1000.0)
	return _clock_left


func clock_running() -> bool:
	return _clock_running


## Ein Platz ist frei, wenn ihn gerade niemand steuert (auch KI-Vertretung).
func is_free(index: int) -> bool:
	var p := player_entry(index)
	return not p.is_empty() and not p["connected"]


func free_slots() -> Array:
	var out := []
	for i in players().size():
		if is_free(i):
			out.append(i)
	return out


## Lobby eines geladenen Spielstands (Spieler stehen schon fest)?
func is_resume() -> bool:
	return lobby.get("resume", false)


# ------------------------------------------------- Lokal / Host / Beitreten

## Neues lokales Spiel (Einzelspieler/Hotseat): Lobby oeffnen.
func start_local(player_name: String) -> void:
	leave()
	mode = Mode.LOCAL
	lobby = _new_lobby(false)
	_add_player(player_name, device_id, 1, false, saved_char())
	lobby_changed.emit()


## Neues LAN-Spiel eroeffnen. Liefert "" oder eine Fehlermeldung.
func host_game(player_name: String) -> String:
	var err := _open_server()
	if err != "":
		return err
	lobby = _new_lobby(true)
	_add_player(player_name, device_id, 1, false, saved_char())
	_register_hostable(device_id, LanDiscovery.local_ipv4())
	lobby_changed.emit()
	return ""


## Spielstand lokal weiterspielen: alle Menschen sitzen an diesem Geraet.
func load_local(save_id: String) -> String:
	var data := SaveStore.read(save_id)
	if data.is_empty():
		return "Spielstand ist beschädigt."
	if _is_legacy_save(data):
		return LEGACY_SAVE
	leave()
	mode = Mode.LOCAL
	lobby = _normalize_lobby(data["lobby"])
	lobby["lan"] = false
	lobby["running"] = true
	lobby["resume"] = false
	var drive := lobby.has("drive")
	for p in players():
		if not p["ai"]:
			# Drive-Spiel: nur die eigenen Spieler steuert dieses Geraet.
			if drive:
				p["peer"] = 1 if p["device"] == device_id else 2
			else:
				p["peer"] = 1
				p["device"] = device_id
		p["connected"] = true
	_start_state = data["state"]
	_enter_game()
	return ""


## Drive-Spiel betreten (Mitspieler: Startstand aus der Spieldatei des Hosts).
## l = Lobby fuer dieses Geraet (DriveGame.local_lobby) inkl. "drive".
func start_drive(l: Dictionary, start: GameState) -> void:
	leave()
	mode = Mode.LOCAL
	lobby = _normalize_lobby(l)
	lobby["running"] = true
	lobby["resume"] = false
	_start_state = start
	_enter_game()


## Drive-Host: Mitspieler eines anderen Geraets in die Lobby aufnehmen.
func add_remote_player(player_name: String, device: String, character: Dictionary) -> void:
	if not is_local() or lobby["running"] or players().size() >= MAX_PLAYERS:
		return
	_add_player(player_name, device, 2, false, character)
	lobby_changed.emit()


## Drive-Mitspieler: Lobby aus der Spieldatei uebernehmen (vor dem Start).
func set_lobby_from_drive(l: Dictionary) -> void:
	var drive = lobby.get("drive")
	lobby = _normalize_lobby(l)
	if drive != null:
		lobby["drive"] = drive
	lobby_changed.emit()


## Spielstand als LAN-Spiel hosten: Lobby mit den gespeicherten Spielern.
## Spieler dieses Geraets sind belegt, die anderen frei. Wer beitritt, bekommt
## seine alten Spieler automatisch zurueck oder waehlt einen freien Platz bzw.
## steigt neu ein.
func host_saved(save_id: String) -> String:
	var data := SaveStore.read(save_id)
	if data.is_empty():
		return "Spielstand ist beschädigt."
	if _is_legacy_save(data):
		return LEGACY_SAVE
	var err := _open_server()
	if err != "":
		return err
	lobby = _normalize_lobby(data["lobby"])
	lobby["lan"] = true
	lobby["running"] = false
	lobby["resume"] = true
	lobby["hostable"] = {}
	_register_hostable(device_id, LanDiscovery.local_ipv4())
	for p in players():
		var mine: bool = p["orig"] == device_id or (p["orig"] == "" and not p["ai"])
		if p["ai"]:
			p["peer"] = 0
			p["connected"] = true
		else:
			p["peer"] = 1 if mine else 0
			p["connected"] = mine
			p["device"] = device_id if mine else ""
	_start_state = data["state"]
	lobby_changed.emit()
	return ""


## Einem Spiel beitreten. Liefert "" oder eine Fehlermeldung.
func join(ip: String, player_name: String) -> String:
	leave()
	ip = ip.strip_edges()
	if ip == "" or ip.contains(" ") or ip.contains("/"):
		return "„%s“ ist keine gültige Adresse." % ip
	var peer := _connect(ip)
	if peer == null:
		return "Verbindung zu %s nicht möglich." % ip
	mode = Mode.CLIENT
	_pending_name = player_name
	_pending_ip = ip
	status_changed.emit("Verbinde mit %s …" % ip)
	var t := get_tree().create_timer(CONNECT_TIMEOUT)
	t.timeout.connect(func():
		if is_client() and multiplayer.multiplayer_peer == peer \
				and peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
			_fail("Keine Antwort von %s.%s" % [ip, cert_hint(ip)]))
	return ""


func _connect(ip: String) -> WebSocketMultiplayerPeer:
	var peer := _new_ws_peer()
	# Browser pruefen das Zertifikat selbst (einmal bestaetigt), Apps nehmen
	# das selbst signierte Zertifikat des Hosts ungeprueft an.
	var tls: TLSOptions = null if is_web() else TLSOptions.client_unsafe()
	if peer.create_client("wss://%s:%d" % [LanDiscovery.url_host(ip), game_port], tls) != OK:
		return null
	multiplayer.multiplayer_peer = peer
	return peer


const LEGACY_SAVE := "Dieser Spielstand nutzt die alte Standardkarte und lässt sich nicht mehr laden."


static func _is_legacy_save(data: Dictionary) -> bool:
	var state: GameState = data["state"]
	return state == null or MapGen.is_legacy(state.settings.get("map", {}))


## Spiel verlassen bzw. beenden (Host: fuer alle).
func leave() -> void:
	_reconnecting = false
	Drive.detach()
	director.detach()
	discovery.stop_host()
	web_server.stop()
	# Erst den Modus zuruecksetzen: beim Schliessen kommen noch
	# "peer_disconnected"-Meldungen, auf die nicht mehr reagiert werden soll.
	mode = Mode.OFF
	var peer := multiplayer.multiplayer_peer
	if peer and not peer is OfflineMultiplayerPeer:
		peer.close()
	multiplayer.multiplayer_peer = null
	lobby = _empty_lobby()
	session = null
	_start_state = null
	_buffer.clear()
	_peer_devices.clear()
	_clock_running = false
	_clock_left = 0.0


# ------------------------------------------------------- Lobby bearbeiten

func add_local_player(player_name: String) -> void:
	player_name = player_name.strip_edges()
	if player_name == "" or players().size() >= MAX_PLAYERS:
		return
	if is_authority():
		if lobby["running"]:
			return
		_add_player(player_name, device_id, 1, is_resume())
		_broadcast_lobby()
	elif is_client():
		_req_add_player.rpc_id(1, player_name)


func add_ai_player() -> void:
	if not is_authority() or lobby["running"] or players().size() >= MAX_PLAYERS:
		return
	var n := 1
	for p in players():
		if p["ai"]:
			n += 1
	_add_player("KI %d" % n, "", 0, is_resume(), random_char())
	players()[-1]["ai"] = true
	_broadcast_lobby()


## Charakter, den dieses Geraet zuletzt erstellt hat (fuer den ersten Spieler).
func saved_char() -> Dictionary:
	return Attributes.normalize_char(load_setting("char", {}))


## Zufaelliger, gueltiger Charakter (KI-Mitspieler).
static func random_char() -> Dictionary:
	var order := GameData.species_order()
	var c := Attributes.default_char(order[randi() % order.size()])
	var ids := Attributes.ids()
	for id in ids:
		c["attrs"][id] = int(Attributes.data()["start"])
	var left := Attributes.points_left(c)
	while left > 0:
		var id: String = ids[randi() % ids.size()]
		if c["attrs"][id] < int(Attributes.data()["start_max"]):
			c["attrs"][id] += 1
			left -= 1
	return c


## Charakter eines Spielers setzen (Charaktergenerator in der Lobby).
## Liefert "" oder den Grund, warum er nicht gueltig ist.
func set_char(index: int, character: Dictionary) -> String:
	var c := Attributes.normalize_char(character)
	var err := Attributes.validate_creation(c)
	if err != "":
		return err
	if index == _first_own_player():
		save_setting("char", c)
	if is_authority():
		var p := player_entry(index)
		if p.is_empty() or lobby["running"]:
			return "Das Spiel läuft schon"
		p["char"] = c
		_broadcast_lobby()
	elif is_client():
		_req_set_char.rpc_id(1, index, c)
	return ""


func _first_own_player() -> int:
	for i in players().size():
		if int(players()[i]["peer"]) == my_peer() and not players()[i]["ai"]:
			return i
	return -1


func player_chars() -> Array:
	return players().map(func(p): return p.get("char", {}))


## Teams aus der Lobby ("" = kein Team; ein Team mit nur einem Spieler zaehlt nicht).
func player_teams() -> Array:
	var count := {}
	for p in players():
		var t := str(p.get("team", ""))
		if t != "":
			count[t] = int(count.get(t, 0)) + 1
	return players().map(func(p): return str(p.get("team", "")) if int(count.get(str(p.get("team", "")), 0)) > 1 else "")


const LOBBY_TEAMS := ["", "A", "B", "C", "D"]


## Team in der Lobby waehlen (eigene Spieler; der Host darf alle einteilen).
func set_team(index: int, team: String) -> void:
	var p := player_entry(index)
	if p.is_empty() or lobby["running"] or not LOBBY_TEAMS.has(team):
		return
	if is_authority():
		p["team"] = team
		_broadcast_lobby()
	elif is_client() and controls(index):
		_req_set_team.rpc_id(1, index, team)


func remove_player(index: int) -> void:
	if is_authority():
		_remove_player_checked(index, 1)
	elif is_client():
		_req_remove_player.rpc_id(1, index)


## Lobby eines geladenen Spiels: freien Platz uebernehmen (Host oder Client).
func take_slot(index: int) -> void:
	if is_authority():
		_assign(index, 1, device_id)
		_broadcast_lobby()
	elif is_client():
		_claim.rpc_id(1, index, _pending_name, {})


## Lobby eines geladenen Spiels (Host): Platz freigeben fuer andere Geraete.
func free_slot(index: int) -> void:
	var p := player_entry(index)
	if not is_host() or p.is_empty() or lobby["running"] or p.get("new", false):
		return
	p["peer"] = 0
	p["connected"] = false
	p["device"] = ""
	_broadcast_lobby()


## Client im laufenden Spiel: als neuer Spieler einsteigen.
func join_as_new() -> void:
	if is_client():
		_claim.rpc_id(1, -1, _pending_name, saved_char())


## Client im laufenden Spiel: freien Platz uebernehmen.
func claim(index: int) -> void:
	if is_client():
		_claim.rpc_id(1, index, _pending_name, {})


func set_turn_time(seconds: int) -> void:
	_set_lobby_value("turn_time", seconds)


func set_season_length(rounds: int) -> void:
	_set_lobby_value("season_length", rounds)


func set_map(settings: Dictionary) -> void:
	_set_lobby_value("map", settings)


## Spielmodus waehlen: Schalter gehen auf die Standardwerte des Modus.
func set_mode(id: String) -> void:
	if not GameModes.MODES.has(id) or not is_authority() or lobby["running"]:
		return
	lobby["mode_options"] = GameModes.default_options(id)
	save_setting("mode_options", lobby["mode_options"])
	_set_lobby_value("mode", id)


## Einen Schalter des Modus aendern (combat, seasons, round_limit).
func set_mode_option(key: String, value: Variant) -> void:
	var o := mode_options()
	o[key] = value
	_set_lobby_value("mode_options", o)


func _set_lobby_value(key: String, value: Variant) -> void:
	if not is_authority() or lobby["running"]:
		return
	lobby[key] = value
	save_setting(key, value)
	_broadcast_lobby()


func can_start() -> bool:
	if not is_authority() or lobby["running"]:
		return false
	if is_host() and not not_ready_names().is_empty():
		return false
	if lobby.has("drive"):
		return Drive.can_start()
	return players().size() >= (1 if is_local() else 2) or is_resume()


## Spiel starten (alle Geraete wechseln ins Spiel).
func start_game() -> void:
	if not can_start():
		return
	lobby["running"] = true
	lobby["resume"] = false
	_broadcast_lobby()
	_enter_game()


## Haken "Bereit" in der LAN-Lobby (nur eigene Spieler).
func set_ready(index: int, on: bool) -> void:
	var p := player_entry(index)
	if p.is_empty() or lobby["running"] or not controls(index):
		return
	if is_authority():
		p["ready"] = on
		_broadcast_lobby()
	elif is_client():
		_req_set_ready.rpc_id(1, index, on)


## Spieler an anderen Geraeten, die noch nicht "Bereit" gesetzt haben.
func not_ready_names() -> Array:
	var names := []
	for p in players():
		if p["connected"] and not p["ai"] and int(p["peer"]) != my_peer() and not p.get("ready", false):
			names.append(p["name"])
	return names


# ------------------------------------------------ Abstimmung warten / KI

## Ist der Spieler am Zug getrennt, stimmen die verbundenen Spieler ab:
## Mehrheit "KI" -> KI spielt fuer ihn, bis er zurueck ist; Gleichstand = warten.
## lobby["vote"] = {"player": int, "round": int, "votes": {device: "wait"|"ai"}}
func cast_vote(choice: String) -> void:
	if not ["wait", "ai"].has(choice) or session == null or session.state == null:
		return
	if is_authority():
		_set_vote(device_id, choice)
	elif is_client():
		_req_vote.rpc_id(1, choice)


## Stimmgewicht je Geraet = Zahl seiner verbundenen (menschlichen) Spieler.
func vote_weights() -> Dictionary:
	var w := {}
	for p in players():
		if p["connected"] and not p["ai"] and int(p["peer"]) != 0:
			var d := str(p["device"])
			w[d] = int(w.get(d, 0)) + 1
	return w


## Gueltige Stimmen fuer den aktuellen Zug ({} wenn keine Abstimmung laeuft).
func current_votes(state: GameState) -> Dictionary:
	var v: Dictionary = lobby.get("vote", {})
	if state == null or v.is_empty() or int(v.get("player", -1)) != waiting_player(state) or int(v.get("round", -1)) != state.round_number:
		return {}
	return v.get("votes", {})


func my_vote(state: GameState) -> String:
	return str(current_votes(state).get(device_id, ""))


## "ai", "wait" (Mehrheit oder Gleichstand nach allen Stimmen) oder "" (offen).
func vote_result(state: GameState) -> String:
	var votes := current_votes(state)
	var weights := vote_weights()
	var total := 0
	var ai := 0
	var wait := 0
	for d in weights:
		total += int(weights[d])
		match str(votes.get(d, "")):
			"ai":
				ai += int(weights[d])
			"wait":
				wait += int(weights[d])
	if total == 0:
		return ""
	if ai * 2 > total:
		return "ai"
	if wait * 2 >= total:
		return "wait"
	return ""


## Stimmen-Stand fuer die Anzeige: [abgegeben, gesamt]
func vote_count(state: GameState) -> Array:
	var votes := current_votes(state)
	var weights := vote_weights()
	var given := 0
	var total := 0
	for d in weights:
		total += int(weights[d])
		if votes.has(d):
			given += int(weights[d])
	return [given, total]


func _set_vote(device: String, choice: String) -> void:
	var state := session.state
	if not is_paused(state):
		return
	var v: Dictionary = lobby.get("vote", {})
	if current_votes(state).is_empty():
		v = {"player": waiting_player(state), "round": state.round_number, "votes": {}}
	v["votes"][device] = choice
	lobby["vote"] = v
	if vote_result(state) == "ai":
		lobby.erase("vote")
		players()[waiting_player(state)]["ai"] = true
	_broadcast_lobby()


## Host: KI fuer einen Spieler ein-/ausschalten.
func set_ai(index: int, on: bool) -> void:
	if not is_authority() or player_entry(index).is_empty():
		return
	players()[index]["ai"] = on
	_broadcast_lobby()


# ------------------------------------------------ Verbindung zur Spielszene

## GameSession holt hier beim Start den Spielstand ab (null = neues Spiel).
func take_start_state() -> GameState:
	var s := _start_state
	_start_state = null
	return s


func player_names() -> Array:
	var names := []
	for p in players():
		names.append(p["name"])
	return names


## Die GameSession der Spielszene meldet sich an.
func attach(s: GameSession) -> void:
	session = s
	# Neu eingestiegene Spieler (Lobby eines geladenen Spiels) ins Spiel holen.
	if is_authority():
		for i in range(s.state.players.size(), players().size()):
			var p: Dictionary = players()[i]
			if s.try_submit(GameRules.make_join(s.state, p["name"], s.free_start_cell(), p.get("char", {}))) != "":
				push_warning("Neuer Spieler %s konnte nicht einsteigen" % p["name"])
			p.erase("new")
		while players().size() > s.state.players.size():
			players().pop_back()
	if is_host():
		s.move_applied.connect(_on_host_move_applied)
		_game_start.rpc(s.state.to_json(false), lobby)
	if is_authority():
		director.attach(s)
		if lobby.has("drive"):
			Drive.attach(s)
	else:
		var pending := _buffer.duplicate()
		_buffer.clear()
		for m in pending:
			s.apply_remote(m)
	s.save_now()


func detach(s: GameSession) -> void:
	if session == s:
		session = null
		director.detach()


## Client: Zug-Wunsch an den Host schicken.
func send_moves(moves: Array) -> void:
	if _reconnecting:
		if session:
			session.move_rejected.emit("Keine Verbindung zum Host – verbinde neu …")
		return
	if is_client():
		_req_moves.rpc_id(1, moves)


## Client: eigener Stand passt nicht mehr, ganzen Stand neu holen.
func request_sync() -> void:
	if is_client() and not _reconnecting:
		_req_sync.rpc_id(1)


## Zuguhr setzen (Autoritaet) und im LAN an alle schicken.
func set_clock(left: float, running: bool) -> void:
	if not is_authority():
		return
	_set_clock_local(left, running)
	if is_host():
		_clock.rpc(left, running)


func _set_clock_local(left: float, running: bool) -> void:
	_clock_left = left
	_clock_running = running
	_clock_end_ms = Time.get_ticks_msec() + int(left * 1000.0)
	clock_changed.emit()


# ------------------------------------------------------------ Einstellungen

func load_setting(key: String, default: Variant) -> Variant:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	return cfg.get_value("lan", key, default)


func save_setting(key: String, value: Variant) -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	cfg.set_value("lan", key, value)
	cfg.save(SETTINGS)


# ------------------------------------------------------------------ intern

func _empty_lobby() -> Dictionary:
	return {"players": [], "turn_time": 0, "season_length": DEFAULT_SEASON_LENGTH,
		"map": {}, "mode": GameModes.FREI, "mode_options": GameModes.default_options(GameModes.FREI),
		"running": false, "resume": false, "lan": false, "id": ""}


## Neue Lobby mit den zuletzt benutzten Einstellungen.
func _new_lobby(lan: bool) -> Dictionary:
	var l := _empty_lobby()
	l["lan"] = lan
	l["id"] = "%d_%s" % [int(Time.get_unix_time_from_system()), Crypto.new().generate_random_bytes(3).hex_encode()]
	l["turn_time"] = int(load_setting("turn_time", 0))
	l["season_length"] = int(load_setting("season_length", DEFAULT_SEASON_LENGTH))
	var map_settings = load_setting("map", {})
	l["map"] = map_settings if map_settings is Dictionary and not MapGen.is_legacy(map_settings) else {}
	var mode := str(load_setting("mode", GameModes.FREI))
	l["mode"] = mode if GameModes.MODES.has(mode) else GameModes.FREI
	var opts := GameModes.default_options(l["mode"])
	var saved = load_setting("mode_options", {})
	if saved is Dictionary:
		opts.merge(saved, true)
	l["mode_options"] = opts
	return l


## Felder aelterer Spielstaende ergaenzen.
func _normalize_lobby(raw: Dictionary) -> Dictionary:
	var l := _empty_lobby()
	l.merge(raw, true)
	for p in l["players"]:
		p["ai"] = bool(p.get("ai", false))
		p["device"] = str(p.get("device", ""))
		p["orig"] = str(p.get("orig", p["device"]))
		p["peer"] = int(p.get("peer", 0))
		p["connected"] = bool(p.get("connected", false))
		p["ready"] = false
		p["char"] = Attributes.normalize_char(p.get("char", {}))
		p.erase("new")
	return l


func _open_server() -> String:
	leave()
	if is_web():
		return "Im Browser kann man kein LAN-Spiel eröffnen – bitte auf PC oder Handy."
	var tls := tls_server_options()
	var peer := _new_ws_peer()
	if peer.create_server(game_port, "*", tls) != OK:
		return "Port %d ist belegt – läuft schon ein Spiel auf diesem Gerät?" % game_port
	multiplayer.multiplayer_peer = peer
	mode = Mode.HOST
	discovery.start_host(_announce_info)
	# Browser-Version mit ausliefern, falls sie auf diesem Geraet liegt.
	var folder := web_folder()
	if folder != "":
		var err := web_server.start(folder, WEB_PORT, tls)
		if err != "":
			push_warning(err)
	return ""


func _add_player(player_name: String, device: String, peer: int, is_new := false, character := {}) -> void:
	var p := {"name": player_name.left(20), "device": device, "orig": device, "peer": peer,
		"ai": false, "connected": true, "ready": false, "char": Attributes.normalize_char(character)}
	if is_new:
		p["new"] = true
	players().append(p)


func _assign(index: int, peer: int, device: String) -> void:
	var p := player_entry(index)
	if p.is_empty():
		return
	p["peer"] = peer
	p["device"] = device
	p["connected"] = true
	p["ai"] = false
	p["ready"] = false


func _remove_player_checked(index: int, sender: int) -> void:
	var p := player_entry(index)
	if p.is_empty() or lobby["running"]:
		return
	# In einem geladenen Spiel lassen sich nur neu hinzugekommene Spieler entfernen.
	if is_resume() and not p.get("new", false):
		return
	if sender != 1 and int(p["peer"]) != sender:
		return
	players().remove_at(index)
	_broadcast_lobby()


func _broadcast_lobby() -> void:
	if not is_authority():
		return
	lobby_changed.emit()
	if is_host():
		_lobby.rpc(lobby)
	if lobby["running"] and session:
		session.save_now()


func _announce_info() -> Dictionary:
	var host_name := ""
	for p in players():
		if int(p["peer"]) == 1:
			host_name = p["name"]
			break
	return {"id": lobby["id"], "proto": PROTOCOL, "version": game_version(), "host": host_name, "players": players().size(),
		"running": lobby["running"] or is_resume(), "port": game_port, "device": device_id,
		"peers": multiplayer.get_peers().size() if is_host() else 0}


func _enter_game() -> void:
	Glob.start_lan_game()


func _fail(reason: String) -> void:
	var was_in_game := session != null
	leave()
	status_changed.emit(reason)
	if was_in_game:
		last_error = reason
		Glob.go_to_menu()


func _owned_by(index: int, peer: int) -> bool:
	var p := player_entry(index)
	return not p.is_empty() and int(p["peer"]) == peer and p["connected"] and not p["ai"]


func _send_sync(peer: int) -> void:
	if session == null:
		return
	_sync.rpc_id(peer, session.state.to_json(false), lobby, time_left(), _clock_running)


## Spieler, die urspruenglich diesem Geraet gehoeren, zurueckgeben (Vorrang!).
## Liefert [bekommen: bool, verdraengte Peers: Array].
func _reclaim(device: String, peer: int) -> Array:
	var got := false
	var bumped := []
	for p in players():
		if p["orig"] != device:
			continue
		var holder := int(p["peer"])
		if p["connected"] and holder != 0 and holder != peer:
			if not bumped.has(holder):
				bumped.append(holder)
		p["peer"] = peer
		p["device"] = device
		p["connected"] = true
		p["ai"] = false
		got = true
	# Verdraengte Geraete behalten ggf. noch andere Spieler.
	var still := []
	for b in bumped:
		var has_any := false
		for p in players():
			if int(p["peer"]) == b:
				has_any = true
		if not has_any:
			still.append(b)
	return [got, still]


func _load_device_id() -> String:
	if FileAccess.file_exists(DEVICE_FILE):
		var text := FileAccess.get_file_as_string(DEVICE_FILE).strip_edges()
		if text != "":
			return text
	var id := Crypto.new().generate_random_bytes(8).hex_encode()
	var f := FileAccess.open(DEVICE_FILE, FileAccess.WRITE)
	if f:
		f.store_string(id)
	return id


# ------------------------------------------------- Netzwerk-Ereignisse

func _on_peer_connected(_id: int) -> void:
	pass  # Der Client meldet sich mit _hello.


func _on_peer_disconnected(id: int) -> void:
	if not is_host():
		return
	_peer_devices.erase(id)
	for i in range(players().size() - 1, -1, -1):
		var p: Dictionary = players()[i]
		if int(p["peer"]) != id:
			continue
		if lobby["running"] or (is_resume() and not p.get("new", false)):
			p["peer"] = 0
			p["connected"] = false
		else:
			players().remove_at(i)
	# Erst im naechsten Frame senden: andere Peers koennen gerade mit abbauen.
	_broadcast_lobby.call_deferred()


func _on_connected_to_server() -> void:
	if _reconnecting:
		_reconnecting = false
		discovery.stop_search()
		status_changed.emit("")
		lobby_changed.emit()
	_hello.rpc_id(1, device_id, PROTOCOL, _pending_name)
	if not is_web():
		_req_hostable.rpc_id(1, LanDiscovery.local_ipv4())


func _on_connection_failed() -> void:
	if _reconnecting:
		return  # der naechste Versuch kommt vom Timer
	_fail("Verbindung fehlgeschlagen." + cert_hint(_pending_ip))


func _on_server_disconnected() -> void:
	if _reconnecting:
		return
	if session != null and lobby.get("running", false) and _pending_ip != "":
		_start_reconnect()
		return
	_fail("Verbindung zum Host verloren.")


## Client im laufenden Spiel: Verbindung pruefen (resync: Stand neu holen).
func _check_connection(resync: bool) -> void:
	if not is_client() or session == null or _reconnecting:
		return
	var peer := multiplayer.multiplayer_peer
	if peer == null or peer.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED:
		_start_reconnect()
	elif resync:
		request_sync()


## Verbindung im Spiel verloren: Spiel offen lassen und neu verbinden. Der Host
## erkennt das Geraet an der device_id und schickt den aktuellen Stand.
func _start_reconnect() -> void:
	_reconnecting = true
	_reconnect_start_ms = Time.get_ticks_msec()
	_reconnect_until_ms = _reconnect_start_ms + int(RECONNECT_GIVE_UP * 1000.0)
	_reconnect_try = 0
	_old_host_device = _device_of_peer(1)
	_successor = successor_device(_old_host_device)
	discovery.start_search()
	status_changed.emit("Verbindung weg – verbinde neu …")
	lobby_changed.emit()
	_try_reconnect.call_deferred()


func _try_reconnect() -> void:
	if not _reconnecting or not is_client():
		return
	if Time.get_ticks_msec() > _reconnect_until_ms:
		_fail("Verbindung zum Host verloren.")
		return
	var waited := (Time.get_ticks_msec() - _reconnect_start_ms) / 1000.0
	# Alter Host bleibt weg: das naechste Geraet uebernimmt den Host.
	if waited >= HOST_GRACE and _successor == device_id and not is_web():
		if _become_host():
			return
		_successor = ""
	var ips := _reconnect_targets(waited >= HOST_GRACE)
	var ip: String = ips[_reconnect_try % ips.size()]
	_reconnect_try += 1
	var old := multiplayer.multiplayer_peer
	if old and not old is OfflineMultiplayerPeer:
		old.close()
	var peer := _connect(ip)
	if peer:
		_pending_ip = ip
	get_tree().create_timer(RECONNECT_INTERVAL).timeout.connect(func():
		if _reconnecting and (peer == null or multiplayer.multiplayer_peer != peer \
				or peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED):
			_try_reconnect())


# ------------------------------------------------------- Host-Uebernahme

## Moegliche Hosts (PC/Android, nicht Browser): lobby["hostable"] = {device: [ips]}
func _register_hostable(device: String, ips: Array) -> void:
	var h: Dictionary = lobby.get("hostable", {})
	h[device] = ips
	lobby["hostable"] = h


func _device_of_peer(peer: int) -> String:
	for p in players():
		if int(p["peer"]) == peer and not p["ai"]:
			return str(p["device"])
	return ""


## Wer uebernimmt, wenn der Host wegfaellt: der erste verbundene Spieler (in
## Spielerreihenfolge), dessen Geraet hosten kann. Alle rechnen gleich.
func successor_device(old_host: String) -> String:
	var hostable: Dictionary = lobby.get("hostable", {})
	for p in players():
		var d := str(p["device"])
		if p["connected"] and not p["ai"] and d != old_host and d != "" and hostable.has(d):
			return d
	return ""


## Adressen zum Neuverbinden: im Netz gefundene Hosts dieses Spiels, nach der
## Wartezeit auch das uebernehmende Geraet, dazu der bisherige Host.
func _reconnect_targets(after_grace: bool) -> Array:
	var ips := []
	for h in discovery.host_list():
		var info: Dictionary = h["info"]
		if info.get("id", "") == lobby.get("id", "") and info.get("device", "") != device_id and not ips.has(h["ip"]):
			ips.append(h["ip"])
	if after_grace and _successor != "":
		for ip in lobby.get("hostable", {}).get(_successor, []):
			if not ips.has(ip):
				ips.append(ip)
	if not ips.has(_pending_ip):
		ips.append(_pending_ip)
	return ips


## Dieses Geraet wird Host des laufenden Spiels (alter Host ist weg).
func _become_host() -> bool:
	var old := multiplayer.multiplayer_peer
	if old and not old is OfflineMultiplayerPeer:
		old.close()
	var tls := tls_server_options()
	var peer := _new_ws_peer()
	if peer.create_server(game_port, "*", tls) != OK:
		return false
	_reconnecting = false
	multiplayer.multiplayer_peer = peer
	mode = Mode.HOST
	discovery.stop_search()
	discovery.start_host(_announce_info)
	_peer_devices.clear()
	# Eigene Spieler sind jetzt Peer 1, alle anderen erst mal getrennt, bis sie
	# sich neu verbinden (Wiedererkennung ueber die device_id).
	for p in players():
		if p["ai"]:
			continue
		var mine: bool = str(p["device"]) == device_id
		p["peer"] = 1 if mine else 0
		p["connected"] = mine
	lobby.erase("vote")
	_register_hostable(device_id, LanDiscovery.local_ipv4())
	session.move_applied.connect(_on_host_move_applied)
	director.attach(session)
	status_changed.emit("")
	_broadcast_lobby()
	return true


## Host ohne Mitspieler: hat inzwischen ein anderes Geraet das Spiel uebernommen
## (z. B. weil dieses Geraet minimiert war), tritt es dort als Gast bei.
func _process(delta: float) -> void:
	if not is_host() or session == null or not lobby.get("running", false):
		return
	if not multiplayer.get_peers().is_empty():
		if discovery.is_searching():
			discovery.stop_search()
		return
	_orphan_check -= delta
	if _orphan_check > 0.0:
		return
	_orphan_check = 2.0
	if not discovery.is_searching():
		discovery.start_search()
		return
	for h in discovery.host_list():
		var info: Dictionary = h["info"]
		if info.get("id", "") != lobby["id"] or info.get("device", "") == device_id:
			continue
		var other := str(info.get("device", ""))
		if int(info.get("peers", 0)) > 0 or other < device_id:
			_demote_to_client(h["ip"])
			return


func _demote_to_client(ip: String) -> void:
	director.detach()
	if session.move_applied.is_connected(_on_host_move_applied):
		session.move_applied.disconnect(_on_host_move_applied)
	discovery.stop_host()
	web_server.stop()
	var old := multiplayer.multiplayer_peer
	mode = Mode.CLIENT
	if old and not old is OfflineMultiplayerPeer:
		old.close()
	multiplayer.multiplayer_peer = null
	_pending_ip = ip
	for p in players():
		if str(p["device"]) == device_id and not p["ai"]:
			_pending_name = p["name"]
			break
	_start_reconnect()
	_successor = ""


@rpc("any_peer", "call_remote", "reliable")
func _req_hostable(ips: Array) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not is_host() or not _peer_devices.has(id):
		return
	var clean := []
	for ip in ips.slice(0, 8):
		clean.append(str(ip))
	_register_hostable(str(_peer_devices[id]["device"]), clean)
	_broadcast_lobby()


func _on_host_move_applied(move: Dictionary, _state: GameState) -> void:
	_remote_move.rpc(move)


# ------------------------------------------------------- RPC: Client -> Host

@rpc("any_peer", "call_remote", "reliable")
func _hello(device: String, protocol: int, player_name: String) -> void:
	if not is_host():
		return
	var id := multiplayer.get_remote_sender_id()
	if protocol != PROTOCOL:
		_reject(id, "Andere Spielversion (Host: %s) – bitte alle Geräte auf denselben Stand bringen." % version_text())
		return
	_peer_devices[id] = {"device": device, "name": player_name}
	if lobby["running"] or is_resume():
		var result := _reclaim(device, id)
		_broadcast_lobby()
		if lobby["running"]:
			if result[0]:
				_send_sync(id)
			else:
				_choose_slot.rpc_id(id, lobby)
			for b in result[1]:
				_choose_slot.rpc_id(b, lobby)
		else:
			_welcome.rpc_id(id)
		return
	if players().size() >= MAX_PLAYERS:
		_reject(id, "Die Lobby ist voll (%d Spieler)." % MAX_PLAYERS)
		return
	_add_player(player_name, device, id)
	_broadcast_lobby()
	_welcome.rpc_id(id)


## index >= 0: freien Platz uebernehmen, -1: als neuer Spieler einsteigen.
@rpc("any_peer", "call_remote", "reliable")
func _claim(index: int, player_name: String, character: Dictionary) -> void:
	if not is_host():
		return
	var id := multiplayer.get_remote_sender_id()
	if not _peer_devices.has(id):
		return
	var device: String = _peer_devices[id]["device"]
	player_name = player_name.strip_edges().left(20)
	if player_name == "":
		player_name = "Spieler %d" % (players().size() + 1)
	if index < 0:
		if players().size() >= MAX_PLAYERS:
			_move_rejected.rpc_id(id, "Das Spiel ist voll.")
			return
		if lobby["running"]:
			if session == null:
				return
			var err := session.try_submit(GameRules.make_join(session.state, player_name, session.free_start_cell(), character))
			if err != "":
				_move_rejected.rpc_id(id, err)
				return
			_add_player(player_name, device, id, false, character)
		elif is_resume():
			_add_player(player_name, device, id, true, character)
		else:
			return
	else:
		if not is_free(index) or not (lobby["running"] or is_resume()):
			if lobby["running"]:
				_choose_slot.rpc_id(id, lobby)
			return
		_assign(index, id, device)
	_broadcast_lobby()
	if lobby["running"]:
		_send_sync(id)


@rpc("any_peer", "call_remote", "reliable")
func _req_add_player(player_name: String) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not is_host() or lobby["running"] or not _peer_devices.has(id):
		return
	player_name = player_name.strip_edges()
	if player_name == "" or players().size() >= MAX_PLAYERS:
		return
	_add_player(player_name, _peer_devices[id]["device"], id, is_resume())
	_broadcast_lobby()


@rpc("any_peer", "call_remote", "reliable")
func _req_set_char(index: int, character: Dictionary) -> void:
	var id := multiplayer.get_remote_sender_id()
	var p := player_entry(index)
	if not is_host() or lobby["running"] or p.is_empty() or int(p["peer"]) != id:
		return
	var c := Attributes.normalize_char(character)
	if Attributes.validate_creation(c) == "":
		p["char"] = c
		_broadcast_lobby()


@rpc("any_peer", "call_remote", "reliable")
func _req_vote(choice: String) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not is_host() or session == null or not _peer_devices.has(id) or not ["wait", "ai"].has(choice):
		return
	_set_vote(str(_peer_devices[id]["device"]), choice)


@rpc("any_peer", "call_remote", "reliable")
func _req_set_team(index: int, team: String) -> void:
	if not is_host() or lobby["running"] or not _owned_by(index, multiplayer.get_remote_sender_id()) or not LOBBY_TEAMS.has(team):
		return
	players()[index]["team"] = team
	_broadcast_lobby()


@rpc("any_peer", "call_remote", "reliable")
func _req_set_ready(index: int, on: bool) -> void:
	if not is_host() or lobby["running"] or not _owned_by(index, multiplayer.get_remote_sender_id()):
		return
	players()[index]["ready"] = on
	_broadcast_lobby()


@rpc("any_peer", "call_remote", "reliable")
func _req_remove_player(index: int) -> void:
	if is_host():
		_remove_player_checked(index, multiplayer.get_remote_sender_id())


@rpc("any_peer", "call_remote", "reliable")
func _req_moves(moves: Array) -> void:
	if not is_host() or session == null:
		return
	var id := multiplayer.get_remote_sender_id()
	if session.state and is_paused(session.state):
		_move_rejected.rpc_id(id, "Spiel ist pausiert.")
		return
	for m in moves:
		if not m is Dictionary or m.get("type") == GameRules.TYPE_JOIN or not _owned_by(int(m.get("player", -1)), id):
			_move_rejected.rpc_id(id, "Das ist nicht dein Zug.")
			return
		var err := session.try_submit(m)
		if err != "":
			_move_rejected.rpc_id(id, err)
			return


@rpc("any_peer", "call_remote", "reliable")
func _req_sync() -> void:
	if is_host():
		_send_sync(multiplayer.get_remote_sender_id())


func _reject(peer: int, reason: String) -> void:
	_rejected.rpc_id(peer, reason)
	get_tree().create_timer(0.5).timeout.connect(func():
		if is_host() and multiplayer.multiplayer_peer:
			multiplayer.multiplayer_peer.disconnect_peer(peer))


# ------------------------------------------------------- RPC: Host -> Clients

@rpc("authority", "call_remote", "reliable")
func _welcome() -> void:
	status_changed.emit("")
	joined.emit()
	# Eigenen gespeicherten Charakter mitbringen.
	var mine := _first_own_player()
	if mine >= 0 and not is_resume():
		set_char(mine, saved_char())


@rpc("authority", "call_remote", "reliable")
func _rejected(reason: String) -> void:
	_fail(reason)


@rpc("authority", "call_remote", "reliable")
func _lobby(data: Dictionary) -> void:
	lobby = data
	lobby_changed.emit()
	if lobby.get("running", false) and session:
		session.save_now()


@rpc("authority", "call_remote", "reliable")
func _choose_slot(data: Dictionary) -> void:
	lobby = data
	status_changed.emit("")
	if session:
		# Im Spiel verdraengt (urspruenglicher Spieler ist zurueck): ins Menue
		# zur Platzwahl, die Verbindung bleibt bestehen.
		session = null
		Glob.menu_entry = Glob.MENU_SLOTS
		get_tree().change_scene_to_file(Glob.LAN_SCENE)
		return
	choose_slot.emit()


@rpc("authority", "call_remote", "reliable")
func _game_start(state_json: String, data: Dictionary) -> void:
	lobby = data
	if session:
		session.load_state(GameState.from_json(state_json))
		return
	if local_player_count() == 0:
		# Wir haben (noch) keinen Platz: Platz waehlen oder neu einsteigen.
		choose_slot.emit()
		return
	_buffer.clear()
	_start_state = GameState.from_json(state_json)
	_enter_game()


@rpc("authority", "call_remote", "reliable")
func _sync(state_json: String, data: Dictionary, left: float, running: bool) -> void:
	lobby = data
	lobby_changed.emit()
	_set_clock_local(left, running)
	var state := GameState.from_json(state_json)
	_buffer.clear()
	if session:
		session.load_state(state)
		return
	_start_state = state
	_enter_game()


@rpc("authority", "call_remote", "reliable")
func _remote_move(move: Dictionary) -> void:
	if session:
		session.apply_remote(move)
	else:
		_buffer.append(move)


@rpc("authority", "call_remote", "reliable")
func _move_rejected(reason: String) -> void:
	if session:
		session.move_rejected.emit(reason)
	else:
		status_changed.emit(reason)


@rpc("authority", "call_remote", "reliable")
func _clock(left: float, running: bool) -> void:
	_set_clock_local(left, running)

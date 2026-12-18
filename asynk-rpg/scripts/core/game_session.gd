class_name GameSession
extends Node
## Verbindet Spiellogik und Szene. Haelt den aktuellen GameState, nimmt Zuege
## entgegen, prueft sie mit GameRules und meldet Aenderungen per Signal.
## Die Anzeige (Figuren, HUD) hoert nur auf diese Signale und veraendert den
## Spielstand nie selbst.
##
## Im LAN-Spiel (siehe Net) gehen Zug-Wuensche eines Clients erst zum Host;
## der Host prueft, fuehrt aus und schickt die Zuege an alle (apply_remote).
## Im Drive-Spiel (siehe Drive) ist jedes Geraet lokal Autoritaet; fremde Zuege
## kommen aus den Drive-Dateien und laufen ueber try_submit.

signal game_started(state: GameState)
signal move_applied(move: Dictionary, state: GameState)
signal turn_started(player_index: int, state: GameState)
signal move_rejected(reason: String)
## Eine Karte wurde erzeugt (MapGen-Ergebnis); kommt vor game_started.
signal map_ready(gen: Dictionary)
## Ein Zug wurde geprueft und wird gleich ausgefuehrt (unveraendert, vor apply;
## Drive schreibt so die eigenen Zuege mit).
signal move_accepted(move: Dictionary)
## Spiel vorbei (siehe GameRules.check_winner), einmal pro Spiel.
signal game_over(result: Dictionary)

const GROUP := "game_session"

## Die Bodenebene, aus der die begehbaren Felder gelesen werden.
@export var terrain: TileMapLayer
## Objekt-Ebenen (Baeume, Steine) links und rechts im Feld.
@export var objects_left: TileMapLayer
@export var objects_right: TileMapLayer
@export var player_names: PackedStringArray = ["Spieler 1", "Spieler 2"]
@export var start_cells: Array[Vector2i] = [Vector2i(0, 1), Vector2i(2, 2)]
## Spielstand nach jedem Zug in user://savegame.json sichern und beim Start laden.
@export var autosave := true

const SAVE_PATH := "user://savegame.json"

var state: GameState
var map: HexMap
var objects: WorldObjects


func _enter_tree() -> void:
	add_to_group(GROUP)


func _ready() -> void:
	map = HexMap.from_cells([])
	objects = WorldObjects.from_layers(terrain, objects_left, objects_right)
	Net.lobby_changed.connect(update_actor)
	# Erst starten, wenn alle Figuren/HUDs ihr _ready hinter sich haben.
	_start.call_deferred()


func _exit_tree() -> void:
	Net.detach(self)


func _start() -> void:
	if Net.is_active():
		_start_lan()
		return
	if Glob.start_new_game:
		Glob.start_new_game = false
		new_game()
		return
	var loaded := load_game() if autosave else null
	if loaded:
		state = loaded
		state.map = map
		update_actor()
	else:
		new_game()
		return
	_over_emitted = false
	game_started.emit(state)
	turn_started.emit(state.turn_player, state)
	check_game_over()


func new_game(names: Array = player_names) -> void:
	var settings := new_game_settings()
	_setup_map(settings)
	var chars: Array = Net.player_chars() if Net.is_active() else []
	state = GameState.new_game(names, pick_start_cells(names.size()), GameRules.STEPS_PER_TURN,
		scene_file_path_or_name(), settings, chars, map)
	var teams: Array = Net.player_teams() if Net.is_active() else []
	for i in mini(teams.size(), state.players.size()):
		state.players[i]["team"] = teams[i]
	# Ein Team zieht gemeinsam: alle Mitglieder bekommen gleich Schritte/Aktionen.
	for i in state.group(state.turn_player):
		state.refill(i)
	_register_villages(state)
	# Gegner (nur mit Feature combat): nicht auf Doerfer oder besondere Orte.
	var blocked: Array = []
	if objects != null:
		for id in objects.ids():
			if WorldObjects.id_slot(id) in [WorldObjects.SLOT_VILLAGE, WorldObjects.SLOT_SITE]:
				blocked.append(WorldObjects.id_cell(id))
	Combat.setup(state, map, blocked)
	update_actor()
	_save()
	_over_emitted = false
	game_started.emit(state)
	turn_started.emit(state.turn_player, state)
	check_game_over()


## LAN: Client bekommt den Stand vom Host, der Host setzt ein gespeichertes
## Spiel fort oder beginnt ein neues mit den Spielern aus der Lobby.
func _start_lan() -> void:
	var s := Net.take_start_state()
	if s == null and Net.is_authority():
		new_game(Net.player_names())
	elif s != null:
		load_state(s)
	else:
		Net.last_error = "Kein Spielstand vom Host erhalten."
		Glob.go_to_menu()
		return
	Net.attach(self)


## Einstellungen fuer ein neues Spiel aus der Lobby (ohne Lobby: kleine
## generierte Karte ohne Jahreszeiten). Ein Seed 0 wird hier einmal ausgewuerfelt, damit
## alle Geraete dieselbe Karte bekommen.
func new_game_settings() -> Dictionary:
	if not Net.is_active():
		# Szene ohne Lobby (Tests/Editor): kleine Karte mit festem Seed.
		return {"map": {"preset": MapGen.PRESET_CONTINENTS, "size": "small", "seed": 1}}
	var map_settings: Dictionary = MapGen.default_settings()
	map_settings.merge(Net.lobby.get("map", {}), true)
	if int(map_settings.get("seed", 0)) == 0:
		map_settings["seed"] = randi_range(1, 999999)
	var s := GameModes.settings_for(Net.game_mode(), Net.mode_options(), Net.season_length())
	s["map"] = map_settings
	return s


## Generierte Karte zu den Einstellungen aufbauen (dann map_ready, damit MapPainter sie zeichnet).
func _setup_map(settings: Dictionary) -> void:
	var map_settings: Dictionary = settings.get("map", {})
	if MapGen.is_legacy(map_settings):
		return
	var gen := MapGen.generate(map_settings)
	map = HexMap.from_types(gen["types"], gen["flow"])
	objects = WorldObjects.from_dict(gen["objects"])
	start_cells = [gen["start"]]
	map_ready.emit(gen)


## Tier-Staemme der Karte im Spielstand vermerken (fuer Rundenberechnungen).
func _register_villages(s: GameState) -> void:
	for id in objects.ids():
		if Villages.is_village(objects.kind(id)):
			s.villages[id] = objects.kind(id)


## Kompletten Spielstand uebernehmen (LAN-Start, Wiederbeitritt, Neuabgleich).
func load_state(s: GameState) -> void:
	if state == null or state.settings != s.settings:
		_setup_map(s.settings)
	state = s
	state.map = map
	update_actor()
	if state.villages.is_empty():
		_register_villages(state)
	_save()
	_over_emitted = false
	game_started.emit(state)
	turn_started.emit(state.turn_player, state)
	check_game_over()


## Freies Startfeld fuer einen neu einsteigenden Spieler.
func free_start_cell() -> Vector2i:
	var taken := state.occupied_cells()
	var origin: Vector2i = start_cells[0] if not start_cells.is_empty() else taken[0]
	for c in map.reachable(origin):
		var ok := not taken.has(c) and map.is_land(c)
		for t in taken:
			if map.are_neighbors(t, c):
				ok = false
				break
		if ok:
			return c
	for c in map.reachable(origin):
		if not taken.has(c):
			return c
	return origin


## Startfelder fuer n Spieler: erst die eingestellten, dann weitere begehbare
## Felder in der Naehe, die nicht direkt nebeneinander liegen.
func pick_start_cells(n: int) -> Array:
	var cells: Array = []
	for c in start_cells:
		if cells.size() < n and map.is_land(c) and not cells.has(c):
			cells.append(c)
	if cells.size() < n and not start_cells.is_empty():
		for c in map.reachable(start_cells[0]):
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


## Versucht, den aktuellen Spieler auf das Feld zu bewegen.
func request_move_to(cell: Vector2i) -> bool:
	if not _may_act():
		return false
	var move := GameRules.make_move_to(state, map, cell)
	if move.is_empty():
		move_rejected.emit("Feld nicht erreichbar")
		return false
	return _request([move])


## Zu einem (evtl. fernen) Ziel laufen: so weit es in diesem Zug geht, das
## Ziel wird fuer die naechsten Runden gemerkt (set_goal).
func request_route(cell: Vector2i) -> bool:
	if not _may_act():
		return false
	var r := GameRules.make_route_moves(state, map, cell)
	if r.has("error"):
		move_rejected.emit(r["error"])
		return false
	return _request(r["moves"])


## Zum gemerkten Ziel weiterlaufen (Knopf "Loslaufen").
func request_continue_goal() -> bool:
	if state == null or state.current().get("goal") == null:
		return false
	return request_route(state.current()["goal"])


func request_clear_goal() -> bool:
	if not _may_act() or state.current().get("goal") == null:
		return false
	return _request([GameRules.make_set_goal(state, null)])


## Mit gewaehlter Faehigkeit auf ein Feld getippt: hinlaufen (falls noetig)
## und dort abbauen. ACT_WALK ist normales Laufen.
func request_action(cell: Vector2i, action: String, item: String = "") -> bool:
	if action == ResourceConfig.ACT_WALK:
		return request_move_to(cell)
	if not _may_act():
		return false
	var plan := GameRules.make_action_at(state, map, objects, cell, action, item)
	if plan.has("error"):
		move_rejected.emit(plan["error"])
		return false
	return _request(plan["moves"])


## Zug bei einem Tier-Stamm (Geschenk, Handel, Abholen, Begleiter).
func request_tribe(type: String, village_id: String, extra := {}) -> bool:
	if not _may_act():
		return false
	return _request([GameRules.make_tribe_move(state, objects, type, village_id, extra)])


## Gebaeude im eigenen Lager bauen (building = ID aus Buildings).
func request_build(building: String) -> bool:
	if not _may_act():
		return false
	return _request([Buildings.make_build(state, building)])


## Werkzeug (field "tool") oder Fahrzeug (field "vehicle") im Lager herstellen.
func request_craft(id: String, field := "tool") -> bool:
	if not _may_act():
		return false
	if field == "vehicle":
		return _request([Vehicles.make_craft(state, id)])
	if field == "gear":
		return _request([Equipment.make_craft(state, id)])
	return _request([Crafting.make_craft(state, id)])


## Koop: Rohstoffe in den Wintervorrat eines Dorfs geben.
func request_vorrat(village_id: String, item: String, amount: int) -> bool:
	if not _may_act():
		return false
	return _request([DorfVorrat.make_store(state, village_id, item, amount)])


## Rohstoffe in ein Dorf-Bauprojekt geben.
func request_project(village_id: String, item: String, amount: int, project := "") -> bool:
	if not _may_act():
		return false
	return _request([Projects.make_contribute(state, village_id, item, amount, project)])


## Gegner auf der Karte angreifen (target = Gegner-ID).
func request_attack(target: String) -> bool:
	if not _may_act():
		return false
	return _request([Combat.make_attack(state, target)])


## Lager: amount > 0 einlagern, < 0 holen.
func request_store(item: String, amount: int) -> bool:
	if not _may_act():
		return false
	return _request([{"type": GameRules.TYPE_STORE, "player": state.current_player, "round": state.round_number,
		"item": item, "amount": amount}])


## Handel mit Spielern: Angebot machen, annehmen, ablehnen/zurueckziehen.
func request_offer(to: int, give: Dictionary, want: Dictionary, give_map := "", want_map := "") -> bool:
	if not _may_act():
		return false
	return _request([Trade.make_offer(state, to, give, want, give_map, want_map)])


func request_offer_answer(offer_id: String, accept: bool) -> bool:
	if not _may_act():
		return false
	return _request([{"type": GameRules.TYPE_ACCEPT if accept else GameRules.TYPE_WITHDRAW,
		"player": state.current_player, "round": state.round_number, "offer": offer_id}])


## Begleiter entlassen (village_id: den von diesem Stamm, "" = den zuletzt dazugekommenen).
func request_dismiss(village_id := "") -> bool:
	if not _may_act():
		return false
	var m := {"type": GameRules.TYPE_DISMISS, "player": state.current_player, "round": state.round_number}
	if village_id != "":
		m["target"] = village_id
	return _request([m])


## Auftrag im Tier-Dorf abgeben.
func request_quest(village_id: String) -> bool:
	if not _may_act():
		return false
	var move := GameRules.make_quest(state, objects, village_id)
	if move.has("error"):
		move_rejected.emit(move["error"])
		return false
	return _request([move])


func request_team_invite(to: int) -> bool:
	return _may_act() and _request([GameRules.make_team_invite(state, to)])


func request_team_answer(from: int, accept: bool) -> bool:
	return _may_act() and _request([GameRules.make_team_answer(state, from, accept)])


func request_team_leave() -> bool:
	return _may_act() and _request([GameRules.make_team_leave(state)])


func request_end_turn() -> bool:
	if not _may_act():
		return false
	return _request([GameRules.make_end_turn(state)])


## Darf dieses Geraet gerade ziehen? (Im LAN: eigener Spieler und keine Pause.)
func _may_act() -> bool:
	if state == null:
		return false
	var who: String = state.current()["name"]
	if Net.is_paused(state):
		move_rejected.emit("Spiel pausiert – %s fehlt" % who)
		return false
	if not Net.controls(state.current_player):
		move_rejected.emit("%s ist dran" % who)
		return false
	if not state.is_active(state.current_player):
		move_rejected.emit("Du bist fertig – warte auf dein Team")
		return false
	if not Drive.may_act(state, state.current_player):
		move_rejected.emit("Team zieht nacheinander – %s ist zuerst dran" % state.players[DriveGame.drive_actor(state)]["name"])
		return false
	return true


## Wer an diesem Geraet handelt (Team-Zug: eigenes Teammitglied).
func update_actor() -> void:
	if state:
		state.actor = Net.pick_actor(state)


## Zuege dieses Geraets: lokal direkt ausfuehren, als LAN-Client erst
## vorpruefen und dann an den Host schicken.
func _request(moves: Array) -> bool:
	if Net.is_client():
		var sim := state.duplicate_state()
		for m in moves:
			var err := GameRules.validate(sim, map, m, objects)
			if err != "":
				move_rejected.emit(err)
				return false
			GameRules.apply(sim, m)
		Net.send_moves(moves)
		return true
	for m in moves:
		if not submit(m):
			return false
	return true


## Einziger Weg, den Spielstand zu aendern (lokal bzw. auf dem Host).
func submit(move: Dictionary) -> bool:
	var err := try_submit(move)
	if err != "":
		move_rejected.emit(err)
		return false
	return true


## Wie submit(), meldet einen Fehler aber nicht per Signal, sondern gibt ihn
## zurueck (fuer Zuege anderer Geraete, der KI und der Zuguhr).
func try_submit(move: Dictionary) -> String:
	var err := GameRules.validate(state, map, move, objects)
	if err != "":
		return err
	move_accepted.emit(move.duplicate(true))
	_apply(move)
	_save()
	return ""


## LAN-Client: Zug, den der Host schon ausgefuehrt hat, uebernehmen.
func apply_remote(move: Dictionary) -> void:
	if state == null:
		return
	var err := GameRules.validate(state, map, move, objects)
	if err != "":
		push_warning("LAN: Zug vom Host passt nicht (%s), hole Spielstand neu" % err)
		Net.request_sync()
		return
	_apply(move)
	_save()


func _apply(move: Dictionary) -> void:
	var before_player := state.turn_player
	var before_round := state.round_number
	GameRules.apply(state, move)
	update_actor()
	move_applied.emit(state.history[-1], state)
	if state.turn_player != before_player or state.round_number != before_round:
		turn_started.emit(state.turn_player, state)
	check_game_over()


var _over_emitted := false


## Meldet game_over, sobald das Spiel vorbei ist (auch nach dem Laden).
func check_game_over() -> void:
	if state == null or _over_emitted:
		return
	var res := GameRules.check_winner(state)
	if res["over"]:
		_over_emitted = true
		game_over.emit(res)


## true, wenn der alte Einzel-Spielstand existiert (Szene ohne Lobby gestartet).
static func has_savegame() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


## Sofort speichern (z. B. nach Lobby-Aenderungen im laufenden Spiel).
func save_now() -> void:
	_save()


func load_game() -> GameState:
	if not FileAccess.file_exists(SAVE_PATH):
		return null
	var s := GameState.from_json(FileAccess.get_file_as_string(SAVE_PATH))
	if s == null or s.players.size() != player_names.size() or MapGen.is_legacy(s.settings.get("map", {})):
		return null
	_setup_map(s.settings)
	for p in s.players:
		if not map.is_walkable(p["pos"]):
			return null
	return s


## Spiele mit Lobby landen in SaveStore (auf jedem beteiligten Geraet, auch
## als LAN-Client), die Szene ohne Lobby (Tests/Editor) im alten Einzelstand.
func _save() -> void:
	if not autosave or state == null:
		return
	if Net.is_active():
		SaveStore.save(Net.lobby.get("id", ""), state, Net.lobby)
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(state.to_json())


func scene_file_path_or_name() -> String:
	var owner_scene := owner if owner else get_tree().current_scene
	return owner_scene.scene_file_path if owner_scene else ""

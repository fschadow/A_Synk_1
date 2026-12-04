extends Node2D
## Eingabe fuer die Spielwelt: Ziehen/Zoomen bewegt die Kamera, ein kurzer
## Klick/Tipp auf ein Feld wird je nach gewaehlter Faehigkeit zum Laufen oder
## Abbauen an die GameSession geschickt.

@onready var Camera := %Camera2D
@onready var Session: GameSession = %GameSession
@onready var Hud := %TurnHud
@onready var Ui := $CanvasLayer/inGameUi
var StartMousPos: Vector2
var _fell_dialog: ConfirmationDialog
var _pending_fell := Vector2i.ZERO
var _start_zoom: Vector2
var _cam_tween: Tween
var _village_dialog: VillageDialog
var village_view: VillageView
var path_preview: PathPreview
var resource_pips: ResourcePips
var site_view: SiteView
var tile_menu: TileMenu
var fog: FogView
var camp_view: CampView
var weather_view: WeatherView
var _store_dialog: StoreDialog
var _sheet: CharacterSheet
var _trade: TradeDialog
var _team: TeamDialog
var tile_info: TileInfoPanel
var _hover_cell := Vector2i(-99999, -99999)
var _tap_armed := false


func _ready() -> void:
	_start_zoom = Camera.zoom
	Session.turn_started.connect(_on_turn_started)
	Hud.focus_requested.connect(focus_on_player)
	Session.move_applied.connect(_maybe_auto_end)
	# Android-Zurueck-Taste fuehrt im Spiel ins Hauptmenue statt die App zu schliessen.
	get_tree().set_quit_on_go_back(false)
	_fell_dialog = ConfirmationDialog.new()
	_fell_dialog.title = "Baum fällen"
	_fell_dialog.dialog_text = "Der Baum ist danach für immer weg.\nTrotzdem fällen?"
	_fell_dialog.ok_button_text = "Fällen"
	_fell_dialog.cancel_button_text = "Abbrechen"
	_fell_dialog.confirmed.connect(func(): Session.request_action(_pending_fell, ResourceConfig.ACT_FELL))
	$CanvasLayer.add_child(_fell_dialog)
	weather_view = WeatherView.new()
	weather_view.name = "WeatherView"
	add_child(weather_view)
	$CanvasLayer.layer = 2  # Bedienoberflaeche ueber Regen/Schnee (Wetter-Ebene 1)
	camp_view = CampView.new()
	camp_view.name = "CampView"
	add_child(camp_view)
	_trade = TradeDialog.new()
	_trade.name = "TradeDialog"
	$CanvasLayer.add_child(_trade)
	Hud.trade_requested.connect(func(): _trade.open())
	_team = TeamDialog.new()
	_team.name = "TeamDialog"
	$CanvasLayer.add_child(_team)
	Hud.team_requested.connect(func(): _team.open())
	tile_info = TileInfoPanel.new()
	tile_info.name = "TileInfo"
	$CanvasLayer.add_child(tile_info)
	_sheet = CharacterSheet.new()
	_sheet.name = "CharacterSheet"
	$CanvasLayer.add_child(_sheet)
	Hud.sheet_requested.connect(func(): _sheet.open())
	_store_dialog = StoreDialog.new()
	_store_dialog.name = "StoreDialog"
	$CanvasLayer.add_child(_store_dialog)
	fog = FogView.new()
	fog.name = "FogView"
	add_child(fog)
	village_view = VillageView.new()
	village_view.name = "VillageView"
	add_child(village_view)
	tile_info.setup(Session, fog)
	resource_pips = ResourcePips.new()
	resource_pips.name = "ResourcePips"
	add_child(resource_pips)
	Hud.ring_toggled.connect(resource_pips.set_show_ring)
	site_view = SiteView.new()
	site_view.name = "SiteView"
	add_child(site_view)
	tile_menu = TileMenu.new()
	tile_menu.name = "TileMenu"
	tile_menu.chosen.connect(_on_menu_chosen)
	$CanvasLayer.add_child(tile_menu)
	Session.turn_started.connect(func(_p, _s): tile_menu.close())
	path_preview = PathPreview.new()
	path_preview.name = "PathPreview"
	add_child(path_preview)
	_village_dialog = VillageDialog.new()
	_village_dialog.name = "VillageDialog"
	$CanvasLayer.add_child(_village_dialog)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if Hud.is_settings_open():
			Hud.close_settings()
		else:
			Glob.go_to_menu()


func _input(event: InputEvent) -> void:
	if Hud.is_blocking() or _fell_dialog.visible or _village_dialog.visible or _store_dialog.visible \
			or _sheet.visible or _trade.visible or _team.visible:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_SPACE, KEY_HOME]:
		focus_on_player()
		return
	# Am PC: Feld unter der Maus im Info-Fenster zeigen
	if event is InputEventMouseMotion and not Ui.covers(event.position) and not Hud.covers(event.position) \
			and not tile_menu.covers(event.position):
		tile_info.show_cell(_screen_to_cell(event.position))
	# Tippen/Klicken: genau ein Ereignis je Tipp auswerten. Am Handy kommen ein
	# Touch- und ein nachgebildetes Maus-Ereignis im selben Frame; frueher wurde
	# der Tipp darum doppelt gezaehlt und das Feldmenue gleich wieder geschlossen.
	var tap := _tap_phase(event)
	if tap == 1:
		StartMousPos = event.position
		_tap_armed = true
	if tap == -1 and _tap_armed and StartMousPos.distance_to(event.position) < _tap_slop():
		_tap_armed = false
		_on_tap(event.position)
	else:
		if tap == -1:
			_tap_armed = false
		Camera.moveCamera(event)
		if event is InputEventMouseMotion and event.button_mask == 0:
			_on_hover(event.position)


## 1 = Tipp beginnt, -1 = Tipp endet, 0 = sonst. Mit Maus-Nachbildung (Standard)
## zaehlt nur das Maus-Ereignis, sonst nur der erste Finger. Ein zweiter Finger
## (Zoomen) bricht den Tipp ab.
func _tap_phase(event: InputEvent) -> int:
	if event is InputEventScreenTouch and event.index > 0:
		_tap_armed = false
		return 0
	var from_touch_too: bool = ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch", true)
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		return 1 if event.pressed else -1
	if not from_touch_too and event is InputEventScreenTouch and event.index == 0:
		return 1 if event.pressed else -1
	return 0


## Wie weit sich der Finger bewegen darf, damit es noch ein Tipp ist (in Pixeln).
func _tap_slop() -> float:
	return maxf(10.0, DisplayServer.screen_get_dpi() * 0.08)


func _screen_to_cell(screen_pos: Vector2) -> Vector2i:
	var world_pos := get_canvas_transform().affine_inverse() * screen_pos
	return Session.terrain.local_to_map(Session.terrain.to_local(world_pos))


## Maus ueber der Karte (PC): im Laufmodus den Weg dorthin vorschauen.
func _on_hover(screen_pos: Vector2) -> void:
	if Glob.CurStatus != Glob.Status.Walk or Session.state == null \
			or not Net.controls(Session.state.current_player) or Ui.covers(screen_pos) or Hud.covers(screen_pos):
		return
	var cell := _screen_to_cell(screen_pos)
	if cell == _hover_cell:
		return
	_hover_cell = cell
	if not Session.map.is_walkable(cell) or cell == Session.state.current()["pos"]:
		path_preview.clear()
		return
	path_preview.show_route(cell)


## Laufmodus: Ziel in diesem Zug -> sofort laufen. Ferneres Ziel: erster Tipp
## zeigt die Vorschau, zweiter Tipp aufs selbe Feld laeuft los und merkt das Ziel.
func _walk_tap(cell: Vector2i) -> void:
	var st := Session.state
	if cell == st.current()["pos"]:
		path_preview.clear()
		return
	if not GameRules.make_move_to(st, Session.map, cell).is_empty():
		path_preview.clear()
		Session.request_move_to(cell)
		return
	if path_preview.has_preview and path_preview.target == cell and not path_preview.plan.is_empty():
		path_preview.clear()
		Session.request_route(cell)
		return
	var plan := path_preview.show_route(cell)
	if plan.is_empty():
		Session.move_rejected.emit("Feld nicht erreichbar")
	else:
		Session.move_rejected.emit("Nochmal tippen: losgehen (%d Runden)" % plan["turns"])


func _on_tap(screen_pos: Vector2) -> void:
	if tile_menu.covers(screen_pos):
		return
	if tile_menu.visible:
		# Tipp neben das Menue schliesst es nur.
		tile_menu.close()
		path_preview.clear()
		return
	if Ui.covers(screen_pos) or Hud.covers(screen_pos) or _any_unit_moving():
		return
	var cell := _screen_to_cell(screen_pos)
	if Glob.CurStatus == Glob.Status.Nothing:
		open_tile_menu(cell, screen_pos)
		return
	tile_info.show_cell(cell)
	# Tippen auf ein Tier-Dorf oeffnet den Dialog (egal welche Faehigkeit).
	for id in Session.objects.ids_at(cell):
		if WorldObjects.id_slot(id) == WorldObjects.SLOT_VILLAGE and not fog.is_fogged(Session.state, cell):
			_village_dialog.open(id)
			return
	var action: String = Glob.action_for(Glob.CurStatus)
	# Mit "Laufen" im eigenen Lager stehend aufs Lager tippen: Lager oeffnen.
	if action == ResourceConfig.ACT_WALK and _at_own_camp(cell):
		_store_dialog.open()
		return
	if action == ResourceConfig.ACT_COLLECT:
		_quick_collect(cell, screen_pos)
		return
	if action == ResourceConfig.ACT_FELL:
		# Erst pruefen, ob Faellen ueberhaupt ginge, dann nachfragen.
		var plan := GameRules.make_action_at(Session.state, Session.map, Session.objects, cell, action)
		if plan.has("error"):
			Session.move_rejected.emit(plan["error"])
			return
		_ask_fell(cell, plan["moves"][-1])
		return
	if action == ResourceConfig.ACT_WALK:
		_walk_tap(cell)
		return
	Session.request_action(cell, action)


## Auswahl-Modus: Kontextmenue mit allen Aktionen auf dem Feld.
func open_tile_menu(cell: Vector2i, screen_pos: Vector2) -> void:
	var st := Session.state
	if st == null or not Session.map.is_walkable(cell):
		return
	var who := ResourcePips.viewer(st)
	var entries: Array = []
	if fog.is_fogged(st, cell):
		# Im Nebel weiss man nicht, was dort ist: nur hinlaufen.
		for e in GameRules.actions_at(st, Session.map, null, who, cell):
			entries.append(e)
	else:
		entries = GameRules.actions_at(st, Session.map, Session.objects, who, cell)
	if _at_own_camp(cell):
		entries.push_front({"id": "store", "action": "store", "item": "", "target": "",
			"text": "Lager öffnen", "enabled": true, "reason": ""})
	entries.append({"id": "info", "action": "info", "item": "", "target": "",
		"text": "Info zum Feld", "enabled": true, "reason": ""})
	var title: String = "Nebel" if fog.is_fogged(st, cell) else Terrain.NAMES.get(Session.map.kind_at(cell), "")
	tile_menu.open(entries, cell, screen_pos, title)
	if who == st.current_player and Session.map.is_walkable(cell) and cell != st.current()["pos"]:
		path_preview.show_route(cell)


## Schnellwahl "Sammeln": bei nur einer Sorte direkt, sonst Sorten-Menue.
func _quick_collect(cell: Vector2i, screen_pos: Vector2) -> void:
	var st := Session.state
	var entries := []
	for e in GameRules.actions_at(st, Session.map, Session.objects, st.current_player, cell):
		if e["action"] == ResourceConfig.ACT_COLLECT:
			entries.append(e)
	if entries.size() > 1:
		tile_menu.open(entries, cell, screen_pos, "Was sammeln?")
		return
	var item: String = entries[0]["item"] if entries.size() == 1 else ""
	Session.request_action(cell, ResourceConfig.ACT_COLLECT, item)


func _on_menu_chosen(entry: Dictionary, cell: Vector2i) -> void:
	path_preview.clear()
	match entry["action"]:
		"village":
			_village_dialog.open(entry["target"])
		"info":
			tile_info.show_cell(cell)
		"store":
			_store_dialog.open()
		ResourceConfig.ACT_WALK:
			if not GameRules.make_move_to(Session.state, Session.map, cell).is_empty():
				Session.request_move_to(cell)
			else:
				Session.request_route(cell)
		ResourceConfig.ACT_FELL:
			var plan := GameRules.make_action_at(Session.state, Session.map, Session.objects, cell, ResourceConfig.ACT_FELL)
			if plan.has("error"):
				Session.move_rejected.emit(plan["error"])
			else:
				_ask_fell(cell, plan["moves"][-1])
		_:
			Session.request_action(cell, entry["action"], entry.get("item", ""))


## Steht der Spieler am Zug in seinem Lager und meint genau dieses Feld?
func _at_own_camp(cell: Vector2i) -> bool:
	var st := Session.state
	if st == null:
		return false
	var who := Net.viewer(st)
	if not Net.controls(who):
		return false
	var me := st.players[who]
	return cell == me["camp"] and me["pos"] == me["camp"]


func _ask_fell(cell: Vector2i, harvest: Dictionary) -> void:
	_pending_fell = cell
	_fell_dialog.dialog_text = _fell_warning(cell, harvest)
	_fell_dialog.popup_centered()


## Warnung vor dem Faellen: Einzelbaum, Waldbaum (waechst nach) oder letzter Baum des Waldes.
func _fell_warning(cell: Vector2i, harvest: Dictionary) -> String:
	if not Terrain.FOREST_KINDS.has(Session.map.kind_at(cell)):
		return "Der Baum ist danach für immer weg.\nTrotzdem fällen?"
	if harvest.get("regrow", false):
		return "Im Wald wächst der Baum in %d Runden nach,\nsolange der Wald nicht ganz abgeholzt ist.\nFällen?" % ResourceConfig.FOREST_REGROW_ROUNDS
	return "Achtung: Das ist der letzte Baum dieses Waldstücks!\nDanach wächst hier kein Wald mehr nach.\nTrotzdem fällen?"


## Schalter "Zug automatisch beenden": sind alle Schritte des eigenen Spielers
## verbraucht und ist keine Aktion mehr moeglich, endet der Zug von selbst,
## sobald die Figur angekommen ist.
func _maybe_auto_end(move: Dictionary, state: GameState) -> void:
	if not Hud.auto_end or move["type"] == GameRules.TYPE_END_TURN:
		return
	var player := state.current_player
	if int(move.get("player", -1)) != player or not Net.controls(player) or not _turn_used_up(state):
		return
	var token := [state.round_number, player]
	while _any_unit_moving():
		await get_tree().process_frame
	await get_tree().create_timer(0.5).timeout
	# Inzwischen nichts anderes passiert? (Zug schon beendet, anderer Spieler ...)
	var now := Session.state
	if [now.round_number, now.current_player] == token and _turn_used_up(now) and Hud.auto_end:
		Session.request_end_turn()


## Keine Schritte mehr und keine Aktion mehr hier oder nebenan moeglich?
func _turn_used_up(state: GameState) -> bool:
	var me := state.current()
	if me["steps_left"] > 0:
		return false
	if me["actions_left"] <= 0:
		return true
	var cells: Array = [me["pos"]] + Session.map.neighbors(me["pos"])
	for c in cells:
		for e in GameRules.actions_at(state, Session.map, Session.objects, state.current_player, c):
			if e["enabled"] and e["action"] != "walk" and e["action"] != "info":
				return false
	return true


func _any_unit_moving() -> bool:
	for agent in get_tree().get_nodes_in_group("hex_agents"):
		if agent.isMoving:
			return true
	return false


func _on_turn_started(player_index: int, state: GameState) -> void:
	# Kamera auf die Figur des Spielers setzen, der jetzt dran ist.
	var cell: Vector2i = state.players[player_index]["pos"]
	Camera.position = Session.terrain.to_global(Session.terrain.map_to_local(cell))


## Kamera weich zur Figur des aktiven Spielers fahren und den Zoom auf den
## Startwert zuruecksetzen (Button "Zur Figur" bzw. Leertaste/Pos1).
func focus_on_player() -> void:
	var target := _current_player_position()
	if _cam_tween:
		_cam_tween.kill()
	_cam_tween = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_cam_tween.tween_property(Camera, "position", target, 0.4)
	_cam_tween.tween_property(Camera, "zoom", _start_zoom, 0.4)


func _current_player_position() -> Vector2:
	# Die sichtbare Figur nehmen (laeuft sie gerade, dorthin, wo sie gerade ist).
	for agent in get_tree().get_nodes_in_group("hex_agents"):
		if agent.player_index == Net.viewer(Session.state):
			return agent.get_parent().global_position
	var cell: Vector2i = Session.state.players[Net.viewer(Session.state)]["pos"]
	return Session.terrain.to_global(Session.terrain.map_to_local(cell))

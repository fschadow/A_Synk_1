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
var tile_menu: TileMenu
var _hover_cell := Vector2i(-99999, -99999)


func _ready() -> void:
	_start_zoom = Camera.zoom
	Session.turn_started.connect(_on_turn_started)
	Hud.focus_requested.connect(focus_on_player)
	# Android-Zurueck-Taste fuehrt im Spiel ins Hauptmenue statt die App zu schliessen.
	get_tree().set_quit_on_go_back(false)
	_fell_dialog = ConfirmationDialog.new()
	_fell_dialog.title = "Baum fällen"
	_fell_dialog.dialog_text = "Der Baum ist danach für immer weg.\nTrotzdem fällen?"
	_fell_dialog.ok_button_text = "Fällen"
	_fell_dialog.cancel_button_text = "Abbrechen"
	_fell_dialog.confirmed.connect(func(): Session.request_action(_pending_fell, ResourceConfig.ACT_FELL))
	$CanvasLayer.add_child(_fell_dialog)
	village_view = VillageView.new()
	village_view.name = "VillageView"
	add_child(village_view)
	resource_pips = ResourcePips.new()
	resource_pips.name = "ResourcePips"
	add_child(resource_pips)
	Hud.ring_toggled.connect(resource_pips.set_show_ring)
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
		Glob.go_to_menu()


func _input(event: InputEvent) -> void:
	if Hud.is_blocking() or _fell_dialog.visible or _village_dialog.visible:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_SPACE, KEY_HOME]:
		focus_on_player()
		return
	if Input.is_action_just_pressed("MOUSE_BUTTON_LEFT") or (event is InputEventScreenTouch and event.pressed):
		StartMousPos = event.position
	if Input.is_action_just_released("MOUSE_BUTTON_LEFT") and StartMousPos.distance_to(event.position) < 10:
		_on_tap(event.position)
	else:
		Camera.moveCamera(event)
		if event is InputEventMouseMotion and event.button_mask == 0:
			_on_hover(event.position)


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
	# Tippen auf ein Tier-Dorf oeffnet den Dialog (egal welche Faehigkeit).
	for id in Session.objects.ids_at(cell):
		if WorldObjects.id_slot(id) == WorldObjects.SLOT_VILLAGE:
			_village_dialog.open(id)
			return
	var action: String = Glob.action_for(Glob.CurStatus)
	if action == ResourceConfig.ACT_COLLECT:
		_quick_collect(cell, screen_pos)
		return
	if action == ResourceConfig.ACT_FELL:
		# Erst pruefen, ob Faellen ueberhaupt ginge, dann nachfragen.
		var plan := GameRules.make_action_at(Session.state, Session.map, Session.objects, cell, action)
		if plan.has("error"):
			Session.move_rejected.emit(plan["error"])
			return
		_pending_fell = cell
		_fell_dialog.popup_centered()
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
	var entries := GameRules.actions_at(st, Session.map, Session.objects, who, cell)
	if entries.is_empty() and cell == st.players[who]["pos"]:
		return
	var title: String = Terrain.NAMES.get(Session.map.kind_at(cell), "")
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
		ResourceConfig.ACT_WALK:
			if not GameRules.make_move_to(Session.state, Session.map, cell).is_empty():
				Session.request_move_to(cell)
			else:
				Session.request_route(cell)
		ResourceConfig.ACT_FELL:
			_pending_fell = cell
			_fell_dialog.popup_centered()
		_:
			Session.request_action(cell, entry["action"], entry.get("item", ""))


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
		if agent.player_index == Session.state.current_player:
			return agent.get_parent().global_position
	var cell: Vector2i = Session.state.current()["pos"]
	return Session.terrain.to_global(Session.terrain.map_to_local(cell))

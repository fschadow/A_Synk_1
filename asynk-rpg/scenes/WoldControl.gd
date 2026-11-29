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
var fog: FogView
var camp_view: CampView
var weather_view: WeatherView
var _store_dialog: StoreDialog
var _sheet: CharacterSheet
var _trade: TradeDialog
var tile_info: TileInfoPanel
var overlay: ResourceOverlay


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
	overlay = ResourceOverlay.new()
	overlay.name = "ResourceOverlay"
	Session.terrain.get_parent().add_child.call_deferred(overlay)
	overlay.setup(Session, fog)
	Hud.overlay_requested.connect(func(): overlay.toggle())
	_village_dialog = VillageDialog.new()
	_village_dialog.name = "VillageDialog"
	$CanvasLayer.add_child(_village_dialog)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		Glob.go_to_menu()


func _input(event: InputEvent) -> void:
	if Hud.is_blocking() or _fell_dialog.visible or _village_dialog.visible or _store_dialog.visible or _sheet.visible or _trade.visible:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_SPACE, KEY_HOME]:
		focus_on_player()
		return
	# Am PC: Feld unter der Maus im Info-Fenster zeigen
	if event is InputEventMouseMotion and not Ui.covers(event.position) and not Hud.covers(event.position):
		tile_info.show_cell(_cell_at(event.position))
	if Input.is_action_just_pressed("MOUSE_BUTTON_LEFT") or (event is InputEventScreenTouch and event.pressed):
		StartMousPos = event.position
	if Input.is_action_just_released("MOUSE_BUTTON_LEFT") and StartMousPos.distance_to(event.position) < 10:
		_on_tap(event.position)
	else:
		Camera.moveCamera(event)


func _on_tap(screen_pos: Vector2) -> void:
	if Ui.covers(screen_pos) or Hud.covers(screen_pos) or _any_unit_moving():
		return
	var cell := _cell_at(screen_pos)
	tile_info.show_cell(cell)
	# Tippen auf ein Tier-Dorf oeffnet den Dialog (egal welche Faehigkeit).
	for id in Session.objects.ids_at(cell):
		if WorldObjects.id_slot(id) == WorldObjects.SLOT_VILLAGE and not fog.is_fogged(Session.state, cell):
			_village_dialog.open(id)
			return
	var action: String = Glob.action_for(Glob.CurStatus)
	# Mit "Laufen" im eigenen Lager stehend aufs Lager tippen: Lager oeffnen.
	var me := Session.state.current()
	if action == ResourceConfig.ACT_WALK and cell == me["camp"] and me["pos"] == me["camp"] 			and Net.controls(Session.state.current_player):
		_store_dialog.open()
		return
	if action == ResourceConfig.ACT_FELL:
		# Erst pruefen, ob Faellen ueberhaupt ginge, dann nachfragen.
		var plan := GameRules.make_action_at(Session.state, Session.map, Session.objects, cell, action)
		if plan.has("error"):
			Session.move_rejected.emit(plan["error"])
			return
		_pending_fell = cell
		_fell_dialog.dialog_text = _fell_warning(cell, plan["moves"][-1])
		_fell_dialog.popup_centered()
		return
	Session.request_action(cell, action)


func _cell_at(screen_pos: Vector2) -> Vector2i:
	var world_pos := get_canvas_transform().affine_inverse() * screen_pos
	return Session.terrain.local_to_map(Session.terrain.to_local(world_pos))


## Warnung vor dem Faellen: Einzelbaum, Waldbaum (waechst nach) oder letzter Baum des Waldes.
func _fell_warning(cell: Vector2i, harvest: Dictionary) -> String:
	if not Terrain.FOREST_KINDS.has(Session.map.kind_at(cell)):
		return "Der Baum ist danach für immer weg.
Trotzdem fällen?"
	if harvest.get("regrow", false):
		return "Im Wald wächst der Baum in %d Runden nach,
solange der Wald nicht ganz abgeholzt ist.
Fällen?" % ResourceConfig.FOREST_REGROW_ROUNDS
	return "Achtung: Das ist der letzte Baum dieses Waldstücks!
Danach wächst hier kein Wald mehr nach.
Trotzdem fällen?"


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

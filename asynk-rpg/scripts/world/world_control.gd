extends Node2D
## Eingabe fuer die Spielwelt: Ziehen/Zoomen bewegt die Kamera, ein kurzer
## Klick/Tipp auf ein Feld oeffnet das Kontextmenue (TileMenu) mit allen
## Aktionen dort; die Wahl geht an die GameSession.

@onready var Camera := %Camera2D
@onready var Session: GameSession = %GameSession
@onready var Hud := %TurnHud
var StartMousPos: Vector2
var _fell_dialog: ConfirmationDialog
var _quit_dialog: ConfirmationDialog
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
var event_log: EventLog
var toast: Toast
var hover_tip: HoverTip
var enemy_view: EnemyView
var reach_view: ReachView
var bridge_view: BridgeView
var _tap_armed := false
var _press_ms := 0
## Begann der laufende Druck mit dem Finger (nicht mit der Maus)?
var _touch_press := false
var _pointer := Vector2.ZERO
var _last_tap_ms := 0
var _last_tap_cell := Vector2i(2147483647, 0)
var _last_tap_pos := Vector2.ZERO
## Dorf, dessen Dialog bei Ankunft am Nachbarfeld aufgehen soll ("" = keins).
var _pending_village := ""
const LONG_PRESS_MS := 550
const DOUBLE_TAP_MS := 400
## Begann der letzte Druck/Finger auf der Karte (nicht auf einem Menue)?
var _press_on_world := false


func _ready() -> void:
	_start_zoom = Camera.zoom
	Session.turn_started.connect(_on_turn_started)
	Hud.focus_requested.connect(focus_on_player)
	Session.move_applied.connect(_maybe_auto_end)
	Session.move_applied.connect(_check_pending_village)
	Session.turn_started.connect(func(_p, _s): _pending_village = "")
	# Jede Ablehnung ("geht nicht") mit kurzem Ton und als Toast (der Hinweis im Seitenmenue entfaellt dafuer).
	Session.move_rejected.connect(func(_r): Sfx.play("error"))
	# Android-Zurueck-Taste fuehrt im Spiel ins Hauptmenue statt die App zu schliessen.
	get_tree().set_quit_on_go_back(false)
	_fell_dialog = ConfirmationDialog.new()
	_fell_dialog.title = "Baum fällen"
	_fell_dialog.dialog_text = "Der Baum ist danach für immer weg.\nTrotzdem fällen?"
	_fell_dialog.ok_button_text = "Fällen"
	_fell_dialog.cancel_button_text = "Abbrechen"
	_fell_dialog.confirmed.connect(func(): Session.request_action(_pending_fell, ResourceConfig.ACT_FELL))
	$CanvasLayer.add_child(_fell_dialog)
	_dialog_buttons(_fell_dialog, "Fällen", "Abbrechen")
	_quit_dialog = ConfirmationDialog.new()
	_quit_dialog.title = "Spiel verlassen?"
	_quit_dialog.dialog_text = "Zurück ins Hauptmenü?\nDer Spielstand wird gespeichert."
	_quit_dialog.ok_button_text = "Verlassen"
	_quit_dialog.cancel_button_text = "Weiterspielen"
	_quit_dialog.confirmed.connect(_quit_now)
	$CanvasLayer.add_child(_quit_dialog)
	_dialog_buttons(_quit_dialog, "Verlassen", "Weiterspielen")
	Hud.menu_requested.connect(ask_quit)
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
	# Kindermodus: Handel, Team und Charakterblatt bleiben zu (Knoepfe sind aus).
	Hud.trade_requested.connect(func():
		if not Anzeige.kinder:
			_trade.open())
	_team = TeamDialog.new()
	_team.name = "TeamDialog"
	$CanvasLayer.add_child(_team)
	Hud.team_requested.connect(func():
		if not Anzeige.kinder:
			_team.open())
	tile_info = TileInfoPanel.new()
	tile_info.name = "TileInfo"
	$CanvasLayer.add_child(tile_info)
	_sheet = CharacterSheet.new()
	_sheet.name = "CharacterSheet"
	$CanvasLayer.add_child(_sheet)
	Hud.sheet_requested.connect(func():
		if not Anzeige.kinder:
			_sheet.open())
	Anzeige.changed.connect(_close_expert_dialogs)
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
	event_log = EventLog.new()
	event_log.name = "EventLog"
	$CanvasLayer.add_child(event_log)
	event_log.wait_while = func(): return Hud.is_blocking()
	event_log.setup(Session)
	toast = Toast.new()
	toast.name = "Toast"
	$CanvasLayer.add_child(toast)
	Session.move_rejected.connect(toast.push)
	Session.move_applied.connect(_toast_move)
	hover_tip = HoverTip.new()
	hover_tip.name = "HoverTip"
	$CanvasLayer.add_child(hover_tip)
	reach_view = ReachView.new()
	reach_view.name = "ReachView"
	add_child(reach_view)
	enemy_view = EnemyView.new()
	enemy_view.name = "EnemyView"
	add_child(enemy_view)
	bridge_view = BridgeView.new()
	bridge_view.name = "BridgeView"
	add_child(bridge_view)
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
	tile_menu.refused.connect(_refuse)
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
		handle_back()


## ESC (PC) bzw. Zurueck-Taste (Android): zuerst das oberste offene Fenster
## schliessen, ist keins offen, fragen, ob man das Spiel verlassen will.
func handle_back() -> void:
	if _quit_dialog.visible:
		_quit_dialog.hide()
	elif _fell_dialog.visible:
		_fell_dialog.hide()
	elif Hud.is_settings_open():
		Hud.close_settings()
	elif _village_dialog.visible:
		_village_dialog.close()
	elif _store_dialog.visible:
		_store_dialog.close()
	elif _sheet.visible or _trade.visible or _team.visible:
		_sheet.visible = false
		_trade.visible = false
		_team.visible = false
	elif tile_menu.visible:
		tile_menu.close()
		path_preview.clear()
	elif tile_info.visible:
		tile_info.hide_info()
	elif event_log.visible:
		event_log.dismiss()
	elif Hud.is_blocking():
		return  # "Gerät weitergeben" / Spielende: hier nicht verlassen
	else:
		ask_quit()


## "Spiel verlassen?" – bei Ja wird gespeichert und ins Hauptmenue gewechselt.
func ask_quit() -> void:
	Sfx.play("menu_open")
	_style_dialog(_quit_dialog, "Spiel verlassen?", "Zurück ins Hauptmenü?\nDer Spielstand wird gespeichert.",
		["ui_beenden", "ui_menue"])
	_quit_dialog.popup_centered()


## Ja/Nein-Knoepfe eines Dialogs: im Bild-Modus Haken und Kreuz (Text als Tooltip).
func _dialog_buttons(dlg: ConfirmationDialog, ok_text: String, cancel_text: String) -> void:
	Anzeige.apply(dlg.get_ok_button(), "st_ok", ok_text, 40)
	Anzeige.apply(dlg.get_cancel_button(), "st_nein", cancel_text, 40)
	var apply_size := func():
		# Knoepfe ausdruecklich nachziehen (verlaesst sich nicht auf den Selbst-Hook von apply).
		Anzeige.retext(dlg.get_ok_button(), ok_text)
		Anzeige.retext(dlg.get_cancel_button(), cancel_text)
		var big := Vector2(110, 60) if Anzeige.shows_icon() else Vector2.ZERO
		dlg.get_ok_button().custom_minimum_size = big
		dlg.get_cancel_button().custom_minimum_size = big
	apply_size.call()
	Anzeige.changed.connect(apply_size)
	dlg.tree_exiting.connect(func():
		if Anzeige.changed.is_connected(apply_size):
			Anzeige.changed.disconnect(apply_size))


## Dialoginhalt nach Anzeige-Modus: Text (wie bisher), Bildreihe oder beides.
func _style_dialog(dlg: ConfirmationDialog, title: String, text: String, icons: Array) -> void:
	dlg.title = title if Anzeige.shows_text() else ""
	dlg.dialog_text = text if Anzeige.shows_text() else ""
	var pics: HBoxContainer = dlg.get_meta("pics") if dlg.has_meta("pics") else null
	if pics == null:
		pics = HBoxContainer.new()
		pics.alignment = BoxContainer.ALIGNMENT_CENTER
		pics.add_theme_constant_override("separation", 10)
		dlg.set_meta("pics", pics)
		dlg.add_child(pics)
	for c in pics.get_children():
		pics.remove_child(c)
		c.queue_free()
	pics.visible = Anzeige.shows_icon()
	if Anzeige.shows_icon():
		pics.tooltip_text = text
		for e in icons:
			if e is Array:
				pics.add_child(Anzeige.count(str(e[0]), int(e[1]), str(e[0]), 44, 28))
			elif Icons.has(str(e)):
				pics.add_child(Toast.icon_rect(str(e), 56))


func _quit_now() -> void:
	Session.save_now()
	Glob.go_to_menu()


## Tastenkuerzel am PC (stehen auch an den Knoepfen im Seitenmenue).
func _shortcut(keycode: Key) -> bool:
	match keycode:
		KEY_E:
			if Session.state and Net.controls(Session.state.current_player):
				Session.request_end_turn()
			return true
		KEY_I:
			if not Anzeige.kinder:
				_sheet.open()
			return true
		KEY_L:
			if _at_own_camp(Session.state.players[Net.viewer(Session.state)]["camp"]):
				_store_dialog.open()
			else:
				Session.move_rejected.emit("Das Lager öffnet sich nur, wenn du in deinem Lager stehst.")
			return true
	return false


## Kindermodus eingeschaltet: offene Experten-Fenster schliessen.
func _close_expert_dialogs() -> void:
	if Anzeige.kinder:
		_sheet.visible = false
		_trade.visible = false
		_team.visible = false


func _blocked() -> bool:
	return Hud.is_blocking() or _fell_dialog.visible or _village_dialog.visible or _store_dialog.visible \
			or _sheet.visible or _trade.visible or _team.visible


## Sieht jedes Ereignis zuerst (vor den Menues): Finger zaehlen und merken,
## dass ein Druck begonnen hat. Ob er auf der Karte begann, entscheidet sich in
## _unhandled_input: dort kommt er nur an, wenn kein Menue/Panel ihn abfing.
func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		handle_back()
		return
	Camera.track_touch(event)
	if event is InputEventScreenTouch and event.index == 0 and event.pressed:
		_touch_press = true
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		# Nachgebildete Maus-Ereignisse (Finger) tragen die Emulations-Geraete-ID.
		_touch_press = event.device == InputEvent.DEVICE_ID_EMULATION
	if _press_phase(event) == 1:
		_press_on_world = false


## Eingaben, die keine Oberflaeche abgefangen hat: Karte bewegen, Feld antippen.
## Mausrad oder Wischen ueber einem Menue kommen hier gar nicht erst an.
func _unhandled_input(event: InputEvent) -> void:
	if _press_phase(event) == 1:
		_press_on_world = true
	if _blocked():
		return
	# Mausrad geht in Godot durch Knoepfe/Panels hindurch: ueber einem Menue nicht zoomen.
	if event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] 			and _over_ui():
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_SPACE, KEY_HOME]:
		focus_on_player()
		return
	if event is InputEventKey and event.pressed and not event.echo and not event.ctrl_pressed \
			and Session.state != null and _shortcut(event.keycode):
		return
	# Rechtsklick (PC): Feldinfo direkt am Feld
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed \
			and not Hud.covers(event.position):
		show_info_at(event.position)
		return
	if event is InputEventMouseMotion or event is InputEventScreenDrag:
		_pointer = event.position
	if event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION:
		_update_hover(event.position)
	# Tippen/Klicken: genau ein Ereignis je Tipp auswerten. Am Handy kommen ein
	# Touch- und ein nachgebildetes Maus-Ereignis im selben Frame; frueher wurde
	# der Tipp darum doppelt gezaehlt und das Feldmenue gleich wieder geschlossen.
	var tap := _tap_phase(event)
	if tap == 1:
		StartMousPos = event.position
		_pointer = event.position
		_tap_armed = true
		_press_ms = Time.get_ticks_msec()
		hover_tip.hide_tip()
	if tap == -1 and _tap_armed and _press_on_world and StartMousPos.distance_to(event.position) < _tap_slop():
		_tap_armed = false
		_on_tap(event.position)
	else:
		if tap == -1:
			_tap_armed = false
		Camera.moveCamera(event, _press_on_world)


## Schwebetext: Feldname, wenn die Maus ueber einem Feld mit Aktionen steht.
func _update_hover(screen_pos: Vector2) -> void:
	var st := Session.state
	if st == null or Hud.covers(screen_pos) or tile_menu.visible or event_log.visible:
		hover_tip.hide_tip()
		return
	var cell := _screen_to_cell(screen_pos)
	if cell == hover_tip._cell and hover_tip.visible:
		hover_tip.show_for(cell, hover_tip.text, screen_pos)
		return
	hover_tip.show_for(cell, tip_text(cell), screen_pos)


## Text des Schwebetexts fuer ein Feld ("" = keiner; im Nebel nie).
func tip_text(cell: Vector2i) -> String:
	var st := Session.state
	if st == null or Session.map == null:
		return ""
	var text := ""
	if Session.map.is_walkable(cell) and not fog.is_fogged(st, cell):
		var enemy := Combat.enemy_at(st, cell)
		if enemy != "":
			text = Combat.info(str(st.gegner[enemy]["kind"])).get("name", "Gegner")
		else:
			var who := ResourcePips.viewer(st)
			for e in GameRules.actions_at(st, Session.map, Session.objects, who, cell):
				if e["action"] != ResourceConfig.ACT_WALK and e["action"] != "info":
					text = Terrain.NAMES.get(Session.map.kind_at(cell), "")
					break
	return text


## Erfolgs-Kurzmeldungen fuer Zuege der Spieler an diesem Geraet.
func _toast_move(move: Dictionary, state: GameState) -> void:
	var p := int(move.get("player", -1))
	if p < 0 or p >= state.players.size() or not Net.controls(p):
		return
	var who: String = state.players[p]["name"]
	# Zweites Argument: Symbolkette fuer den Bild-Modus (Text-Modus zeigt den Satz).
	match str(move.get("type", "")):
		GameRules.TYPE_BUILD:
			var b := str(move.get("building", ""))
			toast.push("Gebaut: %s" % Buildings.info(b).get("name", ""), ["st_ok", "tool_hammer", Icons.building(b)])
		GameRules.TYPE_CRAFT:
			if move.has("vehicle"):
				var v := str(move["vehicle"])
				toast.push("Gebaut: %s" % Vehicles.info(v).get("name", ""), ["st_ok", "tool_hammer", Icons.vehicle(v)])
			elif move.has("gear"):
				var g := str(move["gear"])
				toast.push("Hergestellt: %s" % Equipment.info(g).get("name", ""), ["st_ok", "akt_herstellen", Icons.craft(g)])
			else:
				var t := str(move.get("tool", ""))
				toast.push("Hergestellt: %s" % Crafting.info(t).get("name", ""), ["st_ok", "akt_herstellen", Icons.craft(t)])
		GameRules.TYPE_VORRAT:
			var item := str(move.get("item", ""))
			var amount := int(move.get("amount", 0))
			toast.push("Eingelagert: %s" % Villages.items_text({item: amount}),
				["st_ok", "akt_einlagern", [Icons.item(item), amount]])
		Combat.TYPE_ATTACK:
			var t := Combat.result_text(move)
			if t != "":
				toast.push("%s %s" % [who, t], _attack_icons(move.get("kampf", {})))


## Symbolkette zu einem Kampfergebnis: Angriff, Gegner, Treffer/Fehlschlag, Folgen.
func _attack_icons(r: Dictionary) -> Array:
	var out: Array = ["akt_angreifen", Icons.enemy(str(r.get("kind", "")))]
	out.append("st_ok" if r.get("treffer", false) else "st_nein")
	if r.get("gegen_treffer", false):
		out.append("st_herz_leer")
	if r.get("gegner_besiegt", false):
		out.append("st_stern")
	if r.get("spieler_besiegt", false):
		out.append("st_warnung")
	return out


## Liegt die Maus gerade ueber einem Menue/Panel (das Mausereignisse annimmt)?
func _over_ui() -> bool:
	return get_viewport().gui_get_hovered_control() != null


## Wie _tap_phase, aber ohne Nebenwirkung: 1 = erster Finger/linke Taste unten.
## Mit Maus-Nachbildung zaehlt nur das Maus-Ereignis (das Touch-Ereignis faengt
## kein Menue ab und darf den Druck darum nicht als "auf der Karte" werten).
func _press_phase(event: InputEvent) -> int:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		return 1 if event.pressed else -1
	if event is InputEventScreenTouch and event.index == 0 \
			and not ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch", true):
		return 1 if event.pressed else -1
	return 0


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


## Langes Druecken (Handy, auch Maus): Feldinfo statt Feldmenue.
func _process(_delta: float) -> void:
	if not _tap_armed or not _press_on_world or _blocked():
		return
	if StartMousPos.distance_to(_pointer) >= _tap_slop():
		return
	if Time.get_ticks_msec() - _press_ms >= LONG_PRESS_MS:
		_tap_armed = false  # das Loslassen oeffnet dann kein Menue mehr
		show_info_at(StartMousPos)
		if _touch_press:
			# Am Handy gibt es kein Mausover: das Tipp-Feld kommt per langem Druck,
			# unter den Finger versetzt (die Feldinfo steht darueber).
			var cell := _screen_to_cell(StartMousPos)
			hover_tip.show_for(cell, tip_text(cell), StartMousPos + Vector2(0, 40))


## Feldinfo zum Feld unter diesem Bildschirmpunkt zeigen.
func show_info_at(screen_pos: Vector2) -> void:
	tile_menu.close()
	path_preview.clear()
	tile_info.show_at(_screen_to_cell(screen_pos), screen_pos)


func _on_tap(screen_pos: Vector2) -> void:
	var cell := _screen_to_cell(screen_pos)
	var now := Time.get_ticks_msec()
	# Doppelklick/Doppeltipp aufs selbe Feld: direkt hinlaufen (bzw. Dorf besuchen).
	if now - _last_tap_ms <= DOUBLE_TAP_MS and cell == _last_tap_cell \
			and tile_menu.visible and tile_menu.cell == cell \
			and screen_pos.distance_to(_last_tap_pos) < _tap_slop() * 3.0:
		_last_tap_ms = 0
		tile_menu.close()
		path_preview.clear()
		quick_go(cell)
		return
	_last_tap_ms = now
	_last_tap_cell = cell
	_last_tap_pos = screen_pos
	tile_info.hide_info()
	if tile_menu.covers(screen_pos):
		return
	if tile_menu.visible:
		# Tipp neben das Menue schliesst es nur.
		tile_menu.close()
		path_preview.clear()
		return
	if Hud.covers(screen_pos) or _any_unit_moving():
		return
	open_tile_menu(_screen_to_cell(screen_pos), screen_pos)


## Auswahl-Modus: Kontextmenue mit allen Aktionen auf dem Feld.
func open_tile_menu(cell: Vector2i, screen_pos: Vector2) -> void:
	var st := Session.state
	if st == null:
		return
	var who := ResourcePips.viewer(st)
	var entries: Array = []
	if fog.is_fogged(st, cell):
		# Im Nebel weiss man nicht, was dort ist: nur hinlaufen.
		for e in GameRules.actions_at(st, Session.map, null, who, cell):
			entries.append(e)
	else:
		entries = GameRules.actions_at(st, Session.map, Session.objects, who, cell)
	# Nicht begehbare Felder (z. B. Tier-Dorf) nur, wenn es dort etwas zu tun gibt.
	if entries.is_empty() and not Session.map.is_walkable(cell):
		return
	if _at_own_camp(cell):
		entries.push_front({"id": "store", "action": "store", "item": "", "target": "",
			"text": Hud.key_hint("Lager öffnen", "L"), "enabled": true, "reason": ""})
	entries.append({"id": "info", "action": "info", "item": "", "target": "",
		"text": "Info zum Feld", "enabled": true, "reason": ""})
	var foggy := fog.is_fogged(st, cell)
	var title: String = "Nebel" if foggy else Terrain.NAMES.get(Session.map.kind_at(cell), "")
	var title_icon := "wetter_fog" if foggy else Icons.terrain(Session.map.kind_at(cell))
	tile_menu.open(entries, cell, screen_pos, title, title_icon)
	if who == st.current_player and Session.map.is_walkable(cell) and cell != st.current()["pos"]:
		path_preview.show_route(cell)


func _on_menu_chosen(entry: Dictionary, cell: Vector2i) -> void:
	path_preview.clear()
	match entry["action"]:
		"village":
			visit_village(entry["target"])
		"info":
			tile_info.show_at(cell, tile_menu.position)
		"store":
			_store_dialog.open()
		"build":
			Session.request_build(entry["target"])
		"craft":
			Session.request_craft(entry["target"], entry.get("item", "tool"))
		"vorrat":
			Session.request_vorrat(entry["target"], entry["item"], int(entry["amount"]))
		"project":
			Session.request_project(entry["target"], entry["item"], int(entry["amount"]), str(entry.get("project", "")))
		Combat.TYPE_ATTACK:
			Session.request_attack(entry["target"])
		ResourceConfig.ACT_WALK:
			walk_to(cell)
		ResourceConfig.ACT_FELL:
			var plan := GameRules.make_action_at(Session.state, Session.map, Session.objects, cell, ResourceConfig.ACT_FELL)
			if plan.has("error"):
				Session.move_rejected.emit(plan["error"])
			else:
				_ask_fell(cell, plan["moves"][-1])
		_:
			Session.request_action(cell, entry["action"], entry.get("item", ""))


## Doppelklick: auf ein Dorf -> besuchen, sonst direkt hinlaufen (auch ueber
## mehrere Runden als Route).
func quick_go(cell: Vector2i) -> void:
	var st := Session.state
	if st == null or _any_unit_moving():
		return
	if not fog.is_fogged(st, cell):
		for id in Session.objects.ids_at(cell):
			if Villages.is_village(Session.objects.kind(id)):
				visit_village(id)
				return
	if not Net.controls(st.current_player) or Net.viewer(st) != st.current_player:
		_refuse("%s ist dran" % st.current()["name"])
		return
	if cell == st.current()["pos"] or not Session.map.is_walkable(cell):
		_refuse("Dorthin kann man nicht laufen")
		return
	path_preview.show_route(cell)
	walk_to(cell)
	get_tree().create_timer(0.6).timeout.connect(path_preview.clear)


func walk_to(cell: Vector2i) -> void:
	if not GameRules.make_move_to(Session.state, Session.map, cell).is_empty():
		Session.request_move_to(cell)
	else:
		Session.request_route(cell)


## Dorf besuchen: steht man daneben, geht der Dialog auf. Sonst laeuft die
## Figur zum naechsten Nachbarfeld und der Dialog oeffnet sich bei Ankunft;
## ist das Dorf diese Runde nicht erreichbar, wird es als Ziel gemerkt.
func visit_village(id: String) -> void:
	var st := Session.state
	var spots := GameRules.work_cells(st, Session.map, id)
	var me := st.current()
	var mine := Net.controls(st.current_player) and Net.viewer(st) == st.current_player
	if not mine or spots.has(me["pos"]):
		_open_village(id)
		return
	var best := {}
	var best_cell := Vector2i.ZERO
	for spot in spots:
		var w := GameRules.make_move_to(st, Session.map, spot)
		if not w.is_empty() and (best.is_empty() or w["cost"] < best["cost"]):
			best = w
			best_cell = spot
	if not best.is_empty():
		_pending_village = id
		Session.request_move_to(best_cell)
		return
	var turns := 0
	for spot in spots:
		var plan := GameRules.plan_route(st, Session.map, st.current_player, spot)
		if not plan.is_empty() and (turns == 0 or plan["turns"] < turns):
			turns = plan["turns"]
			best_cell = spot
	if turns == 0:
		_refuse("Das Dorf ist nicht erreichbar")
	elif Session.request_route(best_cell):
		Hud.show_hint("Das Dorf ist %d Runden entfernt – Weg gemerkt." % turns, 4.0)


func _open_village(id: String) -> void:
	_pending_village = ""
	Sfx.play("village")
	_village_dialog.open(id)


## Nach dem Hinlaufen: angekommen neben dem gemerkten Dorf? Dann Dialog auf.
func _check_pending_village(move: Dictionary, state: GameState) -> void:
	if _pending_village == "" or int(move.get("player", -1)) != state.current_player:
		return
	var id := _pending_village
	if not GameRules.work_cells(state, Session.map, id).has(state.current()["pos"]):
		return
	_pending_village = ""
	while _any_unit_moving():
		await get_tree().process_frame
	if Session.state.current_player == state.current_player:
		_open_village(id)


func _refuse(reason: String) -> void:
	Session.move_rejected.emit(reason)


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
	_style_dialog(_fell_dialog, "Baum fällen", _fell_warning(cell, harvest), _fell_icons(cell, harvest))
	_fell_dialog.popup_centered()


## Bilder zur Faell-Warnung: Axt, Baum, dann "fuer immer weg" (Kreuz), "waechst nach"
## (Mond je Runde) oder "letzter Baum" (Warnzeichen + Kreuz).
func _fell_icons(cell: Vector2i, harvest: Dictionary) -> Array:
	var tree := "ort_tree_apple"
	for id in Session.objects.ids_at(cell):
		if ResourceConfig.is_tree(Session.objects.kind(id)):
			tree = Icons.place(Session.objects.kind(id))
			break
	var out: Array = ["akt_faellen", tree]
	if not Terrain.FOREST_KINDS.has(Session.map.kind_at(cell)):
		out.append("st_nein")
	elif harvest.get("regrow", false):
		out.append(["st_mond", ResourceConfig.FOREST_REGROW_ROUNDS])
	else:
		out.append_array(["st_warnung", "st_nein"])
	return out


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
	var target: Vector2 = Session.terrain.to_global(Session.terrain.map_to_local(cell))
	if _cam_tween:
		_cam_tween.kill()
	# Am eigenen Geraet weich hingleiten (0,6 s), sonst (fremder Zug) sofort.
	if Net.controls(player_index) and Camera.is_inside_tree() and Camera.position.distance_to(target) > 1.0 \
			and state.round_number > 0 and state.history.size() > 0:
		_cam_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_cam_tween.tween_property(Camera, "position", target, 0.6)
	else:
		Camera.position = target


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

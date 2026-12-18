extends Node
## Prueft jede Oberflaeche bei kleinen Bildschirmen: Alles Sichtbare muss im
## Bild liegen; was nicht passt, muss in einem Scrollbereich stecken.
## Groessen = kleinster sichtbarer Bereich (UiScale.MIN_SHORT x MIN_LONG bei
## 150 % eigener Stufe), quer und hochkant.
## Ausfuehren mit:
##   godot --headless --path asynk-rpg res://tests/test_ui_fit.tscn

const SIZES := [Vector2i(533, 360), Vector2i(360, 533), Vector2i(1280, 720)]

var _failures := 0


func check(cond: bool, what: String) -> void:
	if not cond:
		_failures += 1
		printerr("FEHLER: ", what)


func _ready() -> void:
	Anzeige.mode = Anzeige.TEXT  # Tests pruefen die Texte; Bildmodus hat test_anzeige
	_run.call_deferred()


## Sichtbaren Bereich auf genau w x h Basis-Pixel setzen (wie UiScale).
func _set_screen(sz: Vector2i) -> void:
	var root := get_tree().root
	root.size = sz
	var base := Vector2(root.content_scale_size)
	var auto := minf(sz.x / base.x, sz.y / base.y)
	root.content_scale_factor = 1.0 / auto
	for i in 4:
		await get_tree().process_frame


func _in_scroll(c: Node) -> bool:
	var p := c.get_parent()
	while p:
		if p is ScrollContainer:
			return true
		p = p.get_parent()
	return false


## Alles Sichtbare unter node (ausser Scroll-Inhalt) liegt im Bild.
func _fits(node: Node, what: String) -> void:
	var vp := get_tree().root.get_visible_rect().grow(1.0)
	var bad := []
	var shown := 0
	for c in node.find_children("*", "Control", true, false):
		if c is Button and c.is_visible_in_tree():
			shown += 1
		if not c.is_visible_in_tree() or _in_scroll(c):
			continue
		if not vp.encloses(c.get_global_rect()):
			bad.append("%s %s" % [c.name if c.name != "" else c.get_class(), c.get_global_rect()])
	check(shown > 0, "%s: keine sichtbaren Knoepfe" % what)
	check(bad.is_empty(), "%s passt nicht (%s): %s" % [what, vp.size, ", ".join(bad.slice(0, 4))])


## Fuer jede Groesse: prepare aufrufen (oeffnet die Oberflaeche), dann pruefen.
func _each_size(node: Node, what: String, prepare := Callable()) -> void:
	for sz in SIZES:
		await _set_screen(sz)
		if prepare.is_valid():
			prepare.call()
			for i in 3:
				await get_tree().process_frame
		_fits(node, "%s bei %dx%d" % [what, sz.x, sz.y])


func _wait_for_scene(path: String) -> Node:
	for i in 60:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		if cur and cur.scene_file_path == path:
			for j in 3:
				await get_tree().process_frame
			return cur
	return null


func _run() -> void:
	get_tree().current_scene = null
	SaveStore.dir = "user://test_saves_fit"
	SaveStore.clear_all()

	# --- Hauptmenue: Hauptseite, Einstellungen, Meldung ---
	get_tree().change_scene_to_file(Glob.MENU_SCENE)
	var menu := await _wait_for_scene(Glob.MENU_SCENE)
	await _each_size(menu, "Hauptmenü", func(): menu._show_main())
	await _each_size(menu, "Einstellungen", func(): menu._show_settings())
	await _each_size(menu, "Meldung", func(): menu._show_info("Test", "Zeile\nZeile\nZeile\nZeile"))

	# --- Drive: Startseite, Lobby des Hosts, Warten auf den Host ---
	Drive.use_backend(DriveLocalBackend.new("user://test_drive_fit"))
	Glob.open_game_menu(Glob.MENU_DRIVE)
	var dmenu := await _wait_for_scene(Glob.LAN_SCENE)
	var drive: DriveMenu = dmenu._drive
	check(drive.page.visible, "Drive-Seite offen")
	await _each_size(dmenu, "Drive-Seite")
	await drive._on_host()
	check(Drive.is_host() and dmenu._lobby_page.visible and drive.lobby_box.visible, "Drive-Lobby mit Einladungscode")
	check(drive._invite_show.text == Drive.invite_code() and Drive.invite_code() != "", "Einladungscode angezeigt")
	await _each_size(dmenu, "Drive-Lobby")
	dmenu._back()
	check(not Drive.is_active() and drive.page.visible, "Zurück aus der Drive-Lobby")
	Net.save_setting(Drive.JOIN_SETTING, {"game_file": "x", "my_file": "abc", "game": "g", "host": "Hanna", "backend": "local"})
	drive.open_page()
	check(drive.wait_page.visible and drive._answer_edit.text == "abc", "Warteseite mit Antwortcode")
	await _each_size(dmenu, "Drive-Warteseite")
	Drive.cancel_join()
	Drive.use_backend(null)

	# --- Lobby mit vielen Spielern ---
	Glob.open_game_menu(Glob.MENU_NEW)
	var lobby := await _wait_for_scene(Glob.LAN_SCENE)
	for i in 7:
		Net.add_local_player("P%d" % i)
	await _each_size(lobby, "Lobby (8 Spieler)")
	while Net.players().size() > 2:
		Net.remove_player(Net.players().size() - 1)
	for b in lobby.find_children("*", "Button", true, false):
		if b.text == "Spiel starten":
			b.pressed.emit()
			break

	# --- Im Spiel: Seitenmenue, Einstellungen, Dialoge ---
	var game := await _wait_for_scene(Glob.GAME_SCENE)
	check(game != null, "Spielszene wurde nicht geladen")
	if game:
		var hud = game.Hud
		await _each_size(game, "Seitenmenü")
		await _each_size(game, "Einstellungen im Spiel", func(): hud.open_settings())
		check(hud.is_settings_open() and hud.is_blocking(), "Einstellungen im Spiel offen und blockieren die Karte")
		hud.close_settings()
		for d in [game._sheet, game._trade, game._team, game._store_dialog]:
			await _each_size(game, d.name, func(): d.open())
			d.visible = false
		var session := get_tree().get_first_node_in_group(GameSession.GROUP) as GameSession
		if session and not session.state.villages.is_empty():
			var vid: String = session.state.villages.keys()[0]
			await _each_size(game, "Dorf", func(): game._village_dialog.open(vid))
			game._village_dialog.close()
		var many := []
		for i in 14:
			many.append({"id": "x%d" % i, "text": "Aktion %d" % i, "enabled": i % 2 == 0, "reason": "Grund"})
		await _each_size(game, "Feldmenü (14 Einträge)", func(): game.tile_menu.open(many, Vector2i.ZERO, Vector2(500, 300), "Feld"))
		game.tile_menu.close()

	await _set_screen(Vector2i(1280, 720))
	Net.leave()
	SaveStore.clear_all()
	if get_tree().current_scene:
		get_tree().current_scene.queue_free()
		await get_tree().process_frame
	print("UI-Groessen-Test: ", "OK" if _failures == 0 else "%d Fehler" % _failures)
	await _release_sounds()
	get_tree().quit(0 if _failures == 0 else 1)


## Alle Abspieler stoppen und Klang-Cache leeren, sonst meldet Godot beim Beenden
## "resources still in use" (laufende AudioStreamPlayback halten die WAVs fest).
## Der Audio-Thread braucht einen Moment, bis er das Stoppen verarbeitet hat.
func _release_sounds() -> void:
	var players := get_tree().root.find_children("*", "AudioStreamPlayer", true, false)
	for p in players:
		p.stop()
		p.stream = null
	await get_tree().create_timer(0.3).timeout
	for p in Sfx._players:
		if is_instance_valid(p):
			p.free()
	Sfx._players.clear()
	Sfx._streams.clear()

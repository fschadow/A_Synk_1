extends Node
## Integrationstest fuer Menue, lokale Lobby und Spielstaende:
## Menue -> Neues Spiel (Lobby: Mensch + Hotseat-Spieler + KI) -> Spiel, die KI
## spielt ihren Zug -> Hauptmenue -> Weiterspielen -> Spiel laden -> Loeschen.
## Ausfuehren mit:
##   godot --headless --path asynk-rpg res://tests/test_menu.tscn
## Nutzt einen eigenen Spielstand-Ordner (user://test_saves_menu).

var _failures := 0


func check(cond: bool, what: String) -> void:
	if not cond:
		_failures += 1
		printerr("FEHLER: ", what)


func _ready() -> void:
	Anzeige.mode = Anzeige.TEXT  # Tests pruefen die Texte; Bildmodus hat test_anzeige
	_run.call_deferred()


func _buttons(root: Node) -> Dictionary:
	var out := {}
	for b in root.find_children("*", "Button", true, false):
		out[b.text] = b
	return out


func _visible_button(root: Node, text: String) -> Button:
	for btn in root.find_children("*", "Button", true, false):
		if btn.text == text and btn.is_visible_in_tree():
			return btn
	return null


func _wait_for_scene(path: String) -> Node:
	for i in 60:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		if cur and cur.scene_file_path == path:
			# Session startet per call_deferred: noch ein paar Frames abwarten.
			for j in 3:
				await get_tree().process_frame
			return cur
	return null


func wait_until(cond: Callable, timeout: float) -> bool:
	var end := Time.get_ticks_msec() + int(timeout * 1000.0)
	while Time.get_ticks_msec() < end:
		if cond.call():
			return true
		await get_tree().process_frame
	return cond.call()


func _run() -> void:
	# Dieser Test-Knoten darf beim Szenenwechsel nicht mit entfernt werden.
	get_tree().current_scene = null
	SaveStore.dir = "user://test_saves_menu"
	SaveStore.clear_all()
	var old_season = Net.load_setting("season_length", Net.DEFAULT_SEASON_LENGTH)
	var old_mode = Net.load_setting("mode", GameModes.FREI)
	var old_mode_options = Net.load_setting("mode_options", {})

	# 1. Menue ohne Spielstand: "Weiterspielen" und "Spiel laden" ausgeblendet.
	get_tree().change_scene_to_file(Glob.MENU_SCENE)
	var menu := await _wait_for_scene(Glob.MENU_SCENE)
	check(menu != null, "Menue wurde nicht geladen")
	var b := _buttons(menu)
	for t in ["Weiterspielen", "Neues Spiel", "Spiel laden", "LAN-Spiel", "Google Drive", "Einstellungen", "Zurück"]:
		check(b.has(t), "Button fehlt: " + t)
	check(not b["Weiterspielen"].visible and not b["Spiel laden"].visible, "Weiterspielen/Laden sichtbar ohne Spielstand")
	menu._show_info("Test", "Meldung")
	var back := _visible_button(menu, "Zurück")
	check(back != null, "Meldungsseite nicht sichtbar")
	if back:
		back.pressed.emit()
	check(b["Neues Spiel"].is_visible_in_tree(), "Zurueck zur Hauptseite klappt nicht")
	# Einstellungen: Groesse der Oberflaeche einstellen (wird gespeichert)
	var old_scale: float = UiScale.user_factor
	b["Einstellungen"].pressed.emit()
	check(b.has("+") and b["+"].is_visible_in_tree(), "Einstellungsseite nicht sichtbar")
	UiScale.set_user_factor(1.0)
	b["+"].pressed.emit()
	check(is_equal_approx(UiScale.user_factor, 1.05), "+ -> 105 %")
	var cfg := ConfigFile.new()
	cfg.load(UiScale.SETTINGS)
	check(is_equal_approx(float(cfg.get_value("ui", "scale", 0.0)), 1.05), "Stufe in settings.cfg gespeichert")
	b["−"].pressed.emit()
	b["−"].pressed.emit()
	check(is_equal_approx(UiScale.user_factor, 0.95), "− -> 95 %")
	var slider: HSlider = menu.find_children("*", "HSlider", true, false)[0]
	check(slider.min_value == 50.0 and slider.max_value == 150.0, "Regler 50–150 %")
	slider.value = 50.0
	check(is_equal_approx(UiScale.user_factor, 0.5), "Regler auf 50 %")
	slider.value = 200.0
	check(is_equal_approx(UiScale.user_factor, 1.5), "Regler hoechstens 150 %")
	UiScale.set_user_factor(old_scale)
	back = _visible_button(menu, "Zurück")
	if back:
		back.pressed.emit()
	check(b["Neues Spiel"].is_visible_in_tree(), "Zurueck aus den Einstellungen klappt nicht")

	# 2. Neues Spiel -> lokale Lobby
	b["Neues Spiel"].pressed.emit()
	var lobby_menu := await _wait_for_scene(Glob.LAN_SCENE)
	check(lobby_menu != null, "Lobby wurde nicht geladen")
	check(Net.is_local() and Net.players().size() == 1, "Lokale Lobby mit einem Spieler")
	Net.add_local_player("Ben")
	Net.add_ai_player()
	Net.set_season_length(5)
	# Spielmodus ueber die Lobby-Oberflaeche waehlen: Punkte-Rennen, 10 Runden
	var mode_opt: OptionButton = lobby_menu._mode_option
	mode_opt.select(GameModes.ORDER.find(GameModes.RENNEN))
	mode_opt.item_selected.emit(GameModes.ORDER.find(GameModes.RENNEN))
	check(Net.game_mode() == GameModes.RENNEN, "Lobby: Modus Punkte-Rennen gewaehlt")
	var limit_opt: OptionButton = lobby_menu._limit_option
	limit_opt.item_selected.emit(GameModes.ROUND_LIMITS.find(10))
	check(int(Net.mode_options()["round_limit"]) == 10, "Lobby: Rundenlimit 10")
	lobby_menu._combat_check.toggled.emit(true)
	check(bool(Net.mode_options()["combat"]), "Lobby: Kampf eingeschaltet")
	lobby_menu._combat_check.toggled.emit(false)
	check(Net.players().size() == 3 and Net.is_ai(2), "Lobby: 2 Menschen + 1 KI")
	b = _buttons(lobby_menu)
	check(b.has("Spiel starten") and not b["Spiel starten"].disabled, "Start-Knopf aktiv")
	b["Spiel starten"].pressed.emit()

	# 3. Spiel: Menschen beenden, KI spielt selbst
	var game := await _wait_for_scene(Glob.GAME_SCENE)
	check(game != null, "Spielszene wurde nicht geladen")
	var session := get_tree().get_first_node_in_group(GameSession.GROUP) as GameSession
	check(session != null and session.state != null, "Keine GameSession/kein Spielstand")
	if session == null or session.state == null:
		_finish()
		return
	var s := session.state
	check(s.players.size() == 3 and s.round_number == 1, "Neues Spiel: 3 Spieler, Runde 1")
	check(s.settings.get("mode") == GameModes.RENNEN and int(s.settings["win"]["rounds"]) == 10, "Modus-Auswahl steht in den Settings")
	check(not GameRules.has_feature(s, "combat"), "Kampf aus")
	check(Net.controls(0) and Net.controls(1) and not Net.controls(2), "Hotseat: beide Menschen hier, KI nicht")
	check(session.request_end_turn(), "Spieler 1 beendet")
	check(session.request_end_turn(), "Spieler 2 (Hotseat) beendet")
	check(not session.request_end_turn(), "Fuer die KI darf man nicht beenden")
	check(await wait_until(func(): return s.round_number == 2, 15.0), "KI hat ihren Zug gespielt -> Runde 2")
	check(SaveStore.has_any(), "Spielstand wurde gespeichert")

	# 4. Zurueck ins Menue, Weiterspielen
	Glob.go_to_menu()
	menu = await _wait_for_scene(Glob.MENU_SCENE)
	b = _buttons(menu)
	check(b["Weiterspielen"].visible and b["Spiel laden"].visible, "Weiterspielen/Laden da trotz Spielstand?")
	b["Weiterspielen"].pressed.emit()
	await _wait_for_scene(Glob.GAME_SCENE)
	session = get_tree().get_first_node_in_group(GameSession.GROUP) as GameSession
	check(session.state.round_number == 2 and session.state.players.size() == 3, "Weiterspielen laedt Runde 2 mit 3 Spielern")
	check(Net.is_local() and Net.is_ai(2) and Net.season_length() == 5, "Lobby-Einstellungen mitgeladen (KI, Jahreszeit)")

	# 5. Spiel laden: Liste, Loeschen
	Glob.go_to_menu()
	await _wait_for_scene(Glob.MENU_SCENE)
	Glob.open_game_menu(Glob.MENU_LOAD)
	lobby_menu = await _wait_for_scene(Glob.LAN_SCENE)
	b = _buttons(lobby_menu)
	check(b.has("Spielen") and b.has("Im LAN hosten") and b.has("Löschen"), "Spielstand-Zeile mit allen Knoepfen")
	check(SaveStore.list().size() == 1, "Genau ein Spielstand in der Liste")
	SaveStore.delete(SaveStore.latest_id())
	check(not SaveStore.has_any(), "Spielstand geloescht")

	Net.save_setting("season_length", old_season)
	Net.save_setting("mode", old_mode)
	Net.save_setting("mode_options", old_mode_options)
	await _test_scroll_drag()
	_finish()


func _mouse(ev: InputEvent) -> void:
	get_viewport().push_input(ev, true)


func _btn_event(pos: Vector2, pressed: bool) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = pos
	e.global_position = pos
	if pressed:
		e.button_mask = MOUSE_BUTTON_MASK_LEFT
	return e


func _motion(pos: Vector2) -> InputEventMouseMotion:
	var m := InputEventMouseMotion.new()
	m.position = pos
	m.global_position = pos
	m.button_mask = MOUSE_BUTTON_MASK_LEFT
	return m


## Scrollbereich: Ziehen scrollt ohne Knopfdruck, kurzes Tippen drueckt.
func _test_scroll_drag() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := PanelContainer.new()
	panel.position = Vector2(20, 20)
	layer.add_child(panel)
	var box := VBoxContainer.new()
	var hits := [0]
	var first: Button
	for i in 30:
		var b := Button.new()
		b.text = "Eintrag %d" % i
		b.custom_minimum_size = Vector2(200, 48)
		b.pressed.connect(func(): hits[0] += 1)
		box.add_child(b)
		if i == 0:
			first = b
	var sc := MenuStyle.scroll(panel, box, Vector2(0, 0), Vector2(0, 300))
	for i in 4:
		await get_tree().process_frame
	check(sc.overflows(), "Testliste muss scrollen")
	var p := first.get_global_rect().get_center() + Vector2(0, 150)
	var hit_btn: Button = null
	for b in box.get_children():
		if b.get_global_rect().has_point(p):
			hit_btn = b
	# Ziehen: scrollt, Knopf loest nicht aus
	_mouse(_btn_event(p, true))
	for k in range(1, 6):
		_mouse(_motion(p - Vector2(0, 20 * k)))
		await get_tree().process_frame
	# Loslassen auf demselben Knopf (er ist mit der Liste mitgewandert)
	var rel_pos := hit_btn.get_global_rect().get_center()
	_mouse(_motion(rel_pos))
	await get_tree().process_frame
	_mouse(_btn_event(rel_pos, false))
	await get_tree().process_frame
	check(sc.scroll_vertical > 50, "Ziehen scrollt die Liste (%d)" % sc.scroll_vertical)
	check(hits[0] == 0, "Ziehen loest keinen Knopf aus")
	# Tippen: Knopf loest aus
	var tap_btn: Button = null
	for b in box.get_children():
		if b.get_global_rect().has_point(p):
			tap_btn = b
	_mouse(_btn_event(p, true))
	_mouse(_motion(p + Vector2(2, 1)))
	_mouse(_btn_event(p + Vector2(2, 1), false))
	await get_tree().process_frame
	check(hits[0] == 1, "Kurzes Tippen drueckt den Knopf (%d)" % hits[0])
	check(tap_btn != null and tap_btn != hit_btn, "Nach dem Scrollen liegt ein anderer Knopf unter dem Finger")
	layer.queue_free()


func _finish() -> void:
	Net.leave()
	SaveStore.clear_all()
	print("Menue-Test: ", "OK" if _failures == 0 else "%d Fehler" % _failures)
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

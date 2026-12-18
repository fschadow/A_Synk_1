extends Node
## Kindermodus (Anzeige.kinder): HUD ohne Charakter/Handel/Team/Experten-Schalter,
## Charakterblatt bleibt zu, Dorf ohne Begleiter, Charakter-Erstellung nur Tierart +
## Fertig (gueltige, ausgewogene Attribute), Lobby ohne Seed/Zeit/Karte mit
## Standardwerten. Ausschalten stellt alles wieder her. Ausfuehren mit:
##   godot --headless --path asynk-rpg res://tests/test_kinder.tscn

var _failures := 0
var _checks := 0


func check(cond: bool, what: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("FEHLER: ", what)


func _ready() -> void:
	Anzeige.mode = Anzeige.BILD
	Anzeige.kinder = false
	_run.call_deferred()


func _frames(n := 2) -> void:
	for i in n:
		await get_tree().process_frame


## Kindermodus wie in den Einstellungen umschalten, aber ohne user://settings.cfg zu schreiben.
func _kids(on: bool) -> void:
	Anzeige.kinder = on
	if on:
		Anzeige.mode = Anzeige.BILD
	Anzeige.changed.emit()
	await _frames()


func _wait_for_scene(path: String) -> Node:
	for i in 60:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		if cur and cur.scene_file_path == path:
			await _frames(3)
			return cur
	return null


## Sichtbare Knoepfe unter root mit Bild "icon".
func _icon_buttons(root: Node, icon: String) -> Array:
	return root.find_children("*", "Button", true, false).filter(func(b):
		return b.is_visible_in_tree() and str(b.get_meta("an_icon", "")) == icon)


func _run() -> void:
	await _world()
	await _menus()
	Anzeige.kinder = false
	Anzeige.mode = Anzeige.BILD
	print("test_kinder: %d Pruefungen, %s" % [_checks, "OK" if _failures == 0 else "%d Fehler" % _failures])
	get_tree().quit(0 if _failures == 0 else 1)


# ------------------------------------------------------------------ Spielwelt

func _world() -> void:
	var world: Node = load("res://scenes/node_2d.tscn").instantiate()
	var session: GameSession = world.get_node("GameSession")
	session.autosave = false
	add_child(world)
	await _frames()
	var s := session.state
	check(s != null, "Spiel gestartet")
	if s == null:
		return
	var hud: TurnHud = world.get_node("CanvasLayer/TurnHud")
	hud._overlay.visible = false
	var multi := s.players.size() > 1
	# Ohne Kindermodus: wie bisher
	check(hud._sheet_button.is_visible_in_tree(), "HUD: Charakter-Knopf normal sichtbar")
	check(hud._ring_button.is_visible_in_tree() and hud._auto_button.is_visible_in_tree(), "HUD: Schalter normal sichtbar")
	check(hud._trade_button.visible == multi and hud._team_button.visible == multi, "HUD: Handel/Team normal je nach Spielerzahl")

	await _kids(true)
	check(not hud._sheet_button.is_visible_in_tree(), "Kinder: Charakter-Knopf aus")
	check(not hud._trade_button.is_visible_in_tree(), "Kinder: Handel-Knopf aus")
	check(not hud._team_button.is_visible_in_tree(), "Kinder: Team-Knopf aus")
	check(not hud._ring_button.is_visible_in_tree(), "Kinder: Erkundungsweite aus")
	check(not hud._auto_button.is_visible_in_tree() and not hud.auto_end, "Kinder: Auto-Zugende aus")
	check(not hud._ping_button.is_visible_in_tree() and not hud._hide_button.is_visible_in_tree(), "Kinder: Pling/Ausblenden aus")
	check(hud._end_button.is_visible_in_tree(), "Kinder: Zug beenden bleibt")
	check(_icon_buttons(hud, "ui_spieler").size() >= 1, "Kinder: Zur Figur bleibt")
	check(_icon_buttons(hud, "ui_einstellungen").size() == 1, "Kinder: Einstellungen bleiben")
	check(_icon_buttons(hud, "ui_beenden").size() >= 1, "Kinder: Hauptmenue bleibt")
	# Ein Zug aendert die Sichtbarkeit nicht zurueck
	hud._refresh(s)
	check(not hud._trade_button.visible and not hud._team_button.visible, "Kinder: nach Refresh weiter aus")
	# Charakterblatt bleibt zu (Signal und Taste I)
	hud.sheet_requested.emit()
	world._shortcut(KEY_I)
	hud.trade_requested.emit()
	hud.team_requested.emit()
	await _frames()
	check(not world._sheet.visible, "Kinder: Charakterblatt oeffnet nicht")
	check(not world._trade.visible and not world._team.visible, "Kinder: Handel/Team oeffnen nicht")

	# Dorf: Begleiter weg, grosse Knoepfe
	var vid := ""
	for id in session.objects.ids():
		if Villages.is_village(session.objects.kind(id)):
			vid = id
			break
	var vd: VillageDialog = world._village_dialog
	if vid != "":
		Diplomacy.set_relation(s, s.current_player, vid, Diplomacy.ALLIED)
		for item in ResourceConfig.ITEMS:
			s.current()["inv"][item] = 3
		vd.open(vid)
		await _frames()
		check(not vd._recruit.is_visible_in_tree() and not vd._comp_row.is_visible_in_tree(), "Kinder: Dorf ohne Begleiter")
		check(not vd._bar.is_visible_in_tree(), "Kinder: Dorf ohne Beziehungsbalken")
		check(vd._gifts.get_child_count() > 0, "Kinder: Dorf-Geschenke da")
		check(vd._pickup.is_visible_in_tree() and vd._pickup.custom_minimum_size.y >= 64, "Kinder: Vorraete abholen gross")
		check(vd._close_button.custom_minimum_size.y >= 64, "Kinder: Schliessen gross")
		await _kids(false)
		check(vd._recruit.is_visible_in_tree() and vd._comp_row.is_visible_in_tree() and vd._bar.is_visible_in_tree(), "Aus: Dorf wieder mit Begleiter")
		check(vd._close_button.custom_minimum_size.y < 64, "Aus: Dorf-Knoepfe normal")
		vd.close()
	else:
		check(false, "Dorf vorhanden")
		await _kids(false)

	# Ausschalten: alles wieder da
	check(hud._sheet_button.is_visible_in_tree() and hud._ring_button.is_visible_in_tree(), "Aus: Charakter/Erkundungsweite wieder da")
	check(hud._auto_button.is_visible_in_tree() and hud._hide_button.is_visible_in_tree(), "Aus: Schalter wieder da")
	check(hud._trade_button.visible == multi and hud._team_button.visible == multi, "Aus: Handel/Team wieder je nach Spielerzahl")
	hud.sheet_requested.emit()
	await _frames()
	check(world._sheet.visible, "Aus: Charakterblatt oeffnet wieder")
	world._sheet.visible = false
	world.queue_free()
	await _frames()


# ------------------------------------------------------------------ Menues

func _menus() -> void:
	get_tree().current_scene = null
	SaveStore.dir = "user://test_saves_kinder"
	SaveStore.clear_all()

	# --- Hauptmenue: kein Google Drive ---
	get_tree().change_scene_to_file(Glob.MENU_SCENE)
	var menu := await _wait_for_scene(Glob.MENU_SCENE)
	check(menu != null and menu._drive_button.is_visible_in_tree(), "Hauptmenue: Drive normal sichtbar")
	await _kids(true)
	check(not menu._drive_button.is_visible_in_tree(), "Kinder: Hauptmenue ohne Drive")
	check(_icon_buttons(menu, "ui_lan").size() == 1 and _icon_buttons(menu, "ui_einstellungen").size() == 1, "Kinder: LAN und Einstellungen bleiben")
	await _kids(false)
	check(menu._drive_button.is_visible_in_tree(), "Aus: Drive wieder da")

	# --- Lobby ---
	Glob.open_game_menu(Glob.MENU_NEW)
	var lobby := await _wait_for_scene(Glob.LAN_SCENE)
	check(lobby != null, "Lobby geladen")
	Net.add_local_player("Ben")
	await _frames()
	# Erwachsene Einstellungen, die im Kindermodus nicht gelten sollen
	Net.set_mode(GameModes.RENNEN)
	Net.set_turn_time(60)
	Net.set_season_length(5)
	Net.set_map({"preset": MapGen.PRESETS[1], "size": "large", "seed": 42})
	await _frames()
	check(lobby._seed_row.is_visible_in_tree(), "Lobby: Seed normal sichtbar")
	check(_icon_buttons(lobby._players_box, "ui_team").size() == 2, "Lobby: Team-Knoepfe normal da")

	await _kids(true)
	var page: Control = lobby._lobby_page
	check(not lobby._seed_row.is_visible_in_tree() and not lobby._seed_label.is_visible_in_tree(), "Kinder: Lobby ohne Seed")
	for o in [lobby._time_option, lobby._limit_option, lobby._season_option, lobby._preset_option, lobby._size_option]:
		check(not (o.get_meta("row_widget") as Control).is_visible_in_tree() and not (o.get_meta("row_label") as Control).is_visible_in_tree(),
			"Kinder: Lobby-Zeile aus (%s)" % (o.get_meta("row_label") as Control).tooltip_text)
	check(not lobby._combat_check.is_visible_in_tree() and not lobby._seasons_check.is_visible_in_tree(), "Kinder: Kampf/Jahreszeiten-Schalter aus")
	check(lobby._start_button.is_visible_in_tree() and not lobby._start_button.disabled, "Kinder: Start sichtbar und bereit")
	check(_icon_buttons(page, "ui_ki").size() >= 1, "Kinder: KI-Mitspieler moeglich")
	check(_icon_buttons(lobby._players_box, "ui_team").is_empty(), "Kinder: keine Team-Knoepfe")
	var mode_row: Control = lobby._mode_option.get_meta("tile_row")
	check(mode_row.is_visible_in_tree(), "Kinder: Spielmodus-Kacheln sichtbar")
	for i in GameModes.ORDER.size():
		var kid_ok: bool = lobby.KID_MODES.has(GameModes.ORDER[i])
		check(mode_row.get_child(i).visible == kid_ok, "Kinder: Kachel %s %s" % [GameModes.ORDER[i], "da" if kid_ok else "aus"])
	# Standardwerte
	check(lobby.KID_MODES.has(Net.game_mode()), "Kinder: kindgerechter Modus (%s)" % Net.game_mode())
	check(Net.mode_options() == GameModes.default_options(Net.game_mode()), "Kinder: Modus-Schalter auf Standard")
	check(Net.turn_time() == 0, "Kinder: keine Zugzeit")
	check(Net.season_length() == Net.DEFAULT_SEASON_LENGTH, "Kinder: Jahreszeit-Laenge Standard")
	check(lobby._map_settings() == MapGen.default_settings(), "Kinder: Karte Standard (mittel, Zufall) %s" % [lobby._map_settings()])
	check(str(lobby._map_settings()["size"]) == "medium", "Kinder: Karte mittel")
	# Kachel Abenteuer waehlen geht
	mode_row.get_child(GameModes.ORDER.find(GameModes.ABENTEUER)).pressed.emit()
	await _frames()
	check(Net.game_mode() == GameModes.ABENTEUER, "Kinder: Abenteuer waehlbar")

	# --- Charakter-Erstellung ---
	lobby._edit_char(0)
	await _frames()
	var creator: CharacterCreator = lobby._creator
	creator.edit("Ben", {"species": "fuchs", "attrs": {"str": 7, "end": 1, "per": 1, "dex": 1, "cha": 1, "int": 1, "wil": 1}})
	await _frames()
	check(creator.is_visible_in_tree(), "Kinder: Charaktergenerator sichtbar")
	check(_icon_buttons(creator, "ui_plus").is_empty() and _icon_buttons(creator, "ui_minus").is_empty(), "Kinder: keine Attributknoepfe")
	check(not creator._attr_grid.is_visible_in_tree() and not creator._points_row.is_visible_in_tree(), "Kinder: Attribute/Punkte aus")
	check(not creator._random_button.is_visible_in_tree() and not creator._cancel_button.is_visible_in_tree(), "Kinder: nur Fertig")
	check(creator._done_button.is_visible_in_tree() and creator._done_button.custom_minimum_size.y >= 64, "Kinder: Fertig gross")
	check(creator._species_box.is_visible_in_tree() and creator._species_box.get_child_count() > 1, "Kinder: Tierarten waehlbar")
	check(Attributes.validate_creation(creator._char) == "", "Kinder: Attribute gueltig (%s)" % Attributes.validate_creation(creator._char))
	var species: String = creator._species_box.get_child(1).get_meta("species")
	creator._set_species(species)
	creator._done()
	await _frames()
	var ch: Dictionary = Net.player_entry(0).get("char", {})
	check(str(ch.get("species", "")) == species, "Kinder: Tierart uebernommen")
	check(Attributes.validate_creation(Attributes.normalize_char(ch)) == "", "Kinder: gespeicherter Charakter gueltig")
	check(ch.get("attrs", {}) == CharacterCreator.kid_attrs(species), "Kinder: ausgewogene Attribute")
	check(lobby._lobby_page.visible, "Kinder: Fertig fuehrt zur Lobby")

	# --- Ausschalten: alles zurueck ---
	lobby._edit_char(0)
	await _kids(false)
	check(creator._attr_grid.is_visible_in_tree() and creator._points_row.is_visible_in_tree(), "Aus: Attribute wieder da")
	check(_icon_buttons(creator, "ui_plus").size() == 7, "Aus: Attributknoepfe wieder da")
	check(creator._random_button.is_visible_in_tree() and creator._cancel_button.is_visible_in_tree(), "Aus: Zufaellig/Abbrechen wieder da")
	check(creator._done_button.custom_minimum_size.y < 64, "Aus: Fertig normal")
	creator.cancelled.emit()
	await _frames()
	check(lobby._seed_row.is_visible_in_tree(), "Aus: Seed wieder da")
	for o in [lobby._time_option, lobby._limit_option, lobby._season_option, lobby._preset_option, lobby._size_option]:
		check((o.get_meta("row_widget") as Control).is_visible_in_tree(), "Aus: Lobby-Zeile wieder da")
	check(lobby._combat_check.is_visible_in_tree(), "Aus: Kampf-Schalter wieder da")
	for i in GameModes.ORDER.size():
		check(mode_row.get_child(i).visible, "Aus: alle Modus-Kacheln da")
	check(_icon_buttons(lobby._players_box, "ui_team").size() == 2, "Aus: Team-Knoepfe wieder da")
	Net.leave()
	SaveStore.clear_all()

extends Node
## Integrationstest: laedt die echte Spielszene und spielt ein paar Zuege im
## Hotseat-Modus durch (ohne Maus, direkt ueber die GameSession). Ausfuehren mit:
##   godot --headless --path asynk-rpg res://tests/test_hotseat.tscn

var _failures := 0


func check(cond: bool, what: String) -> void:
	if not cond:
		_failures += 1
		printerr("FEHLER: ", what)


## Feld genau zwei Schritte (je Kosten 1) entfernt.
func two_steps_away(session: GameSession, s: GameState, from: Vector2i) -> Vector2i:
	for a in session.map.neighbors(from):
		if GameRules.step_cost(s, session.map, a) != 1 or s.occupied_cells(0).has(a):
			continue
		for b in session.map.neighbors(a):
			if b != from and not session.map.are_neighbors(from, b) and not s.occupied_cells(0).has(b) 					and GameRules.step_cost(s, session.map, b) == 1:
				return b
	return from


## Wartet, bis keine Figur mehr laeuft oder eine Aktion vorspielt (max. 10 s),
## dann noch secs Sekunden (Zug-Ende-Automatik, Anzeige).
## Mausrad-"Klick" wie echte Hardware: gedrueckt und gleich wieder los.
func _push_click(ev: InputEventMouseButton) -> void:
	get_viewport().push_input(ev, true)
	var rel: InputEventMouseButton = ev.duplicate()
	rel.pressed = false
	get_viewport().push_input(rel, true)


func settle(secs: float) -> void:
	var deadline := Time.get_ticks_msec() + 10000
	await get_tree().process_frame
	while Time.get_ticks_msec() < deadline:
		var moving := false
		for agent in get_tree().get_nodes_in_group("hex_agents"):
			moving = moving or agent.isMoving
		if not moving:
			break
		await get_tree().process_frame
	await get_tree().create_timer(secs).timeout


func _ready() -> void:
	Anzeige.mode = Anzeige.TEXT  # Tests pruefen die Texte; Bildmodus hat test_anzeige
	var world: Node = load("res://scenes/node_2d.tscn").instantiate()
	var session: GameSession = world.get_node("GameSession")
	session.autosave = false
	add_child(world)
	await get_tree().process_frame
	await get_tree().process_frame

	var s := session.state
	check(s != null and s.players.size() == 2, "Spiel mit 2 Spielern gestartet")
	check(session.map.cell_count() > 1000, "Karte aus der TileMap gelesen (%d Felder)" % session.map.cell_count())
	for p in s.players:
		check(session.map.is_walkable(p["pos"]), "Startfeld %s ist begehbar" % p["pos"])

	var hud = world.get_node("CanvasLayer/TurnHud")
	check(hud.is_blocking(), "Uebergabe-Bildschirm zeigt sich zu Beginn")

	var a1: Node2D = world.get_node("Objects/CharacterBody2D")
	var a2: Node2D = world.get_node("Objects/CharacterBody2D2")
	var agent1 = a1.get_node("HexAgent")
	check(a1.global_position.distance_to(agent1.cell_to_position(s.players[0]["pos"])) < 0.5, "Figur 1 steht auf ihrem Feld")

	# Spieler 1 zieht 2 Felder, Spieler 2 darf in der Zeit nichts.
	var target := two_steps_away(session, s, s.players[0]["pos"])
	check(session.request_move_to(target), "Spieler 1 bewegt sich nach %s" % target)
	check(s.players[0]["steps_left"] == s.move_points(0) - 2, "Spieler 1 hat noch %d Schritte" % (s.move_points(0) - 2))
	check(not session.submit({"type": "end_turn", "player": 1, "round": 1}), "Spieler 2 darf nicht beenden")

	await settle(1.0)
	check(a1.global_position.distance_to(agent1.cell_to_position(target)) < 0.5, "Figur 1 ist sichtbar angekommen")

	var p2_before := a2.global_position
	check(session.request_end_turn(), "Spieler 1 beendet den Zug")
	check(s.current_player == 1, "Spieler 2 ist dran")
	check(a2.global_position == p2_before, "Figur 2 hat sich nicht bewegt")
	check(session.request_end_turn(), "Spieler 2 beendet den Zug")
	check(s.current_player == 0 and s.round_number == 2, "Runde 2, Spieler 1")

	# --- Tippen auf die Karte mit "Laufen" (frueher kaputt: ohne Faehigkeit keine Bewegung) ---
	hud._overlay.visible = false
	check(world.get_node_or_null("CanvasLayer/inGameUi") == null, "Keine Aktionsleiste mehr")
	check(Glob.CurStatus == Glob.Status.Nothing, "Immer Auswahl-Modus")
	var from: Vector2i = s.players[0]["pos"]
	var tap_target := from
	for o in HexMap.NEIGHBOR_OFFSETS:
		var c: Vector2i = from + o
		if session.map.is_walkable(c) and not s.occupied_cells(0).has(c):
			tap_target = c
			break
	var terrain: TileMapLayer = session.terrain
	var screen: Vector2 = world.get_canvas_transform() * terrain.to_global(terrain.map_to_local(tap_target))
	world._on_tap(screen)
	check(world.tile_menu.choose("walk"), "Tipp aufs Nachbarfeld: Menue mit 'Hinlaufen'")
	check(s.players[0]["pos"] == tap_target, "Tipp auf Nachbarfeld bewegt die Figur (%s -> %s)" % [from, tap_target])
	await settle(0.6)

	# --- Abbauen in der echten Szene: naechsten Baum suchen, hinlaufen lassen, faellen ---
	var tree_id := ""
	for id in session.objects._kinds:
		if ResourceConfig.TREE_KINDS.has(session.objects.kind(id)):
			var cell := WorldObjects.id_cell(id)
			var path := session.map.find_path(s.players[0]["pos"], cell, s.occupied_cells(0), 2)
			if not path.is_empty() and path.size() <= s.players[0]["steps_left"] - 1:
				tree_id = id
				break
	if tree_id == "":
		# Generierte Karte: Figur neben einen Baum stellen.
		for id in session.objects._kinds:
			if not ResourceConfig.TREE_KINDS.has(session.objects.kind(id)):
				continue
			for n in session.map.neighbors(WorldObjects.id_cell(id)):
				if session.map.is_walkable(n) and not s.occupied_cells(0).has(n):
					s.players[0]["pos"] = n
					tree_id = id
					break
			if tree_id != "":
				break
	check(tree_id != "", "Baum in Reichweite gefunden")
	if tree_id != "":
		var cell := WorldObjects.id_cell(tree_id)
		var layer: TileMapLayer = session.objects_left if WorldObjects.id_slot(tree_id) == "L" else session.objects_right
		check(layer.get_cell_source_id(cell) != -1, "Baum ist vor dem Faellen sichtbar")
		check(session.request_action(cell, ResourceConfig.ACT_FELL), "Faellen klappt: " + tree_id)
		check(s.players[0]["inv"][ResourceConfig.HOLZ] == ResourceConfig.FELL_WOOD, "Holz im Inventar")
		await settle(1.2)
		check(layer.get_cell_source_id(cell) == -1, "Gefaellter Baum ist von der Karte verschwunden")
	# --- Leer gesammelter Baum wird blass und nach dem Nachwachsen wieder normal ---
	var view = world.get_node("ResourceView")
	var empty_id := ""
	for id in session.objects._kinds:
		if id != tree_id and ResourceConfig.TREE_KINDS.has(session.objects.kind(id)) and WorldObjects.id_slot(id) != "T":
			empty_id = id
			break
	if empty_id != "":
		var ecell := WorldObjects.id_cell(empty_id)
		var elayer: TileMapLayer = session.objects_left if WorldObjects.id_slot(empty_id) == "L" else session.objects_right
		var coords_before := elayer.get_cell_atlas_coords(ecell)
		s.resources[empty_id] = {"amount": 0, "since": s.round_number, "gone": false}
		view._refresh_tint(s)
		check(view.is_dimmed(elayer, ecell), "Leerer Baum ist blass")
		check(elayer.get_cell_atlas_coords(ecell) == coords_before, "Blasser Baum behaelt sein Aussehen")
		var saved_round := s.round_number
		s.round_number += ResourceConfig.REGROW_ROUNDS
		view._refresh_tint(s)
		check(not view.is_dimmed(elayer, ecell), "Nachgewachsener Baum ist wieder normal")
		s.round_number = saved_round
		s.resources.erase(empty_id)

	# --- Tier-Dorf: Grafik, Antippen oeffnet den Dialog, Auftrag abgeben ---
	check(world.village_view.count() >= 1, "Doerfer auf der Karte (%d)" % world.village_view.count())
	var vid := ""
	for id in session.objects.ids():
		if Villages.is_village(session.objects.kind(id)) and world.fog.is_fogged(s, WorldObjects.id_cell(id)):
			vid = id
			break
	if vid != "":
		var vcell := WorldObjects.id_cell(vid)
		check(world.fog.is_fogged(s, vcell), "Fernes Dorf liegt im Nebel")
		world._on_tap(world.get_canvas_transform() * terrain.to_global(terrain.map_to_local(vcell)))
		check(not world.get_node("CanvasLayer/VillageDialog").visible, "Dorf im Nebel laesst sich nicht oeffnen")
		world.tile_menu.close()
		s.reveal(s.current_player, vcell)
		world.fog.refresh(s, true)
		check(not world.fog.is_fogged(s, vcell), "Aufgedecktes Dorf ist sichtbar")
		var vscreen: Vector2 = world.get_canvas_transform() * terrain.to_global(terrain.map_to_local(vcell))
		world._on_tap(vscreen)
		var menu_ids: Array = []
		for b in world.tile_menu._box.get_children():
			if b is Button:
				menu_ids.append(b.get_meta("id", ""))
		check(not menu_ids.has("walk"), "Aufs Dorf selbst kann man nicht laufen")
		check(world.tile_menu.choose("village"), "Feldmenue am Dorf hat 'Dorf besuchen'")
		var dlg = world.get_node("CanvasLayer/VillageDialog")
		check(not dlg.visible, "Fernes Dorf: Dialog erst bei Ankunft")
		dlg.close()
		world._pending_village = ""
		# Figur neben das Dorf stellen: dann geht der Dialog sofort auf
		var q := Villages.current_quest(s, session.objects.kind(vid), s.current_player)
		var spot: Vector2i = GameRules.work_cells(s, session.map, vid)[0]
		check(spot != vcell, "Arbeitsfelder am Dorf sind Nachbarfelder")
		s.players[s.current_player]["pos"] = spot
		world._on_tap(vscreen)
		check(world.tile_menu.choose("village"), "Neben dem Dorf: 'Dorf besuchen'")
		check(dlg.visible, "Neben dem Dorf oeffnet sich der Dialog")
		for item in q["want"]:
			s.players[s.current_player]["inv"][item] = q["want"][item]
		dlg._refresh()
		check(not dlg._give.disabled, "Abgeben moeglich: " + dlg._status.text)
		dlg._give.pressed.emit()
		check(s.players[s.current_player]["quests"].has(q["id"]), "Auftrag erledigt")
		dlg.close()

	# --- Auswahl-Modus: Tipp aufs Feld oeffnet das Kontextmenue ---
	var sel_me := s.current()
	var sel_target: Vector2i = sel_me["pos"]
	for o in HexMap.NEIGHBOR_OFFSETS:
		var c: Vector2i = sel_me["pos"] + o
		if session.map.is_walkable(c) and not s.occupied_cells(s.current_player).has(c) \
				and GameRules.step_cost(s, session.map, c) == 1:
			sel_target = c
			break
	sel_me["steps_left"] = 4
	var sel_screen: Vector2 = world.get_canvas_transform() * terrain.to_global(terrain.map_to_local(sel_target))
	await settle(0.1)  # Aktions-Animation (Auftrag) abwarten
	world._on_tap(sel_screen)
	check(world.tile_menu.visible, "Auswahl: Kontextmenue offen")
	check(sel_me["pos"] != sel_target, "Auswahl: Tipp allein laeuft nicht")
	check(world.tile_menu.choose("walk"), "Kontextmenue hat 'Hinlaufen'")
	check(sel_me["pos"] == sel_target and not world.tile_menu.visible, "Hinlaufen aus dem Menue")
	await settle(0.6)
	# Tipp neben ein offenes Menue schliesst es nur (ohne zu laufen)
	var back_cell: Vector2i = sel_me["pos"]
	for o in HexMap.NEIGHBOR_OFFSETS:
		var c: Vector2i = sel_me["pos"] + o
		if session.map.is_walkable(c) and not s.occupied_cells(s.current_player).has(c):
			back_cell = c
			break
	world._on_tap(world.get_canvas_transform() * terrain.to_global(terrain.map_to_local(back_cell)))
	check(world.tile_menu.visible, "Menue fuer ein anderes Feld offen")
	var pos_menu: Vector2i = sel_me["pos"]
	world._on_tap(Vector2(5, 300))
	check(not world.tile_menu.visible and sel_me["pos"] == pos_menu, "Tipp daneben schliesst das Menue nur")

	# --- Doppeltipp aufs selbe Feld: direkt hinlaufen ---
	await settle(0.6)
	var dbl_me := s.current()
	dbl_me["steps_left"] = 4
	var dbl_target: Vector2i = dbl_me["pos"]
	for o in HexMap.NEIGHBOR_OFFSETS:
		var c: Vector2i = dbl_me["pos"] + o
		if session.map.is_walkable(c) and not s.occupied_cells(s.current_player).has(c) \
				and GameRules.step_cost(s, session.map, c) == 1 and not GameRules.is_village_cell(s, c):
			dbl_target = c
			break
	var dbl_screen: Vector2 = world.get_canvas_transform() * terrain.to_global(terrain.map_to_local(dbl_target))
	world._last_tap_ms = 0
	world._on_tap(dbl_screen)
	check(world.tile_menu.visible and dbl_me["pos"] != dbl_target, "Doppeltipp: erster Tipp oeffnet nur das Menue")
	world._on_tap(dbl_screen)
	check(dbl_me["pos"] == dbl_target and not world.tile_menu.visible, "Doppeltipp: zweiter Tipp laeuft hin")
	await settle(0.8)

	# --- Feldinfo am Feld (Rechtsklick/langes Druecken) ---
	world.show_info_at(dbl_screen)
	check(world.tile_info.visible and world.tile_info.text() != "", "Feldinfo erscheint am Feld")
	world.handle_back()
	check(not world.tile_info.visible, "ESC schliesst die Feldinfo")

	# --- Gesperrter Menueeintrag nennt den Grund ---
	var other: Vector2i = dbl_target
	dbl_me["steps_left"] = 0
	for o in HexMap.NEIGHBOR_OFFSETS:
		var c: Vector2i = dbl_me["pos"] + o
		if session.map.is_walkable(c) and not s.occupied_cells(s.current_player).has(c) and not GameRules.is_village_cell(s, c):
			other = c
			break
	world._last_tap_ms = 0
	world._on_tap(world.get_canvas_transform() * terrain.to_global(terrain.map_to_local(other)))
	check(not world.tile_menu.choose("walk"), "Ohne Schritte ist 'Hinlaufen' gesperrt")
	for b in world.tile_menu._box.get_children():
		if b is Button and b.get_meta("id", "") == "walk":
			b.pressed.emit()
	check(world.tile_menu.visible and world.tile_menu.refusal_text() != "", "Gesperrt antippen nennt den Grund: " + world.tile_menu.refusal_text())
	dbl_me["steps_left"] = 4

	# --- ESC: erst Menue zu, dann "Spiel verlassen?" ---
	world.handle_back()
	check(not world.tile_menu.visible, "ESC schliesst das Feldmenue")
	world.handle_back()
	check(world._quit_dialog.visible, "ESC ohne offenes Fenster fragt 'Spiel verlassen?'")
	world.handle_back()
	check(not world._quit_dialog.visible, "Nochmal ESC: weiterspielen")

	# --- Ereigniszeile: sichtbarer Zug eines anderen ---
	var other_p := (s.current_player + 1) % s.players.size()
	var line := EventLog.describe({"type": GameRules.TYPE_HARVEST, "player": other_p, "action": ResourceConfig.ACT_FELL,
		"got": {"holz": 2}}, s)
	check(line.contains("Baum gefällt") and line.contains("2 Holz"), "Ereignistext: " + line)

	# --- Wegvorschau: fernes Ziel antippen (Menue + Vorschau), "Hinlaufen" (losgehen + Ziel merken) ---
	var me := s.current()
	var cost := GameRules.cost_func(s, session.map)
	var far_cells := session.map.reachable(me["pos"], s.occupied_cells(s.current_player), 14, cost)
	var far: Vector2i = far_cells[-1]
	var far_screen: Vector2 = world.get_canvas_transform() * terrain.to_global(terrain.map_to_local(far))
	var pos_before: Vector2i = me["pos"]
	if me["steps_left"] < 1:
		me["steps_left"] = 4
	world._on_tap(far_screen)
	check(world.path_preview.has_preview and not world.path_preview.plan.is_empty(), "Erster Tipp: Wegvorschau")
	check(world.path_preview.plan.get("turns", 0) > 1, "Ziel liegt mehrere Runden entfernt")
	check(me["pos"] == pos_before, "Tipp allein laeuft noch nicht")
	check(world.tile_menu.choose("walk"), "Fernes Feld: Menue mit 'Hinlaufen'")
	check(me.get("goal") == far, "Hinlaufen: Ziel gemerkt")
	check(me["pos"] != pos_before, "Hinlaufen: erstes Stueck gelaufen")
	await settle(1.5)
	# Naechste Runde: HUD bietet "Loslaufen" an
	# (Der Zug kann schon automatisch beendet sein, wenn die Schritte aufgebraucht sind.)
	var goal_player := s.current_player
	for i in s.players.size():
		if s.players[i].get("goal") == far:
			goal_player = i
	while s.current_player != goal_player or s.players[goal_player]["steps_left"] == 0:
		session.request_end_turn()
	hud._overlay.visible = false
	check(hud._goal_box.visible and hud._goal_go.text.begins_with("Loslaufen"), "HUD: " + hud._goal_go.text)
	var p_goal: Vector2i = s.players[goal_player]["pos"]
	hud._goal_go.pressed.emit()
	check(s.players[goal_player]["pos"] != p_goal, "Loslaufen bringt die Figur weiter")
	await settle(1.5)
	if s.players[goal_player].get("goal") != null:
		while s.current_player != goal_player:
			session.request_end_turn()
		hud._overlay.visible = false
	session.request_clear_goal()
	check(s.players[goal_player].get("goal") == null and not hud._goal_box.visible, "Ziel geloescht")

	# --- Ressourcen-Pips und Erkundungsring ---
	check(world.resource_pips != null and world.resource_pips.show_ring, "Pips-Ebene mit Erkundungsring")
	hud.ring_toggled.emit(false)
	check(not world.resource_pips.show_ring, "Erkundungsring abschaltbar")
	hud.ring_toggled.emit(true)

	var bar = world.get_node("CanvasLayer/ResourceBar")
	var bar_holz: int = s.players[Net.viewer(s)]["inv"][ResourceConfig.HOLZ]
	check(bar._values[ResourceConfig.HOLZ].text.begins_with(str(bar_holz)), "Rohstoffleiste zeigt das Holz")

	# --- Charakterblatt: Erfahrung, Attributpunkt-Knoepfe ---
	var cur_me := s.current()
	cur_me["xp"]["end+dex"] = Specs.xp_cost("end+dex")
	world._sheet.open()
	check(world._sheet._text.text.contains("Erfahrung") and world._sheet._text.text.contains("Spezialisierungen"), "Charakterblatt zeigt Erfahrung und Pfade")
	check(world._sheet._actions.get_children().filter(func(b): return b.text.contains("END+DEX")).size() == 2, "Charakterblatt: 2 Knöpfe für den Attributpunkt")
	world._sheet.visible = false

	# --- "Zur Figur": Kamera verschoben und rausgezoomt, Button holt sie zurueck ---
	var cam: Camera2D = world.get_node("Camera2D")
	var start_zoom: Vector2 = world._start_zoom
	cam.position += Vector2(5000, -3000)
	cam.zoom = Vector2(0.1, 0.1)
	hud.focus_requested.emit()
	await settle(0.6)
	var cur_fig: Node2D = a1 if s.current_player == 0 else a2
	# Am Kartenrand haelt die Kamera-Begrenzung sie etwas vor der Figur an.
	check(cam.position.distance_to(cur_fig.global_position) < 300.0, "Zur Figur: Kamera steht bei der Figur am Zug")
	check(cam.zoom.is_equal_approx(start_zoom), "Zur Figur: Zoom ist zurueckgesetzt")

	# --- Mausrad/Ziehen ueber dem Seitenmenue bewegt die Karte nicht ---
	hud._overlay.visible = false
	var was_hidden: bool = hud.is_panel_hidden()
	hud.set_panel_hidden(false)
	await settle(0.1)
	var on_panel: Vector2 = hud._panel.get_global_rect().get_center()
	var zoom_before: Vector2 = cam.zoom
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	wheel.position = on_panel
	var hover := InputEventMouseMotion.new()
	hover.position = on_panel
	get_viewport().push_input(hover, true)
	_push_click(wheel)
	check(cam.zoom == zoom_before, "Mausrad ueber dem Seitenmenue zoomt die Karte nicht")
	var wheel2: InputEventMouseButton = wheel.duplicate()
	wheel2.position = Vector2(get_viewport().get_visible_rect().size.x * 0.3, get_viewport().get_visible_rect().size.y * 0.5)
	var hover2: InputEventMouseMotion = hover.duplicate()
	hover2.position = wheel2.position
	get_viewport().push_input(hover2, true)
	_push_click(wheel2)
	check(cam.zoom != zoom_before, "Mausrad ueber der Karte zoomt")
	var cam_pos: Vector2 = cam.position
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = on_panel
	get_viewport().push_input(down, true)
	var drag := InputEventMouseMotion.new()
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	drag.position = on_panel - Vector2(300, 0)
	drag.relative = Vector2(-300, 0)
	get_viewport().push_input(drag, true)
	var up: InputEventMouseButton = down.duplicate()
	up.pressed = false
	up.position = drag.position
	get_viewport().push_input(up, true)
	check(cam.position == cam_pos, "Ziehen, das auf dem Menue beginnt, verschiebt die Karte nicht")
	check(not world._press_on_world, "Druck auf dem Menue zaehlt nicht als Karte")
	hud.set_panel_hidden(was_hidden)
	world.tile_menu.close()

	# --- Schalter "Zug automatisch beenden": letzter Schritt verbraucht -> naechster Spieler ---
	hud._overlay.visible = false
	var before_player := s.current_player
	var mover := s.current()
	var step_to: Vector2i = mover["pos"]
	for c in session.map.neighbors(mover["pos"]):
		if GameRules.step_cost(s, session.map, c) == 1 and not s.occupied_cells(s.current_player).has(c):
			step_to = c
			break
	mover["steps_left"] = 1
	hud.auto_end = false
	check(session.request_move_to(step_to), "Letzten Schritt gehen (Schalter aus)")
	await settle(1.2)
	check(s.current_player == before_player, "Schalter aus: Zug endet nicht von selbst")
	hud.auto_end = true
	mover["steps_left"] = 1
	mover["actions_left"] = 0  # keine Aktion mehr moeglich
	var back: Vector2i = session.map.neighbors(mover["pos"]).filter(func(c): return GameRules.step_cost(s, session.map, c) == 1 		and not s.occupied_cells(s.current_player).has(c))[0]
	check(session.request_move_to(back), "Letzten Schritt gehen (Schalter an)")
	await settle(1.5)
	check(s.current_player != before_player, "Schalter an: Zug endet automatisch")
	hud.auto_end = false
	hud._overlay.visible = false

	# --- Team am selben Geraet: beide ziehen im selben Team-Zug nacheinander ---
	while s.turn_player != 0:
		session.request_end_turn()
	hud._overlay.visible = false
	s.players[0]["team"] = "A"
	s.players[1]["team"] = "A"
	s.players[1]["done"] = false
	s.refill(1)
	session.update_actor()
	var team_round := s.round_number
	check(s.is_active(0) and s.is_active(1), "Team A: beide duerfen ziehen")
	check(s.current_player == 0, "Erst handelt Spieler 1")
	check(session.request_end_turn(), "Spieler 1 ist fertig")
	check(s.turn_player == 0 and s.current_player == 1, "Team-Zug laeuft weiter, jetzt handelt Spieler 2")
	var t_from: Vector2i = s.players[1]["pos"]
	var t_to := t_from
	for c in session.map.neighbors(t_from):
		if GameRules.step_cost(s, session.map, c) == 1 and not s.occupied_cells(1).has(c):
			t_to = c
			break
	check(session.request_move_to(t_to) and s.players[1]["pos"] == t_to, "Spieler 2 laeuft im Team-Zug")
	check(hud._info.text.contains("Team A"), "HUD zeigt das Team: " + hud._info.text)
	world._team.open()
	check(world._team.visible, "Team-Fenster geht auf")
	world._team.visible = false
	check(session.request_end_turn(), "Spieler 2 ist fertig")
	check(s.round_number == team_round + 1 and s.turn_player == 0, "Naechste Runde, Team A wieder dran")
	await settle(0.8)
	hud._overlay.visible = false

	# --- Runde 3: Touch-Tipp, Seitenmenue, "Du bist dran", Sammel-Schrift, Pupillen ---
	await settle(0.1)
	hud._overlay.visible = false
	var tcell: Vector2i = session.map.neighbors(s.current()["pos"]).filter(func(c): return session.map.is_walkable(c))[0]
	var tpos: Vector2 = world.get_canvas_transform() * terrain.to_global(terrain.map_to_local(tcell))
	# Am Handy kommen Touch- und nachgebildetes Maus-Ereignis zusammen: Menue muss offen bleiben
	for pressed in [true, false]:
		var te := InputEventScreenTouch.new()
		te.index = 0
		te.pressed = pressed
		te.position = tpos
		world._input(te)
		world._unhandled_input(te)
		var me_ev := InputEventMouseButton.new()
		me_ev.button_index = MOUSE_BUTTON_LEFT
		me_ev.pressed = pressed
		me_ev.position = tpos
		world._input(me_ev)
		world._unhandled_input(me_ev)
	check(world.tile_menu.visible, "Touch-Tipp oeffnet das Feldmenue (und schliesst es nicht gleich)")
	world.tile_menu.close()
	var hidden_before: bool = hud.is_panel_hidden()
	hud.set_panel_hidden(true)
	check(not hud._panel.visible and hud._show_button.visible, "Seitenmenue ausgeblendet, Einblende-Knopf da")
	check(hud.covers(hud._show_button.get_global_rect().get_center()), "Einblende-Knopf faengt Tipps ab")
	hud.set_panel_hidden(false)
	check(hud._panel.visible and not hud._show_button.visible, "Seitenmenue wieder eingeblendet")
	hud.set_panel_hidden(hidden_before)
	hud.notify_my_turn("A")
	check(hud.turn_notice_text().contains("dran"), "Hinweis 'du bist dran' in der Mitte")
	var ag = world.get_node("Objects/CharacterBody2D").get_node("HexAgent")
	ag._show_gain({"got": {"selten": 1, "aeste": 1}}, false)
	check(ag.last_float_text.contains("Seltenes") and ag.last_float_text.contains("Äste"), "Sammel-Schrift: " + ag.last_float_text)
	var eyes = world.get_node("Objects/CharacterBody2D/Sprite2D").get_node_or_null("Eyes")
	check(eyes != null, "Figur hat bewegliche Pupillen")
	await settle(0.1)

	# --- Spielende: Aufbau-Modus, Ruf erreicht -> Endbildschirm, keine Zuege mehr ---
	s.settings["mode"] = GameModes.AUFBAU
	s.settings["win"] = {"type": "ruf", "target": 1, "rounds": 0}
	s.players[0]["quests"] = ["x"]
	session.check_game_over()
	check(hud._end_overlay.visible and hud._end_label.text.contains("Team A"), "Endbildschirm: " + hud._end_label.text)
	check(not session.request_end_turn(), "Nach Spielende keine Zuege")

	print("Hotseat-Test: %s" % ("OK" if _failures == 0 else "%d Fehler" % _failures))
	await _release_sounds()
	get_tree().quit(1 if _failures > 0 else 0)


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

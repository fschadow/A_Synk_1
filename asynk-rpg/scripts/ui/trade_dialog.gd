class_name TradeDialog
extends Control
## Handel mit anderen Spielern (Knopf "Handel" im HUD): eingehende Angebote
## annehmen/ablehnen, eigene zurueckziehen, neues Angebot mit Rohstoffen und
## Kartenteilen machen. Alles fuer den Spieler, der gerade dran ist.

const Kit := preload("res://scripts/ui/dialog_bild.gd")

var _session: GameSession
var _incoming: VBoxContainer
var _outgoing: VBoxContainer
var _target: OptionButton
var _give_spins := {}
var _want_spins := {}
var _give_map: OptionButton
var _want_map: OptionButton
var _status: Label
var _status_row: HBoxContainer
var _targets: Array = []
## Kopfzeile des Rohstoff-Rasters, Rohstoff-Felder, zweite Symbole der Karten-Beschriftung, Knoepfe
var _hdr_item: Label
var _item_slots := {}
var _extra_icons: Array = []
var _send_button: Button
var _close_button: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 600
	visible = false
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.45)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	shade.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed: visible = false)
	add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("f3e8d0")
	style.border_color = Color("6b4428")
	style.set_border_width_all(4)
	style.set_corner_radius_all(14)
	style.set_content_margin_all(18)
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.custom_minimum_size.x = 620
	# Passt der Inhalt nicht auf den Bildschirm, wird er scrollbar.
	MenuStyle.scroll(panel, col, Vector2(60, 60), Vector2(0, 600))
	_head(col, "akt_handeln", "Handel mit Spielern", 24)
	_head(col, "ui_posteingang", "Angebote an dich", 17)
	_incoming = VBoxContainer.new()
	col.add_child(_incoming)
	_head(col, "ui_postausgang", "Deine offenen Angebote", 17)
	_outgoing = VBoxContainer.new()
	col.add_child(_outgoing)
	col.add_child(HSeparator.new())
	_head(col, "ui_neu", "Neues Angebot", 17)
	var to_row := HBoxContainer.new()
	col.add_child(to_row)
	to_row.add_child(Anzeige.label("ui_spieler", "An: ", 32, 16, Color("2d1d14")))
	_target = OptionButton.new()
	_target.add_theme_constant_override("icon_max_width", 40)
	_target.get_popup().add_theme_constant_override("icon_max_width", 40)
	_target.item_selected.connect(func(_i): _refresh_maps())
	to_row.add_child(_target)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 14)
	col.add_child(grid)
	_hdr_item = _text(grid, "Rohstoff", Color("7a5a44"))
	grid.add_child(Anzeige.label("akt_geschenk", "Ich gebe", 32, 16, Color("7a5a44")))
	grid.add_child(Anzeige.label("akt_holen", "Ich möchte", 32, 16, Color("7a5a44")))
	for item in ResourceConfig.ITEMS:
		var slot := HBoxContainer.new()
		grid.add_child(slot)
		_item_slots[item] = slot
		var g := SpinBox.new()
		grid.add_child(g)
		_give_spins[item] = g
		var w := SpinBox.new()
		w.max_value = 30
		grid.add_child(w)
		_want_spins[item] = w
	var map_row := GridContainer.new()
	map_row.columns = 2
	col.add_child(map_row)
	for entry in [["akt_geschenk", "Ich gebe Karte:"], ["akt_holen", "Ich möchte Karte:"]]:
		var lbl := Anzeige.label(entry[0], entry[1], 32, 16, Color("2d1d14"))
		# Bildmodus: Karten-Symbol hinter dem Geben/Nehmen-Symbol
		var extra := Kit.rect("ui_karte", 32)
		lbl.add_child(extra)
		lbl.move_child(extra, 1)
		_extra_icons.append(extra)
		map_row.add_child(lbl)
		var box := OptionButton.new()
		box.add_theme_constant_override("icon_max_width", 36)
		box.get_popup().add_theme_constant_override("icon_max_width", 36)
		map_row.add_child(box)
		if _give_map == null:
			_give_map = box
		else:
			_want_map = box
	_send_button = Button.new()
	_send_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_send_button.pressed.connect(_send)
	Anzeige.apply(_send_button, "ui_postausgang", "Angebot senden", 36)
	col.add_child(_send_button)
	_status_row = Kit.status_row(Color("a0402a"), 16)
	_status = Kit.status_label(_status_row)
	col.add_child(_status_row)
	_close_button = Button.new()
	_close_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_close_button.pressed.connect(func(): visible = false)
	Anzeige.apply(_close_button, "ui_zurueck", "Schließen", 36)
	col.add_child(_close_button)
	_on_mode()
	Anzeige.changed.connect(_on_mode)
	_session = get_tree().get_first_node_in_group(GameSession.GROUP) as GameSession
	if _session:
		_session.move_applied.connect(func(_m, _s): if visible: _refresh())
		_session.move_rejected.connect(func(r): if visible: Kit.say(_status_row, r))


## Ueberschrift mit Symbol (Bildmodus: nur das Symbol).
func _head(parent: Container, icon: String, text: String, size: int) -> HBoxContainer:
	var row := Anzeige.label(icon, text, 40 if size > 20 else 32, size, Color("5a3b2a"))
	parent.add_child(row)
	return row


## Anzeige-Modus gewechselt: Kopfzeile, Rohstoff-Felder, Knoepfe anpassen, Dialog neu aufbauen.
func _on_mode() -> void:
	_hdr_item.text = "Rohstoff" if Anzeige.shows_text() else ""
	for item in _item_slots:
		var slot: HBoxContainer = _item_slots[item]
		Kit.clear(slot)
		slot.add_child(Kit.item_cell(item, Color("2d1d14"), 16, 22))
	for e in _extra_icons:
		e.visible = Anzeige.shows_icon()
	Kit.fit(_send_button)
	Kit.fit(_close_button)
	for box in [_target, _give_map, _want_map]:
		box.custom_minimum_size.y = 48 if Anzeige.shows_icon() else 0
	Kit.sync(_status_row)
	if visible and _session:
		_refresh()


## Eine Angebotszeile im Bild-/Beides-Modus: Gesicht, Geben-/Nehmen-Symbol mit den Rohstoffen.
## gives = was `who` abgibt, wants = was er haben moechte; mine = eigener Vorrat (fehlt: rot).
func _offer_icons(row: HBoxContainer, who: Dictionary, gives: Dictionary, give_map: String,
		wants: Dictionary, want_map: String, inv_giver: Variant, inv_wanter: Variant) -> void:
	var flow := HFlowContainer.new()
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flow.add_theme_constant_override("h_separation", 8)
	row.add_child(flow)
	flow.add_child(Kit.face_rect(who, 40))
	flow.add_child(Kit.rect("akt_geschenk", 28, "gibt"))
	flow.add_child(Kit.side(gives, give_map, inv_giver))
	flow.add_child(Kit.rect("akt_holen", 28, "möchte"))
	flow.add_child(Kit.side(wants, want_map, inv_wanter))


## Beschriftung; wrap nur fuer lange Texte (in Zeilen/Rastern sonst Buchstabensalat).
func _text(parent: Container, text: String, color := Color("2d1d14"), wrap := false) -> Label:
	var l := Label.new()
	l.text = text
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 200
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l


func open() -> void:
	Kit.say(_status_row, "")
	visible = true
	_refresh()


func _refresh() -> void:
	var state := _session.state
	var me := Net.viewer(state)
	var mine := me == state.current_player and Net.controls(me)
	Kit.clear(_incoming)
	for o in Trade.open_to(state, me):
		var row := HBoxContainer.new()
		_incoming.add_child(row)
		var from_name: String = state.players[int(o["from"])]["name"]
		var line := "%s gibt %s – möchte %s" % [from_name, Trade.side_text(o["give"], o["give_map"]),
			Trade.side_text(o["want"], o["want_map"])]
		if Anzeige.shows_icon():
			# die Rohstoffe, die der andere haben moechte, muss ich dabei haben
			_offer_icons(row, state.players[int(o["from"])], o["give"], o["give_map"], o["want"], o["want_map"],
				null, state.players[me]["inv"])
		if Anzeige.shows_text():
			var l := _text(row, line, Color("2d1d14"), true)
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.tooltip_text = line
		var id: String = o["id"]
		var yes := Button.new()
		yes.pressed.connect(func(): _session.request_offer_answer(id, true))
		Anzeige.apply(yes, "st_ok", "Annehmen", 36)
		var err := Trade.validate_accept(state, {"player": me, "offer": id})
		yes.disabled = not mine or err != ""
		if err != "":
			yes.tooltip_text = err
		row.add_child(Kit.fit(yes))
		var no := Button.new()
		no.disabled = not mine
		no.pressed.connect(func(): _session.request_offer_answer(id, false))
		Anzeige.apply(no, "st_nein", "Ablehnen", 36)
		row.add_child(Kit.fit(no))
	if _incoming.get_child_count() == 0:
		_none(_incoming)
	Kit.clear(_outgoing)
	for o in Trade.open_from(state, me):
		var row := HBoxContainer.new()
		_outgoing.add_child(row)
		var line := "An %s: du gibst %s – möchtest %s" % [state.players[int(o["to"])]["name"],
			Trade.side_text(o["give"], o["give_map"]), Trade.side_text(o["want"], o["want_map"])]
		if Anzeige.shows_icon():
			_offer_icons(row, state.players[int(o["to"])], o["give"], o["give_map"], o["want"], o["want_map"],
				state.players[me]["inv"], null)
		if Anzeige.shows_text():
			var l := _text(row, line, Color("2d1d14"), true)
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.tooltip_text = line
		var id: String = o["id"]
		var back := Button.new()
		back.disabled = not mine
		back.pressed.connect(func(): _session.request_offer_answer(id, false))
		Anzeige.apply(back, "ui_zurueck", "Zurückziehen", 36)
		row.add_child(Kit.fit(back))
	if _outgoing.get_child_count() == 0:
		_none(_outgoing)
	# Neues Angebot
	var selected: int = _targets[_target.selected] if _target.selected >= 0 and _target.selected < _targets.size() else -1
	_target.clear()
	_targets.clear()
	for i in state.players.size():
		if i != me:
			_targets.append(i)
			if Anzeige.mode == Anzeige.TEXT:
				_target.add_item(state.players[i]["name"])
			else:
				var pname: String = state.players[i]["name"]
				_target.add_icon_item(Kit.face(state.players[i]), pname if Anzeige.shows_text() else "")
				_target.set_item_tooltip(_target.item_count - 1, pname)
	if _targets.has(selected):
		_target.select(_targets.find(selected))
	for item in ResourceConfig.ITEMS:
		var g: SpinBox = _give_spins[item]
		g.max_value = state.players[me]["inv"][item]
		g.editable = g.max_value > 0
	_refresh_maps()


## "Keine." (Bildmodus: durchgestrichenes Symbol)
func _none(parent: Container) -> void:
	if Anzeige.shows_icon():
		parent.add_child(Kit.rect("st_nein", 28, "Keine."))
	if Anzeige.shows_text():
		_text(parent, "Keine.", Color("7a5a44"))


func _refresh_maps() -> void:
	var state := _session.state
	var me := Net.viewer(state)
	var other: int = _targets[_target.selected] if _target.selected >= 0 and _target.selected < _targets.size() else -1
	for pair in [[_give_map, me, other], [_want_map, other, me]]:
		var box: OptionButton = pair[0]
		var sel := maxi(0, box.selected)
		box.clear()
		for spec in Trade.MAP_OPTIONS:
			var text: String = Trade.MAP_NAMES[spec]
			var short := ""  # Bildmodus: nur die Zahl der neuen Felder
			if spec != Trade.MAP_NONE and pair[1] >= 0 and pair[2] >= 0:
				var fresh := Trade.new_cells(state, pair[1], pair[2], spec)
				text += " (%d neue Felder)" % fresh
				short = "+%d" % fresh
			if Anzeige.mode == Anzeige.TEXT:
				box.add_item(text)
			else:
				box.add_icon_item(Icons.tex(Kit.map_icon(spec)), text if Anzeige.shows_text() else short)
				box.set_item_tooltip(box.item_count - 1, text)
		box.select(sel)


func _send() -> void:
	if _target.selected < 0 or _target.selected >= _targets.size():
		Kit.say(_status_row, "Kein anderer Spieler da", "st_nein")
		return
	var give := {}
	var want := {}
	for item in ResourceConfig.ITEMS:
		if int(_give_spins[item].value) > 0:
			give[item] = int(_give_spins[item].value)
		if int(_want_spins[item].value) > 0:
			want[item] = int(_want_spins[item].value)
	if _session.request_offer(_targets[_target.selected], give, want,
			Trade.MAP_OPTIONS[maxi(0, _give_map.selected)], Trade.MAP_OPTIONS[maxi(0, _want_map.selected)]):
		Kit.say(_status_row, "Angebot gesendet.", "st_ok")
		for item in ResourceConfig.ITEMS:
			_give_spins[item].value = 0
			_want_spins[item].value = 0

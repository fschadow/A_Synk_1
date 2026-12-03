class_name TradeDialog
extends Control
## Handel mit anderen Spielern (Knopf "Handel" im HUD): eingehende Angebote
## annehmen/ablehnen, eigene zurueckziehen, neues Angebot mit Rohstoffen und
## Kartenteilen machen. Alles fuer den Spieler, der gerade dran ist.

var _session: GameSession
var _incoming: VBoxContainer
var _outgoing: VBoxContainer
var _target: OptionButton
var _give_spins := {}
var _want_spins := {}
var _give_map: OptionButton
var _want_map: OptionButton
var _status: Label
var _targets: Array = []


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
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(620, mini(600, int(get_viewport_rect().size.y) - 60))
	panel.add_child(scroll)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(col)
	_title(col, "Handel mit Spielern", 24)
	_title(col, "Angebote an dich", 17)
	_incoming = VBoxContainer.new()
	col.add_child(_incoming)
	_title(col, "Deine offenen Angebote", 17)
	_outgoing = VBoxContainer.new()
	col.add_child(_outgoing)
	col.add_child(HSeparator.new())
	_title(col, "Neues Angebot", 17)
	var to_row := HBoxContainer.new()
	col.add_child(to_row)
	_text(to_row, "An: ")
	_target = OptionButton.new()
	_target.item_selected.connect(func(_i): _refresh_maps())
	to_row.add_child(_target)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 14)
	col.add_child(grid)
	for h in ["Rohstoff", "Ich gebe", "Ich möchte"]:
		_text(grid, h, Color("7a5a44"))
	for item in ResourceConfig.ITEMS:
		_text(grid, ResourceConfig.ITEM_NAMES[item])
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
	_text(map_row, "Ich gebe Karte:")
	_give_map = OptionButton.new()
	map_row.add_child(_give_map)
	_text(map_row, "Ich möchte Karte:")
	_want_map = OptionButton.new()
	map_row.add_child(_want_map)
	var send := Button.new()
	send.text = "Angebot senden"
	send.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	send.pressed.connect(_send)
	col.add_child(send)
	_status = _text(col, "", Color("a0402a"), true)
	var close := Button.new()
	close.text = "Schließen"
	close.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	close.pressed.connect(func(): visible = false)
	col.add_child(close)
	_session = get_tree().get_first_node_in_group(GameSession.GROUP) as GameSession
	if _session:
		_session.move_applied.connect(func(_m, _s): if visible: _refresh())
		_session.move_rejected.connect(func(r): if visible: _status.text = r)


func _title(parent: Container, text: String, size: int) -> Label:
	var l := _text(parent, text, Color("5a3b2a"))
	l.add_theme_font_size_override("font_size", size)
	return l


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
	_status.text = ""
	visible = true
	_refresh()


func _refresh() -> void:
	var state := _session.state
	var me := Net.viewer(state)
	var mine := me == state.current_player and Net.controls(me)
	for c in _incoming.get_children():
		c.queue_free()
	for o in Trade.open_to(state, me):
		var row := HBoxContainer.new()
		_incoming.add_child(row)
		var from_name: String = state.players[int(o["from"])]["name"]
		var l := _text(row, "%s gibt %s – möchte %s" % [from_name, Trade.side_text(o["give"], o["give_map"]),
			Trade.side_text(o["want"], o["want_map"])], Color("2d1d14"), true)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var id: String = o["id"]
		var yes := Button.new()
		yes.text = "Annehmen"
		var err := Trade.validate_accept(state, {"player": me, "offer": id})
		yes.disabled = not mine or err != ""
		yes.tooltip_text = err
		yes.pressed.connect(func(): _session.request_offer_answer(id, true))
		row.add_child(yes)
		var no := Button.new()
		no.text = "Ablehnen"
		no.disabled = not mine
		no.pressed.connect(func(): _session.request_offer_answer(id, false))
		row.add_child(no)
	if _incoming.get_child_count() == 0:
		_text(_incoming, "Keine.", Color("7a5a44"))
	for c in _outgoing.get_children():
		c.queue_free()
	for o in Trade.open_from(state, me):
		var row := HBoxContainer.new()
		_outgoing.add_child(row)
		var l := _text(row, "An %s: du gibst %s – möchtest %s" % [state.players[int(o["to"])]["name"],
			Trade.side_text(o["give"], o["give_map"]), Trade.side_text(o["want"], o["want_map"])], Color("2d1d14"), true)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var id: String = o["id"]
		var back := Button.new()
		back.text = "Zurückziehen"
		back.disabled = not mine
		back.pressed.connect(func(): _session.request_offer_answer(id, false))
		row.add_child(back)
	if _outgoing.get_child_count() == 0:
		_text(_outgoing, "Keine.", Color("7a5a44"))
	# Neues Angebot
	var selected: int = _targets[_target.selected] if _target.selected >= 0 and _target.selected < _targets.size() else -1
	_target.clear()
	_targets.clear()
	for i in state.players.size():
		if i != me:
			_targets.append(i)
			_target.add_item(state.players[i]["name"])
	if _targets.has(selected):
		_target.select(_targets.find(selected))
	for item in ResourceConfig.ITEMS:
		var g: SpinBox = _give_spins[item]
		g.max_value = state.players[me]["inv"][item]
		g.editable = g.max_value > 0
	_refresh_maps()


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
			if spec != Trade.MAP_NONE and pair[1] >= 0 and pair[2] >= 0:
				text += " (%d neue Felder)" % Trade.new_cells(state, pair[1], pair[2], spec)
			box.add_item(text)
		box.select(sel)


func _send() -> void:
	if _target.selected < 0 or _target.selected >= _targets.size():
		_status.text = "Kein anderer Spieler da"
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
		_status.text = "Angebot gesendet."
		for item in ResourceConfig.ITEMS:
			_give_spins[item].value = 0
			_want_spins[item].value = 0

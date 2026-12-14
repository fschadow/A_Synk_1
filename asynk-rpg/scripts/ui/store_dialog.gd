class_name StoreDialog
extends Control
## Lager im eigenen Zelt: Rohstoffe einlagern (unbegrenzt) und wieder holen
## (bis zur Tragegrenze). Zuege gehen an die GameSession.

var _session: GameSession
var _rows: GridContainer
var _status: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 600
	visible = false
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.45)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	shade.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed: close())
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
	MenuStyle.scroll(panel, col, Vector2(60, 60))
	var title := Label.new()
	title.text = "Lager"
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color("5a3b2a"))
	col.add_child(title)
	_rows = GridContainer.new()
	_rows.columns = 5
	_rows.add_theme_constant_override("h_separation", 10)
	col.add_child(_rows)
	_status = Label.new()
	_status.add_theme_color_override("font_color", Color("a0402a"))
	col.add_child(_status)
	var buttons := HBoxContainer.new()
	col.add_child(buttons)
	var all := Button.new()
	all.text = "Alles einlagern"
	all.pressed.connect(_store_all)
	buttons.add_child(all)
	var close_button := Button.new()
	close_button.text = "Schließen"
	close_button.pressed.connect(close)
	buttons.add_child(close_button)
	_session = get_tree().get_first_node_in_group(GameSession.GROUP) as GameSession
	if _session:
		_session.move_applied.connect(func(_m, _s): if visible: _refresh())
		_session.move_rejected.connect(func(r): if visible: _status.text = r)


func open() -> void:
	_status.text = ""
	visible = true
	_refresh()


func close() -> void:
	visible = false


func _label(text: String, color := Color("2d1d14")) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", color)
	_rows.add_child(l)


func _refresh() -> void:
	for c in _rows.get_children():
		c.queue_free()
	var state := _session.state
	var who := Net.viewer(state)
	var me := state.players[who]
	var mine := who == state.current_player and Net.controls(who)
	for h in ["Rohstoff", "dabei", "im Lager", "", ""]:
		_label(h, Color("7a5a44"))
	for item in ResourceConfig.ITEMS:
		_rows.add_child(MenuStyle.item_row(item, Color("2d1d14"), 16, 22))
		_label(str(me["inv"][item]))
		_label(str(me["store"][item]))
		var it: String = item
		var put := Button.new()
		put.text = "→ Lager"
		put.disabled = not mine or me["inv"][item] <= 0
		put.pressed.connect(func(): _session.request_store(it, 1))
		_rows.add_child(put)
		var take := Button.new()
		take.text = "← holen"
		take.disabled = not mine or me["store"][item] <= 0 or me["inv"][item] >= state.carry_limit(who)
		take.pressed.connect(func(): _session.request_store(it, -1))
		_rows.add_child(take)


func _store_all() -> void:
	var me := _session.state.current()
	for item in ResourceConfig.ITEMS:
		if me["inv"][item] > 0:
			_session.request_store(item, me["inv"][item])

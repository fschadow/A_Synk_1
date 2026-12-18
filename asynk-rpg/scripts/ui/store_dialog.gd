class_name StoreDialog
extends Control
## Lager im eigenen Zelt: Rohstoffe einlagern (unbegrenzt) und wieder holen
## (bis zur Tragegrenze). Zuege gehen an die GameSession.

const Kit := preload("res://scripts/ui/dialog_bild.gd")

var _session: GameSession
var _rows: GridContainer
var _status: Label
var _status_row: HBoxContainer
var _all: Button
var _close: Button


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
	col.add_child(Anzeige.label("ui_lager", "Lager", 40, 24, Color("5a3b2a")))
	_rows = GridContainer.new()
	_rows.columns = 5
	_rows.add_theme_constant_override("h_separation", 10)
	col.add_child(_rows)
	_status_row = Kit.status_row(Color("a0402a"), 16)
	_status = Kit.status_label(_status_row)
	_status.autowrap_mode = TextServer.AUTOWRAP_OFF
	_status.custom_minimum_size.x = 0
	col.add_child(_status_row)
	var buttons := HBoxContainer.new()
	col.add_child(buttons)
	_all = Button.new()
	_all.pressed.connect(_store_all)
	Anzeige.apply(_all, "akt_einlagern", "Alles einlagern", 36)
	buttons.add_child(_all)
	_close = Button.new()
	_close.pressed.connect(close)
	Anzeige.apply(_close, "ui_zurueck", "Schließen", 36)
	buttons.add_child(_close)
	_on_mode()
	Anzeige.changed.connect(_on_mode)
	_session = get_tree().get_first_node_in_group(GameSession.GROUP) as GameSession
	if _session:
		_session.move_applied.connect(func(_m, _s): if visible: _refresh())
		_session.move_rejected.connect(func(r): if visible: Kit.say(_status_row, r))


func open() -> void:
	Kit.say(_status_row, "")
	visible = true
	_refresh()


func close() -> void:
	visible = false


func _label(text: String, color := Color("2d1d14")) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", color)
	_rows.add_child(l)


## Anzeige-Modus gewechselt: Knoepfe/Meldung anpassen, offenen Dialog neu aufbauen.
func _on_mode() -> void:
	Kit.fit(_all)
	Kit.fit(_close)
	Kit.sync(_status_row)
	if visible and _session:
		_refresh()


## Zahl (Textmodus) bzw. Bildreihe (sonst) fuer eine Rohstoffmenge.
func _amount(item: String, n: int) -> void:
	if Anzeige.mode == Anzeige.TEXT:
		_label(str(n))
	else:
		_rows.add_child(Kit.qty(item, n, 18, 16))


## Knopf der Tabelle: Bild (+ Text) je nach Modus.
func _row_button(icon: String, text: String, disabled: bool, action: Callable) -> void:
	var b := Button.new()
	b.disabled = disabled
	b.pressed.connect(action)
	Anzeige.apply(b, icon, text, 36)
	_rows.add_child(Kit.fit(b))


func _refresh() -> void:
	Kit.clear(_rows)
	var state := _session.state
	var who := Net.viewer(state)
	var me := state.players[who]
	var mine := who == state.current_player and Net.controls(who)
	if Anzeige.mode == Anzeige.TEXT:
		for h in ["Rohstoff", "dabei", "im Lager", "", ""]:
			_label(h, Color("7a5a44"))
	else:
		# Kopfzeile: nur Bilder (Hand = dabei, Lager = im Lager), Namen als Tooltip
		_rows.add_child(Control.new())
		_rows.add_child(Kit.rect("ui_hand", 32, "dabei"))
		_rows.add_child(Kit.rect("ui_lager", 32, "im Lager"))
		_rows.add_child(Control.new())
		_rows.add_child(Control.new())
	for item in ResourceConfig.ITEMS:
		_rows.add_child(Kit.item_cell(item, Color("2d1d14"), 16, 22))
		_amount(item, me["inv"][item])
		_amount(item, me["store"][item])
		var it: String = item
		_row_button("akt_einlagern", "→ Lager", not mine or me["inv"][item] <= 0,
			func(): _session.request_store(it, 1))
		_row_button("akt_holen", "← holen",
			not mine or me["store"][item] <= 0 or me["inv"][item] >= state.carry_limit(who),
			func(): _session.request_store(it, -1))


func _store_all() -> void:
	var me := _session.state.current()
	for item in ResourceConfig.ITEMS:
		if me["inv"][item] > 0:
			_session.request_store(item, me["inv"][item])

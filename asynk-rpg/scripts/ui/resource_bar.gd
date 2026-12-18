extends Control
## Rohstoff-Leiste oben links: zeigt das Inventar des Spielers, der gerade
## am Zug ist. Im LAN-Spiel, solange ein anderes Geraet dran ist, das des
## eigenen Spielers. Hoert nur auf die GameSession.

var _session: GameSession
var _title: Label
var _title_badge: HBoxContainer
var _box: VBoxContainer
var _lp: Label
var _lp_row: HBoxContainer
var _grid: GridContainer
var _values := {}
var _icons := {}
## Bildmodus: Item -> Behaelter fuer die Bilderreihe (Menge als n kleine Bilder).
var _counts := {}
var _state: GameState
## Zuletzt gezeigter Stand (Spieler + Mengen), um Zuwachs aufblinken zu lassen.
var _last := {}
var _last_player := -1


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	_session = get_tree().get_first_node_in_group(GameSession.GROUP) as GameSession
	if _session:
		_session.game_started.connect(_refresh)
		_session.move_applied.connect(func(_m, s): _refresh(s))
		_session.turn_started.connect(func(_p, s): _refresh(s))
	Anzeige.changed.connect(_on_mode_changed)


func _exit_tree() -> void:
	if Anzeige.changed.is_connected(_on_mode_changed):
		Anzeige.changed.disconnect(_on_mode_changed)


func _on_mode_changed() -> void:
	if _state != null:
		_refresh(_state)


func _build() -> void:
	var panel := PanelContainer.new()
	panel.position = Vector2(16, 16)
	# Faengt Tipps/Wischen ab, damit die Karte darunter sich nicht bewegt.
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := MenuStyle.parchment()
	panel.add_theme_stylebox_override("panel", bg)
	add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	panel.add_child(box)
	_title = Label.new()
	_title.add_theme_color_override("font_color", MenuStyle.PARCHMENT_TEXT_DIM)
	_title.add_theme_font_size_override("font_size", 14)
	box.add_child(_title)
	_title_badge = HBoxContainer.new()
	_title_badge.visible = false
	box.add_child(_title_badge)
	_lp = Label.new()
	_lp.add_theme_font_size_override("font_size", 18)
	_lp.visible = false
	box.add_child(_lp)
	_lp_row = HBoxContainer.new()
	_lp_row.visible = false
	box.add_child(_lp_row)

	var grid := GridContainer.new()
	_grid = grid
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 2)
	box.add_child(grid)
	for item in ResourceConfig.ITEMS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		row.mouse_filter = Control.MOUSE_FILTER_PASS
		row.tooltip_text = ResourceConfig.ITEM_NAMES[item]
		var icon := MenuStyle.item_icon(item, 28)
		icon.mouse_filter = Control.MOUSE_FILTER_PASS
		row.add_child(icon)
		_icons[item] = icon
		var value := Label.new()
		value.custom_minimum_size.x = 30
		value.add_theme_color_override("font_color", MenuStyle.PARCHMENT_TEXT)
		value.add_theme_font_size_override("font_size", 18)
		row.add_child(value)
		var counts := HBoxContainer.new()  # Bildmodus: Menge als Bilderreihe
		counts.mouse_filter = Control.MOUSE_FILTER_PASS
		counts.visible = false
		row.add_child(counts)
		_counts[item] = counts
		grid.add_child(row)
		_values[item] = value


func _refresh(state: GameState) -> void:
	_state = state
	var shown := _shown_player(state)
	var me := state.players[shown]
	var pic: bool = Anzeige.mode == Anzeige.BILD
	if shown == _last_player:
		for item in _values:
			if int(me["inv"][item]) > int(_last.get(item, 0)):
				_flash(item)
	_last_player = shown
	_last = me["inv"].duplicate()
	_title.text = "Rohstoffe · %s" % me["name"]
	_title.visible = not pic
	_title_badge.visible = pic
	for c in _title_badge.get_children():
		c.queue_free()
		_title_badge.remove_child(c)
	if pic:
		_title_badge.add_child(Toast.icon_rect("ui_lager", 24))
		_title_badge.add_child(TurnHud.badge(shown, me["name"], 24, 16))
		_title_badge.tooltip_text = _title.text
	_grid.columns = 1 if pic else 3
	# LP nur im Kampf-Modus. Maximum: 10 + END-Bonus (Combat.max_lp).
	var has_lp := GameRules.has_feature(state, "combat")
	_lp.visible = has_lp and not pic
	_lp_row.visible = has_lp and pic
	if has_lp:
		var lp := int(me.get("lp", Combat.max_lp(me["char"])))
		var max_lp: int = Combat.max_lp(me["char"])
		_lp.text = "LP %d/%d" % [lp, max_lp]
		_lp.add_theme_color_override("font_color", Color("d02a1c") if lp <= 3 else MenuStyle.PARCHMENT_TEXT)
		for c in _lp_row.get_children():
			c.queue_free()
			_lp_row.remove_child(c)
		if pic:
			var hearts := Anzeige.pips("st_herz", "st_herz_leer", lp, max_lp, 20)
			hearts.tooltip_text = _lp.text
			_lp_row.add_child(hearts)
			_lp_row.tooltip_text = _lp.text
	var limit: int = state.carry_limit(shown)
	for item in _values:
		var n: int = me["inv"][item]
		var label: Label = _values[item]
		label.text = "%d" % n if n < state.carry_limit(_shown_player(state)) else "%d (voll)" % n
		var ratio := float(n) / maxf(1.0, float(limit))
		label.add_theme_color_override("font_color", Color("d94b3d") if ratio >= 1.0 else Color("c99522") if ratio >= 0.7 else MenuStyle.PARCHMENT_TEXT)
		# Bildmodus: Zahl und Bild-Symbol weg, dafuer n Bilder (gelb ab 70 %, rot wenn voll).
		label.visible = not pic
		var counts: HBoxContainer = _counts[item]
		counts.visible = pic
		var lead: Control = _icons[item]
		lead.visible = not pic or n == 0
		lead.modulate = Color(1, 1, 1, 0.35) if pic and n == 0 else Color.WHITE
		for c in counts.get_children():
			c.queue_free()
			counts.remove_child(c)
		if pic and n > 0:
			var tint := Color("ff7a6a") if ratio >= 1.0 else Color("ffd04a") if ratio >= 0.7 else Color.WHITE
			var name: String = ResourceConfig.ITEM_NAMES.get(item, item)
			counts.add_child(Anzeige.count(Icons.item(item), n, name, 20, 16,
				Color("d94b3d") if ratio >= 1.0 else Color("c99522") if ratio >= 0.7 else MenuStyle.PARCHMENT_TEXT, tint))
			if n >= limit:
				counts.add_child(Toast.icon_rect("st_voll", 20))


## Rohstoff kurz hervorheben (hat gerade zugenommen).
func _flash(item: String) -> void:
	var icon: Control = _icons[item]
	var label: Label = _values[item]
	icon.pivot_offset = icon.size / 2.0
	var t := create_tween().set_parallel()
	icon.scale = Vector2(1.5, 1.5)
	t.tween_property(icon, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	label.modulate = Color(0.4, 1.0, 0.4)
	t.tween_property(label, "modulate", Color.WHITE, 0.8)
	var counts: Control = _counts[item]
	counts.modulate = Color(0.4, 1.0, 0.4)
	t.tween_property(counts, "modulate", Color.WHITE, 0.8)


func _shown_player(state: GameState) -> int:
	return Net.viewer(state)

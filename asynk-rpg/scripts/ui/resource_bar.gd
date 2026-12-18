extends Control
## Rohstoff-Leiste oben links: zeigt das Inventar des Spielers, der gerade
## am Zug ist. Im LAN-Spiel, solange ein anderes Geraet dran ist, das des
## eigenen Spielers. Hoert nur auf die GameSession.

var _session: GameSession
var _title: Label
var _lp: Label
var _values := {}
var _icons := {}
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
	_lp = Label.new()
	_lp.add_theme_font_size_override("font_size", 18)
	_lp.visible = false
	box.add_child(_lp)

	var grid := GridContainer.new()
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
		grid.add_child(row)
		_values[item] = value


func _refresh(state: GameState) -> void:
	var shown := _shown_player(state)
	var me := state.players[shown]
	if shown == _last_player:
		for item in _values:
			if int(me["inv"][item]) > int(_last.get(item, 0)):
				_flash(item)
	_last_player = shown
	_last = me["inv"].duplicate()
	_title.text = "Rohstoffe · %s" % me["name"]
	# LP nur im Kampf-Modus. Maximum: 10 + END-Bonus (Combat.max_lp).
	_lp.visible = GameRules.has_feature(state, "combat")
	if _lp.visible:
		var lp := int(me.get("lp", Combat.max_lp(me["char"])))
		_lp.text = "LP %d/%d" % [lp, Combat.max_lp(me["char"])]
		_lp.add_theme_color_override("font_color", Color("d02a1c") if lp <= 3 else MenuStyle.PARCHMENT_TEXT)
	for item in _values:
		var n: int = me["inv"][item]
		var label: Label = _values[item]
		label.text = "%d" % n if n < state.carry_limit(_shown_player(state)) else "%d (voll)" % n
		var ratio := float(n) / maxf(1.0, float(state.carry_limit(shown)))
		label.add_theme_color_override("font_color", Color("d94b3d") if ratio >= 1.0 else Color("c99522") if ratio >= 0.7 else MenuStyle.PARCHMENT_TEXT)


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


func _shown_player(state: GameState) -> int:
	return Net.viewer(state)

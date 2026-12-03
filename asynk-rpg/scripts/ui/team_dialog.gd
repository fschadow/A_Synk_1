class_name TeamDialog
extends Control
## Teams im Spiel (Knopf "Team" im HUD): andere Spieler einladen, Einladungen
## annehmen/ablehnen, das eigene Team verlassen. Teams ziehen gemeinsam, teilen
## die Sicht, duerfen aufs selbe Feld und gewinnen zusammen.

var _session: GameSession
var _rows: VBoxContainer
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
	scroll.custom_minimum_size = Vector2(520, mini(520, int(get_viewport_rect().size.y) - 60))
	panel.add_child(scroll)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(col)
	var title := _text(col, "Teams", Color("5a3b2a"))
	title.add_theme_font_size_override("font_size", 24)
	_text(col, "Ein Team zieht gleichzeitig, teilt die Sicht, darf aufs selbe Feld und gewinnt gemeinsam.",
		Color("7a5a44"), true)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 6)
	col.add_child(_rows)
	_status = _text(col, "", Color("a0402a"), true)
	var close := Button.new()
	close.text = "Schließen"
	close.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	close.pressed.connect(func(): visible = false)
	col.add_child(MenuStyle.touch(close))
	_session = get_tree().get_first_node_in_group(GameSession.GROUP) as GameSession
	if _session:
		_session.move_applied.connect(func(_m, _s): if visible: _refresh())
		_session.move_rejected.connect(func(r): if visible: _status.text = r)


func open() -> void:
	_status.text = ""
	visible = true
	_refresh()


## Offene Einladungen an den eigenen Spieler (fuer den HUD-Knopf).
static func invites_for(state: GameState, me: int) -> Array:
	return state.team_invites.filter(func(inv): return int(inv[1]) == me)


func _refresh() -> void:
	for c in _rows.get_children():
		c.queue_free()
	var state := _session.state
	var me := Net.viewer(state)
	var can := Net.controls(me) and state.is_active(me)
	_text(_rows, "Du: %s – %s" % [state.players[me]["name"],
		"Team %s" % state.team_of(me) if state.team_of(me) != "" else "kein Team"])
	for inv in invites_for(state, me):
		var from := int(inv[0])
		var row := HBoxContainer.new()
		_rows.add_child(row)
		var l := _text(row, "%s lädt dich ins Team ein" % state.players[from]["name"])
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_button(row, "Annehmen", can, func(): _session.request_team_answer(from, true))
		_button(row, "Ablehnen", can, func(): _session.request_team_answer(from, false))
	_rows.add_child(HSeparator.new())
	for i in state.players.size():
		if i == me:
			continue
		var row := HBoxContainer.new()
		_rows.add_child(row)
		var team := state.team_of(i)
		var l := _text(row, "%s%s" % [state.players[i]["name"], "  (Team %s)" % team if team != "" else ""])
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var idx := i
		if state.same_team(me, i):
			_text(row, "in deinem Team", Color("4a7a3a"))
		elif state.team_invites.has([me, i]):
			_text(row, "eingeladen", Color("7a5a44"))
		else:
			_button(row, "Einladen", can, func(): _session.request_team_invite(idx))
	if state.team_of(me) != "":
		_button(_rows, "Team verlassen (beendet deinen Zug)", can, func(): _session.request_team_leave())
	if not can:
		_text(_rows, "Einladen und Annehmen geht nur, wenn du dran bist.", Color("7a5a44"), true)


func _button(parent: Container, text: String, enabled: bool, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.disabled = not enabled
	b.pressed.connect(action)
	parent.add_child(MenuStyle.touch(b))
	return b


func _text(parent: Container, text: String, color := Color("2d1d14"), wrap := false) -> Label:
	var l := Label.new()
	l.text = text
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 200
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l

class_name TeamDialog
extends Control
## Teams im Spiel (Knopf "Team" im HUD): andere Spieler einladen, Einladungen
## annehmen/ablehnen, das eigene Team verlassen. Teams ziehen gemeinsam, teilen
## die Sicht, duerfen aufs selbe Feld und gewinnen zusammen.

const Kit := preload("res://scripts/ui/dialog_bild.gd")
const INFO_TEXT := "Ein Team zieht gleichzeitig, teilt die Sicht, darf aufs selbe Feld und gewinnt gemeinsam."

var _session: GameSession
var _rows: VBoxContainer
var _status: Label
var _status_row: HBoxContainer
var _info: Label
var _title_row: HBoxContainer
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
	col.custom_minimum_size.x = 520
	# Passt der Inhalt nicht auf den Bildschirm, wird er scrollbar.
	MenuStyle.scroll(panel, col, Vector2(60, 60), Vector2(0, 520))
	_title_row = Anzeige.label("ui_team", "Teams", 40, 24, Color("5a3b2a"))
	_title_row.tooltip_text = "Teams: " + INFO_TEXT
	col.add_child(_title_row)
	_info = _text(col, INFO_TEXT, Color("7a5a44"), true)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 6)
	col.add_child(_rows)
	_status_row = Kit.status_row(Color("a0402a"), 16)
	_status = Kit.status_label(_status_row)
	col.add_child(_status_row)
	_close_button = Button.new()
	_close_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_close_button.pressed.connect(func(): visible = false)
	Anzeige.apply(_close_button, "ui_zurueck", "Schließen", 36)
	col.add_child(MenuStyle.touch(_close_button))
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


## Offene Einladungen an den eigenen Spieler (fuer den HUD-Knopf).
static func invites_for(state: GameState, me: int) -> Array:
	return state.team_invites.filter(func(inv): return int(inv[1]) == me)


## Anzeige-Modus gewechselt: Erklaerung/Meldung anpassen, offenen Dialog neu aufbauen.
func _on_mode() -> void:
	_info.visible = Anzeige.shows_text()
	Anzeige.retext(_close_button, "Schließen")
	Kit.sync(_status_row)
	if visible and _session:
		_refresh()


func _refresh() -> void:
	Kit.clear(_rows)
	var state := _session.state
	var me := Net.viewer(state)
	var can := Net.controls(me) and state.is_active(me)
	var icons := Anzeige.shows_icon()
	var texts := Anzeige.shows_text()
	var my_team := state.team_of(me)
	var me_line := "Du: %s – %s" % [state.players[me]["name"], "Team %s" % my_team if my_team != "" else "kein Team"]
	if not icons:
		_text(_rows, me_line)
	else:
		var row := _icon_row(state.players[me], my_team)
		_rows.add_child(row)
		if texts:
			_text(row, me_line)
	for inv in invites_for(state, me):
		var from := int(inv[0])
		var row := HBoxContainer.new()
		_rows.add_child(row)
		var invite_text := "%s lädt dich ins Team ein" % state.players[from]["name"]
		if icons:
			row.add_child(Kit.face_rect(state.players[from], 40))
			row.add_child(Kit.rect("ui_team", 32, invite_text))
		if texts:
			var l := _text(row, invite_text)
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		else:
			row.add_child(_spacer())
		_button(row, "Annehmen", can, func(): _session.request_team_answer(from, true), "st_ok")
		_button(row, "Ablehnen", can, func(): _session.request_team_answer(from, false), "st_nein")
	_rows.add_child(HSeparator.new())
	for i in state.players.size():
		if i == me:
			continue
		var row := HBoxContainer.new()
		_rows.add_child(row)
		var team := state.team_of(i)
		var other_text := "%s%s" % [state.players[i]["name"], "  (Team %s)" % team if team != "" else ""]
		if icons:
			row.add_child(_icon_row(state.players[i], team))
		if texts:
			var l := _text(row, other_text)
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		else:
			row.add_child(_spacer())
		var idx := i
		if state.same_team(me, i):
			_note(row, "in deinem Team", Color("4a7a3a"), "st_ok")
		elif state.team_invites.has([me, i]):
			_note(row, "eingeladen", Color("7a5a44"), "st_warten")
		else:
			_button(row, "Einladen", can, func(): _session.request_team_invite(idx), "ui_team")
	if my_team != "":
		_button(_rows, "Team verlassen (beendet deinen Zug)", can, func(): _session.request_team_leave(), "ui_beenden")
	if not can:
		var why := "Einladen und Annehmen geht nur, wenn du dran bist."
		if icons:
			_rows.add_child(Kit.rect("st_schloss", 36, why))
		if texts:
			_text(_rows, why, Color("7a5a44"), true)


## Gesicht und Team-Zeichen (Team-Symbol + Buchstabe, oder durchgestrichen) eines Spielers.
func _icon_row(p: Dictionary, team: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.add_child(Kit.face_rect(p, 40))
	if team != "":
		row.add_child(Kit.rect("ui_team", 32, "Team %s" % team))
		var l := Label.new()
		l.text = team
		l.add_theme_font_size_override("font_size", 22)
		l.add_theme_color_override("font_color", Color("2d1d14"))
		row.add_child(l)
	else:
		var none := Kit.rect("ui_team", 32, "kein Team")
		none.modulate = Kit.DIM
		row.add_child(none)
		row.add_child(Kit.rect("st_nein", 24, "kein Team"))
	return row


func _spacer() -> Control:
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return sp


## Zustand neben einem Spieler: Symbol (Bild/Beides) und/oder Text.
func _note(row: HBoxContainer, text: String, color: Color, icon: String) -> void:
	if Anzeige.shows_icon():
		row.add_child(Kit.rect(icon, 36, text))
	if Anzeige.shows_text():
		_text(row, text, color)


func _button(parent: Container, text: String, enabled: bool, action: Callable, icon := "") -> Button:
	var b := Button.new()
	b.text = text
	b.disabled = not enabled
	b.pressed.connect(action)
	if icon != "":
		Anzeige.apply(b, icon, text, 36)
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

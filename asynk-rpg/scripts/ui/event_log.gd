class_name EventLog
extends PanelContainer
## "Was ist passiert": sammelt fuer jeden Spieler, den dieses Geraet steuert,
## was andere getan haben, waehrend sie in seinem Sichtfeld waren (Sicht im
## Moment des Zugs, Teams teilen die Sicht). Kommt er wieder dran, steht die
## Liste oben in der Mitte; ein Tipp oder ein paar Sekunden schliessen sie.

const MAX_LINES := 8
const SHOW_SECONDS := 9.0

## Spielerindex -> Array von {"text": String, "icons": Array} (Symbolkette fuer den Bildmodus)
var pending := {}
var _session: GameSession
var _label: Label
var _title: Label
var _title_icon: TextureRect
var _rows: VBoxContainer
var _text := ""
var _lines: Array = []
var _tween: Tween
## Solange das true liefert (z. B. "Gerät weitergeben"), wartet die Anzeige.
var wait_while: Callable = func(): return false


func setup(session: GameSession) -> void:
	_session = session
	session.move_applied.connect(_on_move)
	session.turn_started.connect(_on_turn)
	session.game_started.connect(func(_s): pending.clear())


func _ready() -> void:
	visible = false
	z_index = 500
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", MenuStyle.parchment(16, 10))
	set_anchors_preset(Control.PRESET_CENTER_TOP)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	var box := VBoxContainer.new()
	add_child(box)
	_title = Label.new()
	_title.text = "Was ist passiert?"
	_title.add_theme_color_override("font_color", MenuStyle.PARCHMENT_TEXT_DIM)
	_title.add_theme_font_size_override("font_size", 15)
	box.add_child(_title)
	_title_icon = Toast.icon_rect("ui_info", 26)
	_title_icon.tooltip_text = "Was ist passiert?"
	box.add_child(_title_icon)
	_label = Label.new()
	_label.add_theme_color_override("font_color", MenuStyle.PARCHMENT_TEXT)
	_label.add_theme_font_size_override("font_size", 18)
	box.add_child(_label)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 4)
	box.add_child(_rows)
	_apply_mode()
	Anzeige.changed.connect(_on_mode_changed)
	gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed: dismiss())


## Text zu einem Zug aus Sicht anderer ("" = nicht erwaehnenswert).
static func describe(move: Dictionary, state: GameState) -> String:
	var who: String = state.players[int(move["player"])]["name"]
	match str(move.get("type", "")):
		GameRules.TYPE_MOVE:
			return "%s ist unterwegs" % who
		GameRules.TYPE_HARVEST:
			var what := {ResourceConfig.ACT_FELL: "hat einen Baum gefällt",
				ResourceConfig.ACT_MINE: "hat Stein abgebaut", ResourceConfig.ACT_FISH: "hat gefischt"}
			var text := "%s %s" % [who, what.get(str(move.get("action", "")), "hat gesammelt")]
			var got: Dictionary = move.get("got", {})
			var parts: Array = []
			for item in got:
				if int(got[item]) > 0:
					parts.append("%d %s" % [int(got[item]), ResourceConfig.ITEM_NAMES.get(item, item)])
			return text + (" (%s)" % ", ".join(parts) if not parts.is_empty() else "")
		GameRules.TYPE_INVESTIGATE:
			return "%s hat einen besonderen Ort untersucht" % who
		GameRules.TYPE_GIFT, GameRules.TYPE_TRADE, GameRules.TYPE_QUEST, GameRules.TYPE_PICKUP, GameRules.TYPE_RECRUIT:
			return "%s war bei einem Dorf" % who
		GameRules.TYPE_STORE:
			return "%s war in seinem Lager" % who
		GameRules.TYPE_BUILD:
			return "%s hat gebaut: %s" % [who, Buildings.info(str(move.get("building", ""))).get("name", "")]
		GameRules.TYPE_CRAFT:
			if move.has("vehicle"):
				return "%s hat ein Fahrzeug gebaut: %s" % [who, Vehicles.info(str(move["vehicle"])).get("name", "")]
			if move.has("gear"):
				return "%s hat Ausrüstung hergestellt: %s" % [who, Equipment.info(str(move["gear"])).get("name", "")]
			return "%s hat ein Werkzeug hergestellt: %s" % [who, Crafting.info(str(move.get("tool", ""))).get("name", "")]
		GameRules.TYPE_PROJECT:
			var proj: String = Projects.info(str(move.get("project", ""))).get("name", "")
			if proj == "":
				var entry := Projects.active(state, str(move.get("village", "")))
				proj = Projects.info(str(entry.get("project", ""))).get("name", "")
			return "%s hat für das Dorf gebaut%s: %d %s" % [who, " (%s)" % proj if proj != "" else "",
				int(move.get("amount", 0)), ResourceConfig.ITEM_NAMES.get(str(move.get("item", "")), "")]
		GameRules.TYPE_VORRAT:
			return "%s hat für den Winter eingelagert: %s" % [who,
				Villages.items_text({str(move.get("item", "")): int(move.get("amount", 0))})]
		Combat.TYPE_ATTACK:
			var res := Combat.result_text(move)
			return "%s hat angegriffen: %s" % [who, res] if res != "" else "%s hat angegriffen!" % who
	return ""


## Symbolkette zu einem Zug (wie describe, aber als Bilder; leer = nur Text moeglich).
## Eintraege: Bildname, [Bildname, Menge] oder {"badge": Spielerindex, "name": Name}.
static func describe_icons(move: Dictionary, state: GameState) -> Array:
	var who := int(move["player"])
	var out: Array = [{"badge": who, "name": state.players[who]["name"]}]
	match str(move.get("type", "")):
		GameRules.TYPE_MOVE:
			out.append("feet")
		GameRules.TYPE_HARVEST:
			var act := Icons.action(str(move.get("action", "")))
			out.append(act if act != "" else "akt_sammeln")
			var got: Dictionary = move.get("got", {})
			for item in got:
				if int(got[item]) > 0:
					out.append([Icons.item(str(item)), int(got[item])])
		GameRules.TYPE_INVESTIGATE:
			var site := Icons.place(str(move.get("kind", "")))
			out.append(site if Icons.has(site) else "ui_info")
		GameRules.TYPE_GIFT:
			out.append_array(["ui_dorf", "akt_geschenk"])
		GameRules.TYPE_TRADE:
			out.append_array(["ui_dorf", "akt_handeln"])
		GameRules.TYPE_QUEST:
			out.append_array(["ui_dorf", "akt_auftrag"])
		GameRules.TYPE_PICKUP:
			out.append_array(["ui_dorf", "akt_holen"])
		GameRules.TYPE_RECRUIT:
			out.append_array(["ui_dorf", "ui_team"])
		GameRules.TYPE_STORE:
			out.append("ui_lager")
		GameRules.TYPE_BUILD:
			out.append_array(["tool_hammer", Icons.building(str(move.get("building", "")))])
		GameRules.TYPE_CRAFT:
			out.append("akt_herstellen")
			if move.has("vehicle"):
				out.append(Icons.vehicle(str(move["vehicle"])))
			elif move.has("gear"):
				out.append(Icons.craft(str(move["gear"])))
			else:
				out.append(Icons.craft(str(move.get("tool", ""))))
		GameRules.TYPE_PROJECT:
			var pid := str(move.get("project", ""))
			if pid == "":
				pid = str(Projects.active(state, str(move.get("village", ""))).get("project", ""))
			out.append("ui_dorf")
			if pid != "":
				out.append(Icons.project(pid))
			out.append([Icons.item(str(move.get("item", ""))), int(move.get("amount", 0))])
		GameRules.TYPE_VORRAT:
			out.append_array(["jahr_winter", [Icons.item(str(move.get("item", ""))), int(move.get("amount", 0))]])
		Combat.TYPE_ATTACK:
			out.append("akt_angreifen")
			var r: Dictionary = move.get("kampf", {})
			if not r.is_empty():
				out.append(Icons.enemy(str(r.get("kind", ""))))
				out.append("st_ok" if r.get("treffer", false) else "st_nein")
				if r.get("gegner_besiegt", false):
					out.append("st_stern")
				if r.get("gegen_treffer", false):
					out.append("st_herz_leer")
				if r.get("spieler_besiegt", false):
					out.append("ui_lager")
		_:
			return []
	return out


func _on_move(move: Dictionary, state: GameState) -> void:
	if not move.has("player"):
		return
	var mover := int(move["player"])
	if mover < 0 or mover >= state.players.size():
		return
	var text := describe(move, state)
	if text == "":
		return
	var at: Vector2i = state.players[mover]["pos"]
	for i in state.players.size():
		if not Net.controls(i) or Net.is_ai(i) or state.group(mover).has(i):
			continue
		if not state.visible_now(i).has(at):
			continue
		var lines: Array = pending.get(i, [])
		if lines.is_empty() or lines[-1]["text"] != text:  # "unterwegs" nicht doppelt
			lines.append({"text": text, "icons": describe_icons(move, state)})
		pending[i] = lines.slice(-MAX_LINES)


func _on_turn(player: int, _state: GameState) -> void:
	if not Net.controls(player) or Net.is_ai(player):
		return
	var lines: Array = pending.get(player, [])
	pending.erase(player)
	if lines.is_empty():
		return
	while is_inside_tree() and wait_while.call():
		await get_tree().process_frame
	if not is_inside_tree():
		return  # Szene inzwischen verlassen
	_lines = lines
	var texts: Array = []
	for l in lines:
		texts.append(l["text"])
	_text = "\n".join(texts)
	_apply_mode()
	_fill()
	visible = true
	modulate.a = 1.0
	reset_size()
	position.x = (get_viewport_rect().size.x - get_combined_minimum_size().x) / 2.0
	position.y = 16
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_interval(SHOW_SECONDS)
	_tween.tween_property(self, "modulate:a", 0.0, 0.6)
	_tween.tween_callback(func(): visible = false)


func _exit_tree() -> void:
	if Anzeige.changed.is_connected(_on_mode_changed):
		Anzeige.changed.disconnect(_on_mode_changed)


func _on_mode_changed() -> void:
	_apply_mode()
	_fill()


## Textmodus: ein Textblock wie bisher. Sonst Symbolzeilen (Bildmodus ohne Woerter).
func _apply_mode() -> void:
	var pic := Anzeige.shows_icon()
	_title.visible = not pic or Anzeige.shows_text()
	_title_icon.visible = pic
	_label.visible = not pic
	_rows.visible = pic


func _fill() -> void:
	_label.text = _text
	for c in _rows.get_children():
		c.queue_free()
		_rows.remove_child(c)
	if not Anzeige.shows_icon():
		return
	for l in _lines:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var icons: Array = l["icons"]
		if not icons.is_empty():
			row.add_child(Toast.chain(icons, 28, l["text"]))
		if icons.is_empty() or Anzeige.shows_text():
			var t := Label.new()
			t.text = l["text"]
			t.add_theme_color_override("font_color", MenuStyle.PARCHMENT_TEXT)
			t.add_theme_font_size_override("font_size", 18)
			row.add_child(t)
		_rows.add_child(row)


func dismiss() -> void:
	if _tween:
		_tween.kill()
	visible = false


## Fuer Tests: gezeigter Text ("" = nichts sichtbar).
func shown_text() -> String:
	return _text if visible else ""

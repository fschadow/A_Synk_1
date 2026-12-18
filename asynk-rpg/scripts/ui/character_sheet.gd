class_name CharacterSheet
extends Control
## Charakterbogen im Spiel (Knopf "Charakter" im HUD): Portraet, Attribute,
## daraus berechnete Werte, Begleiter und Beziehungen zu den Staemmen,
## jeweils fuer den Spieler, der gerade dran ist. Nur Anzeige.

var _session: GameSession
var _portrait: TextureRect
var _text: RichTextLabel
var _art := AnimalArt.new()
var _portrait_key := ""
## Knoepfe fuer Attributpunkte und Pfadwahl
var _actions: VBoxContainer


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
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	# Passt der Bogen nicht auf den Bildschirm, wird er scrollbar.
	MenuStyle.scroll(panel, row, Vector2(60, 60), Vector2(0, 640))
	_portrait = TextureRect.new()
	_portrait.custom_minimum_size = Vector2(150, 150)
	_portrait.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(_portrait)
	var col := VBoxContainer.new()
	row.add_child(col)
	_text = RichTextLabel.new()
	_text.bbcode_enabled = true
	_text.fit_content = true
	_text.scroll_active = false
	_text.custom_minimum_size = Vector2(440, 0)
	_text.add_theme_color_override("default_color", Color("2d1d14"))
	col.add_child(_text)
	_actions = VBoxContainer.new()
	_actions.add_theme_constant_override("separation", 6)
	col.add_child(_actions)
	var close := Button.new()
	close.text = "Schließen"
	close.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	close.pressed.connect(func(): visible = false)
	col.add_child(close)
	_session = get_tree().get_first_node_in_group(GameSession.GROUP) as GameSession


func open() -> void:
	visible = true
	_refresh()


func _refresh() -> void:
	var state := _session.state
	var i := Net.viewer(state)
	var p := state.players[i]
	var c: Dictionary = p["char"]
	var key := "%s|%s|%s" % [c["species"], c["fur"], c["cloth"]]
	if key != _portrait_key:
		_portrait_key = key
		_portrait.texture = ImageTexture.create_from_image(_art.portrait(c["species"], AnimalArt.look_for_char(c)))
	var sp := GameData.species(c["species"])
	var t := "[font_size=22][b]%s[/b][/font_size]\n%s (%s) · Herkunftsbonus: %s\n\n" % [
		p["name"], sp.get("name", ""), sp.get("people", ""), _bonus_text(sp.get("bonus", {}))]
	t += "[b]Attribute[/b]\n"
	for id in Attributes.ids():
		var info := Attributes.attr_info(id)
		t += "%s (%s): %d\n" % [info["name"], info["short"], Attributes.value(c, id)]
	t += "\n[b]Werte (je aus zwei Attributen)[/b]\n"
	t += "Bewegung: %d Schritte (END+DEX)\n" % state.move_points(i)
	t += "Aktionen: %d pro Zug (PER+DEX)\n" % state.action_points(i)
	t += "Tragen: %d je Rohstoff (STR+END)\n" % state.carry_limit(i)
	var weather := state.weather()
	t += "Sicht: %d Felder (PER+INT)%s\n" % [state.sight_range(i),
		" – %s" % Weather.NAMES[weather] if Weather.sight_mod(weather) != 0 else ""]
	t += "Diplomatie: ×%.2f (CHA+WIL)\n" % Attributes.diplomacy_factor(c)
	t += "\n[b]Ausrüstung[/b]\n%s\n" % gear_text(p)
	t += "\n[b]Begleiter[/b]\n"
	var comps := Specs.companions(p)
	if comps.is_empty():
		t += "Keiner. Bei einem vertrauten Stamm kannst du einen rekrutieren.\n"
	for comp in comps:
		var ability := Attributes.companion_ability(comp)
		t += "%s – %s\n" % [ability.get("name", ""), ability.get("text", "")]
	t += _progress_text(state, i)
	t += "\n[b]Stämme, die du kennst[/b]\n"
	var known := 0
	for vid in state.villages:
		var cell := WorldObjects.id_cell(vid)
		if not state.is_explored(i, cell):
			continue
		var kind: String = state.villages[vid]
		var rel := Diplomacy.relation(state, i, vid, kind)
		var a := Villages.animal(kind)
		t += "%s (%s): %s (%d)\n" % [a["tribe"], a["village"], Diplomacy.level_name(rel), rel]
		known += 1
	if known == 0:
		t += "Noch keine – erkunde die Welt!\n"
	_text.text = t
	_build_actions(state, i)


## Ausruestung als Text: "Speer (8 Nutzungen), Fellrüstung" oder "Keine".
static func gear_text(p: Dictionary) -> String:
	var parts: Array = []
	for id in Equipment.ORDER:
		if not Equipment.has(p, id):
			continue
		var info := Equipment.info(id)
		if int(info["uses"]) > 0:
			var n := int(Equipment.owned(p)[id])
			parts.append("%s (%d %s)" % [info["name"], n, "Nutzung" if n == 1 else "Nutzungen"])
		else:
			parts.append(str(info["name"]))
	return ", ".join(parts) if not parts.is_empty() else "Keine"


## Erfahrung je Paar und Spezialisierungen.
func _progress_text(state: GameState, i: int) -> String:
	var p := state.players[i]
	var t := "\n[b]Erfahrung[/b] (voll = +1 auf eines der beiden Attribute)\n"
	var names: Dictionary = Specs.data().get("xp_names", {})
	for pair in Specs.xp_pairs():
		var cost := Specs.xp_cost(pair)
		var have := mini(Specs.xp(p, pair), cost)
		var filled := int(10.0 * have / maxi(1, cost))
		t += "%s – %s: %s %d/%d\n" % [str(pair).to_upper(), names.get(pair, ""),
			"█".repeat(filled) + "░".repeat(10 - filled), Specs.xp(p, pair), cost]
	t += "\n[b]Spezialisierungen[/b] (höchstens %d)\n" % Specs.max_active()
	for id in Specs.path_ids():
		var d := Specs.path(id)
		var lvl := Specs.level(state, i, id)
		if lvl > 0:
			t += "[b]%s – Stufe %d[/b]\n" % [d["name"], lvl]
			var levels: Array = d["levels"]
			for k in levels.size():
				t += "  %s Stufe %d: %s%s\n" % ["✓" if k < lvl else "·", k + 1, levels[k],
					"" if k < lvl else " (ab %s %d)" % [str(d["pair"]).to_upper(), int(d["unlock"]) + 2 * k]]
		else:
			var why := Specs.unlock_reason(state, i, id)
			t += "%s: %s\n" % [d["name"], "wählbar!" if why == "" else why]
			t += "  [color=#7a5a44]%s[/color]\n" % " → ".join(d["levels"])
	return t


func _build_actions(state: GameState, i: int) -> void:
	for c in _actions.get_children():
		c.queue_free()
	if not Net.controls(i):
		return
	var p := state.players[i]
	for pair in Specs.ready_pairs(p):
		for attr in str(pair).split("+"):
			var info := Attributes.attr_info(attr)
			var b := Button.new()
			b.text = "+1 %s (%s)" % [info.get("name", attr), str(pair).to_upper()]
			var move := GameRules.make_train(state, pair, attr)
			b.disabled = GameRules.validate(state, _session.map, move) != ""
			b.pressed.connect(func(): _submit(GameRules.make_train(_session.state, pair, attr)))
			_actions.add_child(b)
	for id in Specs.available(state, i):
		var b := Button.new()
		b.text = "Pfad wählen: %s" % Specs.path(id)["name"]
		var pid: String = id
		b.pressed.connect(func(): _submit(GameRules.make_choose_path(_session.state, pid)))
		_actions.add_child(b)


func _submit(move: Dictionary) -> void:
	_session.submit(move)
	_refresh()


static func _bonus_text(bonus: Dictionary) -> String:
	var parts := []
	for id in bonus:
		parts.append("+%d %s" % [int(bonus[id]), Attributes.attr_info(id).get("short", id)])
	return ", ".join(parts) if not parts.is_empty() else "–"

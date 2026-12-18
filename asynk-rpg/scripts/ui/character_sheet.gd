class_name CharacterSheet
extends Control
## Charakterbogen im Spiel (Knopf "Charakter" im HUD): Portraet, Attribute,
## daraus berechnete Werte, Begleiter und Beziehungen zu den Staemmen,
## jeweils fuer den Spieler, der gerade dran ist. Nur Anzeige.

const Kit := preload("res://scripts/ui/dialog_bild.gd")

var _session: GameSession
var _portrait: TextureRect
var _text: RichTextLabel
## Bild-/Beides-Modus: Bogen aus Piktogrammen (im Textmodus leer und unsichtbar)
var _vis: VBoxContainer
var _close_button: Button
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
	_vis = VBoxContainer.new()
	_vis.add_theme_constant_override("separation", 8)
	_vis.custom_minimum_size = Vector2(380, 0)
	col.add_child(_vis)
	_actions = VBoxContainer.new()
	_actions.add_theme_constant_override("separation", 6)
	col.add_child(_actions)
	_close_button = Button.new()
	_close_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_close_button.pressed.connect(func(): visible = false)
	Anzeige.apply(_close_button, "ui_zurueck", "Schließen", 36)
	col.add_child(_close_button)
	_session = get_tree().get_first_node_in_group(GameSession.GROUP) as GameSession
	_on_mode()
	Anzeige.changed.connect(_on_mode)


## Anzeige-Modus gewechselt: Text- bzw. Bildbogen zeigen, offenen Bogen neu aufbauen.
func _on_mode() -> void:
	_text.visible = Anzeige.mode == Anzeige.TEXT
	_vis.visible = Anzeige.mode != Anzeige.TEXT
	Kit.fit(_close_button)
	if visible and _session:
		_refresh()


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
	_portrait.tooltip_text = str(p["name"])
	_portrait.mouse_filter = Control.MOUSE_FILTER_PASS
	Kit.clear(_vis)
	if Anzeige.mode != Anzeige.TEXT:
		_build_visual(state, i, p, sp)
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
	Kit.clear(_actions)
	if not Net.controls(i):
		return
	var p := state.players[i]
	var icons := Anzeige.shows_icon()
	for pair in Specs.ready_pairs(p):
		var pair_row: Container = _actions
		if icons:
			# Bildmodus: das Paar als zwei Knoepfe nebeneinander (je ein Attribut +1)
			pair_row = HBoxContainer.new()
			pair_row.add_theme_constant_override("separation", 8)
			_actions.add_child(pair_row)
			pair_row.add_child(Kit.rect("st_stern", 32, "Erfahrung voll"))
		for attr in str(pair).split("+"):
			var info := Attributes.attr_info(attr)
			var b := Button.new()
			b.text = "+1 %s (%s)" % [info.get("name", attr), str(pair).to_upper()]
			var move := GameRules.make_train(state, pair, attr)
			b.disabled = GameRules.validate(state, _session.map, move) != ""
			b.pressed.connect(func(): _submit(GameRules.make_train(_session.state, pair, attr)))
			if icons:
				b.tooltip_text = b.text
				b.icon = Icons.tex(Icons.attribute(attr))
				b.expand_icon = true
				b.add_theme_constant_override("icon_max_width", 36)
				if not Anzeige.shows_text():
					b.text = "+1"
				Kit.fit(b)
			pair_row.add_child(b)
	for id in Specs.available(state, i):
		var b := Button.new()
		var path_text := "Pfad wählen: %s" % Specs.path(id)["name"]
		var pid: String = id
		b.pressed.connect(func(): _submit(GameRules.make_choose_path(_session.state, pid)))
		if icons:
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 8)
			_actions.add_child(row)
			row.add_child(Kit.pair_icons(str(Specs.path(id)["pair"]), 32))
			Anzeige.apply(b, "ui_plus", path_text, 36)
			row.add_child(Kit.fit(b))
		else:
			b.text = path_text
			_actions.add_child(b)


# --- Bild-/Beides-Modus ---

func _head(icon: String, text: String) -> void:
	_vis.add_child(HSeparator.new())
	_vis.add_child(Anzeige.label(icon, text, 32, 18, Color("5a3b2a")))


func _flow() -> HFlowContainer:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", 14)
	f.add_theme_constant_override("v_separation", 6)
	_vis.add_child(f)
	return f


##  Ein Wert mit Bild, Zahl und den zwei Attributen, aus denen er sich ergibt.
func _value_cell(flow: Container, icon: String, value: String, tip: String, pair: String) -> void:
	var cell := Kit.stat(icon, value, tip, 32, 22, Color("2d1d14"), tip.get_slice(":", 0))
	if pair != "":
		cell.add_child(Kit.pair_icons(pair, 20))
	flow.add_child(cell)


func _build_visual(state: GameState, i: int, p: Dictionary, sp: Dictionary) -> void:
	var c: Dictionary = p["char"]
	var ink := Color("2d1d14")
	var texts := Anzeige.shows_text()
	if texts:
		var name_label := Label.new()
		name_label.text = "%s\n%s (%s) · Herkunftsbonus: %s" % [p["name"], sp.get("name", ""), sp.get("people", ""),
			_bonus_text(sp.get("bonus", {}))]
		name_label.add_theme_color_override("font_color", ink)
		_vis.add_child(name_label)
	var bonus: Dictionary = sp.get("bonus", {})
	if not bonus.is_empty():
		var br := _flow()
		for id in bonus:
			br.add_child(Kit.stat(Icons.attribute(id), "+%d" % int(bonus[id]), "Herkunftsbonus", 32, 22))
	# Attribute: Bild + Zahl
	_head("ui_charakter", "Attribute")
	var attrs := _flow()
	for id in Attributes.ids():
		var info := Attributes.attr_info(id)
		attrs.add_child(Kit.stat(Icons.attribute(id), str(Attributes.value(c, id)),
			"%s (%s)" % [info["name"], info["short"]], 32, 22, ink, str(info["name"])))
	# Werte aus je zwei Attributen
	_head("ui_info", "Werte (je aus zwei Attributen)")
	var vals := _flow()
	_value_cell(vals, "feet", str(state.move_points(i)), "Bewegung: %d Schritte" % state.move_points(i), "end+dex")
	_value_cell(vals, "st_aktionspunkt", str(state.action_points(i)), "Aktionen: %d pro Zug" % state.action_points(i), "per+dex")
	_value_cell(vals, "ui_hand", str(state.carry_limit(i)), "Tragen: %d je Rohstoff" % state.carry_limit(i), "str+end")
	_value_cell(vals, "attr_wahrnehmung", str(state.sight_range(i)), "Sicht: %d Felder" % state.sight_range(i), "per+int")
	var weather := state.weather()
	if Weather.sight_mod(weather) != 0:
		vals.add_child(Kit.rect(Icons.weather(weather), 32, Weather.NAMES[weather]))
	_value_cell(vals, "akt_handeln", "×%.2f" % Attributes.diplomacy_factor(c), "Diplomatie: ×%.2f" % Attributes.diplomacy_factor(c), "cha+wil")
	# Ausruestung
	_head("gear_speer", "Ausrüstung")
	var gear := _flow()
	var any_gear := false
	for id in Equipment.ORDER:
		if not Equipment.has(p, id):
			continue
		any_gear = true
		var ginfo := Equipment.info(id)
		var uses := int(Equipment.owned(p)[id]) if int(ginfo["uses"]) > 0 else 0
		var cell := HBoxContainer.new()
		cell.add_theme_constant_override("separation", 4)
		cell.tooltip_text = str(ginfo["name"]) if uses == 0 else "%s (%d %s)" % [ginfo["name"], uses, "Nutzung" if uses == 1 else "Nutzungen"]
		cell.mouse_filter = Control.MOUSE_FILTER_PASS
		cell.add_child(Kit.rect(Icons.craft(id), 36))
		if uses > 0:
			var ul := Label.new()
			ul.text = str(uses)
			ul.add_theme_font_size_override("font_size", 22)
			ul.add_theme_color_override("font_color", ink)
			cell.add_child(ul)
		if texts:
			var nl := Label.new()
			nl.text = str(ginfo["name"])
			nl.add_theme_color_override("font_color", ink)
			cell.add_child(nl)
		gear.add_child(cell)
	if not any_gear:
		gear.add_child(Kit.rect("st_nein", 32, "Keine"))
	# Begleiter
	_head("ui_team", "Begleiter")
	var comps := Specs.companions(p)
	if comps.is_empty():
		_vis.add_child(Kit.rect("st_nein", 32, "Keiner. Bei einem vertrauten Stamm kannst du einen rekrutieren."))
	for comp in comps:
		var ability := Attributes.companion_ability(comp)
		var crow := HFlowContainer.new()
		crow.add_theme_constant_override("h_separation", 8)
		crow.tooltip_text = "%s – %s" % [ability.get("name", ""), ability.get("text", "")]
		crow.mouse_filter = Control.MOUSE_FILTER_PASS
		_vis.add_child(crow)
		crow.add_child(Kit.rect_tex(Kit.species_portrait(str(comp.get("species", ""))), 44, str(ability.get("name", ""))))
		if int(ability.get("sight", 0)) > 0:
			crow.add_child(Kit.stat("attr_wahrnehmung", "+%d" % int(ability["sight"]), "Sicht", 28, 20))
		if int(ability.get("carry", 0)) > 0:
			crow.add_child(Kit.stat("ui_hand", "+%d" % int(ability["carry"]), "Tragen", 28, 20))
		if int(ability.get("river_cost", 0)) > 0:
			crow.add_child(Kit.rect("gel_river", 28, "Fluss"))
		if bool(ability.get("forecast", false)):
			crow.add_child(Kit.rect("wetter_sun", 28, "Wettervorhersage"))
		var yields: Dictionary = ability.get("yield", {})
		for action in yields:
			crow.add_child(Kit.rect(Icons.action(str(action)), 28, str(action)))
			crow.add_child(Kit.cost_row(yields[action], null, 22))
		if texts:
			var al := Label.new()
			al.text = "%s – %s" % [ability.get("name", ""), ability.get("text", "")]
			al.add_theme_color_override("font_color", ink)
			crow.add_child(al)
	# Erfahrung als Balken je Attribut-Paar
	_head("st_stern", "Erfahrung")
	var xp_names: Dictionary = Specs.data().get("xp_names", {})
	for pair in Specs.xp_pairs():
		var cost := Specs.xp_cost(pair)
		var have := mini(Specs.xp(p, pair), cost)
		var xrow := HBoxContainer.new()
		xrow.add_theme_constant_override("separation", 8)
		xrow.tooltip_text = "%s – %s: %d/%d" % [str(pair).to_upper(), xp_names.get(pair, ""), Specs.xp(p, pair), cost]
		xrow.mouse_filter = Control.MOUSE_FILTER_PASS
		xrow.add_child(Kit.pair_icons(str(pair), 28))
		var bar := ProgressBar.new()
		bar.min_value = 0
		bar.max_value = maxi(1, cost)
		bar.value = have
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(120, 18)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		xrow.add_child(bar)
		var xl := Label.new()
		xl.text = "%d/%d" % [Specs.xp(p, pair), cost]
		xl.add_theme_color_override("font_color", ink)
		xrow.add_child(xl)
		if have >= cost:
			xrow.add_child(Kit.rect("st_ok", 28, "voll"))
		if texts:
			var xn := Label.new()
			xn.text = str(xp_names.get(pair, ""))
			xn.add_theme_color_override("font_color", Color("7a5a44"))
			xrow.add_child(xn)
		_vis.add_child(xrow)
	# Spezialisierungen: Attribut-Paar, Sterne = Stufe, Haken = waehlbar, Schloss = gesperrt
	_head("ui_ziel", "Spezialisierungen")
	for id in Specs.path_ids():
		var d := Specs.path(id)
		var lvl := Specs.level(state, i, id)
		var levels: Array = d["levels"]
		var prow := HBoxContainer.new()
		prow.add_theme_constant_override("separation", 8)
		prow.tooltip_text = "%s\n%s" % [d["name"], "\n".join(levels)]
		prow.mouse_filter = Control.MOUSE_FILTER_PASS
		prow.add_child(Kit.pair_icons(str(d["pair"]), 28))
		prow.add_child(Anzeige.pips("st_stern", "st_stern_leer", lvl, levels.size(), 24))
		if lvl == 0:
			var why := Specs.unlock_reason(state, i, id)
			if why == "":
				prow.add_child(Kit.rect("st_ok", 28, "%s: wählbar!" % d["name"]))
			else:
				prow.add_child(Kit.rect("st_schloss", 28, "%s: %s" % [d["name"], why]))
		if texts:
			var pl := Label.new()
			pl.text = "%s%s" % [d["name"], " – Stufe %d" % lvl if lvl > 0 else ""]
			pl.add_theme_color_override("font_color", ink)
			prow.add_child(pl)
		_vis.add_child(prow)
	# Staemme, die man kennt: Portraet + Herzen
	_head("ui_dorf", "Stämme, die du kennst")
	var tribes := _flow()
	var known := 0
	for vid in state.villages:
		var cell_pos := WorldObjects.id_cell(vid)
		if not state.is_explored(i, cell_pos):
			continue
		var kind: String = state.villages[vid]
		var rel := Diplomacy.relation(state, i, vid, kind)
		var a := Villages.animal(kind)
		var trow := HBoxContainer.new()
		trow.add_theme_constant_override("separation", 6)
		trow.tooltip_text = "%s (%s): %s (%d)" % [a["tribe"], a["village"], Diplomacy.level_name(rel), rel]
		trow.mouse_filter = Control.MOUSE_FILTER_PASS
		trow.add_child(Kit.rect_tex(Kit.species_portrait(Villages.species_of(kind)), 44, str(a["tribe"])))
		trow.add_child(Kit.hearts(rel, 22))
		if texts:
			var tl := Label.new()
			tl.text = trow.tooltip_text
			tl.add_theme_color_override("font_color", ink)
			trow.add_child(tl)
		tribes.add_child(trow)
		known += 1
	if known == 0:
		tribes.add_child(Kit.rect("st_nein", 32, "Noch keine – erkunde die Welt!"))


func _submit(move: Dictionary) -> void:
	_session.submit(move)
	_refresh()


static func _bonus_text(bonus: Dictionary) -> String:
	var parts := []
	for id in bonus:
		parts.append("+%d %s" % [int(bonus[id]), Attributes.attr_info(id).get("short", id)])
	return ", ".join(parts) if not parts.is_empty() else "–"

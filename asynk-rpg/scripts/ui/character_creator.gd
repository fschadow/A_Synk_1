class_name CharacterCreator
extends VBoxContainer
## Optischer Charaktergenerator: Tierart, Fell- und Kleidungsfarbe (mit
## Live-Portraet) und die Verteilung der Attributpunkte. Zeigt die daraus
## berechneten Werte (Bewegung, Tragen, Sicht, Diplomatie) und alle
## Attribut-Paare. Aendert nichts selbst: "Fertig" meldet den Charakter.

signal finished(character: Dictionary)
signal cancelled

const FURS := ["", "f2f0ea", "2c2c3a", "c9b49a", "7a5032", "b04020", "6e6a66", "e0c070"]
const KID_GREEN := Color("3f8f3a")
const CLOTHS := ["3f6e8c", "7a4a2a", "6f9a3a", "8c2f39", "6a3a7a", "3a6a5a", "c08030", "303848"]

var _char: Dictionary
var _title: Label
var _portrait: TextureRect
var _species_box: GridContainer
var _fur_box: HBoxContainer
var _cloth_box: HBoxContainer
var _attr_rows := {}
var _points: Label
var _points_icons: HBoxContainer
var _derived: Label
var _derived_icons: HFlowContainer
var _desc_labels := {}
var _pairs: Label
var _status: Label
var _redraw_pending := false
var _art := AnimalArt.new()
var _player_name := ""
## Tierart-Bilder (Standardfarben), einmal gezeichnet und fuer alle Oeffnungen behalten.
static var _species_tex := {}
var _species_loading := false
## Kindermodus: nur Tierart (+ Farben) und "Fertig"; Attribute werden ausgewogen vergeben.
var _attr_grid: GridContainer
var _points_row: HBoxContainer
var _random_button: Button
var _done_button: Button
var _cancel_button: Button


func _ready() -> void:
	add_theme_constant_override("separation", 10)
	_build()
	Anzeige.changed.connect(_on_anzeige_changed)


func edit(player_name: String, character: Dictionary) -> void:
	_char = Attributes.normalize_char(character)
	if Anzeige.kinder:
		_char["attrs"] = kid_attrs(_char["species"])
	_player_name = player_name
	DriveMenu.set_title(_title, "ui_charakter", "Charakter: %s" % player_name, player_name)
	_status.text = ""
	_refresh()


func _build() -> void:
	_title = DriveMenu.title_row(self, "ui_charakter", "Charakter", 30)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 16)
	add_child(top)
	_portrait = TextureRect.new()
	_portrait.custom_minimum_size = Vector2(170, 170)
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	top.add_child(_portrait)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 6)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(right)
	DriveMenu.prose(MenuStyle.label(right, "Tierart (Herkunft, +1 auf ein Attribut)", 16, true))
	_species_box = GridContainer.new()
	_species_box.columns = 4
	right.add_child(_species_box)
	for sp in GameData.species_order():
		var b := Button.new()
		b.text = GameData.species(sp).get("name", sp)
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(76, 34)
		var species: String = sp
		b.pressed.connect(func(): _set_species(species))
		b.set_meta("species", species)
		b.tooltip_text = b.text
		_species_box.add_child(b)
	DriveMenu.hint(right, "ui_pfote", "Fell", 16)
	_fur_box = HBoxContainer.new()
	right.add_child(_fur_box)
	DriveMenu.hint(right, "gear_fellruestung", "Kleidung", 16)
	_cloth_box = HBoxContainer.new()
	right.add_child(_cloth_box)

	var points_row := HBoxContainer.new()
	points_row.add_theme_constant_override("separation", 8)
	add_child(points_row)
	_points_row = points_row
	_points = MenuStyle.label(points_row, "", 20)
	_points_icons = HBoxContainer.new()
	_points_icons.add_theme_constant_override("separation", 2)
	points_row.add_child(_points_icons)
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 8)
	add_child(grid)
	_attr_grid = grid
	for id in Attributes.ids():
		var info := Attributes.attr_info(id)
		var name_row := Anzeige.label(Icons.attribute(id), "%s (%s)" % [info["name"], info["short"]], 34, 18, DriveMenu.LABEL_COLOR)
		name_row.tooltip_text = "%s (%s): %s" % [info["name"], info["short"], info.get("text", "")]
		grid.add_child(name_row)
		var attr: String = id
		var minus := Button.new()
		minus.text = " − "
		minus.pressed.connect(func(): _change(attr, -1))
		grid.add_child(DriveMenu.ibtn(minus, "ui_minus", " − ", 32))
		var value := MenuStyle.label(grid, "", 20)
		value.custom_minimum_size.x = 56
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var plus := Button.new()
		plus.text = " + "
		plus.pressed.connect(func(): _change(attr, 1))
		grid.add_child(DriveMenu.ibtn(plus, "ui_plus", " + ", 32))
		var desc := MenuStyle.label(grid, info.get("text", ""), 14, true)
		_desc_labels[desc] = info.get("text", "")  # im Bildmodus leer (Zellen bleiben im Raster)
		_attr_rows[id] = {"value": value, "minus": minus, "plus": plus}
	_derived = MenuStyle.label(self, "", 18)
	_derived.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_derived_icons = HFlowContainer.new()
	_derived_icons.add_theme_constant_override("h_separation", 14)
	add_child(_derived_icons)
	_pairs = MenuStyle.label(self, "", 14, true)
	_pairs.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_pairs.custom_minimum_size.x = 440
	_status = MenuStyle.label(self, "", 16)
	_status.add_theme_color_override("font_color", Color(1, 0.75, 0.4))
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	add_child(buttons)
	_random_button = DriveMenu.ibtn(MenuStyle.button(buttons, "Zufällig", _randomize, 120, 18), "ui_wuerfel", "Zufällig")
	_done_button = DriveMenu.ibtn(MenuStyle.button(buttons, "Fertig", _done, 120, 18), "st_ok", "Fertig")
	_cancel_button = DriveMenu.ibtn(MenuStyle.button(buttons, "Abbrechen", func(): cancelled.emit(), 120, 18), "st_nein", "Abbrechen")
	_on_anzeige_changed()


func _swatch(parent: Container, hex: String, selected: bool, on_press: Callable) -> void:
	var b := Button.new()
	b.custom_minimum_size = Vector2(34, 34)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(hex)
	style.set_corner_radius_all(6)
	style.set_border_width_all(3 if selected else 1)
	style.border_color = MenuStyle.ACCENT if selected else Color(0, 0, 0, 0.6)
	for state in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(state, style)
	b.pressed.connect(on_press)
	parent.add_child(b)


func _refresh() -> void:
	for b in _species_box.get_children():
		b.button_pressed = b.get_meta("species") == _char["species"]
	for c in _fur_box.get_children():
		c.queue_free()
	var default_fur: String = GameData.species(_char["species"]).get("look", {}).get("fur", "d9762a")
	for hex in FURS:
		if hex == default_fur:
			continue  # Standardfarbe der Art steht schon vorne
		var h: String = default_fur if hex == "" else hex
		_swatch(_fur_box, h, h == _char["fur"], func(): _char["fur"] = h; _refresh())
	for c in _cloth_box.get_children():
		c.queue_free()
	for hex in CLOTHS:
		var h: String = hex
		_swatch(_cloth_box, h, h == _char["cloth"], func(): _char["cloth"] = h; _refresh())
	var bonus: Dictionary = GameData.species(_char["species"]).get("bonus", {})
	var left := Attributes.points_left(_char)
	for id in _attr_rows:
		var row: Dictionary = _attr_rows[id]
		var base := int(_char["attrs"][id])
		row["value"].text = "%d%s" % [base, " +%d" % int(bonus[id]) if bonus.has(id) else ""]
		row["minus"].disabled = base <= int(Attributes.data()["min"])
		row["plus"].disabled = base >= int(Attributes.data()["start_max"]) or left <= 0
	_points.text = "Noch %d Punkte zu verteilen" % left if left != 0 else "Alle Punkte verteilt"
	_refresh_points(left)
	_derived.text = "Bewegung %d Schritte (END+DEX) · Aktionen %d (PER+DEX) · Tragen %d je Rohstoff (STR+END) · Sicht %d Felder (PER+INT) · Diplomatie ×%.2f (CHA+WIL)" % [
		Attributes.move_points(_char), maxi(1, Attributes.effect(_char, "actions")), Attributes.carry_limit(_char), Attributes.sight_range(_char),
		Attributes.diplomacy_factor(_char)]
	_refresh_derived()
	var lines := []
	for p in Attributes.all_pairs():
		var sum := Attributes.value(_char, p["a"]) + Attributes.value(_char, p["b"])
		lines.append("%s+%s %s: %d" % [p["a"].to_upper(), p["b"].to_upper(), p["name"], sum])
	_pairs.text = "Attribut-Paare: " + " · ".join(lines)
	_queue_redraw()


## Anzeige-Modus gewechselt (oder erster Aufbau): Bild- und Textteile umschalten.
func _on_anzeige_changed() -> void:
	var icons := Anzeige.shows_icon()
	for id in _attr_rows:
		for k in ["minus", "plus"]:
			_attr_rows[id][k].custom_minimum_size.y = 48 if icons else 0
	for d in _desc_labels:
		d.text = _desc_labels[d] if Anzeige.shows_text() else ""  # Zelle bleibt im Raster
	_points.visible = Anzeige.shows_text()
	_derived.visible = Anzeige.shows_text()
	_pairs.visible = Anzeige.shows_text()
	_points_icons.visible = icons
	_derived_icons.visible = icons
	_apply_kinder()
	_update_species_buttons()
	if not _char.is_empty():
		_refresh()


## Kindermodus: Attribute, Werte, "Zufällig" und "Abbrechen" aus; "Fertig" gross und gruen.
func _apply_kinder() -> void:
	var kids := Anzeige.kinder
	_attr_grid.visible = not kids
	_points_row.visible = not kids
	if kids:
		_derived.visible = false
		_derived_icons.visible = false
		_pairs.visible = false
		if not _char.is_empty():
			_char["attrs"] = kid_attrs(_char["species"])
	_random_button.visible = not kids
	_cancel_button.visible = not kids
	if kids:
		_done_button.set_meta("an_px", 56)
		Anzeige.retext(_done_button, "Fertig")
		_done_button.custom_minimum_size = Vector2(160, 72)
		_done_button.add_theme_stylebox_override("normal", MenuStyle.button_style(KID_GREEN))
		_done_button.add_theme_stylebox_override("hover", MenuStyle.button_style(KID_GREEN.lightened(0.15)))
		_done_button.add_theme_stylebox_override("pressed", MenuStyle.button_style(KID_GREEN.darkened(0.15)))
	elif _done_button.custom_minimum_size.y == 72:
		_done_button.set_meta("an_px", 36)
		_done_button.custom_minimum_size = Vector2(120, 48)
		_done_button.add_theme_stylebox_override("normal", MenuStyle.button_style(MenuStyle.BUTTON_COLOR))
		_done_button.add_theme_stylebox_override("hover", MenuStyle.button_style(MenuStyle.BUTTON_HOVER))
		_done_button.add_theme_stylebox_override("pressed", MenuStyle.button_style(MenuStyle.BUTTON_PRESSED))
		DriveMenu.ibtn(_done_button, "st_ok", "Fertig")


## Ausgewogene, gueltige Startwerte (Standardverteilung der Daten; falls die nicht
## passt: alle auf "start", Rest der Reihe nach verteilt – immer gleich).
static func kid_attrs(species: String) -> Dictionary:
	var c := Attributes.default_char(species)
	if Attributes.validate_creation(c) == "":
		return c["attrs"]
	var ids := Attributes.ids()
	for id in ids:
		c["attrs"][id] = int(Attributes.data()["start"])
	var left := Attributes.points_left(c)
	var i := 0
	var guard := 0
	while left > 0 and guard < 1000:
		var id: String = ids[i % ids.size()]
		if int(c["attrs"][id]) < int(Attributes.data()["start_max"]):
			c["attrs"][id] = int(c["attrs"][id]) + 1
			left -= 1
		i += 1
		guard += 1
	return c["attrs"]


## Punkte, die noch zu verteilen sind, als Sterne (alles verteilt: Haken).
func _refresh_points(left: int) -> void:
	for c in _points_icons.get_children():
		_points_icons.remove_child(c)
		c.queue_free()
	if not Anzeige.shows_icon():
		return
	var icon := "st_ok" if left == 0 else ("st_stern" if left > 0 else "st_warnung")
	_points_icons.tooltip_text = "Noch %d Punkte zu verteilen" % left if left != 0 else "Alle Punkte verteilt"
	_points_icons.mouse_filter = Control.MOUSE_FILTER_PASS
	for i in clampi(absi(left), 1, Anzeige.MAX_ICONS):
		_points_icons.add_child(_icon_rect(icon, 30))
	if absi(left) > Anzeige.MAX_ICONS:
		var l := MenuStyle.label(_points_icons, "×%d" % absi(left), 20)
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER


## Abgeleitete Werte als Bild + Zahl (Bewegung, Aktionen, Tragen, Sicht, Diplomatie).
func _refresh_derived() -> void:
	for c in _derived_icons.get_children():
		_derived_icons.remove_child(c)
		c.queue_free()
	if not Anzeige.shows_icon():
		return
	var entries := [
		["feet", str(Attributes.move_points(_char)), "Bewegung (END+DEX)"],
		["st_aktionspunkt", str(maxi(1, Attributes.effect(_char, "actions"))), "Aktionen (PER+DEX)"],
		["ui_lager", str(Attributes.carry_limit(_char)), "Tragen je Rohstoff (STR+END)"],
		["attr_wahrnehmung", str(Attributes.sight_range(_char)), "Sicht (PER+INT)"],
		["akt_handeln", "×%.2f" % Attributes.diplomacy_factor(_char), "Diplomatie (CHA+WIL)"],
	]
	for e in entries:
		var box := HBoxContainer.new()
		box.add_theme_constant_override("separation", 4)
		box.tooltip_text = "%s: %s" % [e[2], e[1]]
		box.mouse_filter = Control.MOUSE_FILTER_PASS
		box.add_child(_icon_rect(e[0], 30))
		var l := MenuStyle.label(box, e[1], 20)
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_derived_icons.add_child(box)


func _icon_rect(icon: String, px: int) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = Icons.tex(icon)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.custom_minimum_size = Vector2(px, px)
	return tr


## Tierart-Knoepfe: im Bild-/Beides-Modus als Portraet (Bilder werden nach und nach gezeichnet).
func _update_species_buttons() -> void:
	var icons := Anzeige.shows_icon()
	for b in _species_box.get_children():
		var sp: String = b.get_meta("species")
		var species_name := str(GameData.species(sp).get("name", sp))
		b.tooltip_text = species_name
		var tex = _species_tex.get(sp)
		if icons and tex != null:
			b.icon = tex
			b.expand_icon = true
			b.add_theme_constant_override("icon_max_width", 56)
			b.text = species_name if Anzeige.shows_text() else ""
			b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER if b.text == "" else HORIZONTAL_ALIGNMENT_LEFT
			b.custom_minimum_size = Vector2(64, 64) if b.text == "" else Vector2(96, 64)
		else:
			b.icon = null
			b.text = species_name
			b.custom_minimum_size = Vector2(76, 34)
	if icons and not _species_loading and _species_tex.size() < GameData.species_order().size():
		_load_species_textures()


func _load_species_textures() -> void:
	_species_loading = true
	for sp in GameData.species_order():
		if _species_tex.has(sp):
			continue
		if not is_inside_tree():
			break
		await get_tree().process_frame
		_species_tex[sp] = ImageTexture.create_from_image(_art.portrait(sp, AnimalArt.look_for(sp)))
		_update_species_buttons()
	_species_loading = false


## Portraet neu zeichnen (dauert einen Moment, deshalb gebuendelt).
func _queue_redraw() -> void:
	if _redraw_pending:
		return
	_redraw_pending = true
	await get_tree().process_frame
	_redraw_pending = false
	var img := _art.portrait(_char["species"], AnimalArt.look_for_char(_char))
	_portrait.texture = ImageTexture.create_from_image(img)


func _set_species(species: String) -> void:
	var keep_attrs: Dictionary = _char["attrs"]
	var keep_cloth: String = _char["cloth"]
	_char = Attributes.default_char(species)
	_char["attrs"] = keep_attrs
	_char["cloth"] = keep_cloth
	_refresh()


func _change(id: String, delta: int) -> void:
	var v := int(_char["attrs"][id]) + delta
	if v < int(Attributes.data()["min"]) or v > int(Attributes.data()["start_max"]):
		return
	if delta > 0 and Attributes.points_left(_char) <= 0:
		return
	_char["attrs"][id] = v
	_refresh()


func _randomize() -> void:
	_char = Net.random_char()
	_refresh()


func _done() -> void:
	if Anzeige.kinder:
		_char["attrs"] = kid_attrs(_char["species"])
	var err := Attributes.validate_creation(_char)
	if err != "":
		_status.text = err
		return
	finished.emit(_char)

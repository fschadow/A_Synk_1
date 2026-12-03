class_name CharacterCreator
extends VBoxContainer
## Optischer Charaktergenerator: Tierart, Fell- und Kleidungsfarbe (mit
## Live-Portraet) und die Verteilung der Attributpunkte. Zeigt die daraus
## berechneten Werte (Bewegung, Tragen, Sicht, Diplomatie) und alle
## Attribut-Paare. Aendert nichts selbst: "Fertig" meldet den Charakter.

signal finished(character: Dictionary)
signal cancelled

const FURS := ["", "f2f0ea", "2c2c3a", "c9b49a", "7a5032", "b04020", "6e6a66", "e0c070"]
const CLOTHS := ["3f6e8c", "7a4a2a", "6f9a3a", "8c2f39", "6a3a7a", "3a6a5a", "c08030", "303848"]

var _char: Dictionary
var _title: Label
var _portrait: TextureRect
var _species_box: GridContainer
var _fur_box: HBoxContainer
var _cloth_box: HBoxContainer
var _attr_rows := {}
var _points: Label
var _derived: Label
var _pairs: Label
var _status: Label
var _redraw_pending := false
var _art := AnimalArt.new()


func _ready() -> void:
	add_theme_constant_override("separation", 10)
	_build()


func edit(player_name: String, character: Dictionary) -> void:
	_char = Attributes.normalize_char(character)
	_title.text = "Charakter: %s" % player_name
	_status.text = ""
	_refresh()


func _build() -> void:
	_title = MenuStyle.title(self, "Charakter", 30)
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
	MenuStyle.label(right, "Tierart (Herkunft, +1 auf ein Attribut)", 16, true)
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
		_species_box.add_child(b)
	MenuStyle.label(right, "Fell", 16, true)
	_fur_box = HBoxContainer.new()
	right.add_child(_fur_box)
	MenuStyle.label(right, "Kleidung", 16, true)
	_cloth_box = HBoxContainer.new()
	right.add_child(_cloth_box)

	_points = MenuStyle.label(self, "", 20)
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 8)
	add_child(grid)
	for id in Attributes.ids():
		var info := Attributes.attr_info(id)
		var name_label := MenuStyle.label(grid, "%s (%s)" % [info["name"], info["short"]], 18)
		name_label.tooltip_text = info.get("text", "")
		var attr: String = id
		var minus := Button.new()
		minus.text = " − "
		minus.pressed.connect(func(): _change(attr, -1))
		grid.add_child(minus)
		var value := MenuStyle.label(grid, "", 20)
		value.custom_minimum_size.x = 56
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var plus := Button.new()
		plus.text = " + "
		plus.pressed.connect(func(): _change(attr, 1))
		grid.add_child(plus)
		MenuStyle.label(grid, info.get("text", ""), 14, true)
		_attr_rows[id] = {"value": value, "minus": minus, "plus": plus}
	_derived = MenuStyle.label(self, "", 18)
	_derived.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_pairs = MenuStyle.label(self, "", 14, true)
	_pairs.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_pairs.custom_minimum_size.x = 440
	_status = MenuStyle.label(self, "", 16)
	_status.add_theme_color_override("font_color", Color(1, 0.75, 0.4))
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	add_child(buttons)
	MenuStyle.button(buttons, "Zufällig", _randomize, 120, 18)
	MenuStyle.button(buttons, "Fertig", _done, 120, 18)
	MenuStyle.button(buttons, "Abbrechen", func(): cancelled.emit(), 120, 18)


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
	_derived.text = "Bewegung %d Schritte (END+DEX) · Aktionen %d (PER+DEX) · Tragen %d je Rohstoff (STR+END) · Sicht %d Felder (PER+INT) · Diplomatie ×%.2f (CHA+WIL)" % [
		Attributes.move_points(_char), maxi(1, Attributes.effect(_char, "actions")), Attributes.carry_limit(_char), Attributes.sight_range(_char),
		Attributes.diplomacy_factor(_char)]
	var lines := []
	for p in Attributes.all_pairs():
		var sum := Attributes.value(_char, p["a"]) + Attributes.value(_char, p["b"])
		lines.append("%s+%s %s: %d" % [p["a"].to_upper(), p["b"].to_upper(), p["name"], sum])
	_pairs.text = "Attribut-Paare: " + " · ".join(lines)
	_queue_redraw()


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
	var err := Attributes.validate_creation(_char)
	if err != "":
		_status.text = err
		return
	finished.emit(_char)

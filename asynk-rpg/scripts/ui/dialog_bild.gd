extends RefCounted
## Gemeinsame Bild-Bausteine fuer Dorf-, Lager-, Handels-, Team-Dialog und den
## Charakterbogen (Piktogramm-Oberflaeche, siehe Autoload "Anzeige").
## Wird per preload eingebunden (kein class_name, braucht keinen Skript-Cache):
##   const Kit := preload("res://scripts/ui/dialog_bild.gd")
## Die Bausteine hier sind fuer die Modi BILD und BEIDES; der TEXT-Modus bleibt
## in den Dialogen selbst wie bisher.

const PORTRAITS := preload("res://assets/npc/Portraits.png")
## Fehlende Menge (z. B. Kosten, die man nicht dabei hat): rot getoent.
const MISSING := Color(1.0, 0.45, 0.4)
## Noch nicht erreichte Menge: blass.
const DIM := Color(1, 1, 1, 0.3)
const INK := Color("2d1d14")

static var _faces := {}
static var _species_faces := {}


# --- Bilder ---

static func rect_tex(tex: Texture2D, px := 24, tip := "") -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = tex
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.custom_minimum_size = Vector2(px, px)
	tr.tooltip_text = tip
	tr.mouse_filter = Control.MOUSE_FILTER_PASS
	return tr


## Piktogramm (Icons.*-Name) als festes Quadrat; tip = Tooltip.
static func rect(icon: String, px := 24, tip := "") -> TextureRect:
	return rect_tex(Icons.tex(icon), px, tip)


## Gesicht (Spielfigur) eines Spielers; wie die Figur auf der Karte.
static func face(p: Dictionary) -> Texture2D:
	var c: Dictionary = p["char"]
	var key := "%s|%s|%s" % [c.get("species", ""), c.get("fur", ""), c.get("cloth", "")]
	if not _faces.has(key):
		_faces[key] = ImageTexture.create_from_image(
			AnimalArt.new().figure(str(c["species"]), AnimalArt.look_for_char(c)))
	return _faces[key]


static func face_rect(p: Dictionary, px := 36) -> TextureRect:
	return rect_tex(face(p), px, str(p.get("name", "")))


## Portraet einer Tierart (Atlas der Staemme).
static func species_portrait(species: String) -> Texture2D:
	if not _species_faces.has(species):
		var at := AtlasTexture.new()
		at.atlas = PORTRAITS
		at.region = Rect2(maxi(0, GameData.species_order().find(species)) * 256, 0, 256, 256)
		_species_faces[species] = at
	return _species_faces[species]


## Zwei Attribut-Bilder nebeneinander fuer ein Paar ("end+dex").
static func pair_icons(pair: String, px := 24) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 1)
	for a in pair.split("+"):
		row.add_child(rect(Icons.attribute(a), px, str(Attributes.attr_info(a).get("name", a))))
	row.tooltip_text = pair.to_upper()
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	return row


## Bild + Zahl (Attributwert u. a.); Zahlen bleiben auch im Bildmodus stehen.
## text_form = Beschriftung davor im Modus BEIDES ("Stärke").
static func stat(icon: String, value: String, tip: String, px := 30, font_size := 20,
		color := INK, text_form := "") -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.add_child(rect(icon, px))
	var l := Label.new()
	l.text = value if text_form == "" or not Anzeige.shows_text() else "%s: %s" % [text_form, value]
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	row.add_child(l)
	row.tooltip_text = tip
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	return row


# --- Mengen ---

## Rohstoff als Bild (Bildmodus) bzw. Bild + Name (sonst), Name als Tooltip.
static func item_cell(item: String, color: Color, font_size := 16, px := 22) -> Control:
	if Anzeige.shows_text():
		return MenuStyle.item_row(item, color, font_size, px)
	return MenuStyle.item_icon(item, maxi(px, 28))


## Menge eines Rohstoffs als Bildreihe (>10: Bild + "x n"); Beides: zusaetzlich die Zahl.
static func qty(item: String, n: int, px := 20, font_size := 16, color := INK,
		tint := Color.WHITE) -> Control:
	var item_name: String = ResourceConfig.ITEM_NAMES.get(item, item)
	if not Anzeige.shows_icon():
		var l := Label.new()
		l.text = str(n)
		l.add_theme_font_size_override("font_size", font_size)
		l.add_theme_color_override("font_color", color)
		return l
	var row := Anzeige.count(Icons.item(item), n, item_name, px, font_size, color, tint)
	if Anzeige.mode == Anzeige.BEIDES and n <= Anzeige.MAX_ICONS and row.get_child_count() > 0:
		var last := row.get_child(row.get_child_count() - 1)
		if last is Label:
			last.text = str(n)
	return row


## Kosten/Gebote als Bildreihe: je Rohstoff n kleine Bilder. have = was man dabei
## hat ({item: n}); fehlende Bilder sind rot getoent. have = null: nichts tonen.
static func cost_row(items: Dictionary, have = null, px := 22, font_size := 16, color := INK) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	for item in items:
		var n := int(items[item])
		var h := n if have == null else int(have.get(item, 0))
		var item_name: String = ResourceConfig.ITEM_NAMES.get(item, item)
		var grp := HBoxContainer.new()
		grp.add_theme_constant_override("separation", 1)
		grp.tooltip_text = "%d %s" % [n, item_name]
		grp.mouse_filter = Control.MOUSE_FILTER_PASS
		if n > Anzeige.MAX_ICONS:
			var one := rect(Icons.item(item), px)
			if h < n:
				one.modulate = MISSING
			grp.add_child(one)
			var l := Label.new()
			l.text = "×%d" % n
			l.add_theme_font_size_override("font_size", font_size)
			l.add_theme_color_override("font_color", MISSING if h < n else color)
			grp.add_child(l)
		else:
			for k in n:
				var one := rect(Icons.item(item), px)
				if k >= h:
					one.modulate = MISSING
				grp.add_child(one)
		row.add_child(grp)
	return row


## Fortschritt einer Menge: `want` Bilder, die ersten `have` kraeftig, der Rest blass.
static func progress(item: String, have: int, want: int, px := 22, font_size := 16, color := INK) -> HBoxContainer:
	var item_name: String = ResourceConfig.ITEM_NAMES.get(item, item)
	var grp := HBoxContainer.new()
	grp.add_theme_constant_override("separation", 1)
	grp.tooltip_text = "%s %d/%d" % [item_name, have, want]
	grp.mouse_filter = Control.MOUSE_FILTER_PASS
	if want > Anzeige.MAX_ICONS:
		grp.add_child(rect(Icons.item(item), px))
		var l := Label.new()
		l.text = "%d/%d" % [have, want]
		l.add_theme_font_size_override("font_size", font_size)
		l.add_theme_color_override("font_color", color)
		grp.add_child(l)
	else:
		for k in want:
			var one := rect(Icons.item(item), px)
			if k >= have:
				one.modulate = DIM
			grp.add_child(one)
	return grp


## Eine Seite eines Handels: Rohstoffe und/oder Karte; nichts = durchgestrichen.
static func side(items: Dictionary, map_spec: String, have = null, px := 24) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	if not items.is_empty():
		row.add_child(cost_row(items, have, px))
	if map_spec != Trade.MAP_NONE:
		row.add_child(rect(map_icon(map_spec), px + 4, Trade.MAP_NAMES.get(map_spec, "")))
	if row.get_child_count() == 0:
		row.add_child(rect("st_nein", px, "nichts"))
	return row


static func map_icon(spec: String) -> String:
	if spec == Trade.MAP_NEAR:
		return "ui_karte_nah"
	if spec == Trade.MAP_ALL:
		return "ui_karte_alles"
	return "st_nein"


## Beziehung als 0..4 Herzen (feindlich 0, neutral 1 ... verbuendet 4).
static func hearts(rel: int, px := 24) -> HBoxContainer:
	var n := 4
	if rel < Diplomacy.HOSTILE:
		n = 0
	elif rel < Diplomacy.FRIENDLY:
		n = 1
	elif rel < Diplomacy.TRUSTED:
		n = 2
	elif rel < Diplomacy.ALLIED:
		n = 3
	var row := Anzeige.pips("st_herz", "st_herz_leer", n, 4, px)
	if rel < Diplomacy.HOSTILE:
		row.add_child(rect("st_warnung", px))
	row.tooltip_text = "%s (%d)" % [Diplomacy.level_name(rel), rel]
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	return row


# --- Meldungen ---

## Meldungszeile: Symbol (Bild/Beides) + Text (Text/Beides). Der Text steht im Label
## row.get_meta("label"); mit say() setzen.
static func status_row(color: Color, font_size := 15) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var ic := rect("st_warnung", 36)
	ic.visible = false
	row.add_child(ic)
	var l := Label.new()
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 200
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	row.add_child(l)
	row.set_meta("icon", ic)
	row.set_meta("label", l)
	return row


static func status_label(row: HBoxContainer) -> Label:
	return row.get_meta("label")


## Meldung zeigen: Text im Label, Symbol (icon) mit dem Text als Tooltip.
static func say(row: HBoxContainer, text: String, icon := "st_warnung") -> void:
	status_label(row).text = text
	var ic: TextureRect = row.get_meta("icon")
	ic.texture = Icons.tex(icon)
	ic.tooltip_text = text
	sync(row)


## Sichtbarkeit von Symbol und Text dem Anzeige-Modus anpassen.
static func sync(row: HBoxContainer) -> void:
	var l := status_label(row)
	var ic: TextureRect = row.get_meta("icon")
	ic.visible = Anzeige.shows_icon() and l.text != "" and ic.texture != null
	l.visible = Anzeige.shows_text() or ic.texture == null


# --- Sonstiges ---

## Knoepfe im Bild-/Beides-Modus mindestens 48 px gross; im Textmodus wie bisher.
## Frischt ausserdem Bild/Text eines mit Anzeige.apply belegten Knopfs auf (bei
## Moduswechsel; die eingebaute Aktualisierung greift nicht bei jedem Knopf).
static func fit(b: Button) -> Button:
	b.custom_minimum_size = Vector2(48, 48) if Anzeige.shows_icon() else Vector2.ZERO
	if b.has_meta("an_text"):
		var tip := b.tooltip_text
		Anzeige.retext(b, str(b.get_meta("an_text")))
		if tip != "" and tip != b.tooltip_text and b.disabled:
			b.tooltip_text = tip  # Fehlergrund behalten
	return b


static func clear(box: Node) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()

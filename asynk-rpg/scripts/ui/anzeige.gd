extends Node
## Autoload "Anzeige": Bild-/Text-Modus der Oberflaeche.
## - BILD (Standard, fuer Kinder, die nicht lesen koennen): Piktogramme, Text nur
##   als Tooltip. Mengen als Reihe kleiner Bilder (5 Aepfel = 5 Aepfelchen).
## - TEXT: wie bisher nur Text.
## - BEIDES: Bild und Text.
## Alle UI-Bausteine bauen ihre Texte/Bilder ueber die Helfer hier (apply,
## label, count, pips); sie aktualisieren sich selbst, wenn der Modus wechselt.

signal changed

enum { BILD, TEXT, BEIDES }

const SETTINGS := "user://settings.cfg"
const MODE_NAMES := ["bild", "text", "beides"]
## Ab dieser Menge steht statt vieler Bilder ein Bild plus Zahl.
const MAX_ICONS := 10

var mode := BILD
## Kindermodus: blendet Schwieriges aus (Attribute, Spezialisierungen, Spieler-Handel,
## Team, Karten-/Zeitoptionen). Die Spielregeln bleiben unveraendert.
var kinder := false


func _ready() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	mode = _parse(str(cfg.get_value("ui", "anzeige", "bild")))
	kinder = bool(cfg.get_value("ui", "kinder", false))


static func _parse(s: String) -> int:
	var i := MODE_NAMES.find(s)
	return BILD if i < 0 else i


func set_mode(m: int) -> void:
	m = clampi(m, BILD, BEIDES)
	if m == mode:
		return
	mode = m
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	cfg.set_value("ui", "anzeige", MODE_NAMES[mode])
	cfg.save(SETTINGS)
	changed.emit()


## Kindermodus ein/aus (schaltet dabei auf Bildanzeige).
func set_kinder(on: bool) -> void:
	if on == kinder:
		return
	kinder = on
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	cfg.set_value("ui", "kinder", kinder)
	if on:
		mode = BILD
		cfg.set_value("ui", "anzeige", MODE_NAMES[mode])
	cfg.save(SETTINGS)
	changed.emit()


## Bilder zeigen? (Bild oder Beides)
func shows_icon() -> bool:
	return mode != TEXT


## Text zeigen? (Text oder Beides)
func shows_text() -> bool:
	return mode != BILD


# --- Bausteine ---

## Knopf nach Modus belegen: icon = Bildname (Icons.*), text = Beschriftung.
## Fehlt das Bild, bleibt immer der Text stehen. Der Text ist stets Tooltip.
## Aktualisiert sich beim Moduswechsel selbst.
func apply(b: Button, icon: String, text: String, px := 32) -> Button:
	b.set_meta("an_icon", icon)
	b.set_meta("an_text", text)
	b.set_meta("an_px", px)
	_refresh_button(b)
	if not b.has_meta("an_hooked"):
		b.set_meta("an_hooked", true)
		var cb := func(): _refresh_button(b)  # Lambda je Knopf (bind() wuerde als gleich gelten)
		changed.connect(cb)
		b.tree_exiting.connect(func():
			if changed.is_connected(cb):
				changed.disconnect(cb))
	return b


## Text eines schon "apply"-ten Knopfes aendern (z. B. Zustand).
func retext(b: Button, text: String, icon := "") -> void:
	b.set_meta("an_text", text)
	if icon != "":
		b.set_meta("an_icon", icon)
	_refresh_button(b)


func _refresh_button(b: Button) -> void:
	if not is_instance_valid(b):
		return
	var icon: String = b.get_meta("an_icon", "")
	var text: String = b.get_meta("an_text", "")
	var tex := Icons.tex(icon)
	var px: int = b.get_meta("an_px", 32)
	b.tooltip_text = text
	if tex != null and shows_icon():
		b.icon = tex
		b.expand_icon = true
		b.add_theme_constant_override("icon_max_width", px)
		b.text = text if shows_text() else ""
	else:
		b.icon = null
		b.text = text


## Bild (+ Text) als Zeile; aktualisiert sich selbst.
func label(icon: String, text: String, px := 28, font_size := 18, font_color := Color.WHITE) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var tr := TextureRect.new()
	tr.texture = Icons.tex(icon)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.custom_minimum_size = Vector2(px, px)
	row.add_child(tr)
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", font_color)
	row.add_child(l)
	row.tooltip_text = text
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	var upd := func():
		var has_icon := tr.texture != null
		tr.visible = has_icon and shows_icon()
		l.visible = shows_text() or not has_icon
	upd.call()
	changed.connect(upd)
	row.tree_exiting.connect(func():
		if changed.is_connected(upd):
			changed.disconnect(upd))
	return row


## Menge als Reihe kleiner Bilder (bis MAX_ICONS), darueber Bild + Zahl.
## Im Textmodus: "Text: n". cap > 0 zeigt freie Plaetze als graue Bilder.
## Gelbe/rote Faerbung ab 70 % bzw. voll wie im Textmodus uebernimmt der
## Aufrufer ueber font_color / tint.
func count(icon: String, n: int, text: String, px := 22, font_size := 18,
		font_color := Color.WHITE, tint := Color.WHITE) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	row.tooltip_text = "%s: %d" % [text, n]
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	var tex := Icons.tex(icon)
	var use_icons := tex != null and shows_icon()
	if use_icons:
		var shown := mini(n, MAX_ICONS)
		for i in shown:
			var tr := TextureRect.new()
			tr.texture = tex
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			tr.custom_minimum_size = Vector2(px, px)
			tr.modulate = tint
			row.add_child(tr)
	if (not use_icons) or n > MAX_ICONS or (shows_text() and use_icons):
		var l := Label.new()
		if not use_icons:
			l.text = "%s: %d" % [text, n]
		elif n > MAX_ICONS:
			l.text = "×%d" % n
		else:
			l.text = "%s" % text
		l.add_theme_font_size_override("font_size", font_size)
		l.add_theme_color_override("font_color", font_color)
		row.add_child(l)
	return row


## Fuellstand als Bilderreihe: `full` volle, Rest als "leer"-Bild.
func pips(full_icon: String, empty_icon: String, filled: int, total: int, px := 22) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	for i in total:
		var tr := TextureRect.new()
		tr.texture = Icons.tex(full_icon if i < filled else empty_icon)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.custom_minimum_size = Vector2(px, px)
		row.add_child(tr)
	row.tooltip_text = "%d / %d" % [filled, total]
	return row

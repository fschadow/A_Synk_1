class_name MenuStyle
extends RefCounted
## Gemeinsames Aussehen fuer Startmenue und LAN-Lobby (dunkelgruene Knoepfe,
## Panel mit runden Ecken). Alles im Code, ohne Theme-Datei.

const BG_COLOR := Color("1d2a24")
const PANEL_COLOR := Color("2b3d33")
const BUTTON_COLOR := Color("3f5a4a")
const BUTTON_HOVER := Color("527561")
const BUTTON_PRESSED := Color("2f4538")
const BUTTON_DISABLED := Color("34443b")
const ACCENT := Color("e8c872")
const TEXT_DIM := Color("b9c8bd")


## Vollbild-Hintergrund + zentriertes Panel. Liefert den Container im Panel.
## Passt der Inhalt nicht auf den Bildschirm, wird er scrollbar (AutoScroll).
static func screen(parent: Control, bg_color := BG_COLOR) -> VBoxContainer:
	var bg := ColorRect.new()
	bg.color = bg_color
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(center)

	var panel := PanelContainer.new()
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = PANEL_COLOR
	panel_style.set_corner_radius_all(16)
	panel_style.set_content_margin_all(32)
	panel.add_theme_stylebox_override("panel", panel_style)
	center.add_child(panel)

	var pages := VBoxContainer.new()
	AutoScroll.wrap(panel, pages, Vector2(96, 96))
	return pages


## Dialog-Panel (Charakter, Handel, Team ...): Inhalt scrollt, wenn er nicht
## passt. reserve = Platz fuer Panel-Rand und Knoepfe ausserhalb des Inhalts.
static func scroll(parent: Container, content: Control, reserve := Vector2(80, 140), max_px := Vector2.ZERO) -> AutoScroll:
	return AutoScroll.wrap(parent, content, reserve, max_px)


static func page(parent: Container, separation := 12) -> VBoxContainer:
	var p := VBoxContainer.new()
	p.add_theme_constant_override("separation", separation)
	parent.add_child(p)
	return p


static func title(parent: Container, text: String, size := 36) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", ACCENT)
	parent.add_child(l)
	return l


static func label(parent: Container, text := "", size := 22, dim := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	if dim:
		l.add_theme_color_override("font_color", TEXT_DIM)
	parent.add_child(l)
	return l


static func button(parent: Container, text: String, action: Callable, min_width := 360.0, size := 26) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(min_width, 64 if size >= 24 else 48)
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_stylebox_override("normal", button_style(BUTTON_COLOR))
	b.add_theme_stylebox_override("hover", button_style(BUTTON_HOVER))
	b.add_theme_stylebox_override("pressed", button_style(BUTTON_PRESSED))
	b.add_theme_stylebox_override("disabled", button_style(BUTTON_DISABLED))
	var focus := button_style(BUTTON_HOVER)
	focus.border_color = ACCENT
	focus.set_border_width_all(2)
	b.add_theme_stylebox_override("focus", focus)
	b.pressed.connect(action)
	parent.add_child(b)
	return b


static func line_edit(parent: Container, placeholder: String, text := "") -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = placeholder
	e.text = text
	e.custom_minimum_size = Vector2(0, 52)
	e.add_theme_font_size_override("font_size", 22)
	parent.add_child(e)
	return e


static func button_style(color: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(10)
	s.set_content_margin_all(12)
	return s


## Mindesthoehe fuer Knoepfe im Spiel (Basis-Pixel; mit UiScale ca. 9 mm am Handy).
const TOUCH_MIN := 48.0


## Knopf touchgross machen (HUD, Dialoge).
static func touch(b: Button) -> Button:
	b.custom_minimum_size.y = maxf(b.custom_minimum_size.y, TOUCH_MIN)
	b.custom_minimum_size.x = maxf(b.custom_minimum_size.x, TOUCH_MIN)
	# Kurzer Klick-Ton bei jedem Knopf (einmal je Knopf verbinden).
	if not b.has_meta("click_sfx"):
		b.set_meta("click_sfx", true)
		b.pressed.connect(func(): Sfx.play("click"))
	return b


# --- Pergament-Look (Rohstoffanzeige links, Seitenmenue rechts) ---

const SHEET := preload("res://assets/ui/Sprite sheet for Basic Pack.png")
const PARCHMENT_TEXT := Color("2d1d14")
const PARCHMENT_TEXT_DIM := Color("5a3b2a")
const BROWN := Color("6b4a2f")
const BROWN_HOVER := Color("7f5a3a")
const BROWN_PRESSED := Color("4e3522")
const BROWN_DISABLED := Color("a98f6d")
const BROWN_TEXT := Color("f3e6c8")


## Bild eines Rohstoffs (res://assets/icons/res_<item>.svg), null wenn keins da ist.
static func item_texture(item: String) -> Texture2D:
	var path := "res://assets/icons/res_%s.svg" % item
	return load(path) if ResourceLoader.exists(path) else null


## Rohstoff-Bild als festes Quadrat (Name als Tooltip).
static func item_icon(item: String, px := 26) -> TextureRect:
	var r := TextureRect.new()
	r.texture = item_texture(item)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = Vector2(px, px)
	r.tooltip_text = ResourceConfig.ITEM_NAMES.get(item, item)
	return r


## Rohstoff als Bild + Name nebeneinander.
static func item_row(item: String, font_color: Color, font_size := 18, px := 26) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.add_child(item_icon(item, px))
	var l := Label.new()
	l.text = ResourceConfig.ITEM_NAMES.get(item, item)
	l.add_theme_color_override("font_color", font_color)
	l.add_theme_font_size_override("font_size", font_size)
	row.add_child(l)
	return row


## Pergament-Hintergrund aus dem UI-Spritesheet (mit Rand).
static func parchment(margin_x := 16, margin_y := 10) -> StyleBoxTexture:
	var bg := StyleBoxTexture.new()
	bg.texture = SHEET
	bg.region_rect = Rect2(153, 57, 30, 30)
	bg.texture_margin_left = 7
	bg.texture_margin_top = 7
	bg.texture_margin_right = 7
	bg.texture_margin_bottom = 7
	bg.content_margin_left = margin_x
	bg.content_margin_right = margin_x
	bg.content_margin_top = margin_y
	bg.content_margin_bottom = margin_y
	return bg


## Theme fuer Panels auf Pergament: braune Knoepfe mit heller Schrift,
## Texte und Schalter dunkelbraun.
static func parchment_theme() -> Theme:
	var t := Theme.new()
	t.set_color("font_color", "Label", PARCHMENT_TEXT)
	var styles := {"normal": BROWN, "hover": BROWN_HOVER, "pressed": BROWN_PRESSED,
		"hover_pressed": BROWN_PRESSED, "disabled": BROWN_DISABLED}
	for state in styles:
		var sb := button_style(styles[state])
		sb.set_content_margin_all(8)
		t.set_stylebox(state, "Button", sb)
	var focus := button_style(BROWN_HOVER)
	focus.draw_center = false
	focus.border_color = ACCENT
	focus.set_border_width_all(2)
	t.set_stylebox("focus", "Button", focus)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		t.set_color(c, "Button", BROWN_TEXT)
	t.set_color("font_disabled_color", "Button", Color("eadcc0"))
	# Schalter (CheckButton) ohne Knopf-Hintergrund: Schrift braun.
	var none := StyleBoxEmpty.new()
	var hover := button_style(Color(0.3, 0.18, 0.08, 0.12))
	hover.set_content_margin_all(4)
	none.set_content_margin_all(4)
	for state in ["normal", "pressed", "disabled", "focus"]:
		t.set_stylebox(state, "CheckButton", none)
	t.set_stylebox("hover", "CheckButton", hover)
	t.set_stylebox("hover_pressed", "CheckButton", hover)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		t.set_color(c, "CheckButton", PARCHMENT_TEXT)
	t.set_color("font_disabled_color", "CheckButton", PARCHMENT_TEXT_DIM)
	return t


## Flacher Knopf (nur Text) auf Pergament: braune Schrift statt heller.
static func parchment_flat(b: Button) -> Button:
	b.flat = true
	for c in ["font_color", "font_focus_color"]:
		b.add_theme_color_override(c, PARCHMENT_TEXT_DIM)
	for c in ["font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(c, PARCHMENT_TEXT)
	return b

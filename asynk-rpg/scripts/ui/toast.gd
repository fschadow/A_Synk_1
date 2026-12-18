class_name Toast
extends Control
## Kurzmeldungen oben in der Mitte: Warteschlange, hoechstens MAX_VISIBLE
## gleichzeitig sichtbar, jede SHOW_SECONDS lang. Ist die Schlange zu lang,
## fallen die aeltesten wartenden Meldungen weg. Reine Anzeige.
## Bildmodus: statt des Satzes eine Symbolkette (Satz bleibt Tooltip). Kommt die
## Meldung nur als fertiger Satz aus dem Regelteil, ordnen `symbols()` bekannte
## Namen und Schluesselwoerter Symbolen zu; Unbekanntes bleibt als Text stehen.

const MAX_VISIBLE := 3
const MAX_QUEUE := 6
const SHOW_SECONDS := 1.5

## Schluesselwort (klein) -> Bild. Reihenfolge = Reihenfolge in der Kette.
const KEYWORDS := [
	["gebaut", "tool_hammer"], ["bauen", "tool_hammer"], ["hergestellt", "akt_herstellen"],
	["herstellen", "akt_herstellen"], ["eingelagert", "akt_einlagern"], ["eigenen lager", "ui_lager"], ["im lager", "ui_lager"],
	["trifft", "akt_angreifen"], ["verfehlt", "akt_angreifen"], ["angreifen", "akt_angreifen"],
	["gegner", "akt_angreifen"], ["kampf", "akt_angreifen"],
	["schritte", "feet"], ["hinlaufen", "feet"], ["aktion", "st_aktionspunkt"],
	["inventar", "st_voll"], ["tragen", "st_voll"], ["voll", "st_voll"],
	["dorf", "ui_dorf"], ["auftrag", "akt_auftrag"], ["aufträge", "akt_auftrag"],
	["handel", "akt_handeln"], ["angebot", "akt_handeln"], ["geschenk", "akt_geschenk"],
	["team", "ui_team"], ["einladung", "ui_team"], ["begleiter", "ui_team"],
	["fische", "akt_fischen"], ["fischen", "akt_fischen"], ["baum", "ort_tree_apple"],
	["steine", "ort_stone"], ["sammeln", "akt_sammeln"], ["untersucht", "ui_info"],
	["versperrt", "blocked"], ["besetzt", "blocked"], ["begehbar", "blocked"], ["erreichbar", "blocked"],
	["zugefroren", "jahr_winter"], ["zu kalt", "jahr_winter"], ["winter", "jahr_winter"],
	["schwimmen", "gel_deep"], ["dürre", "wetter_drought"],
	["erfahrung", "ui_charakter"], ["attribut", "ui_charakter"],
	["pausiert", "ui_lan"], ["verbindung", "ui_lan"], ["fehlt", "st_nein"],
	["nichts", "st_nein"], ["keine ", "st_nein"], ["kein ", "st_nein"], ["nicht genug", "st_nein"],
	["leer", "st_nein"], ["schon ", "st_ok"], ["besiegt", "st_stern"],
	["spiel ist vorbei", "ui_beenden"], ["rundenlimit", "st_runde"],
]
## Beginnt die Meldung so, ist es eine Erfolgsmeldung (statt Warnung).
const OK_PREFIXES := ["gebaut", "hergestellt", "eingelagert"]
## Kampfmeldungen: weder Warnung noch Erfolg als Vorzeichen.
const NEUTRAL_WORDS := ["trifft", "verfehlt", "besiegt", "getroffen"]

static var _names: Array = []

var _queue: Array[String] = []
var _icons := {}
var _box: VBoxContainer


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 600
	_box = VBoxContainer.new()
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_box.position.y = 12
	_box.add_theme_constant_override("separation", 6)
	add_child(_box)


## Meldung einreihen (gleiche Meldung wie gerade sichtbar/wartend wird ignoriert).
## icons: Symbolkette fuer den Bildmodus (leer = aus dem Satz ableiten).
func push(text: String, icons: Array = []) -> void:
	if text == "" or _queue.has(text) or visible_texts().has(text):
		return
	_queue.append(text)
	if not icons.is_empty():
		_icons[text] = icons
	while _queue.size() > MAX_QUEUE:
		_icons.erase(_queue.pop_front())
	_pump()


func visible_texts() -> Array:
	var out := []
	if _box:
		for c in _box.get_children():
			if not c.is_queued_for_deletion():
				out.append(str(c.get_meta("toast_text", "")))
	return out


func _pump() -> void:
	while not _queue.is_empty() and visible_texts().size() < MAX_VISIBLE:
		var text: String = _queue.pop_front()
		_show(text, _icons.get(text, []))
		_icons.erase(text)


func _show(text: String, icons: Array) -> void:
	if icons.is_empty() and Anzeige.shows_icon():
		icons = symbols(text)
	var item: Control
	if Anzeige.mode == Anzeige.TEXT or icons.is_empty():
		item = _text_item(text)
	else:
		item = _icon_item(text, icons)
	item.set_meta("toast_text", text)
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_child(item)
	var t := create_tween()
	t.tween_interval(SHOW_SECONDS)
	t.tween_property(item, "modulate:a", 0.0, 0.25)
	t.tween_callback(func():
		item.queue_free()
		_pump.call_deferred())


static func _style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.11, 0.16, 0.13, 0.92)
	style.border_color = MenuStyle.ACCENT
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(10)
	return style


func _text_item(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 20)
	label.add_theme_color_override("font_color", Color("f3e6c8"))
	label.add_theme_stylebox_override("normal", _style())
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label


func _icon_item(text: String, icons: Array) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _style())
	panel.tooltip_text = text
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(chain(icons, 32))
	if Anzeige.shows_text():
		var l := Label.new()
		l.text = text
		l.add_theme_font_size_override("font_size", 20)
		l.add_theme_color_override("font_color", Color("f3e6c8"))
		row.add_child(l)
	panel.add_child(row)
	return panel


# --- Symbolketten (auch von EventLog und TurnHud benutzt) ---

## Reihe aus Bildern. Eintraege: Bildname (String), [Bildname, Menge] (Array)
## {"badge": Spielerindex, "name": Name} (Spieler-Marke) oder fertiges Control. Unbekannte Bildnamen entfallen.
static func chain(entries: Array, px := 28, tip := "") -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	row.tooltip_text = tip
	for e in entries:
		if e is Control:
			row.add_child(e)
		elif e is Dictionary:  # Spieler-Marke: {"badge": Index, "name": Name}
			row.add_child(TurnHud.badge(int(e["badge"]), str(e.get("name", "")), maxi(16, px - 4), maxi(14, px / 2)))
		elif e is Array:
			var name := str(e[0])
			if Icons.has(name):
				var c := Anzeige.count(name, int(e[1]), name, maxi(16, px - 6), maxi(14, px / 2))
				c.tooltip_text = ""
				row.add_child(c)
		elif Icons.has(str(e)):
			row.add_child(icon_rect(str(e), px))
	return row


static func icon_rect(name: String, px := 28, tint := Color.WHITE) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = Icons.tex(name)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.custom_minimum_size = Vector2(px, px)
	tr.modulate = tint
	return tr


## Name -> Bild-Tabelle (laengste Namen zuerst, damit "Schattenwolf" vor "Wolf" greift).
static func _name_table() -> Array:
	if not _names.is_empty():
		return _names
	var t: Array = []
	for id in ResourceConfig.ITEM_NAMES:
		t.append([str(ResourceConfig.ITEM_NAMES[id]), Icons.item(id)])
	for id in Buildings.DATA:
		t.append([str(Buildings.info(id).get("name", "")), Icons.building(id)])
	for id in Vehicles.DATA:
		t.append([str(Vehicles.info(id).get("name", "")), Icons.vehicle(id)])
	for id in Equipment.DATA:
		t.append([str(Equipment.info(id).get("name", "")), Icons.craft(id)])
	for id in Crafting.DATA:
		t.append([str(Crafting.info(id).get("name", "")), Icons.craft(id)])
	for id in Projects.DATA:
		t.append([str(Projects.info(id).get("name", "")), Icons.project(id)])
	for id in Combat.DATA:
		t.append([str(Combat.info(id).get("name", "")), Icons.enemy(id)])
	for id in Weather.NAMES:
		t.append([str(Weather.NAMES[id]), Icons.weather(id)])
	for id in Terrain.NAMES:
		t.append([str(Terrain.NAMES[id]), Icons.terrain(id)])
	for id in Sites.NAMES:
		t.append([str(Sites.NAMES[id]), Icons.place(id)])
	for id in TileInfo.KIND_NAMES:
		t.append([str(TileInfo.KIND_NAMES[id]), Icons.place(id)])
	var seasons := ["fruehling", "sommer", "herbst", "winter"]
	for i in Terrain.SEASON_NAMES.size():
		t.append([str(Terrain.SEASON_NAMES[i]), Icons.season(seasons[i])])
	var out: Array = []
	for e in t:
		if str(e[0]).length() >= 3 and Icons.has(str(e[1])):
			out.append(e)
	out.sort_custom(func(a, b): return str(a[0]).length() > str(b[0]).length())
	_names = out
	return _names


## Bild zu einem genauen Namen ("Wiese", "Schattenwolf", ...), "" wenn keins passt.
static func icon_for_name(name: String) -> String:
	for e in _name_table():
		if str(e[0]) == name:
			return str(e[1])
	return ""


## Symbolkette zu einem fertigen Satz. Leer = nichts Sicheres erkannt (dann bleibt
## der Satz als Text stehen). Bei Fehlermeldungen steht ein Warnzeichen vorn.
static func symbols(text: String) -> Array:
	var low := text.to_lower()
	var found: Array = []
	var rest := text
	for e in _name_table():
		var name := str(e[0])
		var at := rest.find(name)
		if at < 0:
			continue
		var n := _number_before(rest, at)
		var icon := str(e[1])
		found.append([icon, n] if n > 1 else icon)
		rest = rest.substr(0, at) + " ".repeat(name.length()) + rest.substr(at + name.length())
	var words: Array = []
	for k in KEYWORDS:
		if low.contains(str(k[0])) and not words.has(k[1]) and Icons.has(str(k[1])):
			words.append(k[1])
	if words.is_empty() and found.is_empty():
		return []
	var lead := "st_warnung"
	for p in OK_PREFIXES:
		if low.begins_with(p):
			lead = "st_ok"
	for w in NEUTRAL_WORDS:
		if low.contains(w):
			lead = ""
	var out: Array = []
	if lead != "":
		out.append(lead)
	out.append_array(words)
	out.append_array(found)
	# nur ein Warnzeichen allein sagt nichts: Text bleibt
	return out if out.size() > 1 or lead == "" else []


## Zahl direkt vor Position at ("3 Holz" -> 3), sonst 0.
static func _number_before(s: String, at: int) -> int:
	var i := at - 1
	while i >= 0 and s[i] == " ":
		i -= 1
	var end := i
	while i >= 0 and s[i] >= "0" and s[i] <= "9":
		i -= 1
	return int(s.substr(i + 1, end - i)) if end > i else 0

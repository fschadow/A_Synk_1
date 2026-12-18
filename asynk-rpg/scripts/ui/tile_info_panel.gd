class_name TileInfoPanel
extends PanelContainer
## Feldinfo als kleiner Pergament-Zettel direkt am Feld: Rechtsklick (PC),
## langes Druecken (Handy) oder "Info zum Feld" im Feldmenue. Zeigt immer die
## Sicht des eigenen Spielers. Ein Tipp/Klick woanders, ESC oder ein neuer Zug
## schliessen ihn. Nur Anzeige.

const NO_CELL := Vector2i(2147483647, 0)

var cell := NO_CELL
var _label: Label
var _rows: VBoxContainer
var _session: GameSession
var _fog: FogView


func setup(session: GameSession, fog: FogView) -> void:
	_session = session
	_fog = fog
	session.move_applied.connect(func(_m, _s): if visible: _update())
	session.turn_started.connect(func(_p, _s): hide_info())


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", MenuStyle.parchment(14, 10))
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 6)
	add_child(content)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 4)
	content.add_child(_rows)
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 17)
	_label.add_theme_color_override("font_color", MenuStyle.PARCHMENT_TEXT)
	_label.custom_minimum_size.x = 240
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(_label)
	visible = false
	Anzeige.changed.connect(func():
		if visible and cell != NO_CELL:
			_update())


## Info zu diesem Feld neben dem Bildschirmpunkt zeigen (im Fenster bleiben).
func show_at(c: Vector2i, screen_pos: Vector2) -> void:
	cell = c
	_update()
	size = Vector2.ZERO
	var sz := get_combined_minimum_size()
	var vp := get_viewport_rect().size
	var pos := screen_pos + Vector2(18, -sz.y - 12)
	if pos.y < 8:
		pos.y = screen_pos.y + 24
	pos.x = clampf(pos.x, 8, maxf(8, vp.x - sz.x - 8))
	pos.y = clampf(pos.y, 8, maxf(8, vp.y - sz.y - 8))
	position = pos
	visible = true
	Sfx.play("menu_open")


func hide_info() -> void:
	visible = false
	cell = NO_CELL


func text() -> String:
	return _label.text if visible else ""


func _update() -> void:
	if _session == null or _session.state == null or cell == NO_CELL:
		return
	var viewer := _fog.viewer(_session.state) if _fog else -1
	_label.text = TileInfo.describe(_session.state, _session.map, _session.objects, cell, viewer)
	var note := bridge_note(cell, viewer)
	if note != "":
		_label.text += "\n" + note
	# Anzeige-Modus: Text (wie immer), Bildzeilen, oder beides.
	_label.visible = Anzeige.shows_text()
	_rows.visible = Anzeige.shows_icon()
	for c in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	if Anzeige.shows_icon():
		_build_rows(viewer, note != "")
		_ignore_mouse(_rows)


## Bruecken-Zeile fuer ein erkundetes Feld ("" = keine): auf dem Dorf mit Bruecke
## und auf Flussfeldern in deren Naehe (Wegkosten siehe GameRules.near_bridge).
func bridge_note(c: Vector2i, viewer: int) -> String:
	var s := _session.state
	if s == null or _session.map == null or (viewer >= 0 and not s.is_explored(viewer, c)):
		return ""
	if s.bruecken.has(c):
		return "Brücke steht hier (Fluss in der Nähe: nur 1 Schritt)"
	if _session.map.kind_at(c) != Terrain.RIVER or not GameRules.near_bridge(s.bruecken, c):
		return ""
	var best := Vector2i.ZERO
	var best_d := 1 << 30
	for b in s.bruecken:
		var d := HexCoord.distance(b, c)
		if d < best_d:
			best_d = d
			best = b
	return "Fluss: nur 1 Schritt dank Brücke bei %s" % _village_name(best)


func _village_name(c: Vector2i) -> String:
	for id in _session.objects.ids_at(c):
		var k := _session.objects.kind(id)
		if Villages.is_village(k):
			return str(Villages.animal(k).get("village", "Dorf"))
	return "Dorf"


# --- Bild-Modus: Bildzeilen statt Text ---

const BIG := 40
const MID := 28
const SMALL := 22
const INK := MenuStyle.PARCHMENT_TEXT


func _build_rows(viewer: int, has_bridge_note: bool) -> void:
	var s := _session.state
	var map := _session.map
	if not map.is_walkable(cell):
		_rows.add_child(_row([_pic("st_nein", BIG, "Außerhalb der Karte")], "Außerhalb der Karte"))
		return
	if viewer >= 0 and not s.is_explored(viewer, cell):
		_rows.add_child(_row([_pic("wetter_fog", BIG, "Unerkundet")], "Unerkundet"))
		return
	var kind := map.kind_at(cell)
	var cost := GameRules.step_cost(s, map, cell)
	var title: String = Terrain.NAMES.get(kind, kind)
	var terrain_parts: Array = [_pic(Icons.terrain(kind), BIG, title)]
	if Terrain.is_frozen(kind, s.season(), s.winter_level()):
		terrain_parts.append(_pic("jahr_winter", MID, "zugefroren"))
	if cost > 0:
		terrain_parts.append(Anzeige.count("feet", cost, "Schritte", SMALL, 16, INK))
	else:
		terrain_parts.append(_pic("st_nein", MID, "nicht begehbar"))
	_rows.add_child(_row(terrain_parts, title))
	var who := viewer if viewer >= 0 else s.current_player
	for id in _session.objects.ids_at(cell):
		var k := _session.objects.kind(id)
		if Sites.is_site(k):
			if not Sites.is_known(s, who, id, k):
				continue
			var parts: Array = [_pic(Icons.place(k), BIG, Sites.site_name(k))]
			if s.sites.has(id):
				parts.append(_pic("st_ok", MID, "schon untersucht"))
			else:
				parts.append(_pic("akt_untersuchen", MID, "noch nicht untersucht"))
				parts.append(Anzeige.count("feet", Sites.step_cost(s, who), "Schritte", SMALL, 16, INK))
			_rows.add_child(_row(parts, Sites.site_name(k)))
			continue
		if Villages.is_village(k):
			var a := Villages.animal(k)
			var rel := Diplomacy.relation(s, who, id, k)
			var level := _relation_level(rel)
			var hearts := Anzeige.pips("st_herz", "st_herz_leer", level, 4, SMALL)
			hearts.tooltip_text = Diplomacy.level_name(rel)
			var vparts: Array = [_pic("ui_dorf", BIG, "%s (%s)" % [a["tribe"], a["village"]]), hearts]
			if rel < Diplomacy.HOSTILE:
				vparts.append(_pic("st_warnung", MID, Diplomacy.level_name(rel)))
			_rows.add_child(_row(vparts, "%s (%s)" % [a["tribe"], a["village"]]))
			continue
		_rows.add_child(_resource_row(id, k))
	for i in s.players.size():
		if s.players[i]["camp"] == cell:
			_rows.add_child(_row([_pic("ui_lager", BIG, "Lager von %s" % s.players[i]["name"])], "Lager von %s" % s.players[i]["name"]))
		if s.players[i]["pos"] == cell:
			_rows.add_child(_row([_pic("ui_spieler", BIG, "Hier steht %s" % s.players[i]["name"])], "Hier steht %s" % s.players[i]["name"]))
	if has_bridge_note:
		_rows.add_child(_row([_pic("proj_bruecke", BIG, "Brücke"),
			Anzeige.count("feet", 1, "Schritt", SMALL, 16, INK)], "Brücke"))


## Beziehungsstufe 0-4 (Herzen): feindlich, neutral, freundlich, vertraut, verbuendet.
func _relation_level(rel: int) -> int:
	if rel < Diplomacy.HOSTILE:
		return 0
	if rel < Diplomacy.FRIENDLY:
		return 1
	if rel < Diplomacy.TRUSTED:
		return 2
	if rel < Diplomacy.ALLIED:
		return 3
	return 4


## Rohstoff-Objekt: Bild, Vorrat als Punkte (Bildreihe), Nachwachs-Runden, Ertrag.
func _resource_row(id: String, kind: String) -> Control:
	var s := _session.state
	var name := TileInfo.object_name(s, kind)
	var icon := Icons.place(kind)
	if not Icons.has(icon):
		icon = "res_fisch" if Terrain.is_water(kind) else icon
	var parts: Array = [_pic(icon, BIG, name)]
	var full := ResourceConfig.stock(kind)
	# Ertrag: Aktionsbild + Rohstoffbilder
	var yield_item := ""
	for action in [ResourceConfig.ACT_COLLECT, ResourceConfig.ACT_MINE, ResourceConfig.ACT_FISH]:
		if ResourceConfig.action_fits(action, kind):
			var items := ResourceConfig.yields(action, kind, s.season()).keys()
			if yield_item == "" and not items.is_empty():
				yield_item = str(items[0])
			if not s.is_gone(id):
				var yrow := HBoxContainer.new()
				yrow.add_theme_constant_override("separation", 2)
				yrow.add_child(_pic(Icons.action(action), SMALL, ""))
				for it in items:
					yrow.add_child(_pic(Icons.item(it), SMALL, ResourceConfig.ITEM_NAMES.get(it, it)))
				parts.append(yrow)
			break
	if s.is_gone(id):
		parts.append(_pic("st_nein", MID, "weg"))
		var r: Dictionary = s.resources.get(id, {})
		if r.get("regrow", false):
			var left := ResourceConfig.FOREST_REGROW_ROUNDS - (s.round_number - int(r["since"]))
			parts.append(Anzeige.count("st_mond", maxi(left, 1), "Runden", SMALL, 16, INK))
		return _row(parts, name)
	var now := s.resource_amount(id, kind)
	var stock_icon := Icons.item(yield_item) if yield_item != "" else "res_selten"
	var pips := HBoxContainer.new()
	pips.add_theme_constant_override("separation", 2)
	for i in full:
		var p := _pic(stock_icon, SMALL, "%d/%d" % [now, full])
		if i >= now:
			p.modulate = Color(1, 1, 1, 0.28)
		pips.add_child(p)
	parts.append(pips)
	if now < full and ResourceConfig.regrows(kind) and s.resources.has(id):
		var since := int(s.resources[id]["since"])
		var left2 := ResourceConfig.REGROW_ROUNDS - ((s.round_number - since) % ResourceConfig.REGROW_ROUNDS)
		parts.append(Anzeige.count("st_mond", left2, "Runden", SMALL, 16, INK))
	elif now == 0:
		parts.append(_pic("st_nein", MID, "leer"))
	return _row(parts, name)


func _row(parts: Array, tip: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.tooltip_text = tip
	for p in parts:
		if p is Control:
			p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(p)
	return row


func _pic(icon: String, px: int, tip: String) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = Icons.tex(icon)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.custom_minimum_size = Vector2(px, px)
	tr.tooltip_text = tip
	return tr


func _ignore_mouse(n: Node) -> void:
	if n is Control:
		(n as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c in n.get_children():
		_ignore_mouse(c)

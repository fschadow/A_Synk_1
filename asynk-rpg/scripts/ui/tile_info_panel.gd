class_name TileInfoPanel
extends PanelContainer
## Feldinfo als kleiner Pergament-Zettel direkt am Feld: Rechtsklick (PC),
## langes Druecken (Handy) oder "Info zum Feld" im Feldmenue. Zeigt immer die
## Sicht des eigenen Spielers. Ein Tipp/Klick woanders, ESC oder ein neuer Zug
## schliessen ihn. Nur Anzeige.

const NO_CELL := Vector2i(2147483647, 0)

var cell := NO_CELL
var _label: Label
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
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 17)
	_label.add_theme_color_override("font_color", MenuStyle.PARCHMENT_TEXT)
	_label.custom_minimum_size.x = 240
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_label)
	visible = false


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

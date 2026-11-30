class_name ResourcePips
extends Node2D
## Ressourcen-Symbole an den Feldern (wie in Civilization), fuer den Spieler,
## der gerade an diesem Geraet dran ist (Hotseat: wechselt mit dem Zug):
## - nie erkundet -> nichts
## - erkundet, aber gerade nicht in Erkundungsweite -> Symbol + Hoechstmenge
##   als graue Pips (man weiss nur, was dort grundsaetzlich waechst)
## - in Erkundungsweite -> gefuellte Pips = aktueller Bestand, Rest leer
## Gewaesser (Fische) nur in Erkundungsweite, sonst waere das Meer voller Pips.
## "Erkundet" = schon einmal in Sichtweite (Nebel des Krieges, FogView).
## Dazu ein dezenter Ring fuer die Erkundungsweite um die Figur.
## Aendert den Spielstand nie.

## Unter diesem Kartenmassstab (Zoom * Skalierung) keine Pips (zu klein).
const MIN_SCALE := 0.3
const PIP_R := 6.0
const PIP_GAP := 15.0
const ICON_R := 11.0
## Lage der Symbole relativ zur Feldmitte, je Platz des Objekts im Feld:
## direkt unter dem gemalten Objekt (links L, rechts R, Boden T, Wasser W).
const SLOT_OFFSET := {"L": Vector2(-44, 14), "R": Vector2(62, 14), "T": Vector2(0, 44), "W": Vector2(0, 0)}
const OFFSET := Vector2(0, 34)
const ICONS := {
	"wood": [Color(0.42, 0.68, 0.3), "B"],   # Baum (Aeste/Obst/Laub)
	"stone": [Color(0.62, 0.62, 0.66), "S"],
	"fish": [Color(0.3, 0.6, 0.95), "F"],
	"ore": [Color(0.85, 0.5, 0.25), "E"],     # Erz
	"crystal": [Color(0.7, 0.5, 0.95), "Se"], # Seltenes
	"herbs": [Color(0.55, 0.85, 0.45), "K"],  # Kraeuter
	"reeds": [Color(0.8, 0.75, 0.45), "Fa"],  # Fasern (Schilf)
}
const RING_COLOR := Color(1, 1, 1, 0.35)

var _session: GameSession
var show_ring := true
var _last_scale := -1.0


func _ready() -> void:
	z_index = 40
	_session = get_tree().get_first_node_in_group(GameSession.GROUP) as GameSession
	if _session:
		_session.game_started.connect(func(_s): queue_redraw())
		_session.move_applied.connect(func(_m, _s): queue_redraw())
		_session.turn_started.connect(func(_p, _s): queue_redraw())


func _process(_delta: float) -> void:
	# Beim Zoomen ueber die Schwelle neu zeichnen.
	var sc := get_viewport().get_canvas_transform().get_scale().x
	if (sc < MIN_SCALE) != (_last_scale < MIN_SCALE):
		queue_redraw()
	_last_scale = sc


func set_show_ring(on: bool) -> void:
	show_ring = on
	queue_redraw()


## Fuer wen wird angezeigt? Der Spieler am Zug, wenn dieses Geraet ihn
## steuert, sonst der erste eigene Spieler.
static func viewer(state: GameState) -> int:
	if Net.controls(state.current_player):
		return state.current_player
	for i in state.players.size():
		if Net.controls(i):
			return i
	return state.current_player


func _cell_pos(cell: Vector2i) -> Vector2:
	var t := _session.terrain
	return to_local(t.to_global(t.map_to_local(cell)))


func _draw() -> void:
	if _session == null or _session.state == null:
		return
	var s := _session.state
	var who := viewer(s)
	if show_ring:
		_draw_ring(s, who)
	if get_viewport().get_canvas_transform().get_scale().x < MIN_SCALE:
		return
	var font := ThemeDB.fallback_font
	# Mehrere Objekte auf einem Feld nebeneinander (je eine Zeile).
	for id in _session.objects.ids():
		var info := GameRules.resource_info(s, who, id, _session.objects.kind(id))
		if info.is_empty():
			continue
		var cell := WorldObjects.id_cell(id)
		var at: Vector2 = SLOT_OFFSET.get(WorldObjects.id_slot(id), OFFSET)
		_draw_pips(_cell_pos(cell) + at, info, font)


func _draw_pips(at: Vector2, info: Dictionary, font: Font) -> void:
	var n: int = info["max"]
	var width := ICON_R * 2 + 4 + n * PIP_GAP
	var x := at.x - width / 2.0
	var style: Array = ICONS[info["icon"]]
	var col: Color = style[0] if info["known"] else style[0].lerp(Color(0.5, 0.5, 0.5), 0.6)
	draw_rect(Rect2(x - 4, at.y - ICON_R - 3, width + 8, ICON_R * 2 + 6), Color(0, 0, 0, 0.45))
	draw_circle(Vector2(x + ICON_R, at.y), ICON_R, col)
	var letter: String = style[1]
	var lw := font.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, 13 if letter.length() > 1 else 15).x
	draw_string(font, Vector2(x + ICON_R - lw / 2.0, at.y + 5), letter, HORIZONTAL_ALIGNMENT_LEFT, -1,
		13 if letter.length() > 1 else 15, Color.BLACK)
	for k in n:
		var p := Vector2(x + ICON_R * 2 + 4 + PIP_GAP * k + PIP_R, at.y)
		if info["known"] and k < int(info["filled"]):
			draw_circle(p, PIP_R, Color(1, 0.92, 0.5))
		else:
			draw_arc(p, PIP_R - 1, 0, TAU, 12, Color(0.75, 0.75, 0.75, 0.9), 2.0)


func _draw_ring(s: GameState, who: int) -> void:
	var p := s.players[who]
	var r := GameRules.explore_range(s, who)
	for c in HexMap.cells_within(p["pos"], r):
		if HexMap.distance(p["pos"], c) == r:
			_hex(_cell_pos(c), RING_COLOR, false)


func _hex(center: Vector2, color: Color, filled: bool) -> void:
	var size := Vector2(_session.terrain.tile_set.tile_size) * 0.5
	var pts := PackedVector2Array()
	for k in 6:
		var a := deg_to_rad(60.0 * k)  # flache Sechsecke (Offset-Achse vertikal)
		pts.append(center + Vector2(cos(a) * size.x, sin(a) * size.y))
	if filled:
		draw_colored_polygon(pts, color)
	else:
		pts.append(pts[0])
		draw_polyline(pts, color, 2.0, true)

class_name SiteView
extends Node2D
## Zeichnet die besonderen Orte (Sites) als Abzeichen auf die Karte, fuer
## den Spieler, der an diesem Geraet dran ist. Nur Orte, die er kennt
## (erkundet, verborgene erst mit genug Gespuer). Untersuchte Orte blass
## mit Haken. Aendert den Spielstand nie.

const R := 22.0
const OFFSET := Vector2(0, -30)

var _session: GameSession


func _ready() -> void:
	z_index = 41
	_session = get_tree().get_first_node_in_group(GameSession.GROUP) as GameSession
	if _session:
		_session.game_started.connect(func(_s): queue_redraw())
		_session.move_applied.connect(func(_m, _s): queue_redraw())
		_session.turn_started.connect(func(_p, _s): queue_redraw())
	Anzeige.changed.connect(queue_redraw)


func _cell_pos(cell: Vector2i) -> Vector2:
	var t := _session.terrain
	return to_local(t.to_global(t.map_to_local(cell)))


func _draw() -> void:
	if _session == null or _session.state == null:
		return
	var s := _session.state
	var who := ResourcePips.viewer(s)
	var font := ThemeDB.fallback_font
	for id in _session.objects.ids():
		var kind := _session.objects.kind(id)
		if not Sites.is_site(kind) or not Sites.is_known(s, who, id, kind):
			continue
		var at := _cell_pos(WorldObjects.id_cell(id)) + OFFSET
		var icon: Array = Sites.ICONS.get(kind, ["?", Color.WHITE])
		var done := s.sites.has(id)
		var col: Color = icon[1] if not done else icon[1].lerp(Color(0.45, 0.45, 0.45), 0.6)
		draw_circle(at, R + 3, Color(0, 0, 0, 0.6))
		draw_circle(at, R, col)
		draw_arc(at, R, 0, TAU, 24, Color(1, 0.95, 0.7, 0.9) if not done else Color(0.6, 0.6, 0.6), 2.5)
		var tex := Icons.tex(Icons.place(kind)) if Anzeige.shows_icon() else null
		if tex != null:
			var r := R - 2.0
			draw_texture_rect(tex, Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0), false,
				Color.WHITE if not done else Color(1, 1, 1, 0.55))
		else:
			var letter: String = icon[0]
			var size := 22
			var w := font.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
			draw_string(font, at + Vector2(-w / 2.0, 8), letter, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color.BLACK)
		if done:
			draw_polyline(PackedVector2Array([at + Vector2(8, 10), at + Vector2(14, 17), at + Vector2(26, 2)]),
				Color(0.3, 0.9, 0.4), 4.0)

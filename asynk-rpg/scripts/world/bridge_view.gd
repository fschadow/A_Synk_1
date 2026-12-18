class_name BridgeView
extends Node2D
## Zeigt auf Dorf-Feldern mit fertiger Bruecke (state.bruecken) ein kleines
## Brueckensymbol neben dem Dorf. Nur auf erkundeten Feldern (Nebel verraet
## nichts). Aendert den Spielstand nie.

const OFFSET := Vector2(26, 20)
const W := 15.0

var _session: GameSession
## Zellen mit sichtbarem Symbol (zuletzt gezeichnet), fuer Tests.
var cells: Array[Vector2i] = []


func _ready() -> void:
	z_index = 41
	_session = get_tree().get_first_node_in_group(GameSession.GROUP) as GameSession
	if _session:
		_session.game_started.connect(func(_s): _update())
		_session.move_applied.connect(func(_m, _s): _update())
		_session.turn_started.connect(func(_p, _s): _update())


func _update() -> void:
	cells = []
	var s := _session.state if _session else null
	if s != null:
		var who := Net.viewer(s)
		for c in s.bruecken:
			if who < 0 or s.is_explored(who, c):
				cells.append(c)
	queue_redraw()


func _draw() -> void:
	if _session == null or _session.terrain == null:
		return
	var t := _session.terrain
	for c in cells:
		var at := to_local(t.to_global(t.map_to_local(c))) + OFFSET
		# Wasser unter dem Bogen, Bogen, Fahrbahn.
		draw_rect(Rect2(at + Vector2(-W, 0), Vector2(W * 2.0, 7)), Color(0.25, 0.5, 0.75, 0.9))
		draw_arc(at + Vector2(0, 6), W * 0.6, PI, TAU, 12, Color(0.35, 0.22, 0.1), 3.0)
		draw_line(at + Vector2(-W - 3, -1), at + Vector2(W + 3, -1), Color(0.62, 0.42, 0.2), 5.0)
		draw_line(at + Vector2(-W - 3, -4), at + Vector2(W + 3, -4), Color(0.3, 0.2, 0.1), 1.5)
		draw_rect(Rect2(at + Vector2(-W - 3, -4), Vector2(W * 2.0 + 6, 6)), Color(0, 0, 0, 0.55), false, 1.0)

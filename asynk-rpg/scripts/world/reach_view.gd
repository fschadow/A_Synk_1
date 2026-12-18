class_name ReachView
extends Node2D
## Faerbt die Felder dezent ein, die der Spieler am Zug mit seinen restlichen
## Schritten erreicht (nur wenn dieses Geraet ihn steuert). Nur erkundete Felder:
## im Nebel wird nichts eingefaerbt, damit unbekanntes Gelaende nichts verraet.
## Nutzt HexMap.reachable mit den echten Wegkosten. Aendert den Spielstand nie.

const FILL := Color(1.0, 0.95, 0.55, 0.14)
const EDGE := Color(1.0, 0.95, 0.55, 0.30)

var _session: GameSession
var cells: Array = []


func _ready() -> void:
	z_index = 30
	_session = get_tree().get_first_node_in_group(GameSession.GROUP) as GameSession
	if _session:
		_session.game_started.connect(func(_s): _update())
		_session.move_applied.connect(func(_m, _s): _update())
		_session.turn_started.connect(func(_p, _s): _update())


func _update() -> void:
	cells = []
	var s := _session.state
	if s != null and _session.map != null and Net.controls(s.current_player) \
			and Net.viewer(s) == s.current_player and s.is_active(s.current_player) and not Net.is_ai(s.current_player):
		var me := s.current()
		if int(me["steps_left"]) > 0:
			var reach := _session.map.reachable(me["pos"], s.occupied_cells(s.current_player),
				int(me["steps_left"]), GameRules.cost_func(s, _session.map))
			for c in reach:
				if c != me["pos"] and s.is_explored(s.current_player, c) and Combat.enemy_at(s, c) == "":
					cells.append(c)
	queue_redraw()


func _draw() -> void:
	if cells.is_empty():
		return
	var t := _session.terrain
	var size := Vector2(t.tile_set.tile_size) * 0.5
	for c in cells:
		var center := to_local(t.to_global(t.map_to_local(c)))
		var pts := PackedVector2Array()
		for k in 7:
			var a := deg_to_rad(60.0 * k)
			pts.append(center + Vector2(cos(a) * size.x, sin(a) * size.y))
		draw_colored_polygon(pts.slice(0, 6), FILL)
		draw_polyline(pts, EDGE, 1.5, true)

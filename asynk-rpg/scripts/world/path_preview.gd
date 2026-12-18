class_name PathPreview
extends Node2D
## Wegvorschau wie in Civilization: Linie entlang des geplanten Wegs, an jedem
## Zugende ein Kreis mit der Rundenzahl, am Ziel "3 Runden". Der Teil fuer
## diesen Zug ist kraeftig, spaetere Teile blasser. Unerreichbare Ziele werden
## rot markiert. Dazu Faehnchen an den gespeicherten Zielen der Spieler, die
## dieses Geraet steuert. Aendert den Spielstand nie.

const COLOR_NOW := Color(1.0, 0.95, 0.55, 0.95)
const COLOR_LATER := Color(1.0, 0.95, 0.55, 0.45)
const COLOR_BAD := Color(0.95, 0.25, 0.2, 0.8)
const FLAG_COLOR := Color(0.95, 0.35, 0.25)
const WIDTH := 5.0

var _session: GameSession
## Aktuell gezeigte Vorschau: Zielfeld und Plan ({} = unerreichbar).
var target := Vector2i.ZERO
var plan := {}
var has_preview := false


func _ready() -> void:
	z_index = 50
	_session = get_tree().get_first_node_in_group(GameSession.GROUP) as GameSession
	if _session:
		_session.move_applied.connect(func(_m, _s): _on_state_changed())
		_session.turn_started.connect(func(_p, _s): clear())
		_session.game_started.connect(func(_s): clear())
	Anzeige.changed.connect(queue_redraw)


## Vorschau fuer den aktuellen Spieler zu diesem Feld zeigen. Liefert den Plan.
func show_route(cell: Vector2i) -> Dictionary:
	var s := _session.state
	target = cell
	plan = GameRules.plan_route(s, _session.map, s.current_player, cell)
	has_preview = true
	queue_redraw()
	return plan


func clear() -> void:
	has_preview = false
	plan = {}
	queue_redraw()


func _on_state_changed() -> void:
	# Nach einem Zug ist der alte Plan ueberholt (Figur steht woanders).
	if has_preview:
		show_route(target)
	else:
		queue_redraw()


func _cell_pos(cell: Vector2i) -> Vector2:
	var t := _session.terrain
	return to_local(t.to_global(t.map_to_local(cell)))


func _draw() -> void:
	if _session == null or _session.state == null:
		return
	_draw_goals()
	if not has_preview:
		return
	var font := ThemeDB.fallback_font
	if plan.is_empty():
		_draw_hex(_cell_pos(target), COLOR_BAD)
		return
	var prev := _cell_pos(_session.state.current()["pos"])
	var segments: Array = plan["segments"]
	for i in segments.size():
		var color := COLOR_NOW if i == 0 else COLOR_LATER
		for c in segments[i]:
			var p := _cell_pos(c)
			draw_line(prev, p, color, WIDTH, true)
			prev = p
	# Kreise an den Zugenden (ausser am Ziel) mit der Rundenzahl
	for i in segments.size() - 1:
		if segments[i].is_empty():
			continue
		var p := _cell_pos(segments[i][-1])
		draw_circle(p, 13, Color(0.1, 0.1, 0.1, 0.8))
		draw_arc(p, 13, 0, TAU, 24, COLOR_NOW if i == 0 else COLOR_LATER, 2.5)
		draw_string(font, p + Vector2(-5, 6), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)
	var end := _cell_pos(target)
	_draw_hex(end, COLOR_NOW if plan["turns"] == 1 else COLOR_LATER)
	var turns: int = plan["turns"]
	if Anzeige.shows_icon():
		_draw_turns_icon(end, turns, font)
	if Anzeige.shows_text():
		var text := "diesen Zug" if turns == 1 else "%d Runden" % turns
		var dy := -26.0 if not Anzeige.shows_icon() else -52.0
		draw_string(font, end + Vector2(-34, dy), text, HORIZONTAL_ALIGNMENT_CENTER, 68, 16, Color.WHITE)


## Dauer als Bild: diesen Zug = Blitz-Punkt, sonst Zahl + Mond (Runden).
func _draw_turns_icon(end: Vector2, turns: int, font: Font) -> void:
	var tex := Icons.tex("st_aktionspunkt" if turns == 1 else "st_mond")
	if tex == null:
		return
	var px := 26.0
	var num := "" if turns == 1 else str(turns)
	var nw := font.get_string_size(num, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x if num != "" else 0.0
	var w := px + (nw + 4.0 if num != "" else 0.0) + 12.0
	var left := end.x - w / 2.0
	var top := end.y - 52.0
	draw_rect(Rect2(left, top, w, px + 8.0), Color(0.1, 0.1, 0.1, 0.8))
	var x := left + 6.0
	if num != "":
		draw_string(font, Vector2(x, top + px - 2.0), num, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color.WHITE)
		x += nw + 4.0
	draw_texture_rect(tex, Rect2(x, top + 4.0, px, px), false)


func _draw_goals() -> void:
	var s := _session.state
	for i in s.players.size():
		var goal = s.players[i].get("goal")
		if goal == null or not Net.controls(i):
			continue
		var p := _cell_pos(goal)
		draw_line(p, p + Vector2(0, -30), Color(0.2, 0.15, 0.1), 3)
		draw_colored_polygon(PackedVector2Array([p + Vector2(0, -30), p + Vector2(18, -24), p + Vector2(0, -18)]), FLAG_COLOR)


## Sechseck-Rahmen um ein Feld (Groesse passend zu den Kacheln).
func _draw_hex(center: Vector2, color: Color) -> void:
	var size := Vector2(_session.terrain.tile_set.tile_size) * 0.5
	var pts := PackedVector2Array()
	for k in 7:
		var a := deg_to_rad(60.0 * k)  # flache Sechsecke (Offset-Achse vertikal)
		pts.append(center + Vector2(cos(a) * size.x, sin(a) * size.y))
	draw_polyline(pts, color, 3.0, true)

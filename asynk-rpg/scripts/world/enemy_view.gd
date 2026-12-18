class_name EnemyView
extends Node2D
## Zeigt die Gegner (state.gegner) als Marker auf ihrem Feld: Farbe und Buchstabe
## je Art, darunter ein kleiner LP-Balken. Nur auf erkundeten Feldern (Nebel
## verraet nichts). Besiegte Gegner sind aus state.gegner weg und verschwinden
## beim naechsten Neuzeichnen. Aendert den Spielstand nie.

const R := 18.0
const OFFSET := Vector2(0, -8)
const COLORS := {
	Combat.WOLF: Color(0.85, 0.2, 0.18),
	Combat.GEIST: Color(0.55, 0.3, 0.8),
}
const LETTERS := {Combat.WOLF: "W", Combat.GEIST: "G"}

var _session: GameSession


func _ready() -> void:
	z_index = 42
	_session = get_tree().get_first_node_in_group(GameSession.GROUP) as GameSession
	if _session:
		_session.game_started.connect(func(_s): queue_redraw())
		_session.move_applied.connect(func(_m, _s): queue_redraw())
		_session.turn_started.connect(func(_p, _s): queue_redraw())
	Anzeige.changed.connect(queue_redraw)


func _cell_pos(cell: Vector2i) -> Vector2:
	var t := _session.terrain
	return to_local(t.to_global(t.map_to_local(cell)))


## Ids der Gegner, die gezeichnet werden: nur auf erkundeten Feldern.
func shown_ids() -> Array:
	var out := []
	if _session == null or _session.state == null:
		return out
	var s := _session.state
	var who := Net.viewer(s)
	for id in s.gegner:
		if who < 0 or s.is_explored(who, s.gegner[id]["cell"]):
			out.append(id)
	return out


func _draw() -> void:
	if _session == null or _session.state == null:
		return
	var s := _session.state
	var font := ThemeDB.fallback_font
	for id in shown_ids():
		var g: Dictionary = s.gegner[id]
		var cell: Vector2i = g["cell"]
		var kind := str(g["kind"])
		var col: Color = COLORS.get(kind, Color(0.8, 0.2, 0.2))
		var at := _cell_pos(cell) + OFFSET
		draw_circle(at, R + 3, Color(0, 0, 0, 0.65))
		draw_circle(at, R, col)
		draw_arc(at, R, 0, TAU, 24, Color(1, 0.9, 0.85, 0.9), 2.0)
		var tex := Icons.tex(Icons.enemy(kind)) if Anzeige.shows_icon() else null
		if tex != null:
			var r := R + 3.0
			draw_texture_rect(tex, Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0), false)
		else:
			var letter: String = LETTERS.get(kind, "?")
			var w := font.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
			draw_string(font, at + Vector2(-w / 2.0, 8), letter, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color.WHITE)
		var ratio := clampf(float(g["hp"]) / maxf(1.0, float(g["max_hp"])), 0.0, 1.0)
		var bar := Rect2(at + Vector2(-R, R + 5), Vector2(R * 2.0, 5))
		draw_rect(bar, Color(0, 0, 0, 0.7))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * ratio, bar.size.y)), Color(0.9, 0.25, 0.2))

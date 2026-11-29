class_name ResourceOverlay
extends Node2D
## Schaltbare Anzeige (HUD-Knopf "Vorräte"): kleine Zahlen ueber jedem
## Rohstoff im sichtbaren Kartenausschnitt (aktueller Vorrat, "×" = weg).
## Nur erkundete Felder. Aendert den Spielstand nie.

const OFFSETS := {"L": Vector2(-46, -34), "R": Vector2(46, -34), "T": Vector2(0, 24), "W": Vector2(0, 0)}

var _session: GameSession
var _fog: FogView
var _last_transform := Transform2D()


func setup(session: GameSession, fog: FogView) -> void:
	_session = session
	_fog = fog
	z_index = 55
	visible = false
	session.move_applied.connect(func(_m, _s): queue_redraw())
	session.turn_started.connect(func(_p, _s): queue_redraw())


func toggle() -> bool:
	visible = not visible
	queue_redraw()
	return visible


func _process(_delta: float) -> void:
	if not visible:
		return
	var t := get_viewport().get_canvas_transform()
	if t != _last_transform:
		_last_transform = t
		queue_redraw()


func _draw() -> void:
	if _session == null or _session.state == null:
		return
	var state := _session.state
	var viewer := _fog.viewer(state) if _fog else -1
	var terrain := _session.terrain
	# Sichtbarer Ausschnitt in Weltkoordinaten
	var inv := get_viewport().get_canvas_transform().affine_inverse()
	var view := Rect2(inv * Vector2.ZERO, Vector2.ZERO).expand(inv * get_viewport().get_visible_rect().size).grow(200)
	var zoom := get_viewport().get_canvas_transform().get_scale().x
	var font := ThemeDB.fallback_font
	var size := int(clampf(22.0 / maxf(zoom, 0.05), 22, 160))
	for id in _session.objects.ids():
		var slot := WorldObjects.id_slot(id)
		if not OFFSETS.has(slot):
			continue
		var cell := WorldObjects.id_cell(id)
		var pos: Vector2 = to_local(terrain.to_global(terrain.map_to_local(cell))) + OFFSETS[slot]
		if not view.has_point(pos):
			continue
		if viewer >= 0 and not state.is_explored(viewer, cell):
			continue
		var kind := _session.objects.kind(id)
		var text := "×" if state.is_gone(id) else str(state.resource_amount(id, kind))
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + size * 0.6
		var box := Rect2(pos - Vector2(w * 0.5, size * 0.7), Vector2(w, size * 1.0))
		draw_rect(box, Color(0.1, 0.1, 0.08, 0.75))
		var color := Color(1, 0.6, 0.5) if text == "×" or text == "0" else Color(0.95, 0.95, 0.8)
		draw_string(font, Vector2(box.position.x + size * 0.3, box.position.y + size * 0.8), text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)

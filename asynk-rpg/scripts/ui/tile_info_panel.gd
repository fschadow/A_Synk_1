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

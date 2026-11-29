class_name TileInfoPanel
extends PanelContainer
## Kleines Fenster unter der Rohstoffleiste: zeigt, was auf dem zuletzt
## angetippten (bzw. am PC ueberfahrenen) Feld ist. Nur Anzeige.

var cell := Vector2i(2147483647, 0)
var _label: Label
var _session: GameSession
var _fog: FogView


func setup(session: GameSession, fog: FogView) -> void:
	_session = session
	_fog = fog
	session.move_applied.connect(func(_m, _s): _update())
	session.turn_started.connect(func(_p, _s): _update())


func _ready() -> void:
	position = Vector2(16, 190)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.12, 0.1, 0.78)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(10)
	add_theme_stylebox_override("panel", style)
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 15)
	_label.custom_minimum_size.x = 260
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_label)
	visible = false


func show_cell(c: Vector2i) -> void:
	cell = c
	_update()


func _update() -> void:
	if _session == null or _session.state == null or cell.x == 2147483647:
		return
	var viewer := _fog.viewer(_session.state) if _fog else -1
	_label.text = TileInfo.describe(_session.state, _session.map, _session.objects, cell, viewer)
	visible = true

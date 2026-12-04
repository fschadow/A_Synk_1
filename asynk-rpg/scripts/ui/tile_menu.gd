class_name TileMenu
extends PanelContainer
## Kleines Kontextmenue an einem Feld (Auswahl-Modus): alle Aktionen, die dort
## moeglich sind, touchgross. Nicht moegliche Aktionen sind ausgegraut und
## nennen den Grund. Die Eintraege kommen aus GameRules.actions_at; das Menue
## meldet nur die Wahl (chosen), ausgefuehrt wird in der Welt. Ein normales
## Control (kein Popup-Fenster), damit es mit der UI-Skalierung mitgeht; ein
## Tipp daneben schliesst es (macht die Welt).

signal chosen(entry: Dictionary, cell: Vector2i)

var cell := Vector2i.ZERO
var _box: VBoxContainer
var _title: Label
var _scroll: AutoScroll


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	var style := StyleBoxFlat.new()
	style.bg_color = MenuStyle.PANEL_COLOR
	style.set_corner_radius_all(10)
	style.set_content_margin_all(10)
	add_theme_stylebox_override("panel", style)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 6)
	# Viele Eintraege auf kleinem Bildschirm: scrollbar statt abgeschnitten.
	_scroll = MenuStyle.scroll(self, _box, Vector2(36, 36))
	_title = Label.new()
	_title.add_theme_color_override("font_color", MenuStyle.ACCENT)
	_box.add_child(_title)


## Menue mit diesen Eintraegen an der Bildschirmposition oeffnen.
func open(entries: Array, at_cell: Vector2i, screen_pos: Vector2, title: String = "") -> void:
	cell = at_cell
	for c in _box.get_children():
		if c != _title:
			_box.remove_child(c)
			c.queue_free()
	_title.text = title
	_title.visible = title != ""
	if entries.is_empty():
		var l := Label.new()
		l.text = "Hier gibt es nichts zu tun"
		l.modulate = MenuStyle.TEXT_DIM
		_box.add_child(l)
	for e in entries:
		var b := Button.new()
		b.text = e["text"]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.disabled = not e["enabled"]
		b.tooltip_text = e.get("reason", "")
		b.add_theme_font_size_override("font_size", 20)
		MenuStyle.touch(b)
		b.custom_minimum_size.x = 240
		b.set_meta("id", e["id"])
		b.pressed.connect(func():
			close()
			chosen.emit(e, cell))
		_box.add_child(b)
		if not e["enabled"] and e.get("reason", "") != "":
			var why := Label.new()
			why.text = "   " + e["reason"]
			why.add_theme_font_size_override("font_size", 15)
			why.modulate = Color(1, 0.75, 0.5)
			_box.add_child(why)
	# Neben dem Finger oeffnen, aber im Fenster bleiben.
	size = Vector2.ZERO
	visible = true
	_scroll.fit_now()
	var sz := get_combined_minimum_size()
	var vp := get_viewport_rect().size
	var pos := screen_pos + Vector2(16, -16)
	pos.x = clampf(pos.x, 8, maxf(8, vp.x - sz.x - 8))
	pos.y = clampf(pos.y, 8, maxf(8, vp.y - sz.y - 8))
	position = pos


func close() -> void:
	visible = false


## true, wenn der Bildschirmpunkt auf dem offenen Menue liegt.
func covers(screen_pos: Vector2) -> bool:
	return visible and get_global_rect().has_point(screen_pos)


## Fuer Tests: Eintrag mit dieser id waehlen (als waere er angetippt worden).
func choose(id: String) -> bool:
	for b in _box.get_children():
		if b is Button and not b.disabled and b.get_meta("id", "") == id:
			b.pressed.emit()
			return true
	return false

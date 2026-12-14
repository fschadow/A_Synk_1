class_name TileMenu
extends PanelContainer
## Kleines Kontextmenue an einem Feld (Auswahl-Modus): alle Aktionen, die dort
## moeglich sind, touchgross. Nicht moegliche Aktionen sind ausgegraut (mit
## Sperr-Zeichen) und nennen beim Antippen den Grund. Die Eintraege kommen aus GameRules.actions_at; das Menue
## meldet nur die Wahl (chosen), ausgefuehrt wird in der Welt. Ein normales
## Control (kein Popup-Fenster), damit es mit der UI-Skalierung mitgeht; ein
## Tipp daneben schliesst es (macht die Welt).

signal chosen(entry: Dictionary, cell: Vector2i)
## Ein ausgegrauter Eintrag wurde angetippt: Grund, warum es nicht geht.
signal refused(reason: String)

const BLOCKED_ICON := preload("res://assets/icons/blocked.svg")

var cell := Vector2i.ZERO
var _box: VBoxContainer
var _title: Label
var _scroll: AutoScroll
var _why: Label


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
	Sfx.play("menu_open")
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
		b.add_theme_font_size_override("font_size", 20)
		MenuStyle.touch(b)
		b.custom_minimum_size.x = 240
		b.set_meta("id", e["id"])
		b.set_meta("enabled", e["enabled"])
		if e["enabled"]:
			b.pressed.connect(func():
				close()
				chosen.emit(e, cell))
		else:
			# Nicht moeglich: ausgegraut mit Sperr-Zeichen; Antippen nennt den Grund
			# (am PC auch als Tooltip). Das Menue bleibt offen.
			b.icon = BLOCKED_ICON
			b.expand_icon = false
			b.add_theme_constant_override("icon_max_width", 22)
			b.modulate = Color(1, 1, 1, 0.55)
			b.tooltip_text = e.get("reason", "")
			b.pressed.connect(func(): _refuse(str(e.get("reason", ""))))
		_box.add_child(b)
	_why = Label.new()
	_why.add_theme_font_size_override("font_size", 16)
	_why.modulate = Color(1, 0.75, 0.5)
	_why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_why.custom_minimum_size.x = 240
	_why.visible = false
	_box.add_child(_why)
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


func _refuse(reason: String) -> void:
	if reason == "":
		reason = "Geht hier nicht"
	_why.text = reason
	_why.visible = true
	refused.emit(reason)


## Grund der zuletzt angetippten gesperrten Aktion ("" = keiner).
func refusal_text() -> String:
	return _why.text if _why != null and _why.visible else ""


func close() -> void:
	visible = false


## true, wenn der Bildschirmpunkt auf dem offenen Menue liegt.
func covers(screen_pos: Vector2) -> bool:
	return visible and get_global_rect().has_point(screen_pos)


## Fuer Tests: Eintrag mit dieser id waehlen (als waere er angetippt worden).
func choose(id: String) -> bool:
	for b in _box.get_children():
		if b is Button and b.get_meta("enabled", false) and b.get_meta("id", "") == id:
			b.pressed.emit()
			return true
	return false

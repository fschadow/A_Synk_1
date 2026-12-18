class_name Toast
extends Control
## Kurzmeldungen oben in der Mitte: Warteschlange, hoechstens MAX_VISIBLE
## gleichzeitig sichtbar, jede SHOW_SECONDS lang. Ist die Schlange zu lang,
## fallen die aeltesten wartenden Meldungen weg. Reine Anzeige.

const MAX_VISIBLE := 3
const MAX_QUEUE := 6
const SHOW_SECONDS := 1.5

var _queue: Array[String] = []
var _box: VBoxContainer


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 600
	_box = VBoxContainer.new()
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_box.position.y = 12
	_box.add_theme_constant_override("separation", 6)
	add_child(_box)


## Meldung einreihen (gleiche Meldung wie gerade sichtbar/wartend wird ignoriert).
func push(text: String) -> void:
	if text == "" or _queue.has(text) or visible_texts().has(text):
		return
	_queue.append(text)
	while _queue.size() > MAX_QUEUE:
		_queue.pop_front()
	_pump()


func visible_texts() -> Array:
	var out := []
	if _box:
		for c in _box.get_children():
			if not c.is_queued_for_deletion():
				out.append((c as Label).text)
	return out


func _pump() -> void:
	while not _queue.is_empty() and visible_texts().size() < MAX_VISIBLE:
		_show(_queue.pop_front())


func _show(text: String) -> void:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 20)
	label.add_theme_color_override("font_color", Color("f3e6c8"))
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.11, 0.16, 0.13, 0.92)
	style.border_color = MenuStyle.ACCENT
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(10)
	label.add_theme_stylebox_override("normal", style)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_box.add_child(label)
	var t := create_tween()
	t.tween_interval(SHOW_SECONDS)
	t.tween_property(label, "modulate:a", 0.0, 0.25)
	t.tween_callback(func():
		label.queue_free()
		_pump.call_deferred())

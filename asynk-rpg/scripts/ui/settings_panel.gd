class_name SettingsPanel
extends VBoxContainer
## Einstellungen (im Hauptmenue und im Spiel ueber das Seitenmenue):
## Groesse der Oberflaeche als Schieberegler 50–150 %, dazu -/+ fuer 5-%-Schritte.
## Die neue Groesse gilt erst beim Loslassen des Reglers, sonst wuerde der
## Regler unter dem Finger wegspringen.

signal closed

var slider: HSlider
var _value_label: Label
var _dragging := false


func _ready() -> void:
	add_theme_constant_override("separation", 16)
	MenuStyle.title(self, "Einstellungen")
	MenuStyle.label(self, "Größe der Oberfläche", 22, true)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	add_child(row)
	MenuStyle.button(row, "−", func(): _step(-1), 56, 22).tooltip_text = "Kleiner"
	slider = HSlider.new()
	slider.min_value = UiScale.MIN_USER * 100.0
	slider.max_value = UiScale.MAX_USER * 100.0
	slider.step = UiScale.STEP_USER * 100.0
	slider.custom_minimum_size = Vector2(220, 48)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.drag_started.connect(func(): _dragging = true)
	slider.drag_ended.connect(func(_changed):
		_dragging = false
		_apply())
	slider.value_changed.connect(_on_value)
	row.add_child(slider)
	MenuStyle.button(row, "+", func(): _step(1), 56, 22).tooltip_text = "Größer"
	_value_label = MenuStyle.label(row, "", 24)
	_value_label.custom_minimum_size.x = 80
	_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var sfx := CheckButton.new()
	sfx.text = "Soundeffekte"
	sfx.button_pressed = Sfx.enabled()
	sfx.add_theme_font_size_override("font_size", 22)
	sfx.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	sfx.toggled.connect(func(on):
		Sfx.set_enabled(on)
		Sfx.play("click"))
	add_child(MenuStyle.touch(sfx))
	MenuStyle.button(self, "Zurück", func(): closed.emit())
	refresh()


## Anzeige auf den gespeicherten Wert setzen (beim Oeffnen).
func refresh() -> void:
	if slider == null:
		return
	slider.set_value_no_signal(roundf(UiScale.user_factor * 100.0))
	_show(slider.value)


func _on_value(v: float) -> void:
	_show(v)
	if not _dragging:
		_apply()


func _step(dir: int) -> void:
	UiScale.step(dir)
	refresh()


func _apply() -> void:
	UiScale.set_user_factor(slider.value / 100.0)


func _show(v: float) -> void:
	_value_label.text = "%d %%" % roundi(v)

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
	DriveMenu.title_row(self, "ui_einstellungen", "Einstellungen")
	DriveMenu.hint(self, "ui_karte", "Größe der Oberfläche", 22, false)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	add_child(row)
	DriveMenu.ibtn(MenuStyle.button(row, "−", func(): _step(-1), 56, 22), "ui_minus", "−")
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
	DriveMenu.ibtn(MenuStyle.button(row, "+", func(): _step(1), 56, 22), "ui_plus", "+")
	_value_label = MenuStyle.label(row, "", 24)
	_value_label.custom_minimum_size.x = 80
	_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_build_anzeige()
	_kids = CheckButton.new()
	_kids.button_pressed = Anzeige.kinder
	_kids.add_theme_font_size_override("font_size", 22)
	_kids.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	DriveMenu.ibtn(_kids, "ui_spieler", "Kindermodus", 40)
	_kids.toggled.connect(func(on): Anzeige.set_kinder(on))
	add_child(MenuStyle.touch(_kids))
	var sfx := CheckButton.new()
	DriveMenu.ibtn(sfx, "ui_sound", "Soundeffekte")
	sfx.button_pressed = Sfx.enabled()
	sfx.add_theme_font_size_override("font_size", 22)
	sfx.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	sfx.toggled.connect(func(on):
		Sfx.set_enabled(on)
		Sfx.play("click"))
	add_child(MenuStyle.touch(sfx))
	DriveMenu.ibtn(MenuStyle.button(self, "Zurück", func(): closed.emit()), "ui_zurueck", "Zurück")
	refresh()


## Umschalter Bild / Text / Beides. Die Knoepfe sehen immer gleich aus (Apfel,
## "Abc", beides), damit man sie auch ohne Lesen findet.
var _mode_buttons: Array[Button] = []
var _kids: CheckButton


func _build_anzeige() -> void:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	add_child(row)
	var labels := ["", "Abc", "Abc"]
	for m in 3:
		var b := MenuStyle.button(row, labels[m], func(): _set_mode(m), 96, 22)
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(96, 64)
		if m != Anzeige.TEXT:
			b.icon = Icons.tex("res_obst")
			b.expand_icon = true
			b.add_theme_constant_override("icon_max_width", 36)
		b.tooltip_text = ["Bild", "Text", "Bild + Text"][m]
		_mode_buttons.append(b)
	_mark_mode()
	Anzeige.changed.connect(_mark_mode)


func _set_mode(m: int) -> void:
	Anzeige.set_mode(m)
	_mark_mode()


func _mark_mode() -> void:
	if _kids != null:
		_kids.set_pressed_no_signal(Anzeige.kinder)
	for i in _mode_buttons.size():
		_mode_buttons[i].set_pressed_no_signal(i == Anzeige.mode)


## Anzeige auf den gespeicherten Wert setzen (beim Oeffnen).
func refresh() -> void:
	if slider == null:
		return
	slider.set_value_no_signal(roundf(UiScale.user_factor * 100.0))
	_show(slider.value)
	_mark_mode()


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

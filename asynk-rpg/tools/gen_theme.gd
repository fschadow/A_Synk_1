extends SceneTree
## Erzeugt das Projekt-Theme assets/ui/theme.tres aus der MenuStyle-Palette
## (dunkelgruen, runde Ecken), damit HUD, Dialoge und Menues gleich aussehen.
## Ohne neue Assets: Standardschrift von Godot. Nach Farbaenderungen in
## MenuStyle neu ausfuehren:
##   godot --headless --path asynk-rpg -s res://tools/gen_theme.gd

const OUT := "res://assets/ui/theme.tres"


func _initialize() -> void:
	var t := Theme.new()
	var text := Color("f1efe4")

	# Knoepfe (auch OptionButton, MenuButton, CheckButton-Text)
	for type in ["Button", "OptionButton", "MenuButton"]:
		t.set_stylebox("normal", type, _box(MenuStyle.BUTTON_COLOR, 8))
		t.set_stylebox("hover", type, _box(MenuStyle.BUTTON_HOVER, 8))
		t.set_stylebox("pressed", type, _box(MenuStyle.BUTTON_PRESSED, 8))
		t.set_stylebox("hover_pressed", type, _box(MenuStyle.BUTTON_PRESSED, 8))
		t.set_stylebox("disabled", type, _box(MenuStyle.BUTTON_DISABLED, 8))
		var focus := _box(MenuStyle.BUTTON_HOVER, 8)
		focus.draw_center = false
		focus.border_color = MenuStyle.ACCENT
		focus.set_border_width_all(2)
		t.set_stylebox("focus", type, focus)
		t.set_color("font_color", type, text)
		t.set_color("font_hover_color", type, Color.WHITE)
		t.set_color("font_pressed_color", type, MenuStyle.ACCENT)
		t.set_color("font_disabled_color", type, Color(text, 0.45))
	# Flache Knoepfe (z. B. "Hauptmenue" im HUD) bleiben durchsichtig: Godot
	# zeichnet bei flat=true keinen Hintergrund.

	# Panels, Dialoge, Popups
	var panel := _box(Color(MenuStyle.PANEL_COLOR, 0.94), 12)
	panel.set_content_margin_all(12)
	t.set_stylebox("panel", "PanelContainer", panel)
	t.set_stylebox("panel", "PopupPanel", panel)
	t.set_stylebox("panel", "PopupMenu", panel)
	var window := _box(MenuStyle.PANEL_COLOR, 12)
	window.set_content_margin_all(16)
	t.set_stylebox("panel", "AcceptDialog", window)
	t.set_stylebox("embedded_border", "Window", _box(MenuStyle.BG_COLOR, 12))
	t.set_color("title_color", "Window", MenuStyle.ACCENT)

	# Texte
	t.set_color("font_color", "Label", text)
	t.set_color("font_color", "CheckButton", text)
	t.set_color("font_color", "CheckBox", text)

	# Eingabefelder
	var edit := _box(MenuStyle.BG_COLOR, 8)
	edit.border_color = MenuStyle.BUTTON_COLOR
	edit.set_border_width_all(2)
	t.set_stylebox("normal", "LineEdit", edit)
	var edit_focus := edit.duplicate()
	edit_focus.border_color = MenuStyle.ACCENT
	t.set_stylebox("focus", "LineEdit", edit_focus)
	t.set_color("font_color", "LineEdit", text)
	t.set_color("font_placeholder_color", "LineEdit", Color(MenuStyle.TEXT_DIM, 0.6))

	# Tooltips
	t.set_stylebox("panel", "TooltipPanel", _box(MenuStyle.BG_COLOR, 6))
	t.set_color("font_color", "TooltipLabel", text)

	var err := ResourceSaver.save(t, OUT)
	print("gespeichert: ", OUT, " (", error_string(err), ")")
	quit()


func _box(color: Color, radius: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	s.content_margin_left = 12
	s.content_margin_right = 12
	s.content_margin_top = 6
	s.content_margin_bottom = 6
	return s

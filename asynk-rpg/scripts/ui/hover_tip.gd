class_name HoverTip
extends Label
## Schwebetext am Mauszeiger (PC): zeigt kurz den Namen des Feldes, wenn dort
## etwas zu tun ist (Aktion ausser Hinlaufen/Info) oder ein Objekt steht.
## Im Nebel nie. Reine Anzeige.

var _cell := Vector2i(2147483647, 0)


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 550
	add_theme_font_size_override("font_size", 16)
	add_theme_color_override("font_color", Color("f3e6c8"))
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.11, 0.16, 0.13, 0.85)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(6)
	add_theme_stylebox_override("normal", style)


## Text fuer dieses Feld zeigen ("" = ausblenden). Nur neu setzen, wenn das Feld wechselt.
func show_for(cell: Vector2i, text: String, screen_pos: Vector2) -> void:
	if text == "":
		hide_tip()
		return
	if cell != _cell or not visible:
		self.text = text
		size = Vector2.ZERO
	_cell = cell
	var vp := get_viewport_rect().size
	var sz := get_combined_minimum_size()
	position = Vector2(clampf(screen_pos.x + 16, 4, maxf(4, vp.x - sz.x - 4)), clampf(screen_pos.y + 18, 4, maxf(4, vp.y - sz.y - 4)))
	visible = true


func hide_tip() -> void:
	visible = false
	_cell = Vector2i(2147483647, 0)

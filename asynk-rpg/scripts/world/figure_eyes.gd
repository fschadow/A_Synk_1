class_name FigureEyes
extends Node2D
## Pupillen einer Spielfigur, die dem Mauszeiger bzw. der letzten Beruehrung
## folgen. Kind des Figuren-Sprites (Grafik 128x128 aus AnimalArt.figure ohne
## Pupillen). Reine Anzeige.

## Augenmitten im Bild (Pixel) – wie in AnimalArt.animal (cx=64, cy=52, k=0.5).
const EYE_Y := 50.0
const EYE_DX := 11.0
const K := 0.5
const OUTLINE := Color("2a1d16")  # wie AnimalArt.OUTLINE

var _eye_r := 6.5 * K
var _look := Vector2.ZERO


## species: Tierart (Eule hat groessere Augen); sprite_offset: Sprite2D.offset.
func setup(species: String, sprite_offset: Vector2) -> void:
	_eye_r = (9.0 if species == "eule" else 6.5) * K
	# Bildpixel -> Sprite-Koordinaten (Sprite ist zentriert, 128x128)
	position = sprite_offset + Vector2(-64, EYE_Y - 64)
	queue_redraw()


func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	var target := get_global_mouse_position()
	var d := to_local(target)
	# Schon ab etwas Abstand voll zur Seite schauen
	var max_off := maxf(0.4, _eye_r - _eye_r * 0.55 - 0.35)
	var look := d.normalized() * minf(d.length() / 40.0, 1.0) * max_off if d.length() > 0.5 else Vector2.ZERO
	if look.distance_to(_look) > 0.05:
		_look = look
		queue_redraw()


func _draw() -> void:
	var pr := _eye_r * 0.55
	for side in [-1, 1]:
		var eye := Vector2(64 + side * EYE_DX, 0)
		var p := eye + _look
		draw_circle(p, pr, OUTLINE)
		draw_circle(p + Vector2(0.75, -1.0), 0.9, Color.WHITE)


## Fuer Tests: aktuelle Blickrichtung (Versatz der Pupillen).
func look_offset() -> Vector2:
	return _look

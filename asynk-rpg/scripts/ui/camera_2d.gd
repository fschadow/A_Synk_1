extends Camera2D
## Kamera der Spielwelt: Ziehen verschiebt, Mausrad/zwei Finger zoomen.
## Die Welt (world_control.gd) reicht nur Ereignisse durch, die keine
## Oberflaeche abgefangen hat (_unhandled_input), und sagt mit pan_ok, ob der
## Druck bzw. Finger auf der Karte begann. So bewegt Wischen oder Mausrad ueber
## einem Menue die Karte nicht.

var OldMousePosition: Vector2
var OldMousePositionZoom: Vector2
var Touches := {}
var last_distance := 0.0
var _dragging := false
const ZOOM_SPEED = 0.005
const MIN_ZOOM = 0.05
const MAX_ZOOM = 2.0


func _ready() -> void:
	# Karte waechst nicht mit der Oberflaeche mit (siehe UiScale).
	zoom *= UiScale.world_factor()
	UiScale.changed.connect(func(old_w: float, new_w: float): zoom *= new_w / old_w)


## Finger mitzaehlen (fuer Zwei-Finger-Zoom). Bekommt alle Touch-Ereignisse,
## auch die auf Menues, damit die Zaehlung stimmt.
func track_touch(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			Touches[event.index] = event.position
		else:
			Touches.erase(event.index)
			last_distance = 0.0
	elif event is InputEventScreenDrag and Touches.has(event.index):
		Touches[event.index] = event.position


## Ereignis auf der Karte auswerten. pan_ok = Druck begann auf der Karte.
func moveCamera(event: InputEvent, pan_ok := true) -> void:
	if event is InputEventScreenDrag and pan_ok and Touches.size() == 2:
		var keys := Touches.keys()
		var current_distance: float = Touches[keys[0]].distance_to(Touches[keys[1]])
		if last_distance > 0:
			var zoom_factor := 1.0 + (current_distance - last_distance) * ZOOM_SPEED
			var z := clampf(zoom.x * zoom_factor, MIN_ZOOM, MAX_ZOOM)
			zoom = Vector2(z, z)
		last_distance = current_distance

	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_dragging = event.pressed and pan_ok
			OldMousePosition = get_global_mouse_position()
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			OldMousePositionZoom = get_global_mouse_position()
			if event.button_index == MOUSE_BUTTON_WHEEL_UP and zoom.x < MAX_ZOOM:
				zoom *= 1.1
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and zoom.x > MIN_ZOOM:
				zoom *= 0.9
			position += OldMousePositionZoom - get_global_mouse_position()

	if event is InputEventMouseMotion and _dragging and (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
		position += OldMousePosition - get_global_mouse_position()

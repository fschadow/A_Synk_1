extends Camera2D

var OldMousePosition: Vector2
var OldMousePositionZoom: Vector2
var Touches := {}
var last_distance := 0.0
var OldTouchenter : Vector2
var PresstBeforUI : bool
const ZOOM_SPEED = 0.005
const MIN_ZOOM = 0.05
const MAX_ZOOM = 2.0


func _ready() -> void:
	# Karte waechst nicht mit der Oberflaeche mit (siehe UiScale).
	zoom *= UiScale.world_factor()
	UiScale.changed.connect(func(old_w: float, new_w: float): zoom *= new_w / old_w)

func moveCamera(event: InputEvent):
#func _input(event):
	if event is InputEventScreenTouch:
		PresstBeforUI = not Glob.MouseOnUI
		if event.pressed:
			Touches[event.index] = event.position
		else :
			if Touches.has(event.index):
				Touches.erase(event.index)
			last_distance = 0.0
		
	if event is InputEventScreenDrag and PresstBeforUI:
		if Touches.has(event.index):
			Touches[event.index] = event.position
		
		if Touches.size() == 2:
			var touch_indices = Touches.keys()
			var p1 = Touches[touch_indices[0]]
			var p2 = Touches[touch_indices[1]]
			
			var current_distance = p1.distance_to(p2)
			
			if last_distance > 0:
				var difference = current_distance - last_distance
				var zoom_factor = 1.0 + difference * ZOOM_SPEED
				
				var new_zoom_x = zoom.x * zoom_factor
				new_zoom_x = clamp(new_zoom_x, MIN_ZOOM, MAX_ZOOM)
				
				zoom = Vector2(new_zoom_x, new_zoom_x)
			last_distance = current_distance
	
	if event is InputEventMouseButton:
		OldMousePositionZoom =get_global_mouse_position()
		
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed and (zoom.x < 2.0 and zoom.y < 2.0):
			zoom *= 1.1
			position += OldMousePositionZoom - get_global_mouse_position()
		
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed and (zoom.x > 0.05 and zoom.y > 0.05):
			zoom *= 0.9
			position += OldMousePositionZoom - get_global_mouse_position()
	
	if Input.is_action_just_pressed("MOUSE_BUTTON_LEFT"):
		PresstBeforUI = not Glob.MouseOnUI
		OldMousePosition = get_global_mouse_position()
#	
	if Input.is_action_pressed("MOUSE_BUTTON_LEFT"):
		if event is InputEventMouseMotion and PresstBeforUI:
			position += OldMousePosition - get_global_mouse_position()

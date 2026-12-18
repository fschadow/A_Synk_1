extends SceneTree
## Hilfsskript: Screenshots der Oberflaeche (braucht echtes Fenster, kein --headless).
##   godot --path asynk-rpg -s res://tests/shot.gd -- bild|text|beides ausgabeordner
var out := "user://"
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var m := args[0] if args.size() > 0 else "bild"
	out = args[1] if args.size() > 1 else "user://"
	root.get_node("Anzeige").mode = ["bild", "text", "beides"].find(m)
	root.size = Vector2i(1280, 720)
	var menu: Node = load("res://scenes/main_menu.tscn").instantiate()
	root.add_child(menu)
	await create_timer(1.0).timeout
	_save("menu_" + m)
	menu.queue_free()
	await process_frame
	var world: Node = load("res://scenes/node_2d.tscn").instantiate()
	world.get_node("GameSession").autosave = false
	root.add_child(world)
	await create_timer(1.5).timeout
	_save("welt_start_" + m)
	var hud = world.get_node("CanvasLayer/TurnHud")
	for b in hud.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and b.get_global_rect().size.x > 100:
			b.pressed.emit()
			break
	await create_timer(1.0).timeout
	_save("welt_" + m)
	quit()
func _save(n: String) -> void:
	var img := root.get_texture().get_image()
	img.save_png(out.path_join(n + ".png"))

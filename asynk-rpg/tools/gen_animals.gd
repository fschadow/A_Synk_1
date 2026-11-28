extends SceneTree
## Zeichnet die Platzhalter-Grafiken fuer die Tier-Doerfer (mit AnimalArt):
##   assets/npc/Portraits.png  Portraets (je 256x256, nebeneinander) fuer Dialoge
##   assets/npc/Doerfer.png    Dorf-Kacheln (je 256x256), Boden bei y = 150
## Reihenfolge wie data/tribes.json "order". Zum Uebermalen gedacht.
##   godot --headless --path asynk-rpg -s res://tools/gen_animals.gd


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/npc"))
	var order := GameData.species_order()
	var portraits := Image.create(256 * order.size(), 256, false, Image.FORMAT_RGBA8)
	var villages := Image.create(256 * order.size(), 256, false, Image.FORMAT_RGBA8)
	portraits.fill(Color(0, 0, 0, 0))
	villages.fill(Color(0, 0, 0, 0))
	var art := AnimalArt.new()
	for i in order.size():
		var species: String = order[i]
		var look := AnimalArt.look_for(species)
		portraits.blit_rect(art.portrait(species, look), Rect2i(0, 0, 256, 256), Vector2i(i * 256, 0))
		villages.blit_rect(art.village(species, look), Rect2i(0, 0, 256, 256), Vector2i(i * 256, 0))
	portraits.save_png(ProjectSettings.globalize_path("res://assets/npc/Portraits.png"))
	villages.save_png(ProjectSettings.globalize_path("res://assets/npc/Doerfer.png"))
	print("gespeichert: %d Tierarten" % order.size())
	quit()

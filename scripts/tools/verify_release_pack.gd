extends SceneTree

func _initialize() -> void:
	_verify.call_deferred()

func _verify() -> void:
	var scene := load("res://scenes/main.tscn") as PackedScene
	if not scene:
		quit(1)
		return
	var game := scene.instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	var director := game.find_child("ProceduralVisualDirector", true, false)
	if not director or not director.get("facade_greeble_solver") or not ResourceLoader.exists("res://scripts/world/terrain_generator.gd"):
		push_error("Required procedural generation resources missing from release")
		quit(1)
		return
	var toolbar := game.find_child("BuildToolbar", true, false)
	var research := game.find_child("ResearchManager", true, false)
	for category in ["buildings", "research"]:
		var ids := PackedStringArray()
		var catalog: Array = toolbar._building_resources if category == "buildings" else research.get_all_techs()
		for resource in catalog:
			ids.append(str(resource.id))
		ids.sort()
		print("CATALOG %s %s" % [category, ",".join(ids)])
	print("AEGIS_PACK_OK")
	quit(0)

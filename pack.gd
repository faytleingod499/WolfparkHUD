# Rebuilds package/WolfparkHUD/WolfparkHUD.pck from source/ with the Godot 3.5 engine's own packer.
# Run from this folder with:  godot --no-window -s pack.gd
extends SceneTree

func _init():
	var out = OS.get_environment("PCK_OUT")
	if out == "":
		out = "package/WolfparkHUD/WolfparkHUD.pck"
	var source = OS.get_environment("PCK_SRC")
	if source == "":
		source = "source/mods/WolfparkHUD/main.gd"
	var packer = PCKPacker.new()
	packer.pck_start(out, 32)
	packer.add_file("res://mods/WolfparkHUD/main.gd", source)
	# the other scripts next to main.gd (mapthemes.gd, ...)
	var scripts = Directory.new()
	if scripts.open(source.get_base_dir()) == OK:
		scripts.list_dir_begin(true, true)
		var name = scripts.get_next()
		while name != "":
			if name.ends_with(".gd") and name != "main.gd":
				packer.add_file("res://mods/WolfparkHUD/" + name, source.get_base_dir().plus_file(name))
				print("packed ", name)
			name = scripts.get_next()
	# the titles as resource files, for registering them through Lure when Lure is installed
	var titles_dir = source.get_base_dir().plus_file("titles")
	var dir = Directory.new()
	if dir.open(titles_dir) == OK:
		dir.list_dir_begin(true, true)
		var file = dir.get_next()
		while file != "":
			if file.ends_with(".tres"):
				packer.add_file("res://mods/WolfparkHUD/titles/" + file, titles_dir.plus_file(file))
			file = dir.get_next()
	var result = packer.flush(true)
	print("pack result: ", result)
	quit()

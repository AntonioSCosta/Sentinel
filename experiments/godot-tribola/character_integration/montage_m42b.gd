extends SceneTree
## Build review grids from an existing capture directory. Works on any M4.2 /
## M4.2B capture set so the A/B strips stay identical in layout.

const CELL := 520
const COLUMNS := 4
const ORDER := ["guarda", "ataque-010", "ataque-022", "ataque-034", "ataque-046", "ataque-060", "ataque-078", "ataque-100"]
const VIEWS := ["frente", "perfil", "tres-quartos"]

var source := ""
var output := ""


func _initialize() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--in="):
			source = argument.trim_prefix("--in=")
		elif argument.begins_with("--out="):
			output = argument.trim_prefix("--out=")
	if source.is_empty() or output.is_empty():
		printerr("--in=<capture dir> --out=<grid dir> are required")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(output)
	var listing := DirAccess.open(source)
	if listing == null:
		printerr("cannot open ", source, ": ", DirAccess.get_open_error())
		quit(1)
		return
	var files := listing.get_files()
	print("input files: ", files.size())
	var made := 0
	for profile: String in ["espadeiro", "lanceiro"]:
		for view: String in VIEWS:
			var cells: Array[Image] = []
			for state: String in ORDER:
				var name := ""
				for candidate: String in files:
					if candidate.begins_with(profile + "-") and candidate.ends_with("-" + view + ".png") and ("-" + state + "-") in candidate:
						name = candidate
						break
				if name.is_empty():
					continue
				var image := Image.load_from_file(source.path_join(name))
				if image == null:
					continue
				var height := roundi(CELL * image.get_height() / float(image.get_width()))
				image.resize(CELL, height, Image.INTERPOLATE_LANCZOS)
				cells.append(image)
			if cells.size() < 4:
				continue
			var rows := ceili(cells.size() / float(COLUMNS))
			var height: int = cells[0].get_height()
			var grid := Image.create_empty(CELL * COLUMNS, height * rows, false, cells[0].get_format())
			for index in cells.size():
				grid.blit_rect(cells[index], Rect2i(Vector2i.ZERO, cells[index].get_size()),
					Vector2i((index % COLUMNS) * CELL, (index / COLUMNS) * height))
			var path := output.path_join("sequencia-%s-%s.jpg" % [profile, view])
			if grid.save_jpg(path, 0.92) == OK:
				made += 1
	print("grids written: ", made, " -> ", output)
	quit()

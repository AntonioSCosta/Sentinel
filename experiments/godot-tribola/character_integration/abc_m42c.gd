extends SceneTree
## Builds the M4.2 / M4.2B / M4.2C contact sheets. One row per version (M4.2 on
## top, M4.2C at the bottom), animation phases left to right, so a whole cycle can
## be read as a strip instead of an isolated pose.

const GROUPS := [
	["desequipado-marcha", 6], ["desequipado-corrida", 6],
	["falcata-marcha", 6], ["falcata-corrida", 6],
	["lanca-marcha", 6], ["lanca-corrida", 6],
	["falcata-corrida-defensiva", 6], ["lanca-corrida-defensiva", 6],
	["desequipado-repouso", 6], ["desequipado-guarda", 6], ["desequipado-bloqueio", 6],
	["falcata-repouso", 6], ["falcata-guarda", 6], ["falcata-bloqueio", 6],
	["lanca-repouso", 6], ["lanca-guarda", 6], ["lanca-bloqueio", 6],
	["falcata-ataque", 6], ["lanca-ataque", 6],
]
const CROP := Rect2i(361, 96, 430, 520)
const TILE := Vector2i(340, 411)
const GAP := 6

var trees: Array[String] = []
var output := ""


func _initialize() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--a="):
			trees.append(argument.trim_prefix("--a="))
		elif argument.begins_with("--b="):
			trees.append(argument.trim_prefix("--b="))
		elif argument.begins_with("--c="):
			trees.append(argument.trim_prefix("--c="))
		elif argument.begins_with("--out="):
			output = argument.trim_prefix("--out=")
	if trees.size() != 3 or output.is_empty():
		printerr("--a=<M4.2 dir> --b=<M4.2B dir> --c=<M4.2C dir> --out=<dir> are required")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(output)
	for group: Array in GROUPS:
		_sheet(group[0], group[1])
	quit()


func _sheet(prefix: String, phases: int) -> void:
	var width := (TILE.x + GAP) * phases + GAP
	var height := (TILE.y + GAP) * trees.size() + GAP
	var canvas := Image.create(width, height, false, Image.FORMAT_RGB8)
	canvas.fill(Color(0.09, 0.10, 0.11))
	var drawn := 0
	for row in trees.size():
		for phase in phases:
			var path := trees[row].path_join("%s-%02d-perfil.png" % [prefix, phase])
			if not FileAccess.file_exists(path):
				continue
			var tile := Image.load_from_file(path)
			if tile == null:
				continue
			tile.convert(Image.FORMAT_RGB8)
			tile = tile.get_region(CROP)
			tile.resize(TILE.x, TILE.y, Image.INTERPOLATE_LANCZOS)
			canvas.blit_rect(tile, Rect2i(Vector2i.ZERO, TILE), Vector2i(GAP + phase * (TILE.x + GAP), GAP + row * (TILE.y + GAP)))
			drawn += 1
	var target := output.path_join(prefix + "-abc.jpg")
	if drawn == 0:
		printerr("no captures for ", prefix)
		return
	if canvas.save_jpg(target, 0.9) == OK:
		print("%-24s %d tiles -> %s" % [prefix, drawn, target])
	else:
		printerr("failed to write ", target)

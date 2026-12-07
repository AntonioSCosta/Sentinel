extends SceneTree
## Compose M4.2 (left) against M4.2B (right) pairs that share a capture name.

const WIDTH := 720
## Centred crop so the pair fits the review width at a readable size.
const CROP := Vector2(0.62, 0.92)

var before := ""
var after := ""
var output := ""


func _initialize() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--before="):
			before = argument.trim_prefix("--before=")
		elif argument.begins_with("--after="):
			after = argument.trim_prefix("--after=")
		elif argument.begins_with("--out="):
			output = argument.trim_prefix("--out=")
	if before.is_empty() or after.is_empty() or output.is_empty():
		printerr("--before= --after= --out= are required")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(output)
	var listing := DirAccess.open(after)
	if listing == null:
		printerr("cannot open ", after)
		quit(1)
		return
	var made := 0
	for name: String in listing.get_files():
		if not name.ends_with(".png") or name.begins_with("folha-"):
			continue
		if not FileAccess.file_exists(before.path_join(name)):
			continue
		var left := _load(before.path_join(name))
		var right := _load(after.path_join(name))
		if left == null or right == null:
			continue
		var pair := Image.create_empty(left.get_width() + right.get_width(), left.get_height(), false, left.get_format())
		pair.blit_rect(left, Rect2i(Vector2i.ZERO, left.get_size()), Vector2i.ZERO)
		pair.blit_rect(right, Rect2i(Vector2i.ZERO, right.get_size()), Vector2i(left.get_width(), 0))
		if pair.save_jpg(output.path_join(name.get_basename() + "-ab.jpg"), 0.92) == OK:
			made += 1
	print("pairs written: ", made, " -> ", output)
	quit()


func _load(path: String) -> Image:
	var image := Image.load_from_file(path)
	if image == null:
		return null
	var width := roundi(image.get_width() * CROP.x)
	var height := roundi(image.get_height() * CROP.y)
	var region := Rect2i(Vector2i((image.get_width() - width) / 2, (image.get_height() - height) / 2), Vector2i(width, height))
	image = image.get_region(region)
	image.resize(WIDTH, roundi(WIDTH * image.get_height() / float(image.get_width())), Image.INTERPOLATE_LANCZOS)
	return image

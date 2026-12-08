extends SceneTree
## Crop and downscale captured frames so the hands, wrists and shield read at size.
## godot --headless --script shot_crop.gd -- --in=<png> --out=<jpg> --rect=x,y,w,h [--scale=s]

func _initialize() -> void:
	var source := ""
	var target := ""
	var rect := Rect2i()
	var scale := 1.0
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--in="):
			source = argument.trim_prefix("--in=")
		elif argument.begins_with("--out="):
			target = argument.trim_prefix("--out=")
		elif argument.begins_with("--rect="):
			var parts := argument.trim_prefix("--rect=").split(",")
			rect = Rect2i(int(parts[0]), int(parts[1]), int(parts[2]), int(parts[3]))
		elif argument.begins_with("--scale="):
			scale = float(argument.trim_prefix("--scale="))
	var image := Image.load_from_file(source)
	if image == null:
		printerr("cannot read ", source)
		quit(1)
		return
	if rect.size.x > 0:
		image = image.get_region(rect)
	if scale > 0.0 and not is_equal_approx(scale, 1.0):
		image.resize(int(image.get_width() * scale), int(image.get_height() * scale), Image.INTERPOLATE_LANCZOS)
	if image.save_jpg(target, 0.9) == OK:
		print("wrote ", target, " ", image.get_width(), "x", image.get_height())
	else:
		printerr("cannot write ", target)
	quit()

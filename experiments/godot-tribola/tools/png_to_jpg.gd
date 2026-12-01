extends SceneTree
## Converte as capturas PNG de uma pasta em JPEG (qualidade 0,88) para guardar a evidência com menos peso.
## Uso: Godot --headless --script res://tools/png_to_jpg.gd -- <pasta absoluta>
func _init() -> void:
	var dir: String = OS.get_cmdline_user_args()[0]
	for f in DirAccess.get_files_at(dir):
		if not f.ends_with(".png"): continue
		var img := Image.load_from_file(dir.path_join(f))
		img.save_jpg(dir.path_join(f.get_basename() + ".jpg"), 0.88)
		DirAccess.remove_absolute(dir.path_join(f))
		print("jpg ", f.get_basename())
	quit()

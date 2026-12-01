extends SceneTree
## Junta pares de capturas lado a lado (esquerda: primeira pasta, direita: segunda), a metade da resolução.
## Uso: Godot --headless --script res://tools/compare.gd -- <pasta A> <pasta B> <pasta de saída>
func _init() -> void:
	var args := OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(args[2])
	for f in DirAccess.get_files_at(args[0]):
		if not f.ends_with(".jpg") or not FileAccess.file_exists(args[1].path_join(f)): continue
		var a := Image.load_from_file(args[0].path_join(f)); var b := Image.load_from_file(args[1].path_join(f))
		a.resize(800, 450, Image.INTERPOLATE_LANCZOS); b.resize(800, 450, Image.INTERPOLATE_LANCZOS)
		var out := Image.create(1608, 450, false, Image.FORMAT_RGB8)
		out.fill(Color(0.1, 0.1, 0.1))
		out.blit_rect(a, Rect2i(0, 0, 800, 450), Vector2i(0, 0))
		out.blit_rect(b, Rect2i(0, 0, 800, 450), Vector2i(808, 0))
		out.save_jpg(args[2].path_join("compare-" + f), 0.88)
		print("compare ", f)
	quit()

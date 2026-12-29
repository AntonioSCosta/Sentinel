extends SceneTree
## Exports the compiled R6B overlay JSON bundle for beira_herminia_v1 to /tmp/r7b_r6b_overlay.json
## so verify_production_r6b_compat.gd can execute it inside the unmodified godot-sentinel-2d project.

func _init() -> void:
	var out_path := "/tmp/r7b_r6b_overlay.json"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out_path = arg.trim_prefix("--out=")
	var w := WorldBlueprintLoader.load_default(147)
	var bundle := CampaignAdapter.build_r6b_overlay_bundle(w)
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	f.store_string(JSON.stringify(bundle, "  "))
	f.close()
	print("Exported R6B overlay bundle (%s, %dx%d, %d villages) -> %s" % [w.world_id, w.width, w.height, bundle.market.villages.size(), out_path])
	quit(0)

extends SceneTree
## The first screen when something is wrong: files missing, a save cut short, a save from elsewhere.
##   godot --headless --path . -s res://tools/test_start.gd

const SAVE := "user://test_start.json"
var fails := 0


func ok(yes: bool, what: String) -> void:
	if not yes: fails += 1
	print("  %s %s" % ["ok  " if yes else "FAIL", what])


func _open(data: String, save: Variant) -> Prologue:
	if FileAccess.file_exists(SAVE): DirAccess.remove_absolute(SAVE)
	if save != null: FileAccess.open(SAVE, FileAccess.WRITE).store_string(save)
	var g: Prologue = load("res://main.tscn").instantiate()
	g.save_path = SAVE
	g.data_dir = data
	root.add_child(g)
	for i in 5: await process_frame
	return g


func _buttons(g: Prologue) -> Array:
	return g._menu.get_children().filter(func(c): return c is Button).map(func(b): return b.text)


func _initialize() -> void:
	_run()


func _run() -> void:
	var g := await _open("user://nothing/", null)
	ok(g.mode == "missing" and _buttons(g).size() == 1, "missing files: says so, and only offers to quit")
	g.free()
	g = await _open(Story.DIR, null)
	ok(g.mode == "title" and _buttons(g).size() == 2, "no save: begin or quit")
	g.free()
	for bad in ["", "{\"now\": {\"for", "[]", "{\"now\": 3}", "{\"now\": {}, \"beat\": {}, \"at\": [1, 2]}", "{\"now\": {}, \"beat\": {}, \"at\": [\"a\", null]}"]:
		g = await _open(Story.DIR, bad)
		ok(g.mode == "title" and _buttons(g).size() == 2, "a broken save is set aside: %s" % bad)
		g.free()
	var s := Story.new()
	var old := {"format": "sentinel.prologue.save", "version": 1, "facts": {"b": "meet"}}
	g = await _open(Story.DIR, JSON.stringify({"now": old, "beat": old, "at": [10, 10]}))
	ok(g.mode == "title" and _buttons(g).size() == 2, "a save of the first version is set aside, not misread")
	g.free()
	s.enter("flight")
	g = await _open(Story.DIR, JSON.stringify({"now": s.to_save(), "beat": s.to_save(), "at": [-500.0, 90000.0]}))
	ok(_buttons(g).size() == 3, "a good save can be continued")
	g._resume(g._saved())
	for i in 200: await process_frame
	ok(g.mode in ["walk", "fell"] and g.story.v.b == "flight" and g.world.open(g.me.position), "and a place outside the map becomes one inside it (%s)" % g.mode)
	g.free()
	DirAccess.remove_absolute(SAVE)
	print("test_start: %s" % ("PASS" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails else 0)

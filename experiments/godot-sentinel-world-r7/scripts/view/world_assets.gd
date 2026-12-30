class_name WorldAssets
extends RefCounted
## Cached loader for approved SENTINEL visual assets reused in the R7-B.1 visual overhaul.
## All textures live under res://assets/reused/ (copied unmodified from experiments/godot-sentinel-2d/assets/
## so the standalone R7 prototype remains self-contained and never modifies production files).

const VAU_DIR := "res://assets/reused/vau/"
const REGION_DIR := "res://assets/reused/region/"
const FONTS_DIR := "res://assets/reused/fonts/"
const UI_DIR := "res://assets/reused/ui/"

## Character sheet layout from VauArt (72x56 px per cell, 12 cols, 4 looks per role).
const CELL_W := 72
const CELL_H := 56
const FRAME_IDLE := 8

const ROLE_ROW := {
	"viriato": 0, "espadeiro": 1, "lanceiro": 2, "fundeiro": 3,
	"legionario": 4, "velite": 5, "centuriao": 6, "boi": 7, "carroca": 8, "estandarte": 9,
}

const CIVIL_ROW := {
	"homem": 0, "mulher": 1, "anciao": 2, "ferreiro": 3, "lavrador": 4,
	"chefe": 5, "portadora": 6, "carregador": 7, "moleira": 8, "lenhador": 9,
	"sentado": 10, "pastor": 11, "ovelha": 12,
}

static var _tex_cache := {}
static var _font_cache := {}


static func tex(id: String) -> Texture2D:
	if _tex_cache.has(id):
		return _tex_cache[id]
	var rpath := REGION_DIR + id + ".png"
	var vpath := VAU_DIR + id + ".png"
	var upath := UI_DIR + id + ".png"
	var loaded: Texture2D = null
	if ResourceLoader.exists(rpath):
		loaded = load(rpath)
	elif ResourceLoader.exists(vpath):
		loaded = load(vpath)
	elif ResourceLoader.exists(upath):
		loaded = load(upath)
	if loaded == null:
		# Fallback via Image.load_from_file in case headless run precedes .import scan
		for candidate in [rpath, vpath, upath]:
			var abs_p := ProjectSettings.globalize_path(candidate)
			if FileAccess.file_exists(abs_p):
				var im := Image.load_from_file(abs_p)
				if im != null and not im.is_empty():
					loaded = ImageTexture.create_from_image(im)
					break
	_tex_cache[id] = loaded
	return loaded


static func ui_panel_9patch() -> Texture2D:
	return tex("iron_bronze_9patch")


static func font_title() -> Font:
	return _load_font("cinzel-latin-700-normal.woff2")


static func font_body() -> Font:
	return _load_font("eb-garamond-latin-400-normal.woff2")


static func font_body_bold() -> Font:
	return _load_font("eb-garamond-latin-600-normal.woff2")


static func _load_font(filename: String) -> Font:
	if _font_cache.has(filename):
		return _font_cache[filename]
	var path := FONTS_DIR + filename
	var f: Font = null
	if ResourceLoader.exists(path):
		f = load(path)
	if f == null:
		f = ThemeDB.fallback_font
	_font_cache[filename] = f
	return f

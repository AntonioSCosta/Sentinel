class_name LabText
extends RefCounted
## The lab's words. English is what the code says and what is shown; another language is a catalogue beside it, English on the left:
## data/text.pt_PT.json. Nothing else has to change to add one.

const LANGUAGES := {"en": "English", "pt_PT": "Português"}


static func use(locale: String) -> void:
	if locale != "en" and not TranslationServer.get_loaded_locales().has(locale):
		var t := Translation.new()
		t.locale = locale
		var words := catalogue(locale)
		for en in words: t.add_message(en, words[en])
		TranslationServer.add_translation(t)
	TranslationServer.set_locale(locale)


static func catalogue(locale: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/text.%s.json" % locale))

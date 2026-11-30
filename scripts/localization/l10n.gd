extends RefCounted
## Tiny string table. Catalogs live in res://localization/<locale>.json as flat
## "key": "text" maps. Use L10n.t("key") or L10n.t("key", {"n": 3}) for {n}.

const LOCALES := ["en", "zh-CN"]
static var locale := "en"
static var _catalogs := {}


static func set_locale(value: String) -> void:
	locale = value if value in LOCALES else "en"
	TranslationServer.set_locale("zh_CN" if locale == "zh-CN" else "en")


static func is_zh() -> bool:
	return locale == "zh-CN"


static func _catalog(loc: String) -> Dictionary:
	if not _catalogs.has(loc):
		var text := FileAccess.get_file_as_string("res://localization/%s.json" % loc)
		var data: Variant = JSON.parse_string(text) if not text.is_empty() else {}
		_catalogs[loc] = data if data is Dictionary else {}
	return _catalogs[loc]


static func t(key: String, args: Dictionary = {}) -> String:
	var text: String = _catalog(locale).get(key, _catalog("en").get(key, key))
	for k: String in args:
		text = text.replace("{" + k + "}", str(args[k]))
	return text

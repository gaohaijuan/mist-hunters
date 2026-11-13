class_name Lang
extends RefCounted
## Game language. The game is written in Simplified Chinese; every other
## language is a table data/i18n/<code>.json mapping each Chinese string (as
## it appears in scripts and data, format strings included) to its
## translation. Literals in scripts go through Lang.t() before formatting;
## the data tables (skills, gear, talents, maps…) are translated in place by
## use(), so code that reads a name or description gets the shown language.
## Global release: English unless the player picks another language.

const LANGS := [["en", "English"], ["zh", "简体中文"]]
const DEFAULT := "en"

static var code := ""
static var _loaded := false
static var _orig := {}

## Switches to `lang` ("" or unknown → English) and re-translates the data.
static func use(lang: String) -> void:
	if not _loaded:
		_loaded = true
		for l in LANGS:
			var path: String = "res://data/i18n/%s.json" % l[0]
			if not FileAccess.file_exists(path):
				continue
			var table = JSON.parse_string(FileAccess.get_file_as_string(path))
			if not table is Dictionary:
				continue
			var tr := Translation.new()
			tr.locale = l[0]
			for k in table:
				tr.add_message(k, table[k])
			TranslationServer.add_translation(tr)
	code = lang if LANGS.any(func(l): return l[0] == lang) else DEFAULT
	TranslationServer.set_locale(code)
	_localize_data()

## Debug check: when the game runs with --i18n-scan, every shown text in a
## language other than Chinese is checked once and leftover Chinese is
## printed as "UNTRANSLATED: ..." (the desktop QA greps for it).
static var scan := false
static var _seen := {}
static var _cjk: RegEx

static func check(s: String) -> String:
	if scan and code != "zh" and not _seen.has(s):
		_seen[s] = true
		if _cjk == null:
			_cjk = RegEx.create_from_string("[\\x{4e00}-\\x{9fff}\\x{3000}-\\x{303f}\\x{ff00}-\\x{ffef}]")
		if _cjk.search(s) and not LANGS.any(func(l): return s.contains(l[1])):
			print("UNTRANSLATED: ", s)
	return s

static func t(s: String) -> String:
	return TranslationServer.translate(s) if code != "" else s

static func is_zh() -> bool:
	return code == "zh"

static func name_of(lang: String) -> String:
	for l in LANGS:
		if l[0] == lang:
			return l[1]
	return lang

## The next language in LANGS (for the settings toggle).
static func next_of(lang: String) -> String:
	for i in LANGS.size():
		if LANGS[i][0] == lang:
			return LANGS[(i + 1) % LANGS.size()][0]
	return DEFAULT

static func _localize_data() -> void:
	SkillData.SCHOOLS = _loc("SCHOOLS", SkillData.SCHOOLS)
	SkillData.COMMON = _loc("COMMON", SkillData.COMMON)
	SkillData.SKILLS = _loc("SKILLS", SkillData.SKILLS)
	SkillData.QUALITY_NAMES = _loc("QUALITY_NAMES", SkillData.QUALITY_NAMES)
	GearData.SLOT_NAMES = _loc("SLOT_NAMES", GearData.SLOT_NAMES)
	GearData.STAT_NAMES = _loc("STAT_NAMES", GearData.STAT_NAMES)
	GearData.TYPES = _loc("TYPES", GearData.TYPES)
	GearData.LEGENDS = _loc("LEGENDS", GearData.LEGENDS)
	MetaData.TALENT_TREE_NAMES = _loc("TALENT_TREE_NAMES", MetaData.TALENT_TREE_NAMES)
	MetaData.TALENTS = _loc("TALENTS", MetaData.TALENTS)
	MetaData.KEEP_SLOT_NAMES = _loc("KEEP_SLOT_NAMES", MetaData.KEEP_SLOT_NAMES)
	MetaData.KEEP_SPECIALS = _loc("KEEP_SPECIALS", MetaData.KEEP_SPECIALS)
	MetaData.SETS = _loc("SETS", MetaData.SETS)
	MetaData.ACHIEVEMENTS = _loc("ACHIEVEMENTS", MetaData.ACHIEVEMENTS)
	WorldData.MAPS = _loc("MAPS", WorldData.MAPS)
	WorldData.DIFFICULTY = _loc("DIFFICULTY", WorldData.DIFFICULTY)
	WorldData.AFFIXES = _loc("AFFIXES", WorldData.AFFIXES)

## Keeps the Chinese original of a table and returns a translated copy.
static func _loc(key: String, v: Variant) -> Variant:
	if not _orig.has(key):
		_orig[key] = v.duplicate(true)
	return _tr_deep(_orig[key])

static func _tr_deep(v: Variant) -> Variant:
	if v is String:
		return TranslationServer.translate(v)
	if v is Array:
		var a := (v as Array).duplicate()
		for i in a.size():
			a[i] = _tr_deep(a[i])
		return a
	if v is Dictionary:
		var d := {}
		for k in v:
			d[k] = _tr_deep(v[k])
		return d
	return v

extends SceneTree
## English playthrough: the bot plays whole runs with the language set to
## English, and every text the rules produce (card titles and lines,
## banners, results) must be free of Chinese. Prints i18n failures=N.

var cjk := RegEx.create_from_string("[\\x{4e00}-\\x{9fff}]")
var bad := {}

func _check(s: String, where: String) -> void:
	if cjk.search(s) and not bad.has(s):
		bad[s] = where

func _walk(v: Variant, where: String) -> void:
	if v is String:
		_check(v, where)
	elif v is Array:
		for x in v:
			_walk(x, where)
	elif v is Dictionary:
		for k in v:
			_walk(k, where)
			_walk(v[k], where)

func _init() -> void:
	Lang.use("en")
	for seed in [3, 11, 29]:
		var s := Sim.new()
		s.start({"seed": seed, "map": seed % 3})
		var bot := Bot.new()
		var t := 0
		while t < 30 * 900 and s.state != "lost" and s.state != "won":
			if s.state == "choose":
				for c in s.offer:
					_walk(s.card_text(c), "card")
			bot.drive(s)
			s.step(1.0 / 30.0)
			for a in s.announce:
				_check(String(a), "banner")
			t += 1
		_walk(s.results(), "results")
		print("run seed=%d state=%s t=%.0f lv=%d" % [seed, s.state, s.time, s.level])
		s.dispose()
	for k in bad:
		print("UNTRANSLATED [%s] %s" % [bad[k], k])
	print("i18n failures=%d" % bad.size())
	quit(1 if bad.size() > 0 else 0)

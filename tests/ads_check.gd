extends SceneTree
## 无头:激励广告、年龄分流与统计(工作室标准 game-studio-pipeline 07/08)。
## 用电脑预览后端(preview_auto:不弹测试画面,下一帧给结果),检查:
##   年龄与地区:未答/12 岁及以下/不回答 → 没广告、不统计;青少年只在规则开放地区(英国);成人有;
##   同意:同意模式按 UMP/TCF;需要同意没同意、撤回第 1 项、离线无答复 → 不收集;先设同意再开收集;
##   统计:没资格时事件丢弃不排队;等 UMP 时排队,答复允许才补发;关掉开关后零事件;
##   事件名(基线 34):rewarded_ad_complete / rewarded_ad_skipped 与 reward_granted 分开,ad_offer 带 available;
##   每日上限(基线 9)与重试 15 秒起加倍到 5 分钟(基线 32);
##   规则:倒下 → down → 看广告复活一次;免费重掷用完后广告重掷 3 次;
##   界面:倒下弹层、结算页雾晶 ×2 只入账一次;没资格时没有广告钮。
## 用法:godot --headless --path . --script res://tests/ads_check.gd   打印 ads_check failures=N,失败时退出码 1。

class FakeMain extends Node:
	var added := 0
	var recorded := 0
	func record_results(_r: Dictionary) -> Dictionary:
		recorded += 1
		return {"points": 0, "achievements": []}
	func add_crystals(n: int) -> void:
		added += n
	func start_battle(_m: int, _d: int) -> void:
		pass
	func show_menu(_p: String) -> void:
		pass

var fails: Array = []
var checks := 0

func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails.append(what)
		print("FAIL ", what)

func _init() -> void:
	Lang.use("en")
	_eligibility_rules()
	_statistics_rules()
	_analytics_service()
	_sim_revive()
	_sim_reroll()
	await _ads_flow()
	await _hud_flow()
	print("ads_check checks=%d failures=%d" % [checks, fails.size()])
	quit(1 if fails.size() > 0 else 0)

# ------------------------------------------------------------------ 年龄与地区
func _eligibility_rules() -> void:
	var rules := Eligibility.load_rules()
	ok(not rules.is_empty(), "teen_rules.json loads")
	ok(Eligibility.mode("", "gb", rules) == "none", "not answered → none")
	ok(Eligibility.mode("under_13", "gb", rules) == "none", "12 or under → none")
	ok(Eligibility.mode("unknown", "gb", rules) == "none", "prefer not to say → none")
	ok(Eligibility.mode("18_plus", "", rules) == "adult", "18+ → adult anywhere")
	ok(Eligibility.mode("13_15", "gb", rules) == "teen" and Eligibility.mode("16_17", "gb", rules) == "teen", "UK teens → teen")
	ok(Eligibility.mode("16_17", "us", rules) == "none", "US teens → none")
	ok(Eligibility.mode("13_15", "dk", rules) == "none", "Denmark 13-15 closed")
	ok(Eligibility.mode("13_15", "", rules) == "none", "unknown region teens → none")
	var t := Eligibility.ad_config("teen", "13_15", "gb", rules)
	ok(t.treatment == "child" and t.max_rating == "G" and not t.under_age, "UK teen: CHILD + G, not under age of consent")
	var a := Eligibility.ad_config("adult", "18_plus", "", rules)
	ok(a.treatment == "" and a.max_rating == "T", "adult: no treatment, T cap")
	ok(Eligibility.region({"sim": "gb", "network": "gb", "sims": 1}).country == "gb", "SIM = network → known")
	ok(Eligibility.region({"sim": "gb", "network": "fr", "sims": 1}).country == "", "SIM ≠ network → unknown")
	ok(Eligibility.region({"sim": "gb", "network": "gb", "sims": 2}).country == "", "two SIMs → unknown")
	ok(Eligibility.region({"sim": "gb", "network": "gb", "sims": 1, "roaming": true}).country == "", "roaming → unknown")
	ok(Eligibility.region({}).country == "", "no signal → unknown")
	ok(Eligibility.ads_allowed({"can_request": true, "gdpr": 0}), "ads allowed outside GDPR")
	ok(not Eligibility.ads_allowed({"can_request": true, "gdpr": 1, "purposes": "0111"}), "GDPR without purpose 1 → no ads")
	ok(not Eligibility.ads_allowed({"can_request": false, "gdpr": 0}), "UMP says no → no ads")

func _statistics_rules() -> void:
	var G := Eligibility.GRANT
	var D := Eligibility.DENY
	var U := Eligibility.UMP
	var codes := func(d: Dictionary) -> Array: return [d.collect, d.analytics, d.ad_storage, d.ad_user_data, d.ad_personalization]
	var off := [false, D, D, D, D]
	ok(codes.call(Eligibility.statistics("none", {"consent": 1})) == off, "none → nothing")
	ok(codes.call(Eligibility.statistics("adult", {"consent": 1, "gdpr": 0})) == [true, G, G, G, G], "adult outside EEA → counted, all granted")
	ok(codes.call(Eligibility.statistics("teen", {"consent": 1, "gdpr": 0})) == [true, G, D, D, D], "teen (open region) outside GDPR → analytics storage only")
	ok(codes.call(Eligibility.statistics("adult", {"consent": 0})) == off, "UMP no answer → off")
	ok(codes.call(Eligibility.statistics("adult", {"consent": 2, "gdpr": 1})) == off, "consent required, not given → off")
	ok(codes.call(Eligibility.statistics("adult", {"consent": 3, "gdpr": 1, "purposes": "0111111"})) == off, "EEA purpose 1 declined/withdrawn → off (no events)")
	var e := Eligibility.statistics("adult", {"consent": 3, "gdpr": 1, "purposes": "1011001"})
	ok(codes.call(e) == [true, U, U, U, U], "EEA adult → collect, all four left to UMP (never granted by code)")
	ok(codes.call(Eligibility.statistics("teen", {"consent": 3, "gdpr": 1, "purposes": "1111111111"})) == [true, U, D, D, D], "UK teen → analytics storage left to UMP, ad signals denied")
	for st in [{"consent": 3, "gdpr": 1, "purposes": "1"}, {"consent": 3, "gdpr": 1, "purposes": "1111111111"}]:
		for m in ["adult", "teen"]:
			ok(int(Eligibility.statistics(m, st).analytics) != G, "EEA: code never grants analytics storage (%s)" % m)

# ------------------------------------------------------------------ 统计服务
func _analytics_service() -> void:
	var a := Analytics.setup(root, "none")
	ok(not a.collecting(), "off by default")
	Analytics.event("screen_view", {"screen_name": "home"})
	ok(a.recent.is_empty() and a.queue.is_empty(), "not counted → dropped, not queued")
	a.set_pending()
	Analytics.event("level_start", {"level_name": "M1_D0", "mode": "run", "note": "x".repeat(150), "flag": true})
	ok(a.queue.size() == 1 and a.recent.is_empty(), "UMP pending → queued")
	a.set_eligibility("adult", {"consent": 2, "gdpr": 1})
	ok(a.queue.is_empty() and a.recent.is_empty(), "consent not given → queue dropped")
	a.set_pending()
	Analytics.event("level_start", {"level_name": "M1_D0", "mode": "run", "note": "x".repeat(150), "flag": true})
	a.calls.clear()
	a.set_eligibility("adult", {"consent": 1, "gdpr": 0})
	ok(a.recent.size() == 1, "consent → queued event sent")
	ok(a.calls.size() >= 2 and a.calls[0][0] == "consent" and a.calls[1] == ["collect", true], "consent set before collection on")
	var p: Dictionary = a.recent[0][1]
	ok(String(p.note).length() == 100 and int(p.flag) == 1, "params cleaned (≤100, bool → 1/0)")
	Analytics.event("bad name!", {})
	ok(a.recent.size() == 1, "bad event name dropped")
	# 撤回(隐私选项拒绝第 1 项)→ 之后零事件
	a.calls.clear()
	a.set_eligibility("adult", {"consent": 3, "gdpr": 1, "purposes": "0"})
	ok(a.calls.size() >= 2 and a.calls[0] == ["collect", false] and a.calls[1] == ["consent", 0, 0, 0, 0], "withdrawal: collection off first, then all denied")
	Analytics.event("level_up", {"level": 2})
	ok(a.recent.size() == 1, "withdrawn → no events")
	a.set_eligibility("adult", {"consent": 1, "gdpr": 0})
	Analytics.set_player_enabled(false)
	Analytics.event("level_up", {"level": 3})
	ok(a.recent.size() == 1, "Usage Stats off → no events")
	Analytics.set_player_enabled(true)
	Analytics.event("level_up", {"level": 4})
	ok(a.recent.size() == 2, "Usage Stats back on")
	a.set_eligibility("none", {})

func _names() -> Array:
	return Analytics.inst.recent.map(func(e): return e[0])

func _last(ev: String) -> Dictionary:
	for i in range(Analytics.inst.recent.size() - 1, -1, -1):
		if Analytics.inst.recent[i][0] == ev:
			return Analytics.inst.recent[i][1]
	return {}

# ------------------------------------------------------------------ 规则
func _sim(cfg: Dictionary) -> Sim:
	var s := Sim.new()
	cfg["seed"] = 5
	s.start(cfg)
	return s

func _sim_revive() -> void:
	var s := _sim({"ad_revive": true, "ad_rerolls": 3})
	s.php = 1.0
	s._die()
	ok(s.state == "down", "falling with an ad revive → down (got %s)" % s.state)
	var t0 := s.time
	s.step(1.0 / 60.0)
	ok(s.time == t0, "down pauses the run")
	s.ad_revive_now()
	ok(s.state == "play" and is_equal_approx(s.php, s.pmax) and s.pinv > 0.0, "revived at full health")
	s._die()
	ok(s.state == "lost", "second fall → lost (once per run)")
	s.dispose()
	s = _sim({"ad_revive": true})
	s._die()
	s.give_up()
	ok(s.state == "lost", "give up → lost")
	s.dispose()
	s = _sim({})
	s._die()
	ok(s.state == "lost", "no ads (bots, tests) → lost as before")
	s.dispose()

func _to_offer(s: Sim) -> void:
	var n := 0
	while s.state != "choose" and n < 60 * 120:
		s.move_dir = Vector2.RIGHT.rotated(n * 0.01)
		s.step(1.0 / 60.0)
		n += 1

func _sim_reroll() -> void:
	var s := _sim({"ad_rerolls": 3})
	_to_offer(s)
	ok(s.state == "choose", "reached a level-up offer")
	ok(not s.can_ad_reroll(), "free rerolls first")
	s.rerolls = 0
	for i in 3:
		var v := s.offer_ver
		ok(s.can_ad_reroll() and s.ad_reroll() and s.offer_ver == v + 1, "ad reroll %d" % (i + 1))
	ok(not s.can_ad_reroll() and not s.ad_reroll(), "3 ad rerolls per run")
	s.gold = 1000
	ok(s.reroll(), "gold reroll still works after the ad rerolls")
	s.dispose()

# ------------------------------------------------------------------ 广告服务(年龄分流)
func _ads_flow() -> void:
	ok(not Ads.available() and not Ads.can_show() and not Ads.show_rewarded("revive", func(_e): pass) and Ads.per_run("reroll") == 0, "no instance → no ads")
	var ads := Ads.setup(root, "preview")
	ads.preview_auto = true
	ads.caps_path = "user://ads_check_caps.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ads.caps_path))
	ads.load_caps()
	ok(Ads.per_run("reroll") == 3 and Ads.per_run("revive") == 1, "per-run caps from data/ad_placements.json")
	ok(Ads.left_today("double_crystals") == 20, "daily cap from data")
	ok(is_equal_approx(ads.retry_delay, 15.0) and is_equal_approx(ads._retry_next(15.0), 30.0) and is_equal_approx(ads._retry_next(200.0), 300.0), "retry 15 s doubling, max 5 min")
	ads.configure("")
	ok(not Ads.available() and not Analytics.inst.collecting(), "not answered → no ads, no statistics")
	for band in ["under_13", "unknown"]:
		ads.configure(band)
		ok(not Ads.available() and not Analytics.inst.collecting(), "%s → no ads, no statistics" % band)
	ads.configure("13_15")
	ok(not Ads.available(), "teen, unknown region → no ads")
	ads.preview_country = "gb"
	ads.configure("13_15")
	ok(Ads.available() and Analytics.inst.collecting() and int(Analytics.inst.stats.ad_storage) == Eligibility.DENY, "UK teen → ads, statistics without ad signals")
	ads.preview_country = ""
	ads.configure("18_plus")
	ok(Ads.available() and Ads.can_show() and Analytics.inst.collecting(), "adult → ads and statistics")
	var got := []
	ok(Ads.show_rewarded("reroll", func(e: bool): got.append(e)), "show accepted")
	ok(not Ads.can_show(), "one ad at a time")
	await process_frame
	await process_frame
	ok(got == [true], "reward earned (%s)" % [got])
	ok(_names().back() == "rewarded_ad_complete" and _last("rewarded_ad_complete").get("placement", "") == "reroll", "rewarded_ad_complete")
	ok(not _names().has("ad_impression") and not _names().has("ad_show"), "no hand-made impression events (SDK logs ad_impression)")
	ads.preview_result = false
	var n_ev := _names().size()
	Ads.show_rewarded("reroll", func(e: bool): got.append(e))
	await process_frame
	await process_frame
	ok(got == [true, false] and _names().back() == "rewarded_ad_skipped", "closed early → rewarded_ad_skipped, no reward")
	ok(_names().size() == n_ev + 1, "one event per showing")
	ads.preview_result = true
	Ads.offered("revive")
	ok(_names().back() == "ad_offer" and _last("ad_offer").get("available", "") == "1", "ad_offer with available=\"1\"")
	var before := Ads.left_today("revive")
	Ads.granted("revive")
	ok(_names().back() == "reward_granted", "reward_granted is its own event")
	ok(Ads.left_today("revive") == before - 1, "granted counts toward the daily cap")
	ads.caps.counts["double_crystals"] = 20
	ok(not Ads.available("double_crystals") and not Ads.can_show("double_crystals") and Ads.available("reroll"), "daily cap reached → that placement only is gone")
	ads.caps.counts["double_crystals"] = 0
	ads.load_caps()
	ok(Ads.left_today("revive") == before - 1, "day counts saved and reloaded")
	ads.caps = {"day": "2000-01-01", "counts": {"revive": 20}}
	ok(Ads.left_today("revive") == 20, "a new day resets the counts")

# ------------------------------------------------------------------ 界面
func _hud(sim: Sim, fm: FakeMain, sz: Vector2) -> Hud:
	var view := BattleView.new()
	view.sim = sim
	root.add_child(view)
	var hud := Hud.new()
	hud.main = fm
	hud.view = view
	hud.sim = sim
	var layer := CanvasLayer.new()
	view.add_child(layer)
	layer.add_child(hud)
	root.size = Vector2i(sz)
	return hud

func _buttons(n: Node) -> Array:
	var out: Array = []
	for c in n.get_children():
		if c is Button:
			out.append(c)
		out.append_array(_buttons(c))
	return out

func _hud_flow() -> void:
	for sz in [Vector2(1280, 720), Vector2(720, 1600)]:
		var fm := FakeMain.new()
		root.add_child(fm)
		var s := _sim({"ad_revive": true, "ad_rerolls": 3})
		var hud := _hud(s, fm, sz)
		await process_frame
		s._die()
		hud.sync(0.016)
		ok(hud.modal_kind == "down", "down modal shown %s" % sz)
		var bs := _buttons(hud.modal)
		ok(bs.size() == 2, "down modal: revive + give up (%d)" % bs.size())
		bs[0].pressed.emit()
		await process_frame
		await process_frame
		ok(s.state == "play" and hud.modal_kind == "", "revive button revives %s" % sz)
		ok(_last("reward_granted").get("placement", "") == "revive", "revive granted logged")
		s.time = 300.0
		s.finish()
		hud.sync(0.016)
		ok(hud.modal_kind == "result" and fm.recorded == 1, "result page")
		var crystals := int(hud.res_cache.crystals)
		ok(crystals > 0, "a 5-minute run earns crystals")
		if crystals > 0:
			bs = _buttons(hud.modal)
			ok(bs.size() == 3, "result: replay + ×2 + menu (%d)" % bs.size())
			bs[0].pressed.emit()
			await process_frame
			await process_frame
			ok(fm.added == crystals and hud.crystals_doubled, "crystals doubled once (%d/%d)" % [fm.added, crystals])
			ok(_buttons(hud.modal).size() == 2, "×2 button gone after use")
			ok(_last("reward_granted").get("placement", "") == "double_crystals", "double granted logged")
		ok(fm.recorded == 1, "results recorded once")
		hud.get_parent().get_parent().queue_free()
		fm.queue_free()
		s.dispose()
		await process_frame
	# 12 岁及以下:倒下直接结算、结算页只有两个钮
	Ads.inst.configure("under_13")
	var fm2 := FakeMain.new()
	root.add_child(fm2)
	var s2 := _sim({"ad_revive": true})
	var hud2 := _hud(s2, fm2, Vector2(1280, 720))
	await process_frame
	s2.time = 300.0
	s2.finish()
	hud2.sync(0.016)
	ok(hud2.modal_kind == "result" and _buttons(hud2.modal).size() == 2, "12 or under → plain result page, no ad button")
	s2.dispose()
	var s3 := _sim({"ad_revive": true})
	var hud3 := _hud(s3, fm2, Vector2(1280, 720))
	await process_frame
	s3._die()
	hud3.sync(0.016)
	hud3.sync(0.016)
	ok(s3.state == "lost" and hud3.modal_kind == "result", "12 or under falls → straight to results, no revive offer")
	s3.dispose()

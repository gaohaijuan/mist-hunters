extends SceneTree
## 无头:激励广告与统计。用电脑预览后端(preview_auto:不弹测试画面,下一帧给结果)检查
##   规则:倒下 → down → 看广告满血复活(每局一次,第二次直接 lost);免费重掷用完后看广告重掷 3 次;
##   界面:倒下弹层按钮复活、放弃;结算页雾晶 ×2 只入账一次;没广告实例时不出广告钮;
##   统计:UMP 答复 → 同意模式;同意前排队、答复后补发;关掉开关不再记;事件名校验。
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

func ok(cond: bool, what: String) -> void:
	if not cond:
		fails.append(what)
		print("FAIL ", what)

func _init() -> void:
	Lang.use("en")
	_consent_rules()
	_queue_and_switch()
	_sim_revive()
	_sim_reroll()
	await _ads_flow()
	await _hud_flow()
	print("ads_check failures=%d" % fails.size())
	quit(1 if fails.size() > 0 else 0)

# ------------------------------------------------------------------ 统计
func _consent_rules() -> void:
	var all_on := {"analytics": true, "ad_storage": true, "ad_user_data": true, "ad_personalization": true}
	var all_off := {"analytics": false, "ad_storage": false, "ad_user_data": false, "ad_personalization": false}
	ok(Analytics.consent_from({"consent": 1}) == all_on, "consent not required → all granted")
	ok(Analytics.consent_from({"consent": 3, "gdpr": 0}) == all_on, "obtained outside GDPR → all granted")
	ok(Analytics.consent_from({"consent": 2, "gdpr": 1}) == all_off, "required but not given → all denied")
	ok(Analytics.consent_from({"consent": 0}) == all_off, "unknown (offline) → all denied")
	var c := Analytics.consent_from({"consent": 3, "gdpr": 1, "purposes": "1000000"})
	ok(c.analytics and c.ad_storage and not c.ad_user_data and not c.ad_personalization, "GDPR purpose 1 only")
	c = Analytics.consent_from({"consent": 3, "gdpr": 1, "purposes": "1011001"})
	ok(c.ad_user_data and c.ad_personalization, "GDPR purposes 1,3,4,7 → ads types granted")
	c = Analytics.consent_from({"consent": 3, "gdpr": 1, "purposes": "0111111"})
	ok(not c.analytics and not c.ad_storage, "GDPR without purpose 1 → storage denied")

func _queue_and_switch() -> void:
	var a := Analytics.setup(root, "none")
	a.consent_ready = false
	Analytics.event("run_start", {"map": 0, "diff": 1, "note": "x".repeat(150), "flag": true})
	ok(a.recent.is_empty() and a.queue.size() == 1, "events wait for consent")
	a.apply_consent({"consent": 1})
	ok(a.queue.is_empty() and a.recent.size() == 1, "queued event sent after consent")
	var p: Dictionary = a.recent[0][1]
	ok(String(p.note).length() == 100 and int(p.flag) == 1, "params cleaned (string ≤100, bool → int)")
	Analytics.event("bad name!", {})
	ok(a.recent.size() == 1, "bad event name dropped")
	Analytics.set_player_enabled(false)
	Analytics.event("level_up", {"level": 2})
	ok(a.recent.size() == 1, "switched off → nothing logged")
	Analytics.set_player_enabled(true)
	Analytics.event("level_up", {"level": 3})
	ok(a.recent.size() == 2, "switched back on")

func _names() -> Array:
	return Analytics.inst.recent.map(func(e): return e[0])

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

# ------------------------------------------------------------------ 广告服务
func _ads_flow() -> void:
	ok(not Ads.available() and not Ads.can_show() and not Ads.show_rewarded("revive", func(_e): pass), "no instance → no ads")
	var ads := Ads.setup(root, "preview")
	ads.preview_auto = true
	ok(Ads.available() and Ads.can_show(), "preview backend available")
	var got := []
	ok(Ads.show_rewarded("reroll", func(e: bool): got.append(e)), "show accepted")
	ok(not Ads.can_show(), "one ad at a time")
	await process_frame
	await process_frame
	ok(got == [true], "reward granted (%s)" % [got])
	ok(_names().has("ad_show") and _names().has("ad_reward"), "ad_show / ad_reward logged")
	ads.preview_result = false
	var n_reward := _names().count("ad_reward")
	Ads.show_rewarded("reroll", func(e: bool): got.append(e))
	await process_frame
	await process_frame
	ok(got == [true, false] and _names().count("ad_reward") == n_reward, "closed early → no reward")
	ads.preview_result = true
	Ads.offered("revive")
	ok(_names().back() == "ad_offer", "ad_offer logged")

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
		# 结算页:雾晶 ×2(活够久才有雾晶)
		s.time = 300.0
		s.finish()
		hud.sync(0.016)
		ok(hud.modal_kind == "result" and fm.recorded == 1, "result page")
		var crystals := int(hud.res_cache.crystals)
		if crystals > 0:
			bs = _buttons(hud.modal)
			ok(bs.size() == 3, "result: replay + ×2 + menu (%d)" % bs.size())
			bs[0].pressed.emit()
			await process_frame
			await process_frame
			ok(fm.added == crystals and hud.crystals_doubled, "crystals doubled once (%d/%d)" % [fm.added, crystals])
			ok(_buttons(hud.modal).size() == 2, "×2 button gone after use")
		ok(fm.recorded == 1, "results recorded once")
		hud.get_parent().get_parent().queue_free()
		fm.queue_free()
		s.dispose()
		await process_frame
	# 没有广告实例:倒下直接结算、结算页只有两个钮
	Ads.inst.queue_free()
	await process_frame
	ok(Ads.inst == null, "ads instance gone")
	var fm2 := FakeMain.new()
	root.add_child(fm2)
	var s2 := _sim({})
	var hud2 := _hud(s2, fm2, Vector2(1280, 720))
	await process_frame
	s2.time = 120.0
	s2._die()
	hud2.sync(0.016)
	ok(hud2.modal_kind == "result" and _buttons(hud2.modal).size() == 2, "no ads → plain result page")
	s2.dispose()

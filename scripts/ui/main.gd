extends Node
## 入口:菜单 ↔ 战斗 ↔ 结算的流程、输入、存档。
## 调试参数(放在 -- 之后):--page=home|maps|talents|armory|ach|battle --map=N --diff=N --seed=N
##   --autoplay --speed=N --nolair --profile=<路径> --fresh --shots=<目录> --shot-at=30,120 --offer-shot --quit
##   --loadout=fireball:12:L,mirror:8(开局直接带技能,见 Sim.debug_loadout)
##   --ads=none|preview(广告后端,默认按平台:安卓真广告、电脑调试版测试广告)
##   --region=gb(电脑预览时假装所在地区,测青少年规则;默认未知)
## 年龄题(主菜单首次出现)决定广告与统计:12 岁及以下/不回答/未答 → 都没有(Eligibility)。
## 广告与统计:Ads / Analytics 各一个实例挂在这里(scripts/services/,文档 docs/ads_analytics.md)。

const STEP := 1.0 / 60.0

var profile: Profile
var menu: Menu
var view: BattleView
var hud: Hud
var sim: Sim
var bot: Bot = null
var acc := 0.0
var speed := 1
var args := {}
var shot_times: Array = []
var shots_taken := 0
var offer_shot_done := false
var recorded := false
var frames := 0
var last_level := 0

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv := a.substr(2).split("=", true, 1)
			args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	profile = Profile.new(args.get("profile", ""))
	if not args.has("fresh"):
		profile.load_file()
	Lang.scan = args.has("i18n-scan")
	Lang.use(args.get("lang", String(profile.data.lang)))
	Analytics.setup(self, "none" if args.has("autoplay") else "")
	Analytics.set_player_enabled(bool(profile.data.stats_on))
	var ads := Ads.setup(self, args.get("ads", "none" if args.has("autoplay") else ""))
	ads.preview_country = String(args.get("region", ""))
	ads.configure(String(profile.data.age))
	speed = maxi(1, int(args.get("speed", "1")))
	if args.has("shots"):
		DirAccess.make_dir_recursive_absolute(args.shots)
	for s in String(args.get("shot-at", "")).split(",", false):
		shot_times.append(float(s))
	var page: String = args.get("page", "home")
	if page == "battle":
		start_battle(int(args.get("map", "0")), int(args.get("diff", "0")))
	else:
		show_menu(page)
		if args.has("shots"):
			await get_tree().create_timer(0.6).timeout
			_shot("page_" + page)
			if args.has("quit"):
				_quit()

func show_menu(page: String) -> void:
	_clear_battle()
	if menu == null:
		menu = Menu.new()
		menu.main = self
		menu.profile = profile
		add_child(menu)
	menu.visible = true
	menu.show_page(page)

func _clear_battle() -> void:
	if view != null:
		view.queue_free()
		view = null
	if hud != null:
		hud.queue_free()
		hud = null
	if sim != null:
		sim.dispose()
	sim = null

func start_battle(map_i: int, diff: int) -> void:
	_clear_battle()
	if menu != null:
		menu.visible = false
		menu._viewed = ""     # 回菜单时再记一次 screen_view
	recorded = false
	offer_shot_done = false
	sim = Sim.new()
	var cfg := profile.run_config(map_i, diff, int(args.get("seed", "0")))
	cfg["view"] = get_viewport().get_visible_rect().size
	cfg["cap"] = 300 if OS.has_feature("mobile") else 400
	if Ads.inst != null and Ads.inst.backend != "none" and Ads.inst.elig != "none" and not args.has("autoplay"):
		cfg["ad_revive"] = Ads.per_run("revive") > 0
		cfg["ad_rerolls"] = Ads.per_run("reroll")
	sim.start(cfg)
	last_level = sim.level
	Analytics.event("screen_view", {"screen_name": "battle", "screen_class": "battle"})
	Analytics.event("level_start", {"level_name": level_name(map_i, diff), "mode": "run"})
	if args.has("loadout"):
		sim.debug_loadout(args.loadout)
	view = BattleView.new()
	view.sim = sim
	view.cam = sim.ppos
	add_child(view)
	hud = Hud.new()
	hud.main = self
	hud.view = view
	hud.sim = sim
	var layer := CanvasLayer.new()
	view.add_child(layer)
	layer.add_child(hud)
	if args.has("autoplay"):
		bot = Bot.new()
		bot.lair_ok = not args.has("nolair")

## 结算入账(只记一次)。
func record_results(res: Dictionary) -> Dictionary:
	if recorded:
		return {"points": 0, "achievements": []}
	recorded = true
	var out := profile.apply_results(res)
	profile.save()
	var reason := "won" if res.won else ("died" if sim != null and sim.state == "lost" else "quit")
	Analytics.event("level_end", {"level_name": level_name(int(res.map), int(res.diff)), "success": "1" if res.won else "0", "result": reason,
		"seconds": int(res.time), "level": int(res.level), "kills": int(res.kills), "crystals": int(res.crystals),
		"mode": "endless" if res.endless else "run"})
	if int(res.crystals) > 0:
		Analytics.event("earn_virtual_currency", {"virtual_currency_name": "crystals", "value": int(res.crystals), "source": "run"})
	return out

## 统计里的关卡名(与语言无关):地图 1 起、难度 0 起,如 "M1_D0"。
static func level_name(map_i: int, diff: int) -> String:
	return "M%d_D%d" % [map_i + 1, diff]

## 主菜单年龄题的答案:存本机(不上传),广告与统计按它重新判定。
func set_age(band: String) -> void:
	profile.data.age = band
	profile.save()
	if Ads.inst != null:
		Ads.inst.configure(band)

## 结算页看广告翻倍:再入账一份本局雾晶。
func add_crystals(n: int) -> void:
	profile.add_crystals(n)
	profile.save()
	Analytics.event("earn_virtual_currency", {"virtual_currency_name": "crystals", "value": n, "source": "ad_double"})

func _process(delta: float) -> void:
	if sim == null:
		return
	sim.view = get_viewport().get_visible_rect().size
	if not hud.paused:
		_input_move()
		acc += minf(delta, 0.1) * speed
		while acc >= STEP:
			acc -= STEP
			if bot != null:
				bot.drive(sim)
				if sim.state == "won":
					sim.finish() if args.has("quit") else sim.continue_endless()
			sim.step(STEP)
			frames += 1
			if sim.state != "play":
				acc = 0.0
				break
	if sim.level != last_level:
		last_level = sim.level
		Analytics.event("level_up", {"level": sim.level, "character": "mage"})
	hud.sync(delta)
	_debug_shots()

func _input_move() -> void:
	if bot != null:
		return
	var v := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT): v.x -= 1
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT): v.x += 1
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP): v.y -= 1
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN): v.y += 1
	if hud.joy_on:
		v = hud.joy_vec
	sim.move_dir = v.limit_length(1.0)

func _unhandled_input(ev: InputEvent) -> void:
	if sim == null:
		return
	if ev is InputEventKey and ev.pressed and not ev.echo:
		match ev.physical_keycode:
			KEY_SPACE:
				sim.want_dash = true
			KEY_ESCAPE:
				if sim.state == "play":
					if hud.paused:
						hud.resume()
					else:
						hud.show_pause()
			KEY_R:
				if sim.state == "choose":
					hud.do_reroll()
			KEY_X:
				if sim.state == "choose" and sim.banishes > 0 and sim.offer_kind == "level":
					hud.banish_mode = not hud.banish_mode
					hud.show_offer()
			KEY_1, KEY_2, KEY_3, KEY_4, KEY_5:
				if sim.state == "choose":
					hud.pick(ev.physical_keycode - KEY_1)
	elif ev is InputEventScreenTouch:
		var p := hud.to_ui(ev.position)
		if ev.pressed:
			if p.distance_to(hud.dash_center()) < hud.dash_radius():
				sim.want_dash = true
			elif hud.tap_stats(p):
				pass
			elif hud.pause_rect().has_point(p) and sim.state == "play":
				hud.show_pause()
			elif p.x < hud.size.x * 0.6 and hud.joy_id < 0 and sim.state == "play" and not hud.paused:
				hud.joy_id = ev.index
				hud.joy_on = true
				# 摇杆圈不压技能栏/装备栏:贴底按下时圆心抬到栏上方
				var jr := hud.joy_radius()
				hud.joy_origin = Vector2(maxf(p.x, jr + 10.0), minf(p.y, hud.bars_top() - jr - 6.0))
				hud.joy_vec = Vector2.ZERO
		elif ev.index == hud.joy_id:
			hud.joy_id = -1
			hud.joy_on = false
			hud.joy_vec = Vector2.ZERO
	elif ev is InputEventScreenDrag and ev.index == hud.joy_id:
		hud.joy_vec = ((hud.to_ui(ev.position) - hud.joy_origin) / hud.joy_radius()).limit_length(1.0)

# ------------------------------------------------------------------ 调试截图
func _debug_shots() -> void:
	if not args.has("shots"):
		return
	while shots_taken < shot_times.size() and sim.time >= shot_times[shots_taken]:
		_shot("battle_%03d" % int(shot_times[shots_taken]))
		shots_taken += 1
	if args.has("offer-shot") and sim.state == "choose" and not offer_shot_done and sim.level >= 3:
		offer_shot_done = true
		_shot("offer_lv%d" % sim.level)
	if args.has("quit") and (sim.state == "lost" or sim.state == "done") and frames > 0:
		frames = -1
		await get_tree().create_timer(0.5).timeout
		_shot("result")
		_quit()
	if args.has("quit") and shots_taken >= shot_times.size() and not shot_times.is_empty() and frames > 0 and not args.has("offer-shot"):
		frames = -1
		_quit()

## 退出前断开 Sim 的内部引用,否则退出时报对象泄漏。
func _quit() -> void:
	if sim != null:
		sim.dispose()
	get_tree().quit()

func _shot(tag: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("%s/%s.png" % [args.shots, tag])

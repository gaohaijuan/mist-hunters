class_name Menu
extends Control
## 外围页面:主菜单、选图与难度、天赋、装备、成就、设置(玩法文档 §13.10)。
## 正式美术:按批准效果图 U6–U10 的坐标摆在画布上(UIArt),横屏画布 1920×1080 整体缩放;
## 竖屏主菜单用 1080×1920 画布,其余竖屏页面是 1080 宽、可上下滚动的长画布。

## 版本号只在 project.godot 的 config/version 里改(工作室基线 20)。
static func version_text() -> String:
	return "v" + String(ProjectSettings.get_setting("application/config/version", "0"))
const LAND := Vector2(1920, 1080)
const ACH_TABS := {
	"all": [],
	"journey": ["first_win", "hero_1", "hero_2", "hero_3", "hero_4", "hero_5", "endless_25", "endless_30", "endless_40"],
	"combat": ["kills_1000", "lairs_20", "levels_200"],
	"collect": ["chests_30", "collector", "lucky"],
}

var main: Node
var profile: Profile
var page := "home"
var _viewed := ""                # 统计:上一次记下的页面(同页重建不重复记)
var _age_open := false           # 年龄题正在显示(安卓返回键 = 暂不回答)
var _app_ready_sent := false
var port := false
var stage: Control                 # 画布:页面元素都按效果图坐标加在它下面
var sel_map := -1
var sel_diff := -1
var sel_talent := ""
var sel_tree := "fire"             # 竖屏天赋页一次显示一系
var sel_item := -1                 # 装备页选中的存档装备序号
var ach_tab := "all"

func _ready() -> void:
	# 父节点不是 Control,锚点不生效:跟随视口大小;转屏时按新方向重排
	_fit()
	get_viewport().size_changed.connect(func():
		_fit()
		if visible:
			show_page(page))

func _fit() -> void:
	position = Vector2.ZERO
	scale = Vector2.ONE
	size = get_viewport_rect().size

static func R(x: float, y: float, w: float, h: float) -> Rect2:
	return Rect2(x, y, w, h)

func show_page(p: String) -> void:
	if _viewed == "" and not _app_ready_sent:
		_app_ready_sent = true
		Analytics.event("app_ready", {"seconds": int(Time.get_ticks_msec() / 1000)})
	if p != _viewed:
		_viewed = p
		Analytics.event("screen_view", {"screen_name": p, "screen_class": "menu"})
	page = p
	for c in get_children():
		c.queue_free()
	port = size.y > size.x
	var bg := TextureRect.new()
	bg.texture = UIArt.tex(("bg/bg_menu_port.png" if port else "bg/bg_menu_land.png") if p == "home" else ("bg/bg_pages_port.png" if port else "bg/bg_pages.png"))
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.size = size
	add_child(bg)
	stage = Control.new()
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := 0.0
	match p:
		"home": h = _home()
		"maps": h = _maps()
		"talents": h = _talents()
		"armory": h = _armory()
		"ach": h = _ach()
		"settings": h = _home()
	_mount(h)
	if p == "settings":
		_settings()
	if p == "home" and _needs_age():
		_age_question()

# ------------------------------------------------------------------ 年龄题(工作室规则:中性、只存本机)
## 工作室基线 26:只在能出广告的版本里、第一次可能出广告之前问一次 —— 打完第一局回到主菜单时
## (老存档进主菜单同理);第一局本身没有广告。不在点广告按钮那一刻问,以免诱导选大。
func _needs_age() -> bool:
	if String(profile.data.age) != "":
		return false
	return Ads.inst != null and Ads.inst.backend != "none" and int(profile.data.stats.runs) >= 1

## 五个同样的按钮按年龄顺序排、"暂不回答"在最后,不预选、不说回答会改变什么;只能用回答关掉,
## 安卓返回键算"暂不回答"。答案交给 main.set_age(广告与统计据此判定)。
func _age_question() -> void:
	_age_open = true
	get_tree().quit_on_go_back = false
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.size = size
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	var bh := 960.0
	var box := Control.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.size = Vector2(760, bh)
	var k := minf(size.x / 900.0, size.y / (bh + 80.0))
	box.scale = Vector2(k, k)
	box.position = (size - box.size * k) / 2.0
	add_child(box)
	UIArt.art(box, "menu/detail_panel.png", R(0, 0, 760, bh))
	UIArt.art(box, "menu/name_plate.png", R(150, 40, 460, 100))
	UIArt.text(box, Lang.t("选择年龄段"), R(200, 58, 360, 60), 44, UIArt.GOLD)
	UIArt.text(box, Lang.t("为了给你合适的游戏体验,请选择你的年龄段。只保存在本机,不会上传。"), R(70, 160, 620, 150), 30, UIArt.TEXT, HORIZONTAL_ALIGNMENT_CENTER, true)
	var y := 330.0
	for choice in [["12 岁及以下", "under_13"], ["13–15 岁", "13_15"], ["16–17 岁", "16_17"], ["18 岁及以上", "18_plus"], ["暂不回答", "unknown"]]:
		var b := UIArt.button(box, "menu/diff_btn_green.png", R(150, y, 460, 100), Lang.t(choice[0]), R(185, y + 20, 390, 56), _answer_age.bind(choice[1]), 34)
		b[0].name = "Age_" + choice[1]
		y += 116.0

func _answer_age(band: String) -> void:
	if not _age_open:
		return
	_age_open = false
	# 不能立刻恢复:返回键通知之后引擎才读 quit_on_go_back,立刻恢复会直接退出游戏(糖果屋红米 40 版教训)
	get_tree().set_deferred("quit_on_go_back", true)
	main.set_age(band)
	show_page(page)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and _age_open:
		_answer_age("unknown")

## 把画布放进屏幕。横屏和竖屏主菜单整体等比放进屏幕居中;其它竖屏页按宽度放大,超高就上下滚动。
func _mount(h: float) -> void:
	var cw := 1080.0 if port else LAND.x
	var ch := h if port else LAND.y
	stage.size = Vector2(cw, ch)
	var k := minf(size.x / cw, size.y / ch)
	if port and page != "home" and page != "settings":
		k = size.x / cw
	stage.scale = Vector2(k, k)
	if ch * k <= size.y + 1.0:
		stage.position = (size - stage.size * k) / 2.0
		add_child(stage)
		return
	var sc := ScrollContainer.new()
	sc.size = size
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(sc)
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(size.x, ch * k)
	holder.mouse_filter = Control.MOUSE_FILTER_PASS
	sc.add_child(holder)
	holder.add_child(stage)

# ------------------------------------------------------------------ 公共小件
## 返回按钮在每一页都固定在左上角同一处;货币框在右上角,和它同高同宽、左右对称。
func _top_left() -> Rect2:
	return R(24, 14, 264, 88)

func _top_right() -> Rect2:
	return R((1080.0 if port else LAND.x) - 24 - 264, 14, 264, 88)

## 胶囊框 + 左边的图标 + 右边剩余空间里居中的文字(返回按钮与货币框共用)。
func _pill(r: Rect2, icon: String, label: String, fs: int) -> Array:
	var pad := r.size.y * 0.22
	var s := r.size.y * 0.74
	var nodes: Array = [UIArt.art(stage, "menu/currency_pill.png", r)]
	nodes.append(UIArt.art(stage, icon, Rect2(r.position + Vector2(pad, (r.size.y - s) / 2.0), Vector2(s, s))))
	var x0 := pad + s
	nodes.append(UIArt.text(stage, label, Rect2(r.position + Vector2(x0, r.size.y * 0.16), Vector2(r.size.x - x0 - pad, r.size.y * 0.68)), fs))
	return nodes

func _back(to := "home") -> void:
	var r := _top_left()
	UIArt.hit(stage, r, func(): show_page(to), _pill(r, "menu/ico_back.png", Lang.t("返回"), 38))

func _currency() -> void:
	_pill(_top_right(), "menu/ico_crystal.png", str(int(profile.data.crystals)), 38)

## 小片区域的纵向滚动:返回放内容的节点,内容按 (0,0) 起的局部坐标摆,高度 h。
func _scroll(r: Rect2, h: float) -> Control:
	var sc := ScrollContainer.new()
	sc.position = r.position
	sc.size = r.size
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	stage.add_child(sc)
	var c := Control.new()
	c.custom_minimum_size = Vector2(r.size.x, h)
	c.mouse_filter = Control.MOUSE_FILTER_PASS
	sc.add_child(c)
	return c

func _stars(parent: Control, n: int, right_x: float, y: float, s: float) -> void:
	for i in n:
		UIArt.art(parent, "menu/ico_star.png", R(right_x - s * (i + 1), y, s, s * 1.05))

# ------------------------------------------------------------------ 主菜单(U6)
func _home() -> float:
	var buttons := [[Lang.t("开始战斗"), "menu/ico_play.png", "maps"], [Lang.t("天赋"), "menu/ico_talent.png", "talents"],
		[Lang.t("装备"), "menu/ico_armory.png", "armory"], [Lang.t("成就"), "menu/ico_achieve.png", "ach"],
		[Lang.t("设置"), "menu/ico_settings.png", "settings"]]
	var p := profile.talent_progress()
	var sub := Lang.t("天赋 %d/%d") % [int(profile.data.talent_points), MetaData.TALENT_MAX_POINTS]
	if profile.points_free() > 0:
		sub += Lang.t(" · 未用 %d") % profile.points_free()
	if not port:
		UIArt.art(stage, "bg/magic_circle.png", R(552, 710, 620, 137))
		UIArt.art(stage, "bg/mage_idle.png", R(593, 0, 619, 811))
		UIArt.art(stage, "logo/logo_en.png", R(30, 18, 520, 190))
		_currency()
		for i in buttons.size():
			var y := 234.0 + 139.0 * i
			_menu_btn(buttons[i], R(46, y, 462, 126), R(94, y + 20, 109, 100), R(218, y + 32, 250, 60), 44)
		UIArt.art(stage, "menu/name_plate.png", R(630, 803, 467, 117))
		UIArt.text(stage, Lang.t("烬语法师"), R(722, 847, 299, 55), 44, UIArt.GOLD)
		UIArt.art(stage, "menu/sub_plate.png", R(653, 922, 427, 75))
		UIArt.text(stage, sub, R(700, 939, 333, 41), 30)
		for i in 3:
			_home_card(i, Vector2(0, 247.0 * i), false)
		UIArt.text(stage, version_text(), R(25, 1003, 126, 47), 28, UIArt.DIM, HORIZONTAL_ALIGNMENT_LEFT)
		_progress_hint(p, R(1221, 930, 673, 50))
		return LAND.y
	UIArt.art(stage, "bg/magic_circle.png", R(263, 609, 531, 162))
	UIArt.art(stage, "bg/mage_idle.png", R(301, 173, 401, 553))
	UIArt.art(stage, "logo/logo_en.png", R(150, 18, 600, 200))
	_currency()
	UIArt.art(stage, "menu/name_plate.png", R(316, 779, 450, 92))
	UIArt.text(stage, Lang.t("烬语法师"), R(388, 798, 310, 54), 44, UIArt.GOLD)
	UIArt.art(stage, "menu/sub_plate.png", R(367, 867, 354, 57))
	UIArt.text(stage, sub, R(400, 878, 288, 36), 28)
	for i in buttons.size():
		var y := 963.0 + 162.0 * i
		_menu_btn(buttons[i], R(21, y, 477, 148), R(65, y + 28, 99, 100), R(181, y + 37, 290, 72), 46)
	for i in 3:
		_home_card(i, Vector2(0, 264.0 * i), true)
	UIArt.text(stage, version_text(), R(18, 1851, 117, 42), 28, UIArt.DIM, HORIZONTAL_ALIGNMENT_LEFT)
	_progress_hint(p, R(519, 1760, 543, 50))
	return 1920.0

func _menu_btn(b: Array, r: Rect2, ir: Rect2, tr: Rect2, fs: int) -> void:
	var nodes := UIArt.button(stage, "menu/menu_btn.png", r, b[0], tr, func(): show_page(b[2]), fs)
	nodes.append(UIArt.art(stage, b[1], ir))

func _progress_hint(p: Vector2i, r: Rect2) -> void:
	if p.y > 0:
		UIArt.text(stage, Lang.t("下一天赋点 %d/%d") % [p.x, p.y], r, 28, UIArt.DIM)

## 主菜单右侧地图卡:点开进选图页并选中这张图。
func _home_card(i: int, d: Vector2, vertical: bool) -> void:
	var ids := ["map_mistwood", "map_emberrift", "map_frostbone"]
	var unlocked := profile.map_unlocked(i)
	var cleared := profile.map_cleared(i)
	var img: Rect2
	var frame: Rect2
	var title: Rect2
	var plate: Rect2
	var plate_t: Rect2
	var check: Rect2
	var lock: Rect2
	if not vertical:
		img = R(1234, 180, 366, 218)
		frame = R(1221, 166, 673, 247)
		title = R(1602, 207, 270, 62)
		plate = R(1579, 290, 292, 75)
		plate_t = R(1612, 303, 190, 42)
		check = R(1804, 293, 68, 68)
		lock = R(1571, 291, 46, 55)
	else:
		img = R(531, 973, 519, 227)
		frame = R(519, 961, 543, 257)
		title = R(559, 997, 460, 68)
		plate = R(606, 1130, 424, 68)
		plate_t = R(643, 1143, 280, 42)
		check = R(904, 1120, 79, 82)
		lock = R(574, 1129, 61, 79)
	var nodes: Array = []
	nodes.append(UIArt.art(stage, "bg/%s.png" % ids[i], Rect2(img.position + d, img.size), true))
	nodes.append(UIArt.art(stage, "menu/map_card_frame_selected.png" if i == _default_map() else "menu/map_card_frame.png", Rect2(frame.position + d, frame.size)))
	nodes.append(UIArt.text(stage, WorldData.MAPS[i].name, Rect2(title.position + d, title.size), 40, UIArt.TEXT, HORIZONTAL_ALIGNMENT_CENTER if not vertical else HORIZONTAL_ALIGNMENT_LEFT))
	nodes.append(UIArt.art(stage, "menu/map_title_plate.png", Rect2(plate.position + d, plate.size)))
	var st: String
	if not unlocked:
		st = Lang.t("未解锁")
		nodes.append(UIArt.art(stage, "menu/ico_lock.png", Rect2(lock.position + d, lock.size)))
	elif cleared >= 0:
		st = WorldData.DIFFICULTY[cleared].name + Lang.t(" · 已通关")
		nodes.append(UIArt.art(stage, "menu/ico_check.png", Rect2(check.position + d, check.size)))
	else:
		st = Lang.t("未通关")
	var pt := Rect2(plate_t.position + d, plate_t.size)
	if not unlocked:
		pt = Rect2(pt.position + Vector2(28, 0), pt.size)
	nodes.append(UIArt.text(stage, st, pt, 26))
	if unlocked:
		UIArt.hit(stage, Rect2(frame.position + d, frame.size), func():
			sel_map = i
			sel_diff = -1
			show_page("maps"), nodes)

func _default_map() -> int:
	var m := 0
	for i in WorldData.MAPS.size():
		if profile.map_unlocked(i):
			m = i
	return m

# ------------------------------------------------------------------ 设置(盖在主菜单上)
func _settings() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.size = size
	add_child(dim)
	# 一列:语言、数据统计(可随时撤回)、隐私选项(只在 UMP 要求时)、隐私政策/用户协议/联系我们(工作室基线 25);下面操作说明与关闭
	var privacy := Ads.privacy_options_required()
	var y := 170.0
	var rows := 4 if privacy else 3
	var bh := 820.0 + 125.0 * (rows - 1)
	var box := Control.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.size = Vector2(760, bh)
	var k := minf(size.x / 900.0, size.y / (bh + 80.0))
	box.scale = Vector2(k, k)
	box.position = (size - box.size * k) / 2.0
	add_child(box)
	var s := stage
	stage = box
	UIArt.art(box, "menu/detail_panel.png", R(0, 0, 760, bh))
	UIArt.art(box, "menu/name_plate.png", R(150, 40, 460, 100))
	UIArt.text(box, Lang.t("设置"), R(230, 58, 300, 60), 46, UIArt.GOLD)
	UIArt.button(box, "menu/diff_btn_green.png", R(150, y, 460, 110), Lang.t("语言") + ": " + Lang.name_of(Lang.code), R(185, y + 22, 390, 60), func():
		profile.data.lang = Lang.next_of(Lang.code)
		profile.save()
		Lang.use(profile.data.lang)
		show_page("settings"), 36)
	y += 125.0
	var on := bool(profile.data.stats_on)
	UIArt.button(box, "menu/diff_btn_green.png", R(150, y, 460, 110), Lang.t("数据统计: 开") if on else Lang.t("数据统计: 关"), R(185, y + 22, 390, 60), _toggle_stats, 36)
	y += 125.0
	if privacy:
		UIArt.button(box, "menu/diff_btn_green.png", R(150, y, 460, 110), Lang.t("隐私选项"), R(185, y + 22, 390, 60), func(): Ads.show_privacy_options(), 36)
		y += 125.0
	var links := [[Lang.t("隐私政策"), "privacy"], [Lang.t("用户协议"), "terms"], [Lang.t("联系我们"), "contact"]]
	for i in links.size():
		var r := R(40 + 232 * i, y, 216, 100)
		UIArt.button(box, "menu/diff_btn_green.png", r, links[i][0], r.grow_individual(-20, -22, -20, -26), _open_link.bind(links[i][1]), 28)
	y += 125.0
	UIArt.art(box, "menu/bag_panel_body.png", R(50, y + 25, 660, 300))
	UIArt.text(box, Lang.t("电脑:WASD 移动 · 空格闪现 · 1~5 选卡 · R 重掷 · X 放逐 · Esc 暂停\n手机:左半屏拖动摇杆 · 右下闪现"), R(80, y + 40, 600, 270), 30, UIArt.TEXT, HORIZONTAL_ALIGNMENT_CENTER, true)
	UIArt.button(box, "menu/btn_go.png", R(170, y + 365, 420, 120), Lang.t("关闭"), R(240, y + 393, 280, 64), func(): show_page("home"), 44)
	stage = s

## 数据统计开关:不弹窗,点一下就切换;关掉立即停止收集(撤回)。
func _toggle_stats() -> void:
	profile.data.stats_on = not bool(profile.data.stats_on)
	profile.save()
	Analytics.set_player_enabled(bool(profile.data.stats_on))
	show_page("settings")

## 隐私政策 / 用户协议(法律页面站,按语言)/ 联系邮箱;网址在 data/game.json。
func _open_link(kind: String) -> void:
	var g = JSON.parse_string(FileAccess.get_file_as_string("res://data/game.json"))
	if not g is Dictionary:
		return
	var url := ""
	match kind:
		"privacy":
			url = String(g.privacy_url) % ("zh" if Lang.is_zh() else "en")
		"terms":
			url = String(g.terms_url) % ("zh" if Lang.is_zh() else "en")
		"contact":
			url = "mailto:" + String(g.contact_email)
	if DisplayServer.get_name() == "headless":
		print("OPEN_URL ", url)      # 无头测试不开浏览器
		return
	OS.shell_open(url)

# ------------------------------------------------------------------ 选图与难度(U7)
func _maps() -> float:
	if sel_map < 0 or not profile.map_unlocked(sel_map):
		sel_map = _default_map()
	if sel_diff < 0 or not profile.diff_unlocked(sel_map, sel_diff):
		sel_diff = clampi(profile.map_cleared(sel_map) + 1, 0, WorldData.DIFFICULTY.size() - 1)
		while sel_diff > 0 and not profile.diff_unlocked(sel_map, sel_diff):
			sel_diff -= 1
	var y := 0.0
	if not port:
		_back()
		_currency()
		for i in 3:
			_map_card(i, Vector2([65, 661, 1263][i], 133), 1.0)
		for d in WorldData.DIFFICULTY.size():
			_diff_btn(d, R([122, 412, 689, 966, 1245, 1522][d], 617, 281, 115))
		_map_info(R(108, 782, 1191, 235))
		UIArt.button(stage, "menu/btn_go.png", R(1337, 807, 521, 165), Lang.t("出发"), R(1440, 846, 316, 85), _go, 60)
		return LAND.y
	_back()
	_currency()
	y = 130.0
	for i in 3:
		_map_card(i, Vector2(160, y), 760.0 / 587.0)
		y += 442.0 * 760.0 / 587.0 + 20.0
	for d in WorldData.DIFFICULTY.size():
		_diff_btn(d, R(40 + 340 * (d % 3), y + 130 * (d / 3), 320, 115))
	y += 270.0
	_map_info(R(40, y, 1000, 300))
	y += 320.0
	UIArt.button(stage, "menu/btn_go.png", R(260, y, 560, 170), Lang.t("出发"), R(380, y + 40, 320, 90), _go, 64)
	return y + 220.0

func _go() -> void:
	main.start_battle(sel_map, sel_diff)

## 一张地图卡(U7):o 是框的左上角,f 是相对效果图的放大倍数。
func _map_card(i: int, o: Vector2, f: float) -> void:
	var ids := ["map_mistwood", "map_emberrift", "map_frostbone"]
	var m: Dictionary = WorldData.MAPS[i]
	var unlocked := profile.map_unlocked(i)
	var L := func(x: float, yy: float, w: float, h: float) -> Rect2: return Rect2(o + Vector2(x, yy) * f, Vector2(w, h) * f)
	var nodes: Array = []
	nodes.append(UIArt.art(stage, "bg/%s.png" % ids[i], L.call(14, 16, 559, 336), true))
	if not unlocked:
		nodes.append(UIArt.art(stage, "menu/lock_overlay.png", L.call(12, 16, 566, 335), true))
	nodes.append(UIArt.art(stage, "menu/map_card_frame_selected.png" if i == sel_map else "menu/map_card_frame.png", L.call(0, 0, 587, 442)))
	nodes.append(UIArt.art(stage, "menu/map_title_plate.png", L.call(99, 287, 402, 81)))
	nodes.append(UIArt.text(stage, m.name, L.call(150, 302, 300, 49), int(40 * f)))
	nodes.append(UIArt.art(stage, "menu/sub_plate.png", L.call(18, 352, 551, 75)))
	var cleared := profile.map_cleared(i)
	var st: String
	if not unlocked:
		st = Lang.t("击败%s解锁") % WorldData.MAPS[i - 1].timed[3]
	elif cleared >= 0:
		st = Lang.t("已通关到 ") + WorldData.DIFFICULTY[cleared].name
	else:
		st = Lang.t("首领 2:00 / 4:00 / 6:00 / 8:00")
	nodes.append(UIArt.text(stage, st, L.call(55, 371, 477, 39), int(28 * f), UIArt.TEXT, HORIZONTAL_ALIGNMENT_CENTER, false, 16))
	if unlocked:
		UIArt.hit(stage, L.call(0, 0, 587, 442), func():
			sel_map = i
			sel_diff = -1
			show_page("maps"), nodes)

func _diff_btn(d: int, r: Rect2) -> void:
	var ok := profile.diff_unlocked(sel_map, d)
	var name: String = WorldData.DIFFICULTY[d].name
	var tr := Rect2(r.position + Vector2(r.size.x * 0.17, r.size.y * 0.26), Vector2(r.size.x * 0.66, r.size.y * 0.44))
	if not ok:
		# 未解锁:和已解锁同一张按钮压暗,文字前一把小锁
		UIArt.art(stage, "menu/diff_btn_green.png", r).modulate = Color(0.36, 0.4, 0.45)
		var ls := r.size.y * 0.4
		var tw := UIArt.text_width(name, 36)
		var x := r.position.x + (r.size.x - ls - 8.0 - tw) / 2.0
		UIArt.art(stage, "menu/ico_lock.png", Rect2(x, r.position.y + (r.size.y - ls) / 2.0, ls, ls))
		UIArt.text(stage, name, Rect2(x + ls + 8.0, tr.position.y, tw + 4.0, tr.size.y), 36, UIArt.DIM, HORIZONTAL_ALIGNMENT_LEFT)
		return
	var art := "menu/diff_btn_blue_selected.png" if d == sel_diff else "menu/diff_btn_green.png"
	UIArt.button(stage, art, r, name, tr, func():
		sel_diff = d
		show_page("maps"), 38)

## 下方说明框:难度倍率 + 今日词缀(英雄 III~IV 一个、英雄 V 两个)。
func _map_info(r: Rect2) -> void:
	UIArt.art(stage, "menu/info_panel.png", r)
	var dd: Dictionary = WorldData.DIFFICULTY[sel_diff]
	var line := "%s: " % dd.name
	if sel_diff == 0:
		line += Lang.t("标准难度")
	else:
		line += Lang.t("敌人生命 +%d%% · 伤害 +%d%% · 奖励 ×%.1f") % [roundi((float(dd.hp) - 1.0) * 100.0), roundi((float(dd.dmg) - 1.0) * 100.0), float(dd.reward)]
	var x0 := r.position.x
	var y0 := r.position.y
	var w := r.size.x
	UIArt.text(stage, line, R(x0 + 60, y0 + 30, w - 120, 56), 38, UIArt.GOLD, HORIZONTAL_ALIGNMENT_LEFT)
	var n := 0 if sel_diff < 3 else (1 if sel_diff < 5 else 2)
	var day := int(Time.get_unix_time_from_system() / 86400.0)
	var aff := WorldData.affixes_for(day, n)
	if aff.is_empty():
		UIArt.text(stage, Lang.t("巢穴:") + " / ".join(WorldData.MAPS[sel_map].lairs), R(x0 + 60, y0 + 110, w - 120, r.size.y - 140), 30, UIArt.DIM, HORIZONTAL_ALIGNMENT_LEFT, true)
		return
	var step := (w - 100) / 2.0
	for j in aff.size():
		var a: String = aff[j]
		var ax := x0 + 48 + step * j
		UIArt.art(stage, "menu/affix_frame.png", R(ax, y0 + 117, 100, 96))
		UIArt.art(stage, "menu/affix_%s.png" % a, R(ax + 13, y0 + 131, 74, 68))
		UIArt.text(stage, WorldData.AFFIXES[a].name, R(ax + 120, y0 + 112, step - 140, 46), 34, UIArt.TEXT, HORIZONTAL_ALIGNMENT_LEFT)
		UIArt.text(stage, WorldData.AFFIXES[a].desc, R(ax + 120, y0 + 156, step - 140, r.size.y - 170), 22, UIArt.DIM, HORIZONTAL_ALIGNMENT_LEFT, true, 16)

# ------------------------------------------------------------------ 天赋(U8)
func _talents() -> float:
	if sel_talent == "":
		sel_talent = MetaData.TALENTS[0].id
	var p := profile.talent_progress()
	var info := Lang.t("天赋点 %d / %d · 未用 %d") % [int(profile.data.talent_points), MetaData.TALENT_MAX_POINTS, profile.points_free()]
	if p.y > 0:
		info += Lang.t(" · 下一点 %d/%d") % [p.x, p.y]
	if not port:
		_back()
		UIArt.art(stage, "menu/currency_pill.png", R(400, 16, 1060, 96))
		UIArt.art(stage, "menu/ico_talent.png", R(440, 22, 84, 84))
		UIArt.text(stage, info, R(540, 32, 880, 59), 40)
		_reset_btn(R(1528, 8, 374, 103))
		var trees: Array = MetaData.TALENT_TREES
		for t in trees.size():
			var x := 82.0 + 433.0 * t
			UIArt.art(stage, "menu/tree_column_%s.png" % trees[t], R(x, 150, 435, 885))
		var h := _talent_list_height()
		var sc := _scroll(R(82, 262, 1303, 760), h)
		for t in trees.size():
			_talent_list(sc, trees[t], 433.0 * t, 1.0)
		for t in trees.size():
			_tree_header(trees[t], R(82.0 + 433.0 * t, 125, 435, 134), false)
		_tooltip(R(1408, 182, 495, 822), false)
		return LAND.y
	_back()
	_reset_btn(R(690, 12, 360, 100))
	UIArt.art(stage, "menu/currency_pill.png", R(20, 130, 1040, 96))
	UIArt.art(stage, "menu/ico_talent.png", R(50, 136, 84, 84))
	UIArt.text(stage, info, R(140, 146, 890, 59), 36)
	var trees2: Array = MetaData.TALENT_TREES
	for t in trees2.size():
		_tree_header(trees2[t], R(20 + 350 * t, 250, 340, 110), true)
	_tooltip(R(40, 380, 1000, 560), true)
	var f := 1.45
	var h2 := _talent_list_height() * f
	UIArt.art(stage, "menu/tree_column_%s.png" % sel_tree, R(70, 960, 940, h2 + 80))
	var holder := Control.new()
	holder.position = Vector2(225, 1000)
	holder.scale = Vector2(f, f)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(holder)
	_talent_list(holder, sel_tree, 0.0, 1.0)
	return 1000.0 + h2 + 80.0

func _reset_btn(r: Rect2) -> void:
	UIArt.button(stage, "menu/diff_btn_green.png", r, Lang.t("洗点"), Rect2(r.position + Vector2(r.size.x * 0.2, r.size.y * 0.13), Vector2(r.size.x * 0.6, r.size.y * 0.5)), func():
		profile.reset_talents()
		profile.save()
		show_page("talents"), 40, profile.points_spent() == 0)
	UIArt.art(stage, "menu/sub_plate.png", Rect2(r.position + Vector2(r.size.x * 0.25, r.size.y * 0.66), Vector2(r.size.x * 0.5, r.size.y * 0.48)))
	UIArt.text(stage, Lang.t("免费"), Rect2(r.position + Vector2(r.size.x * 0.3, r.size.y * 0.74), Vector2(r.size.x * 0.4, r.size.y * 0.32)), 26)

func _tree_header(tree: String, r: Rect2, tab: bool) -> void:
	var nodes: Array = [UIArt.art(stage, "menu/tree_header_%s.png" % tree, r)]
	var tr := Rect2(r.position + Vector2(r.size.x * 0.2, r.size.y * 0.52), Vector2(r.size.x * 0.6, r.size.y * 0.36))
	if tab:
		tr = Rect2(r.position + Vector2(r.size.x * 0.12, r.size.y * 0.45), Vector2(r.size.x * 0.76, r.size.y * 0.42))
	nodes.append(UIArt.text(stage, "%s · %d" % [MetaData.TALENT_TREE_NAMES[tree], profile.tree_points(tree)], tr, 36, SkillData.SCHOOLS[tree].color.lightened(0.45)))
	if tab:
		if tree != sel_tree:
			for n in nodes:
				n.modulate = Color(0.6, 0.6, 0.65)
		UIArt.hit(stage, r, func():
			sel_tree = tree
			show_page("talents"), nodes)

## 一系天赋竖排:节点 + 名字条,行门槛变化处加“需 N 点”分隔。返回总高度。
const T_STEP := 108.0
const T_GATE := 44.0

func _talent_list_height() -> float:
	var h := 20.0
	var row := 0
	for t in MetaData.TALENTS:
		if t.tree != "fire":
			continue
		if int(t.row) != row:
			row = int(t.row)
			h += T_GATE
		h += T_STEP
	return h + 20.0

func _talent_list(parent: Control, tree: String, x0: float, _f: float) -> void:
	var y := 20.0
	var row := 0
	var first := true
	for t in MetaData.TALENTS:
		if t.tree != tree:
			continue
		if int(t.row) != row:
			row = int(t.row)
			UIArt.art(parent, "menu/gate_divider.png", R(x0 + 110, y + 6, 230, 34))
			UIArt.text(parent, Lang.t("需 %d 点") % MetaData.TALENT_ROWS[row], R(x0 + 150, y + 4, 150, 36), 24, UIArt.DIM)
			y += T_GATE
		elif not first:
			UIArt.art(parent, "menu/talent_link.png", R(x0 + 92, y - 12, 14, 16), true)
		first = false
		var lv := profile.talent_level(t.id)
		var open: bool = profile.tree_points(tree) >= MetaData.TALENT_ROWS[int(t.row)]
		var node := "menu/talent_node_active.png" if lv > 0 else ("menu/talent_node.png" if open else "menu/talent_node_locked.png")
		var nodes: Array = []
		nodes.append(UIArt.art(parent, "icons/talents/%s.png" % t.id, R(x0 + 60, y + 12, 78, 76)))
		nodes.append(UIArt.art(parent, node, R(x0 + 46, y, 106, 100)))
		if t.id == sel_talent:
			nodes.append(UIArt.art(parent, "menu/talent_node_active.png", R(x0 + 40, y - 6, 118, 112)))
		nodes.append(UIArt.art(parent, "menu/talent_label.png", R(x0 + 150, y + 20, 262, 62)))
		var col := UIArt.TEXT if open else UIArt.DIM
		nodes.append(UIArt.text(parent, "%s %d/%d" % [t.name, lv, t.max], R(x0 + 172, y + 29, 226, 44), 30, UIArt.GOLD if lv > 0 else col))
		if not open:
			nodes[0].modulate = Color(0.45, 0.45, 0.5)
		var tid: String = t.id
		UIArt.hit(parent, R(x0 + 40, y, 380, 100), func():
			sel_talent = tid
			show_page("talents"), nodes)
		y += T_STEP

## 右侧(竖屏为上方)说明面板:选中天赋的图标、名字、说明、学习按钮。
func _tooltip(r: Rect2, wide: bool) -> void:
	var t: Dictionary = {}
	for x in MetaData.TALENTS:
		if x.id == sel_talent:
			t = x
	UIArt.art(stage, "menu/tooltip_panel.png", r)
	var lv := profile.talent_level(t.id)
	var open: bool = profile.tree_points(t.tree) >= MetaData.TALENT_ROWS[int(t.row)]
	var o := r.position
	var icon: Rect2
	var title: Rect2
	var desc: Rect2
	var stat: Rect2
	var btn: Rect2
	if not wide:
		icon = R(o.x + 150, o.y + 60, 190, 180)
		title = R(o.x + 29, o.y + 250, 440, 93)
		desc = R(o.x + 50, o.y + 365, 395, 250)
		stat = R(o.x + 50, o.y + 610, 395, 60)
		btn = R(o.x + 45, o.y + 680, 405, 110)
	else:
		icon = R(o.x + 50, o.y + 50, 200, 190)
		title = R(o.x + 270, o.y + 40, 680, 93)
		desc = R(o.x + 290, o.y + 150, 650, 200)
		stat = R(o.x + 50, o.y + 280, 230, 80)
		btn = R(o.x + 290, o.y + 400, 450, 120)
	UIArt.art(stage, "icons/talents/%s.png" % t.id, icon.grow(-icon.size.x * 0.13))
	UIArt.art(stage, "menu/talent_node_active.png" if lv > 0 else "menu/talent_node.png", icon)
	UIArt.art(stage, "menu/name_plate.png", title)
	UIArt.text(stage, "%s %d/%d" % [t.name, lv, t.max], title.grow_individual(-title.size.x * 0.13, -title.size.y * 0.2, -title.size.x * 0.13, -title.size.y * 0.25), 40, UIArt.GOLD)
	UIArt.text(stage, t.desc, desc, 34, UIArt.TEXT, HORIZONTAL_ALIGNMENT_CENTER if not wide else HORIZONTAL_ALIGNMENT_LEFT, true, 18)
	var need := "" if open else Lang.t("需本系 %d 点") % MetaData.TALENT_ROWS[int(t.row)]
	UIArt.text(stage, need, stat, 28, Color("ff9a6a"), HORIZONTAL_ALIGNMENT_CENTER, true)
	var can := profile.can_add_talent(t.id)
	var label := Lang.t("已满") if lv >= int(t.max) else Lang.t("学习")
	var tid: String = t.id
	UIArt.button(stage, "menu/btn_go.png", btn, label, btn.grow_individual(-btn.size.x * 0.2, -btn.size.y * 0.24, -btn.size.x * 0.2, -btn.size.y * 0.3), func():
		if profile.add_talent(tid):
			profile.save()
			show_page("talents"), 46, not can)

# ------------------------------------------------------------------ 装备(U9)
func _armory() -> float:
	var keep: Array = profile.data.keep
	if sel_item >= keep.size() or sel_item < 0:
		sel_item = -1
		for slot in MetaData.KEEP_SLOTS:
			var i := int(profile.data.equipped.get(slot, -1))
			if i >= 0 and sel_item < 0:
				sel_item = i
		if sel_item < 0 and not keep.is_empty():
			sel_item = 0
	if not port:
		_back()
		_currency()
		UIArt.art(stage, "bg/magic_circle.png", R(204, 723, 341, 56))
		UIArt.art(stage, "bg/mage_idle.png", R(193, 60, 455, 709))
		var sx := [57, 557]
		var sy := [216, 422, 629]
		var order := [["weapon", 0, 0], ["chest", 0, 1], ["legs", 0, 2], ["head", 1, 0], ["gloves", 1, 1], ["boots", 1, 2]]
		for o in order:
			_slot(o[0], Vector2(sx[o[1]], sy[o[2]]), 145.0)
		_detail(R(718, 70, 485, 757))
		_bag(R(1214, 121, 704, 689), 5, true)
		_set_bar(R(23, 841, 1876, 209))
		return LAND.y
	_back()
	_currency()
	UIArt.art(stage, "bg/magic_circle.png", R(320, 790, 440, 72))
	UIArt.art(stage, "bg/mage_idle.png", R(330, 160, 420, 660))
	var order2 := [["weapon", 0, 0], ["chest", 0, 1], ["legs", 0, 2], ["head", 1, 0], ["gloves", 1, 1], ["boots", 1, 2]]
	for o in order2:
		_slot(o[0], Vector2([60, 860][o[1]], [210, 430, 650][o[2]]), 160.0)
	_detail(R(40, 900, 1000, 640))
	var rows := maxi(2, int(ceil(keep.size() / 7.0)))
	var bh := 140.0 + rows * 138.0
	_bag(R(20, 1570, 1040, bh), 7, false)
	_set_bar(R(20, 1590 + bh, 1040, 390))
	return 1590.0 + bh + 420.0

func _item_name(it: Dictionary) -> String:
	return "%s %s" % [MetaData.SETS[it.set].name, MetaData.KEEP_SLOT_NAMES[it.slot]]

## 人物两侧的部位格:部位小标题 + 品质框 + 图标 + 星。
func _slot(slot: String, o: Vector2, s: float) -> void:
	var i := int(profile.data.equipped.get(slot, -1))
	UIArt.art(stage, "menu/slot_label.png", R(o.x + 3, o.y - 47, s - 3, 50))
	UIArt.text(stage, MetaData.KEEP_SLOT_NAMES[slot], R(o.x + 20, o.y - 40, s - 37, 38), 28)
	if i < 0:
		UIArt.art(stage, "menu/item_frame_empty.png", R(o.x, o.y, s, s))
		return
	var it: Dictionary = profile.data.keep[i]
	var nodes: Array = []
	nodes.append(UIArt.art(stage, UIArt.keep_icon(it), R(o.x + s * 0.1, o.y + s * 0.08, s * 0.8, s * 0.8)))
	nodes.append(UIArt.art(stage, "menu/item_frame_%s.png" % UIArt.q_suffix(int(it.q)), R(o.x, o.y, s, s)))
	if i == sel_item:
		nodes.append(UIArt.art(stage, "menu/map_card_frame_selected.png", R(o.x - 6, o.y - 6, s + 12, s + 12), true))
	_stars(stage, int(it.get("stars", 0)), o.x + s * 0.86, o.y + s * 0.75, s * 0.2)
	UIArt.hit(stage, R(o.x, o.y, s, s), func():
		sel_item = i
		show_page("armory"), nodes)

## 中间详情:图标、名字、星、主属性高亮条、词条、穿上/卸下、升星、分解。
func _detail(r: Rect2) -> void:
	UIArt.art(stage, "menu/detail_panel.png", r)
	var o := r.position
	var w := r.size.x
	if sel_item < 0:
		UIArt.text(stage, Lang.t("还没有存档装备。打定时首领有几率掉落,连续 4 只没掉第 5 只必掉。"), R(o.x + 50, o.y + 120, w - 100, 400), 32, UIArt.TEXT, HORIZONTAL_ALIGNMENT_CENTER, true)
		return
	var it: Dictionary = profile.data.keep[sel_item]
	var q := int(it.q)
	UIArt.art(stage, UIArt.keep_icon(it), R(o.x + 56, o.y + 82, 130, 130))
	UIArt.art(stage, "menu/item_frame_%s.png" % UIArt.q_suffix(q), R(o.x + 46, o.y + 73, 149, 149))
	UIArt.text(stage, _item_name(it), R(o.x + 210, o.y + 80, w - 230, 58), 42, UIKit.q_color(q), HORIZONTAL_ALIGNMENT_LEFT)
	var stars := int(it.get("stars", 0))
	UIArt.text(stage, SkillData.QUALITY_NAMES[q] + Lang.t(" · 上限 %d★") % profile.star_cap(), R(o.x + 210, o.y + 182, w - 240, 40), 26, UIArt.DIM, HORIZONTAL_ALIGNMENT_LEFT)
	for s in stars:
		UIArt.art(stage, "menu/ico_star.png", R(o.x + 212 + 44 * s, o.y + 140, 40, 42))
	var ks := MetaData.keep_stats(it)
	var lines: Array = []
	for k in ks:
		lines.append(GearData.stat_text(k, ks[k]))
	if it.has("special"):
		lines.append(MetaData.KEEP_SPECIALS[it.special])
	var y := o.y + 232
	UIArt.art(stage, "menu/stat_row_highlight.png", R(o.x + 38, y, w - 70, 66))
	UIArt.text(stage, lines[0] if not lines.is_empty() else "", R(o.x + 70, y + 10, w - 130, 46), 34, UIArt.TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	y += 74
	for j in range(1, mini(lines.size(), 4)):
		UIArt.text(stage, lines[j], R(o.x + 70, y, w - 130, 44), 30, UIArt.TEXT, HORIZONTAL_ALIGNMENT_LEFT)
		y += 48
	var worn: bool = int(profile.data.equipped.get(it.slot, -1)) == sel_item
	var idx := sel_item
	var bw := w - 90
	var by := o.y + r.size.y - 300
	if port:
		bw = (w - 120) / 3.0
		by = o.y + r.size.y - 140
	var b1 := R(o.x + 45, by, bw, 86)
	var b2 := R(o.x + 45, by + 96, bw, 86)
	var b3 := R(o.x + 45, by + 192, bw, 86)
	if port:
		b2 = R(o.x + 60 + bw, by, bw, 86)
		b3 = R(o.x + 75 + bw * 2, by, bw, 86)
	UIArt.button(stage, "menu/diff_btn_green.png", b1, Lang.t("卸下") if worn else Lang.t("穿上"), b1.grow_individual(-30, -16, -30, -22), func():
		if worn:
			profile.unequip(it.slot)
		else:
			profile.equip(idx)
		profile.save()
		show_page("armory"), 34)
	var cost := profile.star_cost(idx)
	var up_ok := cost >= 0 and stars < profile.star_cap() and int(profile.data.crystals) >= cost
	UIArt.button(stage, "menu/tab_btn_selected.png", b2, Lang.t("升星 %s") % (str(cost) if cost >= 0 else Lang.t("已满")), b2.grow_individual(-30, -16, -30, -22), func():
		if profile.star_up(idx):
			profile.save()
			show_page("armory"), 34, not up_ok)
	UIArt.button(stage, "menu/btn_go.png", b3, Lang.t("分解 +%d") % MetaData.salvage_value(it), b3.grow_individual(-30, -16, -30, -22), func():
		profile.salvage(idx)
		profile.save()
		sel_item = -1
		show_page("armory"), 34)

## 背包:品质框 + 图标 + 星,穿着的打勾;横屏格子多了在框里滚动,竖屏直接往下排。
func _bag(r: Rect2, cols: int, scroll: bool) -> void:
	var keep: Array = profile.data.keep
	UIArt.art(stage, "menu/bag_panel.png", r)
	UIArt.text(stage, Lang.t("背包(%d)") % keep.size(), R(r.position.x + r.size.x / 2 - 170, r.position.y + 8, 340, 47), 34, UIArt.GOLD)
	var cell := 124.0
	var gap := (r.size.x - 56 - cols * cell) / maxf(1, cols - 1)
	var rows := maxi(4 if scroll else 2, int(ceil(keep.size() / float(cols))))
	var area := R(r.position.x + 28, r.position.y + 88, r.size.x - 56, r.size.y - 110)
	var parent := stage
	var base := area.position
	if scroll:
		parent = _scroll(area, rows * (cell + 12))
		base = Vector2.ZERO
	for n in rows * cols:
		var p := base + Vector2((n % cols) * (cell + gap), (n / cols) * (cell + 12))
		if n >= keep.size():
			UIArt.art(parent, "menu/item_frame_empty.png", Rect2(p, Vector2(cell, cell)))
			continue
		var it: Dictionary = keep[n]
		var nodes: Array = []
		nodes.append(UIArt.art(parent, UIArt.keep_icon(it), Rect2(p + Vector2(12, 10), Vector2(cell - 24, cell - 24))))
		nodes.append(UIArt.art(parent, "menu/item_frame_%s.png" % UIArt.q_suffix(int(it.q)), Rect2(p, Vector2(cell, cell))))
		if n == sel_item:
			nodes.append(UIArt.art(parent, "menu/map_card_frame_selected.png", Rect2(p - Vector2(5, 5), Vector2(cell + 10, cell + 10)), true))
		_stars(parent, int(it.get("stars", 0)), p.x + cell - 10, p.y + cell - 34, 24)
		if int(profile.data.equipped.get(it.slot, -1)) == n:
			UIArt.art(parent, "menu/ico_check.png", Rect2(p + Vector2(4, 4), Vector2(36, 36)))
		var idx := n
		UIArt.hit(parent, Rect2(p, Vector2(cell, cell)), func():
			sel_item = idx
			show_page("armory"), nodes)

## 底部套装栏:显示穿得最多的那套(没有就显示选中装备的那套)。
func _set_bar(r: Rect2) -> void:
	var sets := profile.set_status()
	var sid := ""
	var best := 0
	for s in sets:
		if int(sets[s][0]) > best:
			best = int(sets[s][0])
			sid = s
	if sid == "":
		sid = profile.data.keep[sel_item].set if sel_item >= 0 else "mistwalker"
	var stt: Array = sets.get(sid, [0, 0])
	var sd: Dictionary = MetaData.SETS[sid]
	var o := r.position
	UIArt.art(stage, "menu/set_bar.png", r)
	UIArt.art(stage, "menu/set_emblem_%s.png" % sid, R(o.x + 19, o.y - 7, 218, 215) if not port else R(o.x + 20, o.y + 20, 180, 178))
	var nx := o.x + 254 if not port else o.x + 220
	UIArt.text(stage, "%s %d/6" % [sd.name, int(stt[0])], R(nx, o.y + 38, 482, 57), 44, UIArt.TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	var track := R(nx + 4, o.y + 113, 572, 57) if not port else R(nx + 4, o.y + 113, 760, 50)
	UIArt.art(stage, "menu/progress_track.png", track)
	if int(stt[0]) > 0:
		var fw := (track.size.x - 22) * int(stt[0]) / 6.0
		UIArt.art(stage, "menu/progress_fill_blue.png", R(track.position.x + 11, track.position.y + 9, maxf(fw, 40), track.size.y - 18))
	var minstar := int(stt[1]) if int(stt[0]) > 0 else 0
	var b0 := Lang.t("3 件各≥1★:%s") % sd.t3
	var b1 := Lang.t("6 件各≥3★:%s") % sd.t6
	var on0 := int(stt[0]) >= 3 and minstar >= 1
	var on1 := int(stt[0]) >= 6 and minstar >= 3
	var bx := o.x + 944 if not port else o.x + 40
	var by := o.y + 46 if not port else o.y + 196
	var bw := r.size.x - 970 if not port else r.size.x - 80
	UIArt.text(stage, "◆ " + b0, R(bx, by, bw, 57), 34, UIArt.GOLD if on0 else UIArt.DIM, HORIZONTAL_ALIGNMENT_LEFT)
	UIArt.text(stage, "◆ " + b1, R(bx, by + 64, bw, 57), 34, UIArt.GOLD if on1 else UIArt.DIM, HORIZONTAL_ALIGNMENT_LEFT)

# ------------------------------------------------------------------ 成就(U10)
func _ach() -> float:
	var done := 0
	for a in MetaData.ACHIEVEMENTS:
		if profile.has_ach(a.id):
			done += 1
	var list: Array = []
	for a in MetaData.ACHIEVEMENTS:
		if ach_tab == "all" or ACH_TABS[ach_tab].has(a.id):
			list.append(a)
	var tabs := [["all", Lang.t("全部")], ["journey", Lang.t("征途")], ["combat", Lang.t("战斗")], ["collect", Lang.t("收集")]]
	var title := Lang.t("成就 %d/%d") % [done, MetaData.ACHIEVEMENTS.size()]
	if not port:
		_back()
		UIArt.art(stage, "menu/ach_panel.png", R(40, 118, 1848, 940))
		UIArt.text(stage, title, R(781, 179, 414, 56), 44, UIArt.GOLD)
		for i in tabs.size():
			_ach_tab(tabs[i], R(86, 300 + 129.5 * i, 312, 108))
		var sc := _scroll(R(433, 286, 1415, 735), list.size() * 127.0)
		for i in list.size():
			_ach_row(sc, list[i], R(0, 127.0 * i, 1407, 117), false)
		_ach_totals(R(86, 830, 312, 180))
		return LAND.y
	_back()
	UIArt.art(stage, "menu/name_plate.png", R(300, 120, 480, 100))
	UIArt.text(stage, title, R(360, 138, 360, 60), 44, UIArt.GOLD)
	for i in tabs.size():
		_ach_tab(tabs[i], R(15 + 263 * i, 240, 255, 96))
	_ach_totals(R(30, 345, 1020, 80))
	for i in list.size():
		_ach_row(stage, list[i], R(20, 440 + 200.0 * i, 1040, 188), true)
	return 440.0 + 200.0 * list.size() + 40.0

func _ach_tab(t: Array, r: Rect2) -> void:
	var on: bool = ach_tab == t[0]
	var nodes := UIArt.button(stage, "menu/tab_btn_selected.png" if on else "menu/tab_btn.png", r, t[1],
		Rect2(r.position + Vector2(r.size.x * 0.42, r.size.y * 0.24), Vector2(r.size.x * 0.5, r.size.y * 0.5)), func():
		ach_tab = t[0]
		show_page("ach"), 36)
	nodes.append(UIArt.art(stage, "menu/ico_tab_%s.png" % t[0], Rect2(r.position + Vector2(r.size.x * 0.12, r.size.y * 0.2), Vector2(r.size.y * 0.62, r.size.y * 0.62))))

func _ach_totals(r: Rect2) -> void:
	var st: Dictionary = profile.data.stats
	UIArt.text(stage, Lang.t("累计:击杀 %d · 宝箱 %d · 升级 %d · 巢穴首领 %d · 出战 %d 局 · 无尽最长 %s") % [st.kills, st.chests, st.levels, st.lairs, st.runs, UIKit.mmss(float(profile.data.best_endless))], r, 26, UIArt.DIM, HORIZONTAL_ALIGNMENT_CENTER, true, 16)

func _ach_row(parent: Control, a: Dictionary, r: Rect2, tall: bool) -> void:
	var done := profile.has_ach(a.id)
	var st: Dictionary = profile.data.stats
	var o := r.position
	UIArt.art(parent, "menu/ach_row_done.png" if done else "menu/ach_row.png", r)
	var badge := "icons/achievements/%s.png" % a.id if done else "icons/achievements/ach_locked.png"
	var ok_col := UIArt.TEXT if done else UIArt.DIM
	if not tall:
		UIArt.art(parent, badge, R(o.x + 27, o.y + 6, 122, 106))
		UIArt.text(parent, a.name, R(o.x + 165, o.y + 32, 240, 53), 36, UIArt.GOLD if done else UIArt.TEXT, HORIZONTAL_ALIGNMENT_LEFT)
		UIArt.text(parent, a.desc, R(o.x + 410, o.y + 14, 380, 90), 28, ok_col, HORIZONTAL_ALIGNMENT_LEFT, true, 16)
		UIArt.art(parent, "icons/common/star.png", R(o.x + 800, o.y + 30, 56, 56))
		UIArt.text(parent, a.reward, R(o.x + 866, o.y + 14, 270, 90), 28, ok_col, HORIZONTAL_ALIGNMENT_LEFT, true, 16)
		_ach_status(parent, a, done, st, R(o.x + 1170, o.y + 22, 210, 74))
		return
	UIArt.art(parent, badge, R(o.x + 24, o.y + 30, 140, 128))
	UIArt.text(parent, a.name, R(o.x + 185, o.y + 18, 560, 56), 38, UIArt.GOLD if done else UIArt.TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	UIArt.text(parent, a.desc, R(o.x + 185, o.y + 74, 560, 46), 28, ok_col, HORIZONTAL_ALIGNMENT_LEFT, false, 16)
	UIArt.art(parent, "icons/common/star.png", R(o.x + 185, o.y + 126, 42, 42))
	UIArt.text(parent, a.reward, R(o.x + 235, o.y + 124, 520, 46), 28, ok_col, HORIZONTAL_ALIGNMENT_LEFT, false, 16)
	_ach_status(parent, a, done, st, R(o.x + 770, o.y + 56, 240, 80))

func _ach_status(parent: Control, a: Dictionary, done: bool, st: Dictionary, r: Rect2) -> void:
	if done:
		UIArt.art(parent, "menu/ico_check.png", R(r.position.x, r.position.y + 10, 56, 56))
		UIArt.text(parent, Lang.t("已完成"), R(r.position.x + 62, r.position.y + 10, r.size.x - 62, 56), 34, UIArt.GOLD, HORIZONTAL_ALIGNMENT_LEFT)
		return
	if not a.has("stat"):
		UIArt.text(parent, Lang.t("未完成"), R(r.position.x, r.position.y + 4, r.size.x, 44), 30, UIArt.DIM)
		UIArt.art(parent, "menu/progress_track.png", R(r.position.x, r.position.y + 48, r.size.x, 30))
		return
	var cur := mini(int(st[a.stat]), int(a.need))
	UIArt.text(parent, "%d/%d" % [cur, int(a.need)], R(r.position.x, r.position.y + 2, r.size.x, 44), 30)
	var track := R(r.position.x, r.position.y + 48, r.size.x, 30)
	UIArt.art(parent, "menu/progress_track.png", track)
	if cur > 0:
		UIArt.art(parent, "menu/progress_fill_green.png", R(track.position.x + 7, track.position.y + 6, maxf(24, (track.size.x - 14) * cur / float(a.need)), track.size.y - 12))

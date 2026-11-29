class_name Hud
extends Control
## 战斗界面:血条、经验、计时与首领时间线、小地图、巢穴与伤害面板、技能栏、装备栏、闪现钮、屏幕边缘箭头、横幅;
## 以及选卡、宝箱、暂停(技能树)、胜利、结算弹层(玩法文档 §8、§13.9)。
## 正式美术 horde-ui-slices-a:元素按批准效果图 U1(横 1920×1080 / 竖 1080×1920)的坐标摆放,
## 按屏幕高(竖屏按宽)等比缩放,各自贴住左/右/中与上/下,宽屏手机两侧留给战场。
## 图层从下到上:under(每帧:填充条、技能图标、冷却、小地图标记)→ frames(固定框体)→
## over(每帧:装备格、技能框、闪现、箭头、摇杆)→ labels(文字)→ 弹层。

signal finished(res: Dictionary)

class Layer extends Control:
	var painter: Callable
	func _draw() -> void:
		painter.call(self)

var main: Node
var view: BattleView
var sim: Sim
var modal: Control = null
var modal_kind := ""
var shown_ver := -1
var banners: Array = []          # [文字, 剩余秒]
var banish_mode := false
var joy_on := false
var joy_origin := Vector2.ZERO
var joy_vec := Vector2.ZERO
var joy_id := -1
var paused := false
var show_dmg := false            # 竖屏伤害面板(右侧统计钮开关)
var k := 1.0                     # 触摸坐标 → 界面坐标(界面不再整体缩放,恒为 1)
var s := 1.0                     # 效果图坐标 → 屏幕
var port := false
var R := {}                      # 当前方向下各元素的屏幕矩形
var under: Layer
var frames: Control
var over: Layer
var labels: Control
var lab := {}
var face := 0.0                  # 小地图上玩家箭头朝向
var res_cache := {}
var summary_cache := {}
var crystals_doubled := false    # 结算页已看广告翻倍
var _ad_offer_logged := {}       # 每个机会只记一次 ad_offer

const LAIR_HEADS := ["rootdryad", "lavatoad", "twinstatue", "ravenqueen"]

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	under = Layer.new()
	under.painter = _paint_under
	frames = Control.new()
	over = Layer.new()
	over.painter = _paint_over
	labels = Control.new()
	for c in [under, frames, over, labels]:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(c)
	_fit()
	if Ads.inst != null:
		Ads.inst.changed.connect(_ads_changed)

## 广告加载好 / 播完:重画当前带广告按钮的弹层。
func _ads_changed() -> void:
	if not is_inside_tree():
		return
	match modal_kind:
		"down":
			if Ads.available("revive"):
				show_down()
			elif Ads.inst == null or Ads.inst.showing.is_empty():
				sim.give_up()
		"offer":
			show_offer()
		"result":
			_result_page(res_cache, summary_cache)

## 挂在 CanvasLayer 下,锚点不起作用:自己跟视口大小;方向或尺寸变了就重排。
func _fit() -> void:
	var vs := get_viewport().get_visible_rect().size
	var layer := get_parent() as CanvasLayer
	if layer != null:
		layer.scale = Vector2.ONE
	k = 1.0
	size = vs
	port = vs.y > vs.x
	s = minf(vs.x / 1080.0, vs.y / 1920.0) if port else minf(vs.x / 1920.0, vs.y / 1080.0)
	for c in [under, frames, over, labels]:
		c.size = vs
	_layout()
	_build()
	if modal != null:
		var kind := modal_kind
		match kind:
			"offer": show_offer()
			"pause": show_pause()
			"won": show_won()
			"result": _result_page(res_cache, summary_cache)

## 视口坐标(触摸事件)→ 界面坐标。
func to_ui(p: Vector2) -> Vector2:
	return p / k

func portrait() -> bool:
	return port

## 效果图坐标 → 屏幕矩形。ax:L/R/C 贴左/右/居中;ay:T/B 贴上/下。
func A(x: float, y: float, w: float, h: float, ax := "L", ay := "T") -> Rect2:
	var W := 1080.0 if port else 1920.0
	var H := 1920.0 if port else 1080.0
	var px := x * s
	if ax == "R":
		px = size.x - (W - x) * s
	elif ax == "C":
		px = size.x / 2.0 + (x - W / 2.0) * s
	var py := y * s
	if ay == "B":
		py = size.y - (H - y) * s
	return Rect2(px, py, w * s, h * s)

func _layout() -> void:
	R.clear()
	if not port:
		R.portrait = A(8, 6, 145, 150); R.mage = A(22, 21, 114, 117)
		R.badge = A(94, 98, 67, 56); R.badge_t = A(101, 108, 48, 34)
		R.hp = A(138, 53, 323, 44); R.hp_t = A(178, 56, 255, 34)
		R.sh = A(140, 29, 241, 25)
		R.time_t = A(757, 0, 429, 52, "C")
		R.rail = A(588, 72, 683, 21, "C")
		R.nodes = [A(659, 50, 55, 56, "C"), A(844, 50, 55, 56, "C"), A(1029, 50, 55, 56, "C")]
		R.final = A(1209, 38, 78, 75, "C")
		R.tl_x = [595.0, 686.0, 871.0, 1056.0, 1248.0]
		R.tl_fill = A(595, 76, 0, 13, "C")
		R.boss = A(700, 114, 520, 40, "C"); R.boss_t = A(740, 117, 440, 34, "C")
		R.warn = A(620, 165, 656, 79, "C"); R.warn_t = A(781, 180, 425, 49, "C")
		R.ban = A(560, 270, 800, 40, "C")
		R.mm = A(1631, 55, 238, 220, "R"); R.mm_title = A(1612, 5, 279, 56, "R"); R.mm_t = A(1650, 15, 204, 32, "R")
		R.pause = A(1536, 8, 66, 66, "R")
		# 右侧一列与小地图同宽:巢穴只留 4 个头像+推荐等级,伤害统计只列前 3
		R.lair = A(1612, 282, 279, 104, "R")
		R.lair_rows = []
		for i in 4:
			R.lair_rows.append([A(1625 + 66 * i, 289, 58, 58, "R"), Rect2(), A(1621 + 66 * i, 347, 66, 28, "R")])
		R.dmg = A(1612, 396, 279, 168, "R"); R.dmg_title = A(1616, 398, 271, 42, "R"); R.dmg_t = A(1630, 403, 243, 30, "R")
		R.dmg_rows = []
		for i in 3:
			var y := 450.0 + 36.0 * i
			R.dmg_rows.append([A(1626, y, 30, 30, "R"), A(1662, y, 112, 30, "R"), A(1774, y, 62, 30, "R"), A(1836, y, 46, 30, "R")])
		R.gear = []
		for i in 6:
			R.gear.append(A(642 + 102 * i, 782, 88, 79, "C", "B"))
		R.skill = []
		R.sbadge = []
		for i in 6:
			R.skill.append(A(555 + 131 * i, 876, 115, 104, "C", "B"))
			R.sbadge.append(A(637 + 131 * i, 939, 42, 42, "C", "B"))
		R.xp = A(518, 985, 830, 39, "C", "B"); R.xp_t = A(860, 984, 140, 36, "C", "B")
		R.strip = A(565, 1026, 721, 48, "C", "B")
		R.strip_i = [A(607, 1033, 45, 36, "C", "B"), A(864, 1032, 46, 38, "C", "B"), A(1120, 1032, 45, 38, "C", "B")]
		R.strip_t = [A(658, 1030, 190, 40, "C", "B"), A(916, 1030, 190, 40, "C", "B"), A(1172, 1030, 100, 40, "C", "B")]
		R.chest = A(162, 764, 231, 69, "L", "B"); R.chest_i = A(183, 779, 55, 41, "L", "B")
		R.chest_t = A(246, 782, 127, 31, "L", "B"); R.chest_a = A(103, 772, 69, 49, "L", "B")
		R.dash = A(1703, 880, 185, 188, "R", "B"); R.ring = A(1717, 895, 158, 158, "R", "B")
		return
	R.portrait = A(7, 15, 155, 170); R.mage = A(25, 31, 124, 129)
	R.badge = A(18, 124, 70, 65); R.badge_t = A(31, 140, 44, 34)
	R.hp = A(148, 54, 234, 48); R.hp_t = A(168, 57, 194, 32)
	R.sh = A(150, 26, 200, 24)
	R.time_t = A(403, 37, 331, 39, "C")
	R.rail = A(371, 109, 368, 16, "C")
	R.nodes = [A(395, 92, 42, 48, "C"), A(495, 92, 42, 48, "C"), A(595, 92, 42, 48, "C")]
	R.final = A(684, 87, 62, 62, "C")
	R.tl_x = [375.0, 416.0, 516.0, 616.0, 715.0]
	R.tl_fill = A(375, 112, 0, 10, "C")
	R.boss = A(290, 168, 500, 40, "C"); R.boss_t = A(320, 171, 440, 34, "C")
	R.warn = A(170, 222, 740, 90, "C"); R.warn_t = A(350, 240, 480, 54, "C")
	R.ban = A(140, 360, 800, 44, "C")
	R.mm = A(766, 16, 308, 243, "R"); R.mm_title = A(772, 20, 293, 47, "R"); R.mm_t = A(810, 28, 220, 30, "R")
	R.pause = A(672, 272, 74, 74, "R")
	R.lair = A(756, 262, 323, 116, "R")
	R.lair_rows = []
	for i in 4:
		R.lair_rows.append([A(768 + 77 * i, 268, 72, 72, "R"), Rect2(), A(764 + 77 * i, 342, 80, 30, "R")])
	R.stats_btn = A(941, 1251, 124, 117, "R", "B")
	R.dmg = A(560, 905, 505, 330, "R", "B"); R.dmg_title = A(570, 907, 485, 56, "R", "B"); R.dmg_t = A(630, 919, 370, 32, "R", "B")
	R.dmg_rows = []
	for i in 5:
		var y := 972.0 + 44.0 * i
		R.dmg_rows.append([A(585, y, 36, 36, "R", "B"), A(628, y, 200, 36, "R", "B"), A(830, y, 120, 36, "R", "B"), A(955, y, 90, 36, "R", "B")])
	R.gear = []
	for i in 6:
		R.gear.append(A(238 + 102 * i, 1477, 96, 99, "C", "B"))
	R.skill = []
	R.sbadge = []
	for i in 6:
		R.skill.append(A(149 + 133 * i, 1589, 124, 137, "C", "B"))
		R.sbadge.append(A(241 + 133 * i, 1677, 39, 39, "C", "B"))
	R.xp = A(114, 1740, 854, 55, "C", "B"); R.xp_t = A(470, 1748, 140, 40, "C", "B")
	R.strip = A(123, 1810, 831, 73, "C", "B")
	R.strip_i = [A(176, 1826, 62, 54, "C", "B"), A(453, 1821, 57, 57, "C", "B"), A(721, 1822, 54, 56, "C", "B")]
	R.strip_t = [A(244, 1826, 200, 44, "C", "B"), A(516, 1826, 190, 44, "C", "B"), A(781, 1826, 160, 44, "C", "B")]
	R.chest = A(57, 1299, 177, 79, "L", "B"); R.chest_i = A(76, 1309, 56, 52, "L", "B")
	R.chest_t = A(138, 1309, 88, 54, "L", "B"); R.chest_a = A(6, 1305, 52, 48, "L", "B")
	R.dash = A(875, 1396, 197, 200, "R", "B"); R.ring = A(893, 1412, 164, 165, "R", "B")

## 固定框体与文字节点(尺寸或方向变了才重搭)。
func _build() -> void:
	for c in frames.get_children():
		c.free()
	for c in labels.get_children():
		c.free()
	lab.clear()
	UIArt.art(frames, "hud/portrait_mage.png", R.mage)
	UIArt.art(frames, "hud/portrait_frame.png", R.portrait)
	UIArt.art(frames, "hud/level_badge.png", R.badge)
	UIArt.art(frames, "hud/bar_frame.png", R.hp)
	UIArt.art(frames, "hud/timeline_track.png", R.rail)
	UIArt.art(frames, "hud/minimap_frame.png", R.mm)
	UIArt.art(frames, "hud/panel_header.png", R.mm_title)
	UIArt.art(frames, "hud/bar_frame.png", R.xp)
	UIArt.art(frames, "hud/stats_strip.png", R.strip)
	for i in 3:
		UIArt.art(frames, ["hud/ico_damage.png", "hud/ico_gold.png", "hud/ico_kills.png"][i], R.strip_i[i])
	UIArt.art(frames, "hud/panel_dark.png", R.lair)
	for i in 4:
		UIArt.art(frames, "hud/boss_head_%s.png" % LAIR_HEADS[i], R.lair_rows[i][0])
	if not port:
		UIArt.art(frames, "hud/panel_dark.png", R.dmg)
		UIArt.art(frames, "hud/panel_header.png", R.dmg_title)
	lab.level = _lab(R.badge_t, 30, UIArt.GOLD)
	lab.hp = _lab(R.hp_t, 28)
	lab.time = _lab(R.time_t, 40)
	lab.mm = _lab(R.mm_t, 26, UIArt.TEXT, HORIZONTAL_ALIGNMENT_CENTER, WorldData.MAPS[sim.map_i].name)
	lab.boss = _lab(R.boss_t, 28, Color("ffe2c0"))
	lab.warn = _lab(R.warn_t, 34, UIArt.TEXT)
	lab.ban = []
	for i in 3:
		lab.ban.append(_lab(Rect2(R.ban.position + Vector2(0, R.ban.size.y * 1.1 * i), R.ban.size), 32, Color(1, 0.95, 0.75)))
	lab.lair = []
	for i in 4:
		lab.lair.append(_lab(R.lair_rows[i][2], 20, UIArt.TEXT, HORIZONTAL_ALIGNMENT_CENTER))
	var fs := 22 if port else 19
	lab.dmg_t = _lab(R.dmg_t, 26 if port else 21, UIArt.GOLD)
	lab.dmg = []
	for row in R.dmg_rows:
		lab.dmg.append([_lab(row[1], fs, UIArt.TEXT, HORIZONTAL_ALIGNMENT_LEFT), _lab(row[2], fs, UIArt.TEXT, HORIZONTAL_ALIGNMENT_RIGHT), _lab(row[3], fs, UIArt.DIM, HORIZONTAL_ALIGNMENT_RIGHT)])
	lab.sbadge = []
	for i in 6:
		lab.sbadge.append(_lab(R.sbadge[i].grow(-R.sbadge[i].size.x * 0.12), 22, UIArt.TEXT))
	lab.gear = []
	for i in 6:
		var g: Rect2 = R.gear[i]
		lab.gear.append(_lab(Rect2(g.position + g.size * Vector2(0.5, 0.62), g.size * Vector2(0.45, 0.36)), 20, UIArt.GOLD, HORIZONTAL_ALIGNMENT_RIGHT))
	lab.xp = _lab(R.xp_t, 26, UIArt.TEXT)
	lab.strip = []
	for i in 3:
		lab.strip.append(_lab(R.strip_t[i], 28, UIArt.TEXT, HORIZONTAL_ALIGNMENT_LEFT))
	lab.chest = _lab(R.chest_t, 26, UIArt.TEXT)
	_set_dmg_visible()

## 文字节点;给了 fixed 就按这段固定文字缩字号到放得下。
func _lab(r: Rect2, fs: int, col := UIArt.TEXT, align := HORIZONTAL_ALIGNMENT_CENTER, fixed := "") -> Label:
	var l := Label.new()
	l.clip_text = true
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var f := maxi(12, int(fs * s))
	if fixed != "":
		l.text = Lang.check(fixed)
		f = UIArt.fit_size(l.text, r.size, f, 12, false)
	l.position = r.position
	l.size = r.size
	l.add_theme_font_size_override("font_size", f)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", UIArt.OUTLINE)
	l.add_theme_constant_override("outline_size", maxi(3, f / 5))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	labels.add_child(l)
	return l

func _set_dmg_visible() -> void:
	if not port:
		return
	var on := show_dmg
	lab.dmg_t.visible = on
	for row in lab.dmg:
		for l in row:
			l.visible = on

func _put(l: Label, t: String) -> void:
	if l.text != t:
		l.text = Lang.check(t)

static func num(n: float) -> String:
	if Lang.is_zh():
		return "%.1f万" % (n / 10000.0) if n >= 10000.0 else str(int(n))
	if n >= 1000000.0:
		return "%.1fM" % (n / 1000000.0)
	return "%.1fK" % (n / 1000.0) if n >= 10000.0 else str(int(n))

# ------------------------------------------------------------------ 每帧
func sync(delta: float) -> void:
	if size != get_viewport().get_visible_rect().size:
		_fit()
	while not sim.announce.is_empty():
		banners.append([sim.announce.pop_front(), 3.0])
	for b in banners:
		b[1] -= delta
	banners = banners.filter(func(b): return b[1] > 0.0)
	if banners.size() > 3:           # 同时最多 3 条,旧的先走,免得盖住战场
		banners = banners.slice(banners.size() - 3)
	if sim.move_dir.length() > 0.1:
		face = sim.move_dir.angle()
	if sim.state == "choose" and (modal_kind != "offer" or shown_ver != sim.offer_ver):
		show_offer()
	elif sim.state == "won" and modal_kind != "won":
		show_won()
	elif sim.state == "down" and modal_kind != "down":
		if Ads.available("revive"):
			show_down()
		else:
			sim.give_up()        # 没资格/没同意:不问广告,直接结算
	elif (sim.state == "lost" or sim.state == "done") and modal_kind != "result":
		show_result()
	elif sim.state == "play" and modal_kind in ["offer", "won", "down"]:
		close_modal()
	_update_labels()
	under.queue_redraw()
	over.queue_redraw()

func _update_labels() -> void:
	_put(lab.level, str(sim.level))
	_put(lab.hp, "%d/%d" % [int(sim.php), int(sim.pmax)])
	if sim.endless:
		_put(lab.time, Lang.t("无尽模式") + " " + UIKit.mmss(sim.time))
	else:
		_put(lab.time, "%s / 8:00" % UIKit.mmss(sim.time))
	if not sim.bosses_alive.is_empty():
		var e: Sim.Enemy = sim.bosses_alive[0]
		_put(lab.boss, e.name + (Lang.t(" · 狂暴") if e.boss.enraged else ""))
	else:
		_put(lab.boss, "")
	var w := _warn_name()
	_put(lab.warn, Lang.t("%s 正在逼近!") % w if w != "" else "")
	for i in 3:
		_put(lab.ban[i], banners[i][0] if i < banners.size() else "")
		if i < banners.size():
			lab.ban[i].modulate.a = clampf(banners[i][1], 0.0, 1.0)
	for i in 4:
		var l: Label = lab.lair[i]
		if i >= sim.lairs.size():
			_put(l, "")
			continue
		var lr: Sim.Lair = sim.lairs[i]
		if lr.boss.is_empty():
			_put(l, UIKit.mmss(lr.respawn_t) if lr.respawn_t > 0.0 else Lang.t("已击败"))
			l.add_theme_color_override("font_color", UIArt.DIM)
		else:
			var rec := sim.lair_rec_level(lr)
			_put(l, "Lv%d" % rec)
			l.add_theme_color_override("font_color", Color("8fe388") if sim.level >= rec else Color("ff8a8a"))
	var top := _dmg_top()
	var total := 0.0
	for kk in sim.dmg_by:
		total += float(sim.dmg_by[kk])
	_put(lab.dmg_t, Lang.t("伤害统计 · 总计 %s" if port else "伤害 %s") % num(total))
	for i in lab.dmg.size():
		var row: Array = lab.dmg[i]
		if i < top.size():
			var id: String = top[i][0]
			_put(row[0], SkillData.SKILLS[id].name if SkillData.SKILLS.has(id) else id)
			_put(row[1], num(top[i][1]))
			_put(row[2], "%d%%" % roundi(100.0 * top[i][1] / maxf(1.0, total)))
		else:
			for l in row:
				_put(l, "")
	for i in 6:
		_put(lab.sbadge[i], str(sim.skill_level(sim.slots[i])) if i < sim.slots.size() else "")
		var slot: String = GearData.SLOTS[i]
		_put(lab.gear[i], str(sim.gear[slot].rank) if sim.gear.has(slot) and int(sim.gear[slot].rank) > 1 else "")
	_put(lab.xp, "Lv %d" % sim.level)
	_put(lab.strip[0], num(total))
	_put(lab.strip[1], str(sim.gold))
	_put(lab.strip[2], str(sim.kills))
	var ch := _nearest_chest()
	_put(lab.chest, (Lang.t("%d 米") % int(ch.distance_to(sim.ppos) / 10.0)) if ch != Vector2.INF else "")

func _dmg_top() -> Array:
	var top: Array = []
	for kk in sim.dmg_by:
		top.append([String(kk), float(sim.dmg_by[kk])])
	top.sort_custom(func(a, b): return a[1] > b[1])
	return top.slice(0, 5)

## 定时首领出现前 8 秒的警告横幅。
func _warn_name() -> String:
	var left := sim.next_timed - sim.time
	if left <= 0.0 or left > 8.0 or not (sim.timed_i < 4 or sim.endless):
		return ""
	return WorldData.MAPS[sim.map_i].timed[mini(sim.timed_i, 3)]

func _nearest_chest() -> Vector2:
	var best := Vector2.INF
	for c in sim.chests:
		if best == Vector2.INF or c.pos.distance_to(sim.ppos) < best.distance_to(sim.ppos):
			best = c.pos
	return best

## 时间线进度:按节点位置分段插值(节点不是等距的)。
func _tl_x(t: float) -> float:
	var xs: Array = R.tl_x
	var seg := clampf(t / 120.0, 0.0, 4.0)
	var i := mini(int(seg), 3)
	var x: float = lerpf(xs[i], xs[i + 1], seg - i)
	var W := 1080.0 if port else 1920.0
	return size.x / 2.0 + (x - W / 2.0) * s

func _bar_inner(fr: Rect2) -> Rect2:
	return Rect2(fr.position.x + fr.size.x * 0.035, fr.position.y + fr.size.y * 0.2, fr.size.x * 0.93, fr.size.y * 0.6)

func _paint_under(ci: CanvasItem) -> void:
	if sim == null:
		return
	# 生命、护盾、经验、首领
	var hi := _bar_inner(R.hp)
	UIArt.draw_nine(ci, "hud/bar_fill_hp.png", Rect2(hi.position, Vector2(hi.size.x * clampf(sim.php / sim.pmax, 0.0, 1.0), hi.size.y)))
	if sim.shield > 0.0:
		var si := _bar_inner(R.sh)
		UIArt.draw_nine(ci, "hud/bar_fill_shield.png", Rect2(si.position, Vector2(si.size.x * minf(1.0, sim.shield / sim.pmax), si.size.y)))
	var xi := _bar_inner(R.xp)
	UIArt.draw_nine(ci, "hud/bar_fill_xp.png", Rect2(xi.position, Vector2(xi.size.x * clampf(float(sim.xp) / maxf(1.0, sim.xp_need), 0.0, 1.0), xi.size.y)))
	var fx := _tl_x(sim.time if not sim.endless else 480.0)
	var tf: Rect2 = R.tl_fill
	UIArt.draw_nine(ci, "hud/bar_fill_progress.png", Rect2(tf.position, Vector2(fx - tf.position.x, tf.size.y)))
	if not sim.bosses_alive.is_empty():
		var e: Sim.Enemy = sim.bosses_alive[0]
		var bi := _bar_inner(R.boss)
		UIArt.draw_nine(ci, "hud/bar_fill_boss.png", Rect2(bi.position, Vector2(bi.size.x * clampf(e.hp / e.maxhp, 0.0, 1.0), bi.size.y)), Color(1, 0.75, 0.6) if e.boss.enraged else Color.WHITE)
	# 小地图底色与标记
	var mm: Rect2 = R.mm
	var inner := mm.grow(-mm.size.x * 0.1)
	ci.draw_rect(inner, Color(0.1, 0.14, 0.12, 0.72))
	var c := inner.get_center()
	var rad := inner.size.x / 2.0 - 6.0
	var to := func(p: Vector2) -> Vector2:
		var d := (p - sim.ppos) * (rad / 2600.0)
		return c + d.limit_length(rad)
	var mk := 30.0 * s
	for l in sim.lairs:
		if l.boss.is_empty():
			continue
		var m := Color.WHITE if sim.level >= sim.lair_rec_level(l) else Color(1, 0.6, 0.6)
		UIArt.draw(ci, "hud/mm_lair.png", Rect2(to.call(l.pos) - Vector2(mk, mk) / 2.0, Vector2(mk, mk)), m)
	for ch in sim.chests:
		UIArt.draw(ci, "hud/mm_chest.png", Rect2(to.call(ch.pos) - Vector2(mk, mk) / 2.0, Vector2(mk, mk)))
	for g in sim.pickups:
		if g.kind == "magnet":
			ci.draw_circle(to.call(g.pos), 4.0 * s, Color("6fd3ff"))
	for e in sim.bosses_alive:
		ci.draw_circle(to.call(e.pos), 9.0 * s, Color("ffb347"))
	ci.draw_set_transform(c, face + PI / 2.0, Vector2.ONE)
	UIArt.draw(ci, "hud/mm_player.png", Rect2(-Vector2(mk, mk) / 2.0, Vector2(mk, mk)))
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# 技能图标与冷却(框体是空心的,画在框下面)
	for i in 6:
		var r: Rect2 = R.skill[i]
		var icon := Rect2(r.get_center() - r.size * 0.36, r.size * 0.72)
		if i >= sim.slots.size():
			continue
		var id: String = sim.slots[i]
		UIArt.draw(ci, "icons/skills/%s.png" % id, icon)
		var cd: float = sim.skills[id].cd
		var full := sim.sk_cd(id)
		if cd > 0.0 and full > 0.0:
			var f := clampf(cd / full, 0.0, 1.0)
			ci.draw_rect(Rect2(icon.position, Vector2(icon.size.x, icon.size.y * f)), Color(0, 0, 0, 0.58))

func _paint_over(ci: CanvasItem) -> void:
	if sim == null:
		return
	# 首领条框、警告横幅、时间线节点
	if not sim.bosses_alive.is_empty():
		UIArt.draw_nine(ci, "hud/bar_frame.png", R.boss)
	if _warn_name() != "":
		UIArt.draw_nine(ci, "hud/warning_banner.png", R.warn)
	if sim.shield > 0.0:
		UIArt.draw_nine(ci, "hud/bar_frame.png", R.sh)
	for i in 3:
		UIArt.draw(ci, "hud/timeline_node_lit.png" if sim.timed_i > i else "hud/timeline_node.png", R.nodes[i])
	UIArt.draw(ci, "hud/timeline_node_final.png", R.final, Color.WHITE if sim.timed_i > 3 or sim.time > 470.0 else Color(0.8, 0.8, 0.8))
	# 技能框与等级小徽章
	for i in 6:
		var r: Rect2 = R.skill[i]
		if i >= sim.slots.size():
			UIArt.draw(ci, "hud/skill_slot_empty.png", r)
			continue
		UIArt.draw(ci, "hud/skill_slot.png", r)
		var id: String = sim.slots[i]
		if sim.skills[id].legend:
			UIArt.draw(ci, "icons/skills/legend_badge.png", Rect2(r.position + Vector2(r.size.x * 0.62, -r.size.y * 0.08), r.size * 0.42))
		UIArt.draw(ci, "hud/slot_badge.png", R.sbadge[i])
	# 装备格(格子不透明,图标画在上面)
	for i in 6:
		var slot: String = GearData.SLOTS[i]
		var r: Rect2 = R.gear[i]
		if not sim.gear.has(slot):
			UIArt.draw(ci, "hud/gear_slot_empty.png", r)
			UIArt.draw(ci, "icons/common/slot_%s.png" % slot, r.grow(-r.size.x * 0.22), Color(1, 1, 1, 0.35))
			continue
		var g: Dictionary = sim.gear[slot]
		UIArt.draw(ci, "hud/gear_slot_%s.png" % UIArt.q_suffix(int(g.q)), r)
		UIArt.draw(ci, "icons/items/%s.png" % g.type, r.grow(-r.size.x * 0.14))
	# 伤害面板里的技能小图标
	if not port or show_dmg:
		if port:
			UIArt.draw_nine(ci, "hud/panel_dark.png", R.dmg)
			UIArt.draw_nine(ci, "hud/panel_header.png", R.dmg_title)
		var top := _dmg_top()
		for i in mini(top.size(), R.dmg_rows.size()):
			if SkillData.SKILLS.has(top[i][0]):
				UIArt.draw(ci, "icons/skills/%s.png" % top[i][0], R.dmg_rows[i][0])
	if port:
		UIArt.draw(ci, "hud/stats_button.png", R.stats_btn)
	# 暂停钮
	var pr := pause_rect()
	UIArt.draw(ci, "hud/buff_frame.png", pr)
	var bw := pr.size.x * 0.12
	ci.draw_rect(Rect2(pr.position + pr.size * Vector2(0.33, 0.27), Vector2(bw, pr.size.y * 0.46)), UIArt.TEXT)
	ci.draw_rect(Rect2(pr.position + pr.size * Vector2(0.55, 0.27), Vector2(bw, pr.size.y * 0.46)), UIArt.TEXT)
	# 宝箱指引
	var ch := _nearest_chest()
	if ch != Vector2.INF:
		UIArt.draw_nine(ci, "hud/chest_pill.png", R.chest)
		UIArt.draw(ci, "hud/ico_chest.png", R.chest_i)
		var a: Rect2 = R.chest_a
		ci.draw_set_transform(a.get_center(), (ch - sim.ppos).angle() + PI, Vector2.ONE)
		UIArt.draw(ci, "hud/arrow_pointer.png", Rect2(-a.size / 2.0, a.size))
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_draw_arrows(ci)
	# 闪现
	var ready := sim.dash_cd <= 0.0
	UIArt.draw(ci, "hud/dash_button.png", R.dash, Color.WHITE if ready else Color(0.55, 0.55, 0.62))
	var ring: Rect2 = R.ring
	if ready:
		UIArt.draw(ci, "hud/dash_ring.png", ring)
	else:
		var f := 1.0 - sim.dash_cd / sim.dash_max
		ci.draw_arc(ring.get_center(), ring.size.x * 0.47, -PI / 2, -PI / 2 + TAU * f, 48, Color("5fe3ff"), 6.0 * s)
	# 摇杆
	if joy_on:
		var jr := joy_radius()
		UIArt.draw(ci, "hud/joystick_base.png", Rect2(joy_origin - Vector2(jr, jr), Vector2(jr, jr) * 2.0), Color(1, 1, 1, 0.8))
		var kn := jr * 0.45
		UIArt.draw(ci, "hud/joystick_knob.png", Rect2(joy_origin + joy_vec * jr - Vector2(kn, kn), Vector2(kn, kn) * 2.0))

## 屏幕边缘箭头:宝箱、最近的巢穴、在场首领。
func _draw_arrows(ci: CanvasItem) -> void:
	var targets: Array = []
	for ch in sim.chests:
		targets.append([ch.pos, Color.WHITE])
	var best: Sim.Lair = null
	for l in sim.lairs:
		if not l.boss.is_empty() and (best == null or l.pos.distance_to(sim.ppos) < best.pos.distance_to(sim.ppos)):
			best = l
	if best != null:
		targets.append([best.pos, Color("ff8a8a") if sim.level < sim.lair_rec_level(best) else Color("8fe388")])
	for e in sim.bosses_alive:
		targets.append([e.pos, Color("ffb347")])
	var top: float = R.time_t.end.y + 60.0 * s
	var rect := Rect2(Vector2(40, top), Vector2(size.x - 80, bars_top() - top - 20))
	var az := 46.0 * s
	for t in targets:
		var p := view.world_to_screen(t[0])
		if rect.has_point(p):
			continue
		var c := rect.get_center()
		var d: Vector2 = (p - c).normalized()
		var q := c
		for i in 80:
			q += d * 20.0
			if not rect.has_point(q):
				break
		ci.draw_set_transform(q, d.angle() + PI, Vector2.ONE)
		UIArt.draw(ci, "hud/arrow_pointer.png", Rect2(-Vector2(az, az) / 2.0, Vector2(az, az)), t[1])
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

# ------------------------------------------------------------------ 触摸区域(main 用)
## 底部装备栏与技能栏的最高点。
func bars_top() -> float:
	return R.gear[0].position.y

func dash_center() -> Vector2:
	return R.dash.get_center()

func dash_radius() -> float:
	return R.dash.size.x * 0.5

func joy_radius() -> float:
	return 90.0 * s

func pause_rect() -> Rect2:
	return R.pause

## 竖屏右侧统计钮:开关伤害面板;返回是否点中。
func tap_stats(p: Vector2) -> bool:
	if not port or not R.stats_btn.has_point(p):
		return false
	show_dmg = not show_dmg
	_set_dmg_visible()
	return true

# ------------------------------------------------------------------ 弹层
func close_modal() -> void:
	if modal != null:
		modal.queue_free()
	modal = null
	modal_kind = ""
	banish_mode = false

## 弹层:压暗底 + 一块按效果图坐标摆东西的画布(横 1920×1080、竖 1080×1920),等比放进屏幕居中。
func _open(kind: String, dim := 0.6) -> Control:
	close_modal()
	modal_kind = kind
	var root := Control.new()
	root.size = size
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)
	modal = root
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, dim)
	bg.size = size
	root.add_child(bg)
	var cs := Vector2(1080, 1920) if port else Vector2(1920, 1080)
	var stage := Control.new()
	stage.size = cs
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var f := minf(size.x / cs.x, size.y / cs.y)
	stage.scale = Vector2(f, f)
	stage.position = (size - cs * f) / 2.0
	root.add_child(stage)
	return stage

static func _q_name(q: int) -> String:
	return SkillData.QUALITY_NAMES[clampi(q, 0, 4)]

## 卡面图标:技能卡用技能图标,装备卡用装备图标,其它用通用图标。
func _card_icon(c: Dictionary) -> String:
	match c.kind:
		"new", "branch", "legend":
			return "icons/skills/%s.png" % c.skill
		"gear":
			return "icons/items/%s.png" % c.type
		"heal":
			return "icons/common/heart.png"
		_:
			return "icons/common/gold_pile.png"

## 一张选卡。o/sz 是卡在画布上的位置与大小;wide 为竖屏横卡。
func _card(st: Control, c: Dictionary, idx: int, r: Rect2, wide: bool) -> void:
	var info := sim.card_text(c)
	var q := clampi(int(c.get("q", 0)), 0, 4)
	var gear: bool = c.kind == "gear"
	var legend: bool = c.kind == "legend" or GearData.LEGENDS.has(c.get("type", ""))
	var L := func(x: float, y: float, w: float, h: float) -> Rect2: return Rect2(r.position + r.size * Vector2(x, y), r.size * Vector2(w, h))
	var fs := r.size.x / 421.0 if not wide else r.size.x / 980.0
	var nodes: Array = []
	var lines := "\n".join(info.lines)
	if wide:
		nodes.append(UIArt.art(st, "overlay/card_wide_%s.png" % UIArt.q_suffix(q), r))
		nodes.append(UIArt.art(st, _card_icon(c), L.call(0.135, 0.19, 0.17, 0.5)))
		UIArt.text(st, _q_name(q), L.call(0.38, 0.11, 0.18, 0.1), int(30 * fs), UIArt.TEXT)
		UIArt.text(st, info.title, L.call(0.37, 0.235, 0.56, 0.14), int(44 * fs), Color("3b2a1a"), HORIZONTAL_ALIGNMENT_LEFT, false, 16, false)
		UIArt.text(st, info.sub, L.call(0.375, 0.405, 0.19, 0.08), int(24 * fs), UIArt.TEXT, HORIZONTAL_ALIGNMENT_CENTER, false, 12)
		UIArt.text(st, lines, L.call(0.37, 0.51, 0.57, 0.26), int(32 * fs), Color("3b2a1a"), HORIZONTAL_ALIGNMENT_LEFT, true, 14, false)
		UIArt.text(st, Lang.t("技能栏 %d/6") % sim.slots.size() if not gear else GearData.SLOT_NAMES[c.slot], L.call(0.08, 0.8, 0.5, 0.1), int(26 * fs), UIArt.DIM, HORIZONTAL_ALIGNMENT_LEFT)
		UIArt.art(st, "overlay/card_index_badge.png", L.call(0.01, 0.0, 0.1, 0.3))
		UIArt.text(st, str(idx + 1), L.call(0.03, 0.05, 0.06, 0.18), int(40 * fs))
		if legend:
			UIArt.art(st, "overlay/card_tag_legend.png", L.call(0.82, -0.02, 0.17, 0.26))
	else:
		nodes.append(UIArt.art(st, ("overlay/gear_card_%s.png" if gear else "overlay/card_%s.png") % UIArt.q_suffix(q), r))
		if gear:
			UIArt.art(st, "icons/common/slot_%s.png" % c.slot, L.call(0.41, 0.06, 0.18, 0.08))
			UIArt.text(st, _q_name(q), L.call(0.28, 0.18, 0.44, 0.06), int(30 * fs))
			nodes.append(UIArt.art(st, _card_icon(c), L.call(0.27, 0.27, 0.46, 0.22)))
			UIArt.text(st, info.title, L.call(0.12, 0.515, 0.76, 0.08), int(36 * fs))
			UIArt.text(st, info.sub, L.call(0.12, 0.61, 0.76, 0.06), int(26 * fs), Color("6a4a2a"), HORIZONTAL_ALIGNMENT_CENTER, false, 14, false)
			UIArt.text(st, lines, L.call(0.13, 0.67, 0.74, 0.2), int(28 * fs), Color("3b2a1a"), HORIZONTAL_ALIGNMENT_CENTER, true, 14, false)
		else:
			UIArt.text(st, _q_name(q), L.call(0.27, 0.035, 0.46, 0.065), int(30 * fs))
			nodes.append(UIArt.art(st, _card_icon(c), L.call(0.33, 0.15, 0.34, 0.22)))
			UIArt.text(st, info.title, L.call(0.08, 0.395, 0.84, 0.08), int(38 * fs))
			UIArt.text(st, info.sub, L.call(0.26, 0.488, 0.48, 0.052), int(24 * fs), UIArt.TEXT, HORIZONTAL_ALIGNMENT_CENTER, false, 14)
			UIArt.text(st, lines, L.call(0.12, 0.55, 0.76, 0.22), int(28 * fs), Color("3b2a1a"), HORIZONTAL_ALIGNMENT_CENTER, true, 14, false)
			var foot := Lang.t("技能栏 %d/6") % sim.slots.size()
			UIArt.text(st, foot, L.call(0.13, 0.785, 0.74, 0.055), int(24 * fs), UIArt.DIM)
		UIArt.art(st, "overlay/card_index_badge.png", L.call(-0.02, -0.005, 0.2, 0.14))
		UIArt.text(st, str(idx + 1), L.call(0.02, 0.02, 0.12, 0.08), int(40 * fs))
		if legend:
			UIArt.art(st, "overlay/card_tag_legend.png", L.call(0.72, 0.04, 0.32, 0.12))
	UIArt.hit(st, r, func(): pick(idx), nodes)

func show_offer() -> void:
	# _open 会经 close_modal 清掉放逐模式;重画同一次选卡(没重掷)时留住它
	var bm := banish_mode and modal_kind == "offer" and shown_ver == sim.offer_ver
	var st := _open("offer")
	banish_mode = bm
	shown_ver = sim.offer_ver
	var level := sim.offer_kind == "level"
	var n := sim.offer.size()
	var sub := Lang.t("选择一项强化,品质决定强度") if level else Lang.t("选择一件装备")
	if banish_mode:
		sub = Lang.t("放逐:点一张卡把它移出本局")
	if not port:
		if level:
			UIArt.art(st, "overlay/title_banner.png", R2(659, 15, 602, 78))
			UIArt.text(st, Lang.t("等级 %d") % sim.level, R2(847, 30, 226, 46), 34)
			UIArt.text(st, Lang.t("升级!"), R2(716, 95, 488, 101), 84, UIArt.GOLD)
		else:
			UIArt.art(st, "overlay/chest_header.png", R2(568, 0, 796, 213))
			UIArt.text(st, Lang.t("宝箱"), R2(742, 132, 438, 73), 50, UIArt.GOLD)
		UIArt.art(st, "overlay/subtitle_ribbon.png", R2(649, 203, 622, 61) if level else R2(649, 214, 622, 61))
		UIArt.text(st, sub, R2(712, 213, 496, 39) if level else R2(712, 224, 496, 39), 30)
		var cw := 421.0 if n <= 3 else minf(421.0, (1800.0 - 30.0 * (n - 1)) / n)
		var ch := cw * (609.0 / 421.0 if level else 617.0 / 425.0)
		var x0 := 960.0 - (cw * n + 40.0 * (n - 1)) / 2.0
		for i in n:
			var c: Dictionary = sim.offer[i]
			_card(st, c, i, R2(x0 + (cw + 40.0) * i, 278 + (609.0 - ch) / 2.0, cw, ch), false)
		_offer_tools(st, [R2(746, 906, 354, 126), R2(1101, 906, 367, 126), R2(1479, 906, 386, 126)], 34)
		_offer_slots(st, R2(76, 907, 647, 127))
		return
	UIArt.art(st, "overlay/title_banner.png", R2(240, 30, 600, 116))
	UIArt.text(st, Lang.t("等级 %d") % sim.level if level else Lang.t("宝箱"), R2(430, 66, 220, 48), 34)
	UIArt.text(st, Lang.t("升级!") if level else Lang.t("宝箱"), R2(282, 170, 516, 130), 90, UIArt.GOLD)
	UIArt.art(st, "overlay/subtitle_ribbon.png", R2(215, 313, 655, 91))
	UIArt.text(st, sub, R2(300, 330, 480, 54), 34)
	var hh := 332.0 if n <= 3 else minf(332.0, (1160.0 - 14.0 * (n - 1)) / n)
	var cwide := hh * (980.0 / 332.0)
	for i in n:
		_card(st, sim.offer[i], i, R2(540.0 - cwide / 2.0, 470 + (hh + 14.0) * i, cwide, hh), true)
	_offer_slots(st, R2(169, 1550, 743, 126))
	_offer_tools(st, [R2(34, 1716, 319, 156), R2(375, 1719, 321, 153), R2(717, 1719, 321, 153)], 34)

static func R2(x: float, y: float, w: float, h: float) -> Rect2:
	return Rect2(x, y, w, h)

## 选卡下方:当前 6 个技能(升级)或 6 件装备(宝箱)。
func _offer_slots(st: Control, r: Rect2) -> void:
	UIArt.art(st, "overlay/row_frame.png", r)
	var cell := r.size.y * 0.72
	var gap := (r.size.x * 0.9 - cell * 6) / 5.0
	for i in 6:
		var cr := Rect2(r.position + Vector2(r.size.x * 0.05 + (cell + gap) * i, r.size.y * 0.14), Vector2(cell, cell))
		if sim.offer_kind == "level":
			if i < sim.slots.size():
				UIArt.art(st, "icons/skills/%s.png" % sim.slots[i], cr.grow(-cell * 0.12))
				UIArt.art(st, "hud/skill_slot.png", cr)
			else:
				UIArt.art(st, "hud/skill_slot_empty.png", cr)
		else:
			var slot: String = GearData.SLOTS[i]
			if sim.gear.has(slot):
				UIArt.art(st, "hud/gear_slot_%s.png" % UIArt.q_suffix(int(sim.gear[slot].q)), cr)
				UIArt.art(st, "icons/items/%s.png" % sim.gear[slot].type, cr.grow(-cell * 0.14))
			else:
				UIArt.art(st, "hud/gear_slot_empty.png", cr)
				var ic := UIArt.art(st, "icons/common/slot_%s.png" % slot, cr.grow(-cell * 0.22))
				ic.modulate = Color(1, 1, 1, 0.35)

## 重掷 / 放逐 / 跳过 三个按钮。
func _offer_tools(st: Control, rs: Array, fs: int) -> void:
	if sim.can_ad_reroll() and Ads.available("reroll"):
		_offered("reroll:%d" % sim.offer_ver, "reroll")
	if _ad_reroll_on():
		_tool_btn(st, "overlay/btn_green.png", rs[0], "R", Lang.t("重掷 · 看广告 %d") % sim.ad_rerolls, do_reroll, false, fs)
	else:
		var price := sim.reroll_price()
		var rr := Lang.t("重掷 · 免费 %d") % sim.rerolls if price == 0 else Lang.t("重掷 · %d 金币") % price
		_tool_btn(st, "overlay/btn_green.png", rs[0], "R", rr, do_reroll, price > sim.gold, fs)
	if sim.offer_kind == "level" and sim.banishes > 0:
		_tool_btn(st, "overlay/btn_purple.png", rs[1], "X", Lang.t("放逐 · 剩 %d") % sim.banishes, func():
			banish_mode = not banish_mode
			show_offer(), false, fs)
	if sim.offer_kind == "level" and sim.can_skip:
		_tool_btn(st, "overlay/btn_orange.png", rs[2], "", Lang.t("跳过 · +%d 金币") % (10 + sim.level), func(): sim.skip(), false, fs)

func _tool_btn(st: Control, art: String, r: Rect2, key: String, label: String, cb: Callable, disabled: bool, fs: int) -> void:
	var tr := Rect2(r.position + r.size * Vector2(0.3, 0.3), r.size * Vector2(0.62, 0.4))
	var nodes := UIArt.button(st, "overlay/btn_disabled.png" if disabled else art, r, label, tr, cb, fs, disabled)
	if key != "" and not port:
		var kr := Rect2(r.position + r.size * Vector2(0.1, 0.26), Vector2(r.size.y * 0.48, r.size.y * 0.48))
		nodes.append(UIArt.art(st, "overlay/key_cap.png", kr))
		nodes.append(UIArt.text(st, key, kr.grow(-kr.size.x * 0.15), 30))

func pick(i: int) -> void:
	if sim.state != "choose":
		return
	if banish_mode:
		banish_mode = false
		sim.banish(i)
		show_offer()
		return
	sim.choose(i)

func do_reroll() -> void:
	if _ad_reroll_on():
		Ads.show_rewarded("reroll", _ad_reroll_done)
		return
	if sim.reroll():
		show_offer()

## 免费重掷用完、本局还有广告重掷、广告已就绪:重掷钮改成看广告(没就绪时照旧花金币)。
func _ad_reroll_on() -> bool:
	return sim.can_ad_reroll() and Ads.can_show("reroll")

func _offered(key: String, placement: String) -> void:
	if not _ad_offer_logged.has(key):
		_ad_offer_logged[key] = true
		Ads.offered(placement)

## 倒下(Sim 状态 down):看广告满血复活,或放弃进结算。每局一次。
func show_down() -> void:
	var st := _open("down", 0.7)
	var cw := 1080.0 if port else 1920.0
	var cy := 960.0 if port else 540.0
	UIArt.art(st, "overlay/result_banner_lose.png", R2(cw / 2.0 - 450, cy - 380, 900, 236))
	UIArt.text(st, Lang.t("倒下了"), R2(cw / 2.0 - 220, cy - 330, 440, 110), 80, Color("ffb0a0"))
	var pw := minf(cw - 80, 1100.0)
	UIArt.art(st, "hud/panel_dark.png", R2(cw / 2.0 - pw / 2.0, cy - 130, pw, 260))
	UIArt.art(st, "icons/common/heart.png", R2(cw / 2.0 - pw / 2.0 + 50, cy - 75, 150, 150))
	UIArt.text(st, Lang.t("看一段广告,满血复活并震退周围的怪物。每局一次。"), R2(cw / 2.0 - pw / 2.0 + 230, cy - 110, pw - 280, 220), 32, UIArt.TEXT, HORIZONTAL_ALIGNMENT_CENTER, true)
	var ok := Ads.can_show("revive")
	var bw := minf(440.0, (cw - 120) / 2.0)
	var a := R2(cw / 2.0 - bw - 20, cy + 170, bw, 110)
	var b := R2(cw / 2.0 + 20, cy + 170, bw, 110)
	UIArt.button(st, "overlay/btn_green.png", a, Lang.t("看广告复活") if ok else Lang.t("广告加载中"), a.grow_individual(-bw * 0.16, -26, -bw * 0.16, -34), _watch_revive, 40, not ok)
	UIArt.button(st, "overlay/btn_red.png", b, Lang.t("放弃"), b.grow_individual(-bw * 0.2, -26, -bw * 0.2, -34), func(): sim.give_up(), 40)
	_offered("revive", "revive")

func _watch_revive() -> void:
	Ads.show_rewarded("revive", _revive_done)

func _revive_done(earned: bool) -> void:
	if earned and sim.state == "down":
		sim.ad_revive_now()
		Ads.granted("revive")
		close_modal()
	elif sim.state == "down":
		show_down()

func _watch_double() -> void:
	Ads.show_rewarded("double_crystals", _double_done)

func _double_done(earned: bool) -> void:
	if earned and not crystals_doubled:
		crystals_doubled = true
		main.add_crystals(int(res_cache.crystals))
		Ads.granted("double_crystals")
	if modal_kind == "result":
		_result_page(res_cache, summary_cache)

func _ad_reroll_done(earned: bool) -> void:
	if earned and sim.ad_reroll():
		Ads.granted("reroll")
		show_offer()

## 暂停:左侧技能行(名字、等级、各分支阶数)、右侧装备与本局数据、底部按钮(U4)。
func show_pause() -> void:
	paused = true
	var st := _open("pause", 0.75)
	var cw := 1080.0 if port else 1920.0
	var pr := R2(111, 24, 1711, 1033) if not port else R2(10, 60, 1060, 1800)
	UIArt.art(st, "overlay/panel_large.png", pr)
	UIArt.text(st, Lang.t("暂停 · 技能树"), R2(cw / 2.0 - 220, pr.position.y + 32, 440, 62), 44, UIArt.GOLD)
	var rows_x := 147.0 if not port else 40.0
	var rows_w := 1092.0 if not port else 1000.0
	var y := 150.0 if not port else 190.0
	var rh := 124.0
	for id in sim.slots:
		var sd: Dictionary = sim.skills[id]
		var r := R2(rows_x, y, rows_w, rh)
		UIArt.art(st, "overlay/row_frame.png", r)
		UIArt.art(st, "icons/skills/%s.png" % id, R2(r.position.x + 38, y + 22, 80, 80))
		UIArt.text(st, SkillData.SKILLS[id].name, R2(r.position.x + 140, y + 16, 210, 44), 32, UIArt.GOLD if sd.legend else UIArt.TEXT, HORIZONTAL_ALIGNMENT_LEFT)
		UIArt.text(st, "Lv %d%s" % [sim.skill_level(id), Lang.t(" · 质变") if sd.legend else ""], R2(r.position.x + 140, y + 64, 210, 38), 26, UIArt.DIM, HORIZONTAL_ALIGNMENT_LEFT)
		var bx := r.position.x + 360
		var bs: Array = SkillData.branches_of(id)
		var bw := minf(150.0, (r.end.x - 40 - bx) / maxf(1, bs.size()))
		for j in bs.size():
			var b: Dictionary = bs[j]
			var t := int(sd.tiers.get(b.id, 0))
			var cr := R2(bx + bw * j, y + 26, bw - 6, 44)
			UIArt.art(st, "overlay/branch_chip.png", cr)
			UIArt.text(st, b.name, cr.grow_individual(-12, -4, -12, -4), 22, UIArt.TEXT if t > 0 else UIArt.DIM)
			var pips := mini(int(b.max), 5)
			for pp in pips:
				UIArt.art(st, "overlay/pip_on.png" if pp < t else "overlay/pip_off.png", R2(cr.position.x + cr.size.x / 2.0 - pips * 9.0 + pp * 18.0, y + 78, 14, 14))
		y += rh + 4
	# 装备与数据
	var ex := 1247.0 if not port else 40.0
	var ey := 149.0 if not port else y + 10.0
	var ew := 521.0 if not port else 1000.0
	var eh := 749.0 if not port else 560.0
	UIArt.art(st, "hud/panel_dark.png", R2(ex, ey, ew, eh))
	var cols := 2 if not port else 3
	var gw := (ew - 60) / cols
	for i in 6:
		var slot: String = GearData.SLOTS[i]
		var gx := ex + 30 + gw * (i % cols)
		var gy := ey + 26 + 128 * (i / cols)
		var cr := R2(gx, gy, 108, 108)
		if sim.gear.has(slot):
			var g: Dictionary = sim.gear[slot]
			UIArt.art(st, "hud/gear_slot_%s.png" % UIArt.q_suffix(int(g.q)), cr)
			UIArt.art(st, "icons/items/%s.png" % g.type, cr.grow(-15))
			UIArt.text(st, GearData.name_of(g.type), R2(gx + 116, gy + 16, gw - 124, 40), 24, UIArt.TEXT, HORIZONTAL_ALIGNMENT_LEFT, false, 14)
			UIArt.text(st, Lang.t("%d 阶") % int(g.rank), R2(gx + 116, gy + 56, gw - 124, 36), 22, UIArt.DIM, HORIZONTAL_ALIGNMENT_LEFT)
		else:
			UIArt.art(st, "hud/gear_slot_empty.png", cr)
			UIArt.text(st, GearData.SLOT_NAMES[slot], R2(gx + 116, gy + 34, gw - 124, 40), 24, UIArt.DIM, HORIZONTAL_ALIGNMENT_LEFT)
	var info := [[Lang.t("难度"), WorldData.DIFFICULTY[sim.diff].name], [Lang.t("等级"), str(sim.level)], [Lang.t("击杀"), str(sim.kills)], [Lang.t("金币"), str(sim.gold)]]
	if not sim.affixes.is_empty():
		info.append([Lang.t("词缀"), Lang.t("、").join(sim.affixes.map(func(a): return WorldData.AFFIXES[a].name))])
	var iy := ey + 26 + 128 * (6 / cols) + 10
	for row in info:
		UIArt.text(st, row[0], R2(ex + 40, iy, ew * 0.4, 40), 26, UIArt.DIM, HORIZONTAL_ALIGNMENT_LEFT)
		UIArt.text(st, row[1], R2(ex + ew * 0.42, iy, ew * 0.54, 40), 26, UIArt.TEXT, HORIZONTAL_ALIGNMENT_RIGHT, false, 14)
		iy += 44
	# 按钮
	var by := 915.0 if not port else 1730.0
	var go_r := R2(185, by, 560, 104) if not port else R2(40, by, 490, 104)
	var quit_r := R2(1180, by, 560, 104) if not port else R2(550, by, 490, 104)
	UIArt.button(st, "overlay/btn_green.png", go_r, Lang.t("继续 (Esc)"), go_r.grow_individual(-go_r.size.x * 0.2, -go_r.size.y * 0.24, -go_r.size.x * 0.2, -go_r.size.y * 0.3), resume, 38)
	UIArt.button(st, "overlay/btn_red.png", quit_r, Lang.t("放弃本局"), quit_r.grow_individual(-quit_r.size.x * 0.2, -quit_r.size.y * 0.24, -quit_r.size.x * 0.2, -quit_r.size.y * 0.3), func():
		resume()
		sim.finish(), 38)

func resume() -> void:
	paused = false
	close_modal()

func show_won() -> void:
	var st := _open("won", 0.7)
	var cw := 1080.0 if port else 1920.0
	var cy := 960.0 if port else 540.0
	UIArt.art(st, "overlay/result_banner.png", R2(cw / 2.0 - 450, cy - 380, 900, 236))
	UIArt.text(st, Lang.t("胜利!"), R2(cw / 2.0 - 220, cy - 330, 440, 110), 80, UIArt.GOLD)
	var pw := minf(cw - 80, 1100.0)
	UIArt.art(st, "hud/panel_dark.png", R2(cw / 2.0 - pw / 2.0, cy - 130, pw, 260))
	UIArt.text(st, Lang.t("胜利!终焉首领倒下了"), R2(cw / 2.0 - pw / 2.0 + 50, cy - 110, pw - 100, 60), 40, UIArt.GOLD)
	UIArt.text(st, Lang.t("可以继续无尽模式(首领每分钟一只,越来越强),也可以现在结算。"), R2(cw / 2.0 - pw / 2.0 + 50, cy - 40, pw - 100, 140), 30, UIArt.TEXT, HORIZONTAL_ALIGNMENT_CENTER, true)
	var bw := minf(440.0, (cw - 120) / 2.0)
	var a := R2(cw / 2.0 - bw - 20, cy + 170, bw, 110)
	var b := R2(cw / 2.0 + 20, cy + 170, bw, 110)
	UIArt.button(st, "overlay/btn_purple.png", a, Lang.t("继续无尽"), a.grow_individual(-bw * 0.2, -26, -bw * 0.2, -34), func():
		sim.continue_endless()
		close_modal(), 40)
	UIArt.button(st, "overlay/btn_orange.png", b, Lang.t("结算"), b.grow_individual(-bw * 0.2, -26, -bw * 0.2, -34), func(): sim.finish(), 40)

func show_result() -> void:
	res_cache = sim.results()
	summary_cache = main.record_results(res_cache)
	_result_page(res_cache, summary_cache)

## 结算(U5):横幅、法师立绘、左列统计行、右列天赋经验/雾晶/掉落与新成就、底部两个按钮。
func _result_page(res: Dictionary, summary: Dictionary) -> void:
	var st := _open("result", 0.8)
	var won: bool = res.won
	var cw := 1080.0 if port else 1920.0
	var top := 0.0 if not port else 60.0
	if not port:
		UIArt.art(st, "overlay/panel_large.png", R2(145, 132, 1635, 843))
		UIArt.art(st, "overlay/mage_victory.png", R2(59, 240, 602, 631))
	else:
		UIArt.art(st, "overlay/panel_large.png", R2(10, 150, 1060, 1740))
	UIArt.art(st, "overlay/result_banner.png" if won else "overlay/result_banner_lose.png", R2(cw / 2.0 - 504, top, 1008, 264))
	UIArt.text(st, Lang.t("胜利") if won else Lang.t("倒下了"), R2(cw / 2.0 - 170, top + 70, 340, 118), 84, UIArt.GOLD if won else Color("ffb0a0"))
	UIArt.text(st, "%s · %s" % [WorldData.MAPS[res.map].name, WorldData.DIFFICULTY[res.diff].name], R2(cw / 2.0 - 230, top + 206, 460, 40), 30)
	if not port:
		UIArt.art(st, "hud/panel_header.png", R2(178, 784, 495, 75))
		UIArt.text(st, Lang.t("烬语法师 Lv %d") % int(res.level), R2(250, 800, 350, 45), 34)
	var rows := [
		[Lang.t("存活时间"), UIKit.mmss(res.time)], [Lang.t("等级"), str(res.level)], [Lang.t("击杀"), str(res.kills)],
		[Lang.t("精英击杀"), str(res.elites)], [Lang.t("巢穴首领"), str(res.lairs)], [Lang.t("定时首领"), str(res.timed)],
		[Lang.t("获得金币"), str(res.gold)], [Lang.t("开启宝箱"), str(res.chests)], [Lang.t("承受伤害"), num(float(res.taken))],
	]
	var sx := 682.0 if not port else 40.0
	var sy := 294.0 if not port else 300.0
	var sw := 512.0 if not port else 1000.0
	for i in rows.size():
		var r := R2(sx, sy + 54 * i, sw, 50)
		UIArt.art(st, "overlay/stat_row.png", r)
		UIArt.text(st, rows[i][0], R2(sx + 60, r.position.y + 8, sw * 0.55, 34), 26, UIArt.TEXT, HORIZONTAL_ALIGNMENT_LEFT)
		UIArt.text(st, rows[i][1], R2(sx + sw * 0.6, r.position.y + 8, sw * 0.35, 34), 28, UIArt.TEXT, HORIZONTAL_ALIGNMENT_RIGHT)
	# 右列
	var rx := 1213.0 if not port else 40.0
	var ry := 281.0 if not port else sy + 54 * rows.size() + 20
	var rw := 512.0 if not port else 1000.0
	UIArt.art(st, "hud/panel_header.png", R2(rx, ry, rw, 71))
	UIArt.text(st, Lang.t("天赋经验 +%d") % int(res.talent_xp), R2(rx + 60, ry + 16, rw - 120, 41), 34, UIArt.GOLD)
	var yy := ry + 80
	for kk in res.talent_parts:
		if int(res.talent_parts[kk]) > 0:
			UIArt.text(st, "%s +%d" % [kk, res.talent_parts[kk]], R2(rx + 70, yy, rw - 140, 34), 26, UIArt.TEXT, HORIZONTAL_ALIGNMENT_LEFT)
			yy += 38
	yy = maxf(yy, ry + 200) + 8
	UIArt.art(st, "hud/panel_header.png", R2(rx + 20, yy, rw - 40, 64))
	UIArt.art(st, "menu/ico_crystal.png", R2(rx + 70, yy + 6, 50, 52))
	UIArt.text(st, Lang.t("雾晶 +%d") % int(res.crystals) + (" (×2)" if crystals_doubled else ""), R2(rx + 130, yy + 14, rw - 220, 38), 32, UIArt.GOLD if crystals_doubled else UIArt.TEXT)
	yy += 76
	var gh := 210.0 if not port else 180.0
	UIArt.art(st, "hud/panel_dark.png", R2(rx, yy, rw, gh))
	UIArt.text(st, Lang.t("获得装备"), R2(rx + 60, yy + 10, rw - 120, 40), 28, UIArt.GOLD)
	if res.keep.is_empty():
		UIArt.text(st, Lang.t("无"), R2(rx + 60, yy + 70, rw - 120, 60), 28, UIArt.DIM)
	for i in mini(res.keep.size(), 3):
		var it: Dictionary = res.keep[i]
		var cr := R2(rx + 40 + 150 * i, yy + 60, 120, 120)
		UIArt.art(st, "menu/item_frame_%s.png" % UIArt.q_suffix(int(it.q)), cr)
		UIArt.art(st, UIArt.keep_icon(it), cr.grow(-14))
	yy += gh + 10
	var extra: Array = []
	if int(summary.get("points", 0)) > 0:
		extra.append(Lang.t("获得天赋点 %d!") % summary.points)
	for a in summary.get("achievements", []):
		extra.append(Lang.t("新成就:") + a)
	var limit := 975.0 - 110.0 if not port else 1700.0
	for t in extra:
		if yy + 40 > limit:
			break
		UIArt.text(st, t, R2(rx, yy, rw, 38), 28, UIArt.GOLD)
		yy += 42
	var by := 871.0 if not port else 1740.0
	var a := R2(494, by, 454, 125) if not port else R2(40, by, 490, 125)
	var b := R2(982, by, 457, 125) if not port else R2(550, by, 490, 125)
	var dbl := Ads.available("double_crystals") and not crystals_doubled and int(res.crystals) > 0
	if dbl:
		# 三个钮:再来一次 / 雾晶翻倍(广告)/ 主菜单
		a = R2(330, by, 420, 125) if not port else R2(30, by, 330, 125)
		var c := R2(750, by, 420, 125) if not port else R2(375, by, 330, 125)
		b = R2(1170, by, 420, 125) if not port else R2(720, by, 330, 125)
		var ok := Ads.can_show("double_crystals")
		UIArt.button(st, "overlay/btn_purple.png", c, Lang.t("雾晶 ×2 · 广告") if ok else Lang.t("广告加载中"), c.grow_individual(-c.size.x * 0.14, -30, -c.size.x * 0.14, -40), _watch_double, 40, not ok)
		_offered("double_crystals", "double_crystals")
	UIArt.button(st, "overlay/btn_green.png", a, Lang.t("再来一次"), a.grow_individual(-a.size.x * 0.22, -30, -a.size.x * 0.22, -40), func(): main.start_battle(res.map, res.diff), 42)
	UIArt.button(st, "overlay/btn_blue.png", b, Lang.t("主菜单"), b.grow_individual(-b.size.x * 0.22, -30, -b.size.x * 0.22, -40), func(): main.show_menu("home"), 42)

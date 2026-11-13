class_name Hud
extends Control
## 战斗界面:血条、经验、计时、小地图、技能栏、装备栏、闪现钮、屏幕边缘箭头、横幅;
## 以及选卡、暂停(技能树)、胜利、结算弹层(玩法文档 §8、§13.9)。

signal finished(res: Dictionary)

var main: Node
var view: BattleView
var sim: Sim
var font: Font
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
var k := 1.0                     # 界面放大倍数(UIKit.ui_scale),所在 CanvasLayer 按它缩放

func _ready() -> void:
	font = ThemeDB.fallback_font
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fit()

## 挂在 CanvasLayer 下,锚点不起作用:自己跟视口大小,并按放大倍数缩放图层。
func _fit() -> void:
	var vs := get_viewport().get_visible_rect().size
	k = UIKit.ui_scale(vs)
	var layer := get_parent() as CanvasLayer
	if layer != null:
		layer.scale = Vector2(k, k)
	size = vs / k
	if modal != null:
		modal.size = size

## 视口坐标(触摸事件)→ 界面坐标。
func to_ui(p: Vector2) -> Vector2:
	return p / k

func portrait() -> bool:
	return size.y > size.x

# ------------------------------------------------------------------ 每帧
func sync(delta: float) -> void:
	if size * k != get_viewport().get_visible_rect().size:
		_fit()
	while not sim.announce.is_empty():
		banners.append([sim.announce.pop_front(), 3.0])
	for b in banners:
		b[1] -= delta
	banners = banners.filter(func(b): return b[1] > 0.0)
	if banners.size() > 3:           # 同时最多 3 条,旧的先走,免得盖住战场
		banners = banners.slice(banners.size() - 3)
	if sim.state == "choose" and (modal_kind != "offer" or shown_ver != sim.offer_ver):
		show_offer()
	elif sim.state == "won" and modal_kind != "won":
		show_won()
	elif (sim.state == "lost" or sim.state == "done") and modal_kind != "result":
		show_result()
	elif sim.state == "play" and modal_kind in ["offer", "won"]:
		close_modal()
	queue_redraw()

## p 是锚点:左对齐时为起点,居中时为中点,右对齐时为右端(基线高度)。
## Two-letter stand-in for a skill icon until the art lands (Chinese keeps
## the first two characters of the name).
const SHORT := {"fireball": "FB", "pyroblast": "PY", "flameshock": "FS", "firerain": "FR",
	"frostbolt": "FT", "nova": "FN", "blizzard": "BZ", "barrier": "IB", "missiles": "AM",
	"arcblast": "AB", "starfall": "SF", "mirror": "MI", "starwell": "SW"}

func _short(id: String, name: String) -> String:
	return name.substr(0, 2) if Lang.is_zh() else SHORT.get(id, name.substr(0, 2))

func _text(p: Vector2, s: String, size: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	size = maxi(size, UIKit.MIN_FONT)
	Lang.check(s)
	if align != HORIZONTAL_ALIGNMENT_LEFT:
		var tw := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		p.x -= tw / 2.0 if align == HORIZONTAL_ALIGNMENT_CENTER else tw
	draw_string_outline(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 5, Color(0, 0, 0, 0.85))
	draw_string(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)

func skill_slot_rect(i: int) -> Rect2:
	var n := 6
	var sz := 64.0 if not portrait() else 56.0
	var gap := 8.0
	var total := n * sz + (n - 1) * gap
	var x0 := (size.x - total) / 2.0
	var y := size.y - sz - 14.0
	return Rect2(Vector2(x0 + i * (sz + gap), y), Vector2(sz, sz))

## 底部技能栏与装备栏的最高点。
func bars_top() -> float:
	var y := skill_slot_rect(0).position.y
	if portrait():
		y -= 34.0 + 10.0
	return y

func dash_center() -> Vector2:
	if portrait():
		return Vector2(size.x - 70.0, bars_top() - 70.0)   # 竖屏技能栏占满底边,闪现放到栏上方
	return Vector2(size.x - 80.0, size.y - 90.0)

func pause_rect() -> Rect2:
	return Rect2(Vector2(size.x - 64.0, 200.0 if not portrait() else 210.0), Vector2(52, 52))

func _draw() -> void:
	if sim == null:
		return
	var w := size.x
	# 经验条
	draw_rect(Rect2(0, 0, w, 12), Color(0, 0, 0, 0.6))
	draw_rect(Rect2(0, 0, w * float(sim.xp) / maxf(1.0, sim.xp_need), 12), Color("6fd3ff"))
	_text(Vector2(12, 36), "Lv %d" % sim.level, 22, UIKit.GOLD)
	# 生命 + 护盾
	var hb := Rect2(12, 46, 260 if not portrait() else 220, 20)
	draw_rect(hb.grow(2), Color(0, 0, 0, 0.7))
	draw_rect(Rect2(hb.position, Vector2(hb.size.x * sim.php / sim.pmax, hb.size.y)), Color("e84a5f"))
	if sim.shield > 0.0:
		draw_rect(Rect2(hb.position, Vector2(hb.size.x * minf(1.0, sim.shield / sim.pmax), 6)), Color(0.85, 0.95, 1.0))
	_text(hb.position + Vector2(8, 16), "%d / %d" % [int(sim.php), int(sim.pmax)], 15, Color.WHITE)
	_text(Vector2(12, 92), Lang.t("金币 %d") % sim.gold, 20, UIKit.GOLD)
	# 计时与下一首领
	var cx := w / 2.0
	_text(Vector2(cx, 44), UIKit.mmss(sim.time), 30, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	if not sim.bosses_alive.is_empty():
		var e: Sim.Enemy = sim.bosses_alive[0]
		var bw := clampf(w - 600.0, 200.0, 420.0) if not portrait() else w - 330.0   # 横屏让开左上血条与右上小地图
		var r := Rect2(cx - bw / 2.0, 54 if not portrait() else 118, bw, 14)
		draw_rect(r.grow(2), Color(0, 0, 0, 0.7))
		draw_rect(Rect2(r.position, Vector2(bw * e.hp / e.maxhp, 14)), Color("ffb347") if not e.boss.enraged else Color("ff5a3d"))
		_text(Vector2(cx, r.end.y + 22), e.name + (Lang.t(" · 狂暴") if e.boss.enraged else ""), 18, Color("ffd0a0"), HORIZONTAL_ALIGNMENT_CENTER)
	elif sim.timed_i < 4 or sim.endless:
		_text(Vector2(cx, 70), Lang.t("首领 %s") % UIKit.mmss(maxf(0.0, sim.next_timed - sim.time)), 17, UIKit.DIM, HORIZONTAL_ALIGNMENT_CENTER)
	if sim.endless:
		_text(Vector2(cx, 112), Lang.t("无尽模式"), 16, Color("c9a2ff"), HORIZONTAL_ALIGNMENT_CENTER)
	_draw_minimap()
	_draw_arrows()
	_draw_skills()
	_draw_gear()
	_draw_dash()
	# 暂停钮
	var pr := pause_rect()
	draw_rect(pr, Color(0, 0, 0, 0.45))
	draw_rect(Rect2(pr.position + Vector2(16, 12), Vector2(7, 28)), Color.WHITE)
	draw_rect(Rect2(pr.position + Vector2(29, 12), Vector2(7, 28)), Color.WHITE)
	# 横幅
	var y := 150.0 if not portrait() else 200.0
	for b in banners:
		var a := clampf(b[1], 0.0, 1.0)
		_text(Vector2(cx, y), b[0], 24, Color(1, 0.95, 0.75, a), HORIZONTAL_ALIGNMENT_CENTER)
		y += 32.0
	# 摇杆
	if joy_on:
		draw_circle(joy_origin, 70.0, Color(1, 1, 1, 0.12))
		draw_arc(joy_origin, 70.0, 0, TAU, 40, Color(1, 1, 1, 0.4), 3.0)
		draw_circle(joy_origin + joy_vec * 70.0, 28.0, Color(1, 1, 1, 0.45))

func _draw_minimap() -> void:
	var r := 70.0
	var c := Vector2(size.x - r - 14.0, r + 24.0)
	draw_circle(c, r + 3.0, Color(0, 0, 0, 0.7))
	draw_circle(c, r, Color(0.16, 0.2, 0.18, 0.85))
	var k := r / 2600.0
	var to := func(p: Vector2) -> Vector2:
		var d := (p - sim.ppos) * k
		return c + d.limit_length(r - 4.0)
	for l in sim.lairs:
		var col := Color("8fe388") if sim.level >= sim.lair_rec_level(l) else Color("ff6b6b")
		if l.boss.is_empty():
			col = Color(0.5, 0.5, 0.5)
		var p: Vector2 = to.call(l.pos)
		draw_circle(p, 6.0, col)
		draw_circle(p + Vector2(-2, -1), 1.5, Color.BLACK)
		draw_circle(p + Vector2(2, -1), 1.5, Color.BLACK)
	for ch in sim.chests:
		draw_rect(Rect2(to.call(ch.pos) - Vector2(4, 3), Vector2(8, 6)), UIKit.GOLD)
	for g in sim.pickups:
		if g.kind == "magnet":
			draw_circle(to.call(g.pos), 3.0, Color("6fd3ff"))
	for e in sim.bosses_alive:
		draw_circle(to.call(e.pos), 6.0, Color("ffb347"))
	draw_circle(c, 4.0, Color.WHITE)

## 屏幕边缘箭头:宝箱与最近的巢穴。
func _draw_arrows() -> void:
	var targets: Array = []
	for ch in sim.chests:
		targets.append([ch.pos, UIKit.GOLD])
	var best: Sim.Lair = null
	for l in sim.lairs:
		if not l.boss.is_empty() and (best == null or l.pos.distance_to(sim.ppos) < best.pos.distance_to(sim.ppos)):
			best = l
	if best != null:
		targets.append([best.pos, Color("ff8a8a") if sim.level < sim.lair_rec_level(best) else Color("8fe388")])
	for e in sim.bosses_alive:
		targets.append([e.pos, Color("ffb347")])
	var rect := Rect2(Vector2(40, 130), size - Vector2(80, 230))
	for t in targets:
		var s := view.world_to_screen(t[0])
		if rect.has_point(s):
			continue
		var c := size / 2.0
		var d: Vector2 = (s - c).normalized()
		var p := c
		for i in 60:
			p += d * 20.0
			if not rect.has_point(p):
				break
		var tip := p
		var pts := PackedVector2Array([tip, tip - d.rotated(0.5) * 22.0, tip - d.rotated(-0.5) * 22.0])
		draw_colored_polygon(pts, t[1])

func _draw_skills() -> void:
	for i in 6:
		var r := skill_slot_rect(i)
		draw_rect(r, Color(0, 0, 0, 0.6))
		if i >= sim.slots.size():
			draw_rect(r, Color(1, 1, 1, 0.15), false, 2.0)
			continue
		var id: String = sim.slots[i]
		var s: Dictionary = SkillData.SKILLS[id]
		var col: Color = SkillData.SCHOOLS[s.school].color
		draw_rect(r.grow(-3), col.darkened(0.45))
		_text(r.position + Vector2(r.size.x / 2.0, r.size.y / 2.0 + 8), _short(id, s.name), 20, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
		var cd: float = sim.skills[id].cd
		var full := sim.sk_cd(id)
		if cd > 0.0 and full > 0.0:
			var k := clampf(cd / full, 0.0, 1.0)
			draw_rect(Rect2(r.position, Vector2(r.size.x, r.size.y * k)), Color(0, 0, 0, 0.55))
		draw_rect(r, UIKit.GOLD if sim.skills[id].legend else col, false, 3.0)
		_text(r.position + Vector2(r.size.x - 4, r.size.y - 4), str(sim.skill_level(id)), 16, UIKit.GOLD, HORIZONTAL_ALIGNMENT_RIGHT)

func _draw_gear() -> void:
	var sz := 34.0
	var base: Vector2
	if portrait():
		base = skill_slot_rect(0).position - Vector2(0, sz + 10.0)
	else:
		base = Vector2(14, size.y - sz - 14.0)
	for i in GearData.SLOTS.size():
		var slot: String = GearData.SLOTS[i]
		var r := Rect2(base + Vector2(i * (sz + 6.0), 0), Vector2(sz, sz))
		draw_rect(r, Color(0, 0, 0, 0.55))
		if sim.gear.has(slot):
			var g: Dictionary = sim.gear[slot]
			draw_rect(r, UIKit.q_color(int(g.q)), false, 3.0)
			_text(r.position + Vector2(sz / 2.0, 23), GearData.SLOT_NAMES[slot].substr(0, 1 if Lang.is_zh() else 2), 16, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
			if int(g.rank) > 1:
				_text(r.position + Vector2(sz - 2, sz - 2), str(g.rank), 14, UIKit.GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
		else:
			draw_rect(r, Color(1, 1, 1, 0.12), false, 2.0)

func _draw_dash() -> void:
	var c := dash_center()
	draw_circle(c, 46.0, Color(0, 0, 0, 0.5))
	draw_circle(c, 40.0, Color("7a5cc9") if sim.dash_cd <= 0.0 else Color(0.25, 0.22, 0.32))
	if sim.dash_cd > 0.0:
		var k := sim.dash_cd / sim.dash_max
		draw_arc(c, 43.0, -PI / 2, -PI / 2 + TAU * (1.0 - k), 40, Color.WHITE, 4.0)
	_text(c + Vector2(0, 8), Lang.t("闪现"), 18, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)

# ------------------------------------------------------------------ 弹层
func close_modal() -> void:
	if modal != null:
		modal.queue_free()
	modal = null
	modal_kind = ""
	banish_mode = false

func _open(kind: String, dim := 0.6) -> VBoxContainer:
	close_modal()
	modal_kind = kind
	var root := Control.new()
	root.size = size
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)
	modal = root
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, dim)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center.custom_minimum_size = size
	scroll.add_child(center)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(box)
	return box

func _card(c: Dictionary, idx: int) -> Button:
	var info := sim.card_text(c)
	var q := int(c.get("q", 0))
	var col := UIKit.q_color(q)
	var legend: bool = c.kind == "legend" or GearData.LEGENDS.has(c.get("type", ""))
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	var n := sim.offer.size()
	var wide := minf(250.0, (size.x - 40.0 - 14.0 * (n - 1)) / n) if not portrait() else minf(560.0, size.x - 60.0)
	b.custom_minimum_size = Vector2(wide, 230 if not portrait() else 150)
	b.add_theme_stylebox_override("normal", UIKit.sb(Color(0.12, 0.14, 0.2), col, 5 if legend else 3, 16))
	b.add_theme_stylebox_override("hover", UIKit.sb(Color(0.18, 0.21, 0.29), col.lightened(0.3), 5 if legend else 3, 16))
	b.add_theme_stylebox_override("pressed", UIKit.sb(Color(0.1, 0.12, 0.16), col, 3, 16))
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 14
	v.offset_right = -14
	v.offset_top = 10
	v.offset_bottom = -10
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	var top := UIKit.label("%d · %s" % [idx + 1, SkillData.QUALITY_NAMES[q]], 15, col)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(top)
	var t := UIKit.label(info.title, 24, Color.WHITE)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(t)
	var sub := UIKit.label(info.sub, 16, UIKit.GOLD if legend else UIKit.DIM)
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(sub)
	for line in info.lines:
		var l := UIKit.label(line, 18, UIKit.TEXT)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(l)
	b.pressed.connect(func(): pick(idx))
	return b

func show_offer() -> void:
	var box := _open("offer")
	shown_ver = sim.offer_ver
	var title := Lang.t("升级!选择一项强化") if sim.offer_kind == "level" else Lang.t("宝箱:选择一件装备")
	if banish_mode:
		title = Lang.t("放逐:点一张卡把它移出本局")
	box.add_child(UIKit.label(title, 28, UIKit.GOLD))
	var row: BoxContainer = HBoxContainer.new() if not portrait() else VBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(row)
	for i in sim.offer.size():
		row.add_child(_card(sim.offer[i], i))
	var tools := HBoxContainer.new()
	tools.alignment = BoxContainer.ALIGNMENT_CENTER
	tools.add_theme_constant_override("separation", 12)
	box.add_child(tools)
	var price := sim.reroll_price()
	var rr := UIKit.button(Lang.t("重掷 (R) · %s") % (Lang.t("免费 %d") % sim.rerolls if price == 0 else Lang.t("%d 金币") % price), 18)
	rr.disabled = price > sim.gold
	rr.pressed.connect(do_reroll)
	tools.add_child(rr)
	if sim.offer_kind == "level" and sim.banishes > 0:
		var bn := UIKit.button(Lang.t("放逐 (X) · 剩 %d") % sim.banishes, 18)
		bn.pressed.connect(func():
			banish_mode = not banish_mode
			show_offer())
		tools.add_child(bn)
	if sim.offer_kind == "level" and sim.can_skip:
		var sk := UIKit.button(Lang.t("跳过 · +%d 金币") % (10 + sim.level), 18)
		sk.pressed.connect(func(): sim.skip())
		tools.add_child(sk)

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
	if sim.reroll():
		show_offer()

func show_pause() -> void:
	paused = true
	var box := _open("pause", 0.75)
	box.add_child(UIKit.label(Lang.t("暂停 · 技能树"), 30, UIKit.GOLD))
	for id in sim.slots:
		var s: Dictionary = sim.skills[id]
		var parts: Array = []
		for b in SkillData.branches_of(id):
			var t := int(s.tiers.get(b.id, 0))
			parts.append("%s %d/%d" % [b.name, t, b.max])
		var line := "%s Lv%d%s:%s" % [SkillData.SKILLS[id].name, sim.skill_level(id), Lang.t(" · 质变") if s.legend else "", " · ".join(parts)]
		box.add_child(UIKit.label(line, 17, UIKit.TEXT))
	var gl: Array = []
	for slot in GearData.SLOTS:
		if sim.gear.has(slot):
			gl.append(Lang.t("%s:%s %d 阶") % [GearData.SLOT_NAMES[slot], GearData.name_of(sim.gear[slot].type), sim.gear[slot].rank])
	box.add_child(UIKit.label(Lang.t("装备:") + (Lang.t("、").join(gl) if not gl.is_empty() else Lang.t("无")), 17, UIKit.DIM))
	box.add_child(UIKit.label(Lang.t("难度:%s%s") % [WorldData.DIFFICULTY[sim.diff].name, (Lang.t("  词缀:") + Lang.t("、").join(sim.affixes.map(func(a): return WorldData.AFFIXES[a].name))) if not sim.affixes.is_empty() else ""], 17, UIKit.DIM))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	box.add_child(row)
	var go := UIKit.button(Lang.t("继续 (Esc)"), 22, UIKit.GOLD, Vector2(200, 56))
	go.pressed.connect(resume)
	row.add_child(go)
	var quit := UIKit.button(Lang.t("放弃本局"), 22, Color("ff7a7a"), Vector2(200, 56))
	quit.pressed.connect(func():
		resume()
		sim.finish())
	row.add_child(quit)

func resume() -> void:
	paused = false
	close_modal()

func show_won() -> void:
	var box := _open("won", 0.7)
	box.add_child(UIKit.label(Lang.t("胜利!终焉首领倒下了"), 32, UIKit.GOLD))
	box.add_child(UIKit.label(Lang.t("可以继续无尽模式(首领每分钟一只,越来越强),也可以现在结算。"), 18, UIKit.TEXT))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	box.add_child(row)
	var go := UIKit.button(Lang.t("继续无尽"), 22, Color("c9a2ff"), Vector2(200, 56))
	go.pressed.connect(func():
		sim.continue_endless()
		close_modal())
	row.add_child(go)
	var end := UIKit.button(Lang.t("结算"), 22, UIKit.GOLD, Vector2(200, 56))
	end.pressed.connect(func(): sim.finish())
	row.add_child(end)

func show_result() -> void:
	var res := sim.results()
	var box := _open("result", 0.8)
	var won: bool = res.won
	box.add_child(UIKit.label(Lang.t("胜利") if won else Lang.t("倒下了"), 34, UIKit.GOLD if won else Color("ff8a8a")))
	box.add_child(UIKit.label("%s · %s" % [WorldData.MAPS[res.map].name, WorldData.DIFFICULTY[res.diff].name], 18, UIKit.DIM))
	var lines := [
		Lang.t("存活 %s    等级 %d    击杀 %d") % [UIKit.mmss(res.time), res.level, res.kills],
		Lang.t("精英 %d    巢穴首领 %d    定时首领 %d") % [res.elites, res.lairs, res.timed],
		Lang.t("获得金币 %d    开启宝箱 %d    承受伤害 %d") % [res.gold, res.chests, int(res.taken)],
	]
	for l in lines:
		box.add_child(UIKit.label(l, 19, UIKit.TEXT))
	var top: Array = []
	for k in res.dmg_by:
		top.append([k, int(res.dmg_by[k])])
	top.sort_custom(func(a, b): return a[1] > b[1])
	var dl: Array = []
	for p in top.slice(0, 5):
		var nm: String = SkillData.SKILLS[p[0]].name if SkillData.SKILLS.has(p[0]) else String(p[0])
		dl.append("%s %d" % [nm, p[1]])
	box.add_child(UIKit.label(Lang.t("伤害构成:") + "  ".join(dl), 17, UIKit.DIM))
	var tp: Array = []
	for k in res.talent_parts:
		if int(res.talent_parts[k]) > 0:
			tp.append("%s +%d" % [k, res.talent_parts[k]])
	box.add_child(UIKit.label(Lang.t("天赋经验 +%d(%s)    雾晶 +%d") % [res.talent_xp, Lang.t("、").join(tp), res.crystals], 18, Color("c9a2ff")))
	for it in res.keep:
		box.add_child(UIKit.label(Lang.t("获得存档装备:%s %s(%s)") % [SkillData.QUALITY_NAMES[it.q], MetaData.KEEP_SLOT_NAMES[it.slot], MetaData.SETS[it.set].name], 18, UIKit.q_color(it.q)))
	var summary: Dictionary = main.record_results(res)
	if int(summary.points) > 0:
		box.add_child(UIKit.label(Lang.t("获得天赋点 %d!") % summary.points, 20, UIKit.GOLD))
	for a in summary.achievements:
		box.add_child(UIKit.label(Lang.t("新成就:") + a, 20, UIKit.GOLD))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	box.add_child(row)
	var again := UIKit.button(Lang.t("再来一次"), 22, UIKit.GOLD, Vector2(200, 56))
	again.pressed.connect(func(): main.start_battle(res.map, res.diff))
	row.add_child(again)
	var menu := UIKit.button(Lang.t("主菜单"), 22, UIKit.EDGE, Vector2(200, 56))
	menu.pressed.connect(func(): main.show_menu("home"))
	row.add_child(menu)

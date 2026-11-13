class_name Menu
extends Control
## 外围页面:主菜单、选图与难度、天赋、装备、成就(玩法文档 §13.10,占位样式)。

var main: Node
var profile: Profile
var page := "home"
var body: VBoxContainer

func _ready() -> void:
	# 父节点不是 Control,锚点不生效:跟随视口大小
	_fit()
	get_viewport().size_changed.connect(_fit)

func _fit() -> void:
	# 手机上整体放大(UIKit.ui_scale),逻辑尺寸相应缩小
	var k := UIKit.ui_scale(get_viewport_rect().size)
	position = Vector2.ZERO
	scale = Vector2(k, k)
	size = get_viewport_rect().size / k

func show_page(p: String) -> void:
	page = p
	for c in get_children():
		c.queue_free()
	var bg := ColorRect.new()
	bg.color = Color("1b2230")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for k in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + k, 24)
	scroll.add_child(margin)
	body = VBoxContainer.new()
	body.add_theme_constant_override("separation", 14)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_child(body)
	match p:
		"home": _home()
		"maps": _maps()
		"talents": _talents()
		"armory": _armory()
		"ach": _ach()

func _header(title: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	body.add_child(row)
	var back := UIKit.button(Lang.t("← 返回"), 20, UIKit.EDGE, Vector2(120, 48))
	back.pressed.connect(func(): show_page("home"))
	back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(back)
	var t := UIKit.label(title, 30, UIKit.GOLD, false)
	t.autowrap_mode = TextServer.AUTOWRAP_OFF
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(t)
	var c := UIKit.label(Lang.t("雾晶 %d") % int(profile.data.crystals), 20, Color("c9a2ff"), false)
	c.autowrap_mode = TextServer.AUTOWRAP_OFF
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(c)

func _home() -> void:
	body.add_child(Control.new())
	body.add_child(UIKit.label(Lang.t("兽潮爆发"), 56, UIKit.GOLD))
	body.add_child(UIKit.label(Lang.t("HordeBurst · 烬语法师"), 22, UIKit.DIM))
	var p := profile.talent_progress()
	body.add_child(UIKit.label(Lang.t("天赋点 %d(未用 %d)  下一点 %d/%d    雾晶 %d") % [int(profile.data.talent_points), profile.points_free(), p.x, p.y, int(profile.data.crystals)], 18, UIKit.TEXT))
	for item in [[Lang.t("开始战斗"), "maps"], [Lang.t("天赋"), "talents"], [Lang.t("装备"), "armory"], [Lang.t("成就"), "ach"]]:
		var b := UIKit.button(item[0], 26, UIKit.GOLD if item[1] == "maps" else UIKit.EDGE, Vector2(320, 64))
		b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		var to: String = item[1]
		b.pressed.connect(func(): show_page(to))
		body.add_child(b)
	var lb := UIKit.button(Lang.t("语言") + ": " + Lang.name_of(Lang.code), 20, UIKit.EDGE, Vector2(320, 52))
	lb.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	lb.pressed.connect(func():
		profile.data.lang = Lang.next_of(Lang.code)
		profile.save()
		Lang.use(profile.data.lang)
		show_page("home"))
	body.add_child(lb)
	body.add_child(UIKit.label(Lang.t("电脑:WASD 移动 · 空格闪现 · 1~5 选卡 · R 重掷 · X 放逐 · Esc 暂停\n手机:左半屏拖动摇杆 · 右下闪现"), 16, UIKit.DIM))

func _maps() -> void:
	_header(Lang.t("选择地图与难度"))
	var day := int(Time.get_unix_time_from_system() / 86400.0)
	for i in WorldData.MAPS.size():
		var m: Dictionary = WorldData.MAPS[i]
		var pnl := UIKit.panel(m.tint if profile.map_unlocked(i) else Color(0.3, 0.3, 0.35))
		body.add_child(pnl)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 8)
		pnl.add_child(v)
		var cleared := profile.map_cleared(i)
		var st: String = Lang.t("未解锁(先在上一张图打死终焉首领)") if not profile.map_unlocked(i) else (Lang.t("已通关到 ") + WorldData.DIFFICULTY[cleared].name if cleared >= 0 else Lang.t("未通关"))
		v.add_child(UIKit.label("%d. %s  ·  %s" % [i + 1, m.name, st], 24, Color.WHITE, false))
		v.add_child(UIKit.label(Lang.t("定时首领:") + " / ".join(m.timed) + Lang.t("\n巢穴:") + " / ".join(m.lairs), 16, UIKit.DIM, false))
		var row := HFlowContainer.new()
		row.add_theme_constant_override("h_separation", 8)
		row.add_theme_constant_override("v_separation", 8)
		v.add_child(row)
		for d in WorldData.DIFFICULTY.size():
			var b := UIKit.button(WorldData.DIFFICULTY[d].name, 18, UIKit.GOLD if d == 0 else Color("ff9a6a"), Vector2(118, 46))
			b.disabled = not profile.diff_unlocked(i, d)
			var mi := i
			var dd := d
			b.pressed.connect(func(): main.start_battle(mi, dd))
			row.add_child(b)
		var aff3 := WorldData.affixes_for(day, 1)
		var aff5 := WorldData.affixes_for(day, 2)
		v.add_child(UIKit.label(Lang.t("今日词缀:英雄 III~IV %s;英雄 V %s") % [_aff_names(aff3), _aff_names(aff5)], 15, UIKit.DIM, false))

func _aff_names(list: Array) -> String:
	return Lang.t("、").join(list.map(func(a): return WorldData.AFFIXES[a].name))

func _talents() -> void:
	_header(Lang.t("天赋"))
	var p := profile.talent_progress()
	var info := UIKit.label(Lang.t("天赋点 %d / %d,未用 %d;下一点经验 %d/%d。同系每投 5 点开下一行;洗点免费。") % [int(profile.data.talent_points), MetaData.TALENT_MAX_POINTS, profile.points_free(), p.x, p.y], 17, UIKit.TEXT, false)
	body.add_child(info)
	var reset := UIKit.button(Lang.t("洗点"), 18, Color("ff9a6a"), Vector2(120, 44))
	reset.pressed.connect(func():
		profile.reset_talents()
		profile.save()
		show_page("talents"))
	body.add_child(reset)
	var cols: BoxContainer = HBoxContainer.new() if size.x > size.y else VBoxContainer.new()
	cols.add_theme_constant_override("separation", 14)
	body.add_child(cols)
	for tree in MetaData.TALENT_TREES:
		var pnl := UIKit.panel(SkillData.SCHOOLS[tree].color)
		pnl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cols.add_child(pnl)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 6)
		pnl.add_child(v)
		v.add_child(UIKit.label(Lang.t("%s · %d 点") % [MetaData.TALENT_TREE_NAMES[tree], profile.tree_points(tree)], 22, SkillData.SCHOOLS[tree].color))
		for t in MetaData.TALENTS:
			if t.tree != tree:
				continue
			var lv := profile.talent_level(t.id)
			var open: bool = profile.tree_points(tree) >= MetaData.TALENT_ROWS[int(t.row)]
			var b := UIKit.button("%s %d/%d" % [t.name, lv, t.max], 17, UIKit.GOLD if t.has("flag") else UIKit.EDGE, Vector2(0, 44))
			b.tooltip_text = t.desc
			b.disabled = not profile.can_add_talent(t.id)
			var tid: String = t.id
			b.pressed.connect(func():
				if profile.add_talent(tid):
					profile.save()
					show_page("talents"))
			v.add_child(b)
			var d := UIKit.label((Lang.t("需本系 %d 点 · ") % MetaData.TALENT_ROWS[int(t.row)] if not open else "") + t.desc, 14, UIKit.DIM if lv == 0 else UIKit.TEXT, false)
			v.add_child(d)

func _item_text(it: Dictionary) -> String:
	var parts: Array = []
	var ks := MetaData.keep_stats(it)
	for k in ks:
		parts.append(GearData.stat_text(k, ks[k]))
	var s := "%s %s · %s · %d★\n%s" % [SkillData.QUALITY_NAMES[int(it.q)], MetaData.KEEP_SLOT_NAMES[it.slot], MetaData.SETS[it.set].name, int(it.get("stars", 0)), "  ".join(parts)]
	if it.has("special"):
		s += Lang.t("\n特效:") + MetaData.KEEP_SPECIALS[it.special]
	return s

func _armory() -> void:
	_header(Lang.t("装备(存档)"))
	body.add_child(UIKit.label(Lang.t("定时首领有几率掉存档装备,带出局永久生效。雾晶升星(当前最高 %d 星,通关英雄难度提高上限);不要的分解成雾晶。") % profile.star_cap(), 16, UIKit.DIM, false))
	var sets := profile.set_status()
	for s in MetaData.SETS:
		var stt: Array = sets.get(s, [0, 0])
		var set_d: Dictionary = MetaData.SETS[s]
		body.add_child(UIKit.label(Lang.t("%s:穿 %d/6(最低 %d★)  3 件各≥1★:%s;6 件各≥3★:%s;6 件各 5★:%s") % [set_d.name, stt[0], stt[1] if stt[0] > 0 else 0, set_d.t3, set_d.t6, set_d.t6x], 15, UIKit.TEXT, false))
	body.add_child(UIKit.label(Lang.t("—— 穿戴中 ——"), 20, UIKit.GOLD))
	for slot in MetaData.KEEP_SLOTS:
		var i := int(profile.data.equipped.get(slot, -1))
		var txt: String = MetaData.KEEP_SLOT_NAMES[slot] + Lang.t(":空") if i < 0 else _item_text(profile.data.keep[i])
		body.add_child(UIKit.label(txt, 16, UIKit.q_color(int(profile.data.keep[i].q)) if i >= 0 else UIKit.DIM, false))
	body.add_child(UIKit.label(Lang.t("—— 背包(%d) ——") % profile.data.keep.size(), 20, UIKit.GOLD))
	if profile.data.keep.is_empty():
		body.add_child(UIKit.label(Lang.t("还没有存档装备。打定时首领有几率掉落,连续 4 只没掉第 5 只必掉。"), 16, UIKit.DIM))
	for i in profile.data.keep.size():
		var it: Dictionary = profile.data.keep[i]
		var pnl := UIKit.panel(UIKit.q_color(int(it.q)))
		body.add_child(pnl)
		var v := VBoxContainer.new()
		pnl.add_child(v)
		var worn: bool = int(profile.data.equipped.get(it.slot, -1)) == i
		v.add_child(UIKit.label((Lang.t("【穿戴中】") if worn else "") + _item_text(it), 16, Color.WHITE, false))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		v.add_child(row)
		var idx: int = i
		var eq := UIKit.button(Lang.t("卸下") if worn else Lang.t("穿上"), 16, UIKit.EDGE, Vector2(96, 46))
		eq.pressed.connect(func():
			if worn:
				profile.unequip(it.slot)
			else:
				profile.equip(idx)
			profile.save()
			show_page("armory"))
		row.add_child(eq)
		var cost := profile.star_cost(i)
		var up := UIKit.button(Lang.t("升星 %s") % (str(cost) + Lang.t(" 雾晶") if cost >= 0 else Lang.t("已满")), 16, Color("c9a2ff"), Vector2(160, 46))
		up.disabled = cost < 0 or int(it.get("stars", 0)) >= profile.star_cap() or int(profile.data.crystals) < cost
		up.pressed.connect(func():
			if profile.star_up(idx):
				profile.save()
				show_page("armory"))
		row.add_child(up)
		var sv := UIKit.button(Lang.t("分解 +%d") % MetaData.salvage_value(it), 16, Color("ff9a6a"), Vector2(140, 46))
		sv.pressed.connect(func():
			profile.salvage(idx)
			profile.save()
			show_page("armory"))
		row.add_child(sv)

func _ach() -> void:
	_header(Lang.t("成就"))
	var st: Dictionary = profile.data.stats
	body.add_child(UIKit.label(Lang.t("累计:击杀 %d · 宝箱 %d · 升级 %d · 巢穴首领 %d · 出战 %d 局 · 无尽最长 %s") % [st.kills, st.chests, st.levels, st.lairs, st.runs, UIKit.mmss(float(profile.data.best_endless))], 16, UIKit.DIM, false))
	for a in MetaData.ACHIEVEMENTS:
		var done := profile.has_ach(a.id)
		var prog := ""
		if a.has("stat") and not done:
			prog = " (%d/%d)" % [mini(int(st[a.stat]), int(a.need)), a.need]
		var pnl := UIKit.panel(UIKit.GOLD if done else Color(0.3, 0.33, 0.4))
		body.add_child(pnl)
		pnl.add_child(UIKit.label(Lang.t("%s %s%s\n%s → 奖励:%s") % ["✔" if done else "○", a.name, prog, a.desc, a.reward], 17, Color.WHITE if done else UIKit.DIM, false))

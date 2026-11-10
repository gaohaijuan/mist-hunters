class_name Hud
extends CanvasLayer
## 战斗界面:顶部状态、技能栏、摇杆/位移按钮(自绘),以及选职业、三选一、暂停、结算弹窗。

const PANEL_BG := Color("1d2430")
const TEXT_DIM := Color("aab6c4")
const GOLD := Color("ffd84a")
const STAT_NAMES := {"dash": "位移技能", "res_fire": "烈焰共鸣", "res_storm": "雷霆共鸣"}

class HudCanvas:
	extends Control
	var hud: Hud
	func _draw() -> void:
		hud.draw_hud(self)

var battle
var font: Font
var root: Control
var canvas: HudCanvas
var pause_btn: Button
var modal: Control = null
var modal_kind := ""
var shown_offer_ver := -1
var banner := ""
var banner_t := 0.0
var end_delay := 0.0
var card_buttons: Array = []


func _ready() -> void:
	font = ThemeDB.fallback_font
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	canvas = HudCanvas.new()
	canvas.hud = self
	canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(canvas)
	pause_btn = _button("暂停", 18)
	pause_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	pause_btn.position = Vector2(-84, 28)
	pause_btn.size = Vector2(72, 40)
	pause_btn.focus_mode = Control.FOCUS_NONE
	pause_btn.pressed.connect(func(): battle.set_paused(true))
	root.add_child(pause_btn)
	get_viewport().size_changed.connect(_on_resize)


func on_start() -> void:
	close_modal()
	shown_offer_ver = -1
	banner_t = 0.0
	end_delay = 0.0


func _on_resize() -> void:
	match modal_kind:
		"class":
			show_class_select()
		"offer":
			show_offer()
		"pause":
			show_pause()
		"result":
			show_result()


func sync(delta: float) -> void:
	var sim: Sim = battle.sim
	pause_btn.visible = sim != null and sim.state == "play" and modal == null
	canvas.queue_redraw()
	if sim == null:
		return
	banner_t -= delta
	if not sim.announce.is_empty() and banner_t < 1.6:
		banner = sim.announce.pop_front()
		banner_t = 3.2
	if sim.state == "choose" and shown_offer_ver != sim.offer_ver:
		show_offer()
	elif sim.state == "play" and modal_kind == "offer":
		close_modal()
	if (sim.state == "won" or sim.state == "lost") and modal_kind != "result":
		end_delay += delta
		if end_delay > 0.9:
			show_result()


func dash_center() -> Vector2:
	var s := canvas.size
	return Vector2(s.x - 86.0, s.y - 104.0)


func dash_hit(p: Vector2) -> bool:
	return p.distance_to(dash_center()) < 62.0


func pause_hit(p: Vector2) -> bool:
	return pause_btn.get_global_rect().grow(8.0).has_point(p)


func pick(i: int) -> void:
	if modal_kind == "offer" and battle.sim != null:
		battle.sim.choose(i)


func do_reroll() -> void:
	if modal_kind == "offer" and battle.sim != null:
		battle.sim.reroll()


# ───────────────────────── 自绘 HUD ─────────────────────────

func _text(ci: CanvasItem, p: Vector2, s: String, size: int, col: Color, align := 0) -> void:
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	if align == 1:
		p.x -= w * 0.5
	elif align == 2:
		p.x -= w
	ci.draw_string_outline(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 5, Color(0, 0, 0, 0.75 * col.a))
	ci.draw_string(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


func draw_hud(ci: Control) -> void:
	var sim: Sim = battle.sim
	if sim == null:
		return
	var s := ci.size
	# 经验条
	ci.draw_rect(Rect2(0, 0, s.x, 20), Color(0, 0, 0, 0.65))
	ci.draw_rect(Rect2(0, 0, s.x * float(sim.xp) / float(sim.xp_need), 20), Color("4fc3f7"))
	_text(ci, Vector2(s.x * 0.5, 16), "Lv %d" % sim.level, 15, Color.WHITE, 1)
	# 生命
	var hp_w := 210.0
	ci.draw_rect(Rect2(12, 30, hp_w, 20), Color(0, 0, 0, 0.65))
	ci.draw_rect(Rect2(12, 30, hp_w * clampf(sim.php / sim.pmax, 0.0, 1.0), 20), Color("5fe07a") if sim.php > sim.pmax * 0.3 else Color("ff5a5a"))
	_text(ci, Vector2(12 + hp_w * 0.5, 46), "%d / %d" % [ceili(sim.php), int(sim.pmax)], 15, Color.WHITE, 1)
	# 计时 / 首领
	if sim.boss != null:
		var bw := minf(s.x - 200.0, 520.0)
		if s.x < 900.0:
			bw = s.x - 40.0
		var by := 52.0 if s.x >= 900.0 else 196.0
		var bx := (s.x - bw) * 0.5
		_text(ci, Vector2(s.x * 0.5, by - 4.0), GData.ENEMIES["boss"]["name"], 18, Color("e2c9ff"), 1)
		ci.draw_rect(Rect2(bx - 2, by, bw + 4, 18), Color(0, 0, 0, 0.75))
		ci.draw_rect(Rect2(bx, by + 2, bw * clampf(sim.boss.hp / sim.boss.max_hp, 0.0, 1.0), 14), Color("c05cff"))
	else:
		var left := maxf(0.0, Sim.BOSS_TIME - sim.time)
		_text(ci, Vector2(s.x * 0.5, 58), "%d:%02d" % [int(left) / 60, int(left) % 60], 32, Color.WHITE, 1)
		_text(ci, Vector2(s.x * 0.5, 78), "首领降临倒计时", 13, TEXT_DIM, 1)
	_text(ci, Vector2(s.x - 96.0, 56), "击杀 %d" % sim.kills, 17, Color.WHITE, 2)
	# 技能栏
	var x := 12.0
	var y := 58.0
	for id in sim.skill_order:
		var sk: Dictionary = GData.SKILLS[id]
		var col: Color = GData.ELEMS[sk["elem"]]["color"]
		var lv: int = sim.skills[id]
		var r := Rect2(x, y, 40, 40)
		ci.draw_rect(r, col.darkened(0.62))
		if sk["lv"].has("cd"):
			var frac := clampf(float(sim.cds[id]) / (sim.sv(id, "cd") * sim.cd_mult), 0.0, 1.0)
			ci.draw_rect(Rect2(x, y + 40.0 * frac, 40, 40.0 * (1.0 - frac)), col.darkened(0.25))
		else:
			ci.draw_rect(r, col.darkened(0.25))
		ci.draw_rect(r, GOLD if lv >= 5 else col, false, 2.0)
		_text(ci, Vector2(x + 20, y + 27), String(sk["name"]).substr(0, 1), 20, Color.WHITE, 1)
		_text(ci, Vector2(x + 38, y + 39), str(lv), 13, GOLD if lv >= 5 else Color.WHITE, 2)
		x += 45.0
	x = 12.0
	y = 104.0
	for id in sim.passive_order:
		var p: Dictionary = GData.PASSIVES[id]
		var r := Rect2(x, y, 30, 30)
		ci.draw_rect(r, Color("2c3644"))
		ci.draw_rect(r, Color("7f8ea0"), false, 1.5)
		_text(ci, Vector2(x + 15, y + 21), String(p["name"]).substr(0, 1), 15, Color("dfe6ee"), 1)
		_text(ci, Vector2(x + 29, y + 30), str(sim.pl(id)), 11, Color.WHITE, 2)
		x += 34.0
	# 流派共鸣
	x = 12.0
	y = 142.0 if not sim.passive_order.is_empty() else 106.0
	for e in GData.ELEM_ORDER:
		var pts := sim.elem_points(e)
		if pts <= 0:
			continue
		var info: Dictionary = GData.ELEMS[e]
		var tier: int = sim.res_tier[e]
		var goal := GData.RES_T1 if tier == 0 else GData.RES_T2
		var label := "%s %d/%d" % [info["short"], pts, goal] if tier < 2 else "%s 满" % info["short"]
		var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 16.0
		var col: Color = info["color"]
		ci.draw_rect(Rect2(x, y, w, 22), col.darkened(0.7) if tier == 0 else col.darkened(0.35))
		ci.draw_rect(Rect2(x, y, w, 22), col, false, 1.5 + tier)
		_text(ci, Vector2(x + 8, y + 16), label, 14, Color.WHITE)
		x += w + 6.0
	# 位移按钮
	if sim.state == "play":
		var dc := dash_center()
		var ready := sim.dash_cd <= 0.0
		var ccol: Color = GData.CLASSES[sim.cls]["color"]
		ci.draw_circle(dc, 50.0, Color(0, 0, 0, 0.45))
		ci.draw_circle(dc, 44.0, ccol.darkened(0.2) if ready else Color("3a4350"))
		if not ready:
			var frac := 1.0 - sim.dash_cd / sim.dash_cd_max
			ci.draw_arc(dc, 47.0, -PI / 2.0, -PI / 2.0 + TAU * frac, 40, ccol, 5.0)
			_text(ci, dc + Vector2(0, 8), "%.1f" % sim.dash_cd, 22, Color.WHITE, 1)
		else:
			ci.draw_arc(dc, 47.0, 0, TAU, 40, Color.WHITE, 3.0)
			_text(ci, dc + Vector2(0, 8), GData.CLASSES[sim.cls]["dash"], 22, Color.WHITE, 1)
		_text(ci, dc + Vector2(0, 70), "空格", 13, TEXT_DIM, 1)
	# 摇杆
	if battle.joy_id != -1:
		ci.draw_circle(battle.joy_origin, 62.0, Color(1, 1, 1, 0.10))
		ci.draw_arc(battle.joy_origin, 62.0, 0, TAU, 40, Color(1, 1, 1, 0.35), 2.0)
		ci.draw_circle(battle.joy_origin + battle.joy_vec * 60.0, 26.0, Color(1, 1, 1, 0.45))
	# 横幅
	if banner_t > 0.0 and banner != "":
		var a := clampf(banner_t / 0.5, 0.0, 1.0)
		var size := 22 if s.x >= 900.0 else 18
		var w := font.get_string_size(banner, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		var cy := s.y * 0.22 if s.x >= 900.0 else s.y * 0.2
		ci.draw_rect(Rect2((s.x - w) * 0.5 - 18, cy - 26, w + 36, 38), Color(0, 0, 0, 0.6 * a))
		_text(ci, Vector2(s.x * 0.5, cy), banner, size, Color(1, 0.92, 0.6, a), 1)


# ───────────────────────── 弹窗 ─────────────────────────

func _sb(bg: Color, border: Color, bw: int = 2, radius: int = 12) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(12)
	return sb


func _button(text: String, size: int = 22, border: Color = Color("7f8ea0")) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_stylebox_override("normal", _sb(Color("2a3442"), border))
	b.add_theme_stylebox_override("hover", _sb(Color("364459"), border.lightened(0.3)))
	b.add_theme_stylebox_override("pressed", _sb(Color("202835"), border))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return b


func _label(text: String, size: int, col: Color = Color.WHITE, center: bool = true) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if center:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func close_modal() -> void:
	if modal != null:
		modal.queue_free()
		modal = null
	modal_kind = ""
	card_buttons = []


## 建一个带暗色遮罩的居中竖排容器,返回它。
func _open(kind: String, dim: float = 0.7) -> VBoxContainer:
	close_modal()
	modal_kind = kind
	modal = Control.new()
	modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(modal)
	var bg := ColorRect.new()
	bg.color = Color(0.04, 0.06, 0.1, dim)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	modal.add_child(bg)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	modal.add_child(cc)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	cc.add_child(vb)
	return vb


func _portrait() -> bool:
	var s := get_viewport().get_visible_rect().size
	return s.x < s.y


func _card_box() -> BoxContainer:
	var box := BoxContainer.new()
	box.vertical = _portrait()
	box.add_theme_constant_override("separation", 14)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	return box


## 卡片 = 按钮 + 里面的一列文字。rows 每项 [文字, 字号, 颜色]。
func _card(rows: Array, border: Color, bw: int, on_press: Callable) -> Button:
	var portrait := _portrait()
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_stylebox_override("normal", _sb(PANEL_BG, border, bw, 14))
	b.add_theme_stylebox_override("hover", _sb(Color("283346"), border.lightened(0.25), bw + 1, 14))
	b.add_theme_stylebox_override("pressed", _sb(Color("151b25"), border, bw, 14))
	var mc := MarginContainer.new()
	mc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "top", "bottom"]:
		mc.add_theme_constant_override("margin_" + side, 14)
	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_theme_constant_override("separation", 5)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	var w := 660.0 if portrait else 290.0
	for row in rows:
		var l := _label(row[0], row[1], row[2])
		l.custom_minimum_size.x = w - 28.0
		vb.add_child(l)
	mc.add_child(vb)
	b.add_child(mc)
	# 按钮不会跟着子节点长大,手动按内容定高
	b.custom_minimum_size = Vector2(w, 0)
	mc.set_anchors_preset(Control.PRESET_FULL_RECT)
	var h := 28.0
	for row in rows:
		var lines := ceili(font.get_string_size(row[0], HORIZONTAL_ALIGNMENT_LEFT, -1, row[1]).x / (w - 28.0))
		h += maxi(1, lines) * (row[1] * 1.45) + 5.0
	b.custom_minimum_size.y = maxf(h, 120.0 if portrait else 250.0)
	b.pressed.connect(on_press)
	return b


func show_class_select() -> void:
	var vb := _open("class", 0.55)
	var portrait := _portrait()
	vb.add_child(_label("雾境猎团", 46 if not portrait else 42, Color("ffe7a8")))
	vb.add_child(_label("原型试玩 · 选一名猎人,撑到首领降临并击败它", 18, TEXT_DIM))
	var box := _card_box()
	vb.add_child(box)
	for id in GData.CLASS_ORDER:
		var c: Dictionary = GData.CLASSES[id]
		var sk: Dictionary = GData.SKILLS[c["start"]]
		var rows := [
			[c["name"], 28, c["color"]],
			[c["role"], 17, TEXT_DIM],
			["初始技能:%s(%s)" % [sk["name"], GData.ELEMS[sk["elem"]]["name"]], 17, Color.WHITE],
			["天赋:%s" % c["trait"], 17, Color.WHITE],
			["位移「%s」:%s" % [c["dash"], c["dash_desc"]], 17, Color.WHITE],
			["生命 %d · 移速 %d" % [int(c["hp"]), int(c["speed"])], 16, TEXT_DIM],
		]
		box.add_child(_card(rows, c["color"], 3, func(): battle.start(id)))
	vb.add_child(_label("电脑:WASD / 方向键移动(也可按住鼠标拖动) · 空格位移 · 1/2/3 选卡 · R 重掷 · Esc 暂停 · F11 全屏\n手机:按住屏幕任意位置拖动 = 移动 · 右下角圆钮 = 位移 · 技能全自动释放", 15, TEXT_DIM))
	if portrait:
		vb.get_child(vb.get_child_count() - 1).custom_minimum_size.x = 660.0


func _card_rows(c: Dictionary) -> Array:
	var sim: Sim = battle.sim
	var rows: Array = []
	var rare: bool = c["rare"]
	match c["type"]:
		"skill":
			var sk: Dictionary = GData.SKILLS[c["id"]]
			var info: Dictionary = GData.ELEMS[sk["elem"]]
			var head := "新技能" if c["from"] == 0 else "技能升级"
			rows.append(["%s · %s系%s" % [head, info["name"], "  ★稀有 +2级" if rare else ""], 15, GOLD if rare else info["color"]])
			rows.append(["%s  Lv%d" % [sk["name"], c["to"]] if c["from"] == 0 else "%s  Lv%d → Lv%d" % [sk["name"], c["from"], c["to"]], 25, Color.WHITE])
			for line in GData.skill_lines(c["id"], c["from"], c["to"]):
				rows.append([line, 17, GOLD if String(line).begins_with("质变") else Color("dfe6ee")])
			var before := sim.elem_points(sk["elem"])
			var after: int = before + int(c["to"]) - int(c["from"])
			var note := "%s共鸣 %d → %d" % [info["name"], before, after]
			if before < GData.RES_T1 and after >= GData.RES_T1:
				note += "  触发一阶:" + info["t1"]
			elif before < GData.RES_T2 and after >= GData.RES_T2:
				note += "  触发二阶:" + info["t2"]
			rows.append([note, 14, info["color"]])
		"passive":
			var p: Dictionary = GData.PASSIVES[c["id"]]
			rows.append(["被动%s" % ("  ★稀有 +2级" if rare else ""), 15, GOLD if rare else TEXT_DIM])
			rows.append(["%s  Lv%d" % [p["name"], c["to"]], 25, Color.WHITE])
			for line in GData.passive_lines(c["id"], c["from"], c["to"]):
				rows.append([line, 17, Color("dfe6ee")])
		"heal":
			rows.append(["补给", 15, TEXT_DIM])
			rows.append(["急救包", 25, Color.WHITE])
			rows.append(["回复 40% 生命", 17, Color("dfe6ee")])
	return rows


func show_offer() -> void:
	var sim: Sim = battle.sim
	if sim == null or sim.offer.is_empty():
		return
	shown_offer_ver = sim.offer_ver
	var vb := _open("offer", 0.62)
	var chest: bool = not sim.offer_queue.is_empty() and sim.offer_queue[0]
	vb.add_child(_label("宝箱!稀有强化" if chest else "升级!选择一项强化", 30, GOLD if chest else Color.WHITE))
	var box := _card_box()
	vb.add_child(box)
	for i in sim.offer.size():
		var c: Dictionary = sim.offer[i]
		var border := Color("7f8ea0")
		if c["type"] == "skill":
			border = GData.ELEMS[GData.SKILLS[c["id"]]["elem"]]["color"]
		if c["rare"]:
			border = GOLD
		var rows := _card_rows(c)
		rows.append(["[ %d ]" % (i + 1), 13, TEXT_DIM])
		var b := _card(rows, border, 4 if c["rare"] else 3, func(): pick(i))
		box.add_child(b)
		card_buttons.append(b)
	var rr := _button("重掷 (R)  剩余 %d" % sim.rerolls, 19)
	rr.disabled = sim.rerolls <= 0
	rr.custom_minimum_size = Vector2(220, 46)
	rr.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	rr.focus_mode = Control.FOCUS_NONE
	rr.pressed.connect(do_reroll)
	vb.add_child(rr)


func _menu_button(text: String, on_press: Callable) -> Button:
	var b := _button(text, 22)
	b.custom_minimum_size = Vector2(260, 54)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(on_press)
	return b


func show_pause() -> void:
	var vb := _open("pause")
	vb.add_child(_label("暂停", 36))
	vb.add_child(_menu_button("继续", func(): battle.set_paused(false)))
	vb.add_child(_menu_button("重新开始", func(): battle.start(battle.sim.cls)))
	vb.add_child(_menu_button("换职业", func(): battle.back_to_menu()))


func show_result() -> void:
	var sim: Sim = battle.sim
	var vb := _open("result", 0.78)
	var won := sim.state == "won"
	vb.add_child(_label("胜利!雾潮退去" if won else "倒下了…", 40, GOLD if won else Color("ff8a8a")))
	vb.add_child(_label("%s  ·  存活 %d:%02d  ·  等级 %d  ·  击杀 %d" % [
		GData.CLASSES[sim.cls]["name"], int(sim.time) / 60, int(sim.time) % 60, sim.level, sim.kills], 19))
	var keys: Array = sim.dmg_by.keys()
	keys.sort_custom(func(a, b): return sim.dmg_by[a] > sim.dmg_by[b])
	var total := 0.0
	for k in keys:
		total += sim.dmg_by[k]
	vb.add_child(_label("伤害构成", 17, TEXT_DIM))
	for k in keys.slice(0, 7):
		var nm: String = GData.SKILLS[k]["name"] if GData.SKILLS.has(k) else STAT_NAMES.get(k, k)
		var lv := "  Lv%d" % sim.skills[k] if sim.skills.has(k) else ""
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 10)
		var name_l := _label(nm + lv, 17, Color.WHITE, false)
		name_l.autowrap_mode = TextServer.AUTOWRAP_OFF
		name_l.custom_minimum_size.x = 150
		row.add_child(name_l)
		var bar := ProgressBar.new()
		bar.custom_minimum_size = Vector2(240, 16)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.show_percentage = false
		bar.max_value = maxf(1.0, float(sim.dmg_by[keys[0]]))
		bar.value = sim.dmg_by[k]
		var col := Color("9fb0c3")
		if GData.SKILLS.has(k):
			col = GData.ELEMS[GData.SKILLS[k]["elem"]]["color"]
		elif String(k).begins_with("res_"):
			col = GData.ELEMS[String(k).trim_prefix("res_")]["color"]
		bar.add_theme_stylebox_override("fill", _sb(col, col, 0, 4))
		bar.add_theme_stylebox_override("background", _sb(Color("2a3442"), Color("2a3442"), 0, 4))
		row.add_child(bar)
		var pct := _label("%d%%" % int(roundf(100.0 * sim.dmg_by[k] / maxf(total, 1.0))), 17, TEXT_DIM, false)
		pct.autowrap_mode = TextServer.AUTOWRAP_OFF
		pct.custom_minimum_size.x = 48
		row.add_child(pct)
		vb.add_child(row)
	vb.add_child(_menu_button("再来一局", func(): battle.start(battle.sim.cls)))
	vb.add_child(_menu_button("换职业", func(): battle.back_to_menu()))

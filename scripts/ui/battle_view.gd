class_name BattleView
extends Node2D
## 战斗画面(占位图形,画风方向 S3:明亮、圆润、柔和阴影)。2.5D:世界 y 压扁 0.75 当作斜俯视,
## 单位立在脚底点上、身体往上画,脚下椭圆影子,按脚底 y 排序遮挡。规则全在 Sim。

const TILT := 0.75
const OUTLINE := Color(0.10, 0.12, 0.18, 0.9)

var sim: Sim
var cam := Vector2.ZERO
var shake := 0.0
var font: Font
var t := 0.0

func _ready() -> void:
	font = ThemeDB.fallback_font

func world_to_screen(p: Vector2) -> Vector2:
	var vs := get_viewport_rect().size
	return Vector2(p.x - cam.x, (p.y - cam.y) * TILT) + vs / 2.0

func screen_to_world(s: Vector2) -> Vector2:
	var vs := get_viewport_rect().size
	var d := s - vs / 2.0
	return Vector2(d.x + cam.x, d.y / TILT + cam.y)

func _process(delta: float) -> void:
	t += delta
	if sim == null:
		return
	cam = cam.lerp(sim.ppos, minf(1.0, delta * 10.0))
	_player_act(delta)
	queue_redraw()

func _ellipse(c: Vector2, r: float, col: Color, filled := true, width := 2.0) -> void:
	draw_set_transform(c, 0.0, Vector2(1.0, TILT))
	if filled:
		draw_circle(Vector2.ZERO, r, col)
	else:
		draw_arc(Vector2.ZERO, r, 0.0, TAU, 48, col, width / TILT)
	draw_set_transform(Vector2.ZERO)

## 圆润的“立体”身体:底色 + 上方亮面 + 描边。
func _blob(foot: Vector2, r: float, h: float, col: Color, flash := 0.0) -> void:
	var c := foot - Vector2(0, h)
	var base := col.lerp(Color.WHITE, flash)
	draw_circle(c, r + 2.0, OUTLINE)
	draw_circle(c, r, base.darkened(0.15))
	draw_circle(c - Vector2(r * 0.18, r * 0.22), r * 0.72, base)
	draw_circle(c - Vector2(r * 0.35, r * 0.42), r * 0.25, base.lightened(0.45))

func _draw() -> void:
	if sim == null:
		return
	var vs := get_viewport_rect().size
	var view := Rect2(screen_to_world(Vector2.ZERO) - Vector2(200, 200), Vector2(vs.x, vs.y / TILT) + Vector2(400, 400))
	_draw_ground(view)
	for z in sim.zones:
		_draw_zone(z)
	for l in sim.lairs:
		_draw_lair(l)
	for c in sim.chests:
		if view.has_point(c.pos):
			_draw_chest(c)
	for g in sim.pickups:
		if view.has_point(g.pos):
			_draw_pickup(g)
	# 单位按脚底 y 排序
	var units: Array = []
	for o in sim.obstacles:
		var p := Vector2(o.x, o.y)
		if view.grow(o.z).has_point(p):
			units.append([p.y, 0, o])
	for e in sim.enemies:
		if e.alive and view.has_point(e.pos):
			units.append([e.pos.y, 1, e])
	for c in sim.clones:
		units.append([c.pos.y, 2, c])
	units.append([sim.ppos.y, 3, null])
	units.sort_custom(func(a, b): return a[0] < b[0])
	for u in units:
		match u[1]:
			0: _draw_rock(u[2])
			1: _draw_enemy(u[2])
			2: _draw_clone(u[2])
			3: _draw_player()
	for p in sim.projs:
		_draw_proj(p)
	for b in sim.bullets:
		var s := world_to_screen(b.pos) - Vector2(0, 18)
		draw_circle(s, b.r + 3.0, Color(0.6, 0.1, 0.9, 0.35))
		draw_circle(s, b.r, Color("e05cff"))
	for f in sim.fx:
		_draw_fx(f)
	for tx in sim.texts:
		if tx.kind != "":
			_draw_reward(tx)
			continue
		var a: float = 1.0 - tx.t / 0.7
		var s := world_to_screen(tx.pos) - Vector2(0, 30)
		var size := 26 if tx.big else 18
		draw_string_outline(font, s, Lang.check(tx.text), HORIZONTAL_ALIGNMENT_CENTER, -1, size, 5, Color(0, 0, 0, a * 0.8))
		draw_string(font, s, tx.text, HORIZONTAL_ALIGNMENT_CENTER, -1, size, Color(tx.color, a))

## 击杀奖励:魔兽争霸赏金式的 “+数字” 从尸体处慢慢上飘、最后 0.4 秒淡出;金币带金币图标。
func _draw_reward(tx: Sim.FText) -> void:
	var a := clampf((1.1 - tx.t) / 0.4, 0.0, 1.0)
	var pop := 1.0 + 0.35 * maxf(0.0, 1.0 - tx.t / 0.12)
	var size := int((22.0 if tx.big else 17.0) * pop)
	var s := world_to_screen(tx.pos)
	var w := font.get_string_size(tx.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var icon := 0.0
	if tx.kind == "gold":
		icon = size * 0.95
		UIArt.draw(self, "icons/common/gold_coin.png", Rect2(s + Vector2(-(w + icon) / 2.0, -size * 0.8), Vector2(icon, icon)), Color(1, 1, 1, a))
	var p := s + Vector2(-(w + icon) / 2.0 + icon, 0)
	draw_string_outline(font, p, tx.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 5, Color(0.05, 0.03, 0.1, a * 0.85))
	draw_string(font, p, tx.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(tx.color, a))

func _draw_ground(view: Rect2) -> void:
	var m: Dictionary = WorldData.MAPS[sim.map_i]
	var tile := 160.0
	var x0 := floori(view.position.x / tile)
	var y0 := floori(view.position.y / tile)
	for x in range(x0, x0 + int(view.size.x / tile) + 2):
		for y in range(y0, y0 + int(view.size.y / tile) + 2):
			var col: Color = m.ground if (x + y) % 2 == 0 else m.ground2
			var a := world_to_screen(Vector2(x * tile, y * tile))
			draw_rect(Rect2(a, Vector2(tile, tile * TILT) + Vector2(1, 1)), col)
	# 地图边界
	var h := WorldData.MAP_SIZE / 2.0
	var corners := [Vector2(-h, -h), Vector2(h, -h), Vector2(h, h), Vector2(-h, h), Vector2(-h, -h)]
	var pts := PackedVector2Array()
	for c in corners:
		pts.append(world_to_screen(c))
	draw_polyline(pts, Color(0.9, 0.4, 0.4, 0.8), 6.0)

func _draw_rock(o: Vector3) -> void:
	var foot := world_to_screen(Vector2(o.x, o.y))
	_ellipse(foot + Vector2(6, 4), o.z * 1.05, Color(0, 0, 0, 0.25))
	var col := Color("8b8f9c")
	draw_set_transform(foot - Vector2(0, o.z * 0.35), 0.0, Vector2(1.0, 0.8))
	draw_circle(Vector2.ZERO, o.z + 3.0, OUTLINE)
	draw_circle(Vector2.ZERO, o.z, col.darkened(0.2))
	draw_circle(Vector2(-o.z * 0.2, -o.z * 0.25), o.z * 0.7, col)
	draw_circle(Vector2(-o.z * 0.35, -o.z * 0.45), o.z * 0.25, col.lightened(0.35))
	draw_set_transform(Vector2.ZERO)

func _enemy_color(e: Sim.Enemy) -> Color:
	var tint: Color = WorldData.MAPS[sim.map_i].tint
	match e.beh:
		"swarm": return tint.lerp(Color("b9a8ff"), 0.5)
		"bat": return Color("7f6bd6").lerp(tint, 0.3)
		"golem": return Color("9aa38a")
		"shroom": return Color("d06bd8")
		"charger": return Color("c9674f")
		"assassin": return Color("5b6d8f")
		"boss": return Color("ffb347") if e.boss.get("kind", "") == "timed" else Color("8fd46b")
	return Color.WHITE

func _draw_enemy(e: Sim.Enemy) -> void:
	var foot := world_to_screen(e.pos)
	_ellipse(foot, e.r * 0.95, Color(0, 0, 0, 0.28))
	var col := _enemy_color(e)
	if e.freeze_t > 0.0:
		col = col.lerp(Color("bfefff"), 0.6)
	elif e.burn_t > 0.0:
		col = col.lerp(Color("ff8a3d"), 0.25)
	var h := e.r * (1.6 if e.beh == "bat" else 0.9) + (sin(t * 6.0 + e.id) * 3.0 if e.beh == "bat" else 0.0)
	if e.hidden:
		col.a = 0.25
	if e.orb:
		var k := 1.0 - e.state_t / 4.0
		_blob(foot, e.r, e.r, Color("ff5050").lerp(Color.WHITE, 0.5 * sin(t * (6 + k * 20)) * 0.5 + 0.25))
		return
	if e.elite or not e.boss.is_empty():
		_ellipse(foot, e.r * 1.15, Color(1.0, 0.82, 0.3, 0.6), false, 4.0)
	var art := _enemy_art(e)
	if art != "":
		_draw_enemy_art(e, art, foot)
		return
	_blob(foot, e.r, h, col, e.flash * 8.0)
	# 眼睛
	var c := foot - Vector2(0, h)
	var dir := (sim.ppos - e.pos).normalized()
	for s in [-1.0, 1.0]:
		var eye := c + Vector2(s * e.r * 0.32 + dir.x * e.r * 0.2, -e.r * 0.1)
		draw_circle(eye, e.r * 0.18, Color.WHITE)
		draw_circle(eye + dir * e.r * 0.06, e.r * 0.09, Color("1c2030"))
	if not e.boss.is_empty() and e.boss.get("asleep", false):
		draw_string(font, c + Vector2(e.r, -e.r), "Zz", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color("e8ecff"))
	if (e.elite or not e.boss.is_empty()) and e.hp < e.maxhp:
		var w := e.r * 2.4
		var top := c - Vector2(w / 2.0, e.r + 16.0)
		draw_rect(Rect2(top, Vector2(w, 7)), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(top, Vector2(w * e.hp / e.maxhp, 7)), Color("ff5a5a"))

## 有正式模型的怪:行为 → 模型(首领按模板)。没有的返回 ""(仍画占位圆球)。
const ENEMY_ART := {"charger": ["charger", 18.0]}
const BOSS_ART := {"colossus": ["colossus", 46.0]}

func _enemy_art(e: Sim.Enemy) -> String:
	var a: Array = BOSS_ART.get(e.boss.get("tpl", ""), []) if not e.boss.is_empty() else ENEMY_ART.get(e.beh, [])
	return a[0] if not a.is_empty() and UnitArt.has(a[0]) else ""

func _draw_enemy_art(e: Sim.Enemy, id: String, foot: Vector2) -> void:
	var base: float = (BOSS_ART.get(e.boss.get("tpl", ""), []) if not e.boss.is_empty() else ENEMY_ART[e.beh])[1]
	var k := e.r / base
	var v := e.dir if e.dir.length() > 0.05 else sim.ppos - e.pos
	var d := UnitArt.dir_of(v, TILT)
	var act := "walk" if UnitArt.has(id, "walk") else "idle"
	# 冻住、眩晕时停在当前帧;每只怪错开相位,免得整群同步迈腿
	var time := e.id * 0.137 if e.freeze_t > 0.0 or e.stun_t > 0.0 else t + e.id * 0.137
	var bob := 0.0
	if act == "idle" and UnitArt.info(id, act).frames == 1:
		bob = absf(sin(t * 4.0 + e.id)) * 3.0 * k
	var mod := Color.WHITE
	if e.freeze_t > 0.0:
		mod = Color(0.7, 0.9, 1.35)
	elif e.burn_t > 0.0:
		mod = Color(1.25, 0.9, 0.75)
	if e.flash > 0.0:
		mod = mod.lerp(Color(2.2, 2.2, 2.2), clampf(e.flash * 8.0, 0.0, 1.0))
	if e.hidden:
		mod.a = 0.25
	var h := UnitArt.draw(self, id, act, d, time, foot - Vector2(0, bob), k, mod)
	if not e.boss.is_empty() and e.boss.get("asleep", false):
		draw_string(font, foot + Vector2(e.r, -h), "Zz", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color("e8ecff"))
	if (e.elite or not e.boss.is_empty()) and e.hp < e.maxhp:
		var w := e.r * 2.4
		var top := foot - Vector2(w / 2.0, h + 12.0)
		draw_rect(Rect2(top, Vector2(w, 7)), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(top, Vector2(w * e.hp / e.maxhp, 7)), Color("ff5a5a"))

## 法师的动作:受击 > 移动走路 > 施法 > 待机。受击、施法各播完一遍。
var _p_act := "idle"
var _p_act_t := 0.0
var _p_hp := -1.0
var _p_casts := 0

func _player_act(delta: float) -> void:
	_p_act_t += delta
	var hurt := _p_hp >= 0.0 and sim.php < _p_hp - 0.01
	_p_hp = sim.php
	var moving := sim.move_dir.length() > 0.1
	var casted := sim.cast_seq != _p_casts
	_p_casts = sim.cast_seq
	var busy := (_p_act == "hurt" or _p_act == "cast") and _p_act_t < UnitArt.length("mage", _p_act)
	if hurt and UnitArt.has("mage", "hurt") and _p_act != "hurt":
		_set_p_act("hurt")
	elif moving:
		if _p_act != "walk" and not (busy and _p_act == "hurt"):
			_set_p_act("walk")
	elif busy:
		pass
	elif casted and UnitArt.has("mage", "cast"):
		_set_p_act("cast")
	elif _p_act != "idle":
		_set_p_act("idle")

func _set_p_act(a: String) -> void:
	_p_act = a
	_p_act_t = 0.0

func _draw_player() -> void:
	var foot := world_to_screen(sim.ppos)
	_ellipse(foot, 18.0, Color(0, 0, 0, 0.3))
	if sim.php > 0.0 and sim.pinv > 0.0 and fmod(t, 0.2) < 0.1:
		return
	if UnitArt.has("mage", _p_act):
		var v := sim.move_dir if sim.move_dir.length() > 0.1 else sim.pface
		var h := UnitArt.draw(self, "mage", _p_act, UnitArt.dir_of(v, TILT), _p_act_t, foot)
		var mid := foot - Vector2(0, h * 0.5)
		if sim.shield > 0.0:
			draw_arc(mid, 46.0, 0.0, TAU, 40, Color(0.7, 0.92, 1.0, 0.8), 4.0)
		if sim.phoenix_t > 0.0:
			draw_circle(mid, 48.0, Color(1.0, 0.5, 0.1, 0.35))
		return
	var bob := sin(t * 10.0) * 2.0 if sim.move_dir.length() > 0.1 else 0.0
	var c := foot - Vector2(0, 26 + bob)
	# 法袍
	var robe := PackedVector2Array([c + Vector2(-16, -6), c + Vector2(16, -6), c + Vector2(20, 24), c + Vector2(-20, 24)])
	draw_colored_polygon(robe, Color("b8462e"))
	draw_polyline(robe + PackedVector2Array([robe[0]]), OUTLINE, 2.0)
	_blob(foot - Vector2(0, 8), 14.0, 34 + bob, Color("f2c9a0"))
	# 兜帽
	draw_circle(c - Vector2(0, 10), 15.0, Color("8f2f22"))
	draw_circle(c - Vector2(-2, 6), 10.0, Color("f2c9a0"))
	# 法杖
	var sx := 22.0 * signf(sim.pface.x if absf(sim.pface.x) > 0.1 else 1.0)
	draw_line(c + Vector2(sx, 24), c + Vector2(sx, -26), Color("6b4a2b"), 4.0)
	draw_circle(c + Vector2(sx, -30), 7.0 + sin(t * 8.0), Color("ffb347"))
	if sim.shield > 0.0:
		draw_arc(c, 38.0, 0.0, TAU, 40, Color(0.7, 0.92, 1.0, 0.8), 4.0)
	if sim.phoenix_t > 0.0:
		draw_circle(c, 40.0, Color(1.0, 0.5, 0.1, 0.35))

func _draw_clone(cl: Sim.Clone) -> void:
	var foot := world_to_screen(cl.pos)
	_ellipse(foot, 12.0, Color(0, 0, 0, 0.2))
	var col := Color(0.6, 0.85, 1.0, 0.75) if cl.spirit else Color(0.85, 0.7, 1.0, 0.6)
	_blob(foot, 11.0, 28.0, col)

func _draw_pickup(g: Sim.Pickup) -> void:
	var s := world_to_screen(g.pos)
	match g.kind:
		"xp":
			var r := 5.0 + minf(10.0, log(float(g.value)) * 2.0)
			draw_circle(s - Vector2(0, 6), r + 2.0, Color(0.2, 0.6, 1.0, 0.4))
			draw_circle(s - Vector2(0, 6), r, Color("6fd3ff"))
		"gold":
			draw_circle(s - Vector2(0, 6), 8.0, OUTLINE)
			draw_circle(s - Vector2(0, 6), 6.5, Color("ffd84a"))
		"magnet":
			draw_rect(Rect2(s - Vector2(4, 400), Vector2(8, 394)), Color(0.5, 0.8, 1.0, 0.25))
			draw_arc(s - Vector2(0, 14), 10.0, PI, TAU, 16, Color("ff4a4a"), 6.0)
		"fruit":
			draw_circle(s - Vector2(0, 8), 10.0, Color("ff6b6b"))
			draw_circle(s - Vector2(3, 12), 3.0, Color.WHITE)

func _draw_chest(c: Sim.Chest) -> void:
	var s := world_to_screen(c.pos)
	_ellipse(s, 26.0, Color(0, 0, 0, 0.3))
	var col := Color("c58a3a") if not c.free else Color("b58cff")
	draw_rect(Rect2(s - Vector2(24, 34), Vector2(48, 32)), OUTLINE)
	draw_rect(Rect2(s - Vector2(22, 32), Vector2(44, 28)), col)
	draw_rect(Rect2(s - Vector2(22, 32), Vector2(44, 9)), col.lightened(0.3))
	draw_rect(Rect2(s - Vector2(4, 26), Vector2(8, 10)), Color("ffd84a"))
	var label := Lang.t("免费") if c.free else str(c.price)
	var ok := c.free or sim.gold >= c.price
	draw_string_outline(font, s - Vector2(0, 44), Lang.check(label), HORIZONTAL_ALIGNMENT_CENTER, -1, 20, 5, OUTLINE)
	draw_string(font, s - Vector2(0, 44), label, HORIZONTAL_ALIGNMENT_CENTER, -1, 20, Color("ffd84a") if ok else Color("ff6060"))
	if c.stand > 0.0:
		draw_arc(s - Vector2(0, 18), 30.0, -PI / 2, -PI / 2 + TAU * minf(1.0, c.stand / 0.5), 24, Color.WHITE, 4.0)

func _draw_lair(l: Sim.Lair) -> void:
	var s := world_to_screen(l.pos)
	_ellipse(s, 450.0, Color(0.3, 0.1, 0.35, 0.18))
	_ellipse(s, 450.0, Color(0.8, 0.5, 1.0, 0.5), false, 3.0)
	_ellipse(s, 120.0, Color(0.25, 0.2, 0.3, 0.6))
	var rec := sim.lair_rec_level(l)
	var txt := Lang.t("巢穴 · 推荐 Lv%d") % rec if not l.boss.is_empty() else Lang.t("重生 %d 秒") % int(ceil(l.respawn_t))
	var col := Color("8fe388") if sim.level >= rec else Color("ff8a8a")
	draw_string_outline(font, s - Vector2(0, 150), Lang.check(txt), HORIZONTAL_ALIGNMENT_CENTER, -1, 24, 6, OUTLINE)
	draw_string(font, s - Vector2(0, 150), txt, HORIZONTAL_ALIGNMENT_CENTER, -1, 24, col)

func _draw_zone(z: Sim.Zone) -> void:
	var s := world_to_screen(z.pos)
	match z.kind:
		"warn":
			var k := clampf(z.t / z.dur, 0.0, 1.0)
			var col := Color(1.0, 0.25, 0.2, 0.22)
			var edge := Color(1.0, 0.35, 0.3, 0.8)
			match z.shape:
				"circle":
					_ellipse(s, z.r, col)
					_ellipse(s, z.r * k, Color(1.0, 0.3, 0.25, 0.3))
					_ellipse(s, z.r, edge, false, 3.0)
				"ring":
					_ellipse(s, z.r, col)
					_ellipse(s, z.r2, Color(0.2, 0.9, 0.4, 0.25))
					_ellipse(s, z.r, edge, false, 3.0)
					_ellipse(s, z.r2, edge, false, 3.0)
				"line":
					var a := z.pos + z.dir.orthogonal() * z.r / 2.0
					var b := z.pos - z.dir.orthogonal() * z.r / 2.0
					var pts := PackedVector2Array([world_to_screen(a), world_to_screen(a + z.dir * z.length),
						world_to_screen(b + z.dir * z.length), world_to_screen(b)])
					draw_colored_polygon(pts, col)
					var pk := PackedVector2Array([world_to_screen(a), world_to_screen(a + z.dir * z.length * k),
						world_to_screen(b + z.dir * z.length * k), world_to_screen(b)])
					draw_colored_polygon(pk, Color(1.0, 0.3, 0.25, 0.3))
				"cone":
					var pts2 := PackedVector2Array([s])
					for i in 13:
						var ang := z.dir.angle() - z.arc / 2.0 + z.arc * i / 12.0
						pts2.append(world_to_screen(z.pos + Vector2.RIGHT.rotated(ang) * z.r))
					draw_colored_polygon(pts2, col)
					var pts3 := PackedVector2Array([s])
					for i in 13:
						var ang2 := z.dir.angle() - z.arc / 2.0 + z.arc * i / 12.0
						pts3.append(world_to_screen(z.pos + Vector2.RIGHT.rotated(ang2) * z.r * k))
					draw_colored_polygon(pts3, Color(1.0, 0.3, 0.25, 0.3))
		"rain", "lava", "embers":
			_ellipse(s, z.r, Color(1.0, 0.45, 0.15, 0.25))
			_ellipse(s, z.r, Color(1.0, 0.6, 0.2, 0.6), false, 2.0)
			if z.kind == "rain":
				for i in 4:
					var off := Vector2.RIGHT.rotated(t * 3.0 + i * 1.7) * z.r * 0.6 * fmod(t + i * 0.3, 1.0)
					draw_circle(world_to_screen(z.pos + off) - Vector2(0, 40.0 * (1.0 - fmod(t * 2.0 + i * 0.25, 1.0))), 7.0, Color("ffb347"))
		"blizzard":
			_draw_blizzard(z, s)
		"well":
			_ellipse(s, z.r, Color(0.9, 0.85, 0.3, 0.22))
			_ellipse(s, z.r, Color(1.0, 0.95, 0.5, 0.8), false, 3.0)
		"ice":
			_ellipse(s, z.r, Color(0.75, 0.95, 1.0, 0.3))
		"blood":
			_ellipse(s, z.r, Color(0.7, 0.05, 0.1, 0.35))
		"vine":
			_ellipse(s, z.r, Color(0.2, 0.55, 0.2, 0.3))
			_ellipse(s, z.r, Color(0.3, 0.8, 0.3, 0.9), false, 6.0)

## 暴风雪:淡蓝霜面 + 斜着落下的冰屑与雪片,数量随面积增加;罩住全屏时(永冬)再压一层冷色。
func _draw_blizzard(z: Sim.Zone, s: Vector2) -> void:
	var fade := clampf(minf(z.t / 0.3, (z.dur - z.t) / 0.5), 0.0, 1.0)
	var full := z.r >= Sim.BLIZZARD_SCREEN_R
	if full:
		var vs := get_viewport_rect().size
		draw_rect(Rect2(Vector2.ZERO, vs), Color(0.75, 0.9, 1.0, 0.13 * fade))
	else:
		_ellipse(s, z.r, Color(0.75, 0.92, 1.0, 0.2 * fade))
		_ellipse(s, z.r, Color(0.85, 0.97, 1.0, 0.55 * fade), false, 3.0)
		_ellipse(s, z.r * (0.55 + 0.1 * sin(t * 2.0)), Color(0.9, 0.98, 1.0, 0.1 * fade))
	var n := clampi(int(z.r * z.r / 1800.0), 24, 260)
	var fall := Vector2(-0.45, 1.0).normalized()
	var zid := float(z.get_instance_id() % 997)
	for i in n:
		# 每片固定一个落点,按自己的周期从高处斜落下来
		var h := fposmod(sin(i * 12.9898 + zid * 7.1) * 43758.5453, 1.0)
		var h2 := fposmod(sin(i * 78.233 + zid * 3.3) * 12543.123, 1.0)
		var ang := h * TAU
		var dist := sqrt(h2) * z.r
		var ground := world_to_screen(z.pos + Vector2.RIGHT.rotated(ang) * dist)
		var ph := fposmod(t * (1.1 + h2 * 0.8) + h, 1.0)
		var p := ground - fall * (1.0 - ph) * 150.0
		var a := fade * minf(1.0, (1.0 - ph) * 4.0) * 0.9
		if i % 3 == 0:
			draw_line(p, p + fall * 16.0, Color(0.85, 0.96, 1.0, a), 2.5)
		else:
			draw_circle(p, 2.0 + h * 2.0, Color(1, 1, 1, a))
		if ph > 0.92:
			draw_circle(ground, 5.0, Color(0.8, 0.95, 1.0, (1.0 - ph) * 8.0 * 0.5 * fade))

func _draw_proj(p: Sim.Proj) -> void:
	var s := world_to_screen(p.pos) - Vector2(0, 22)
	var col: Color = SkillData.SCHOOLS.get(p.school, {"color": Color.WHITE}).color
	draw_circle(s, p.r + 5.0, Color(col, 0.3))
	draw_circle(s, p.r, col)
	draw_circle(s - Vector2(p.r * 0.3, p.r * 0.3), p.r * 0.4, Color(1, 1, 1, 0.8))

func _draw_fx(f: Sim.Fx) -> void:
	var k := f.t / f.dur
	var s := world_to_screen(f.pos)
	match f.kind:
		"ring":
			_ellipse(s, f.r * (0.6 + 0.4 * k), Color(f.color, 0.8 * (1.0 - k)), false, 6.0)
		"boom", "slam":
			_ellipse(s, f.r * (0.5 + 0.5 * k), Color(f.color, 0.45 * (1.0 - k)))
		"charge", "star":
			_ellipse(s, f.r * (1.0 - k * 0.5), Color(f.color, 0.4), false, 3.0)
		"dash":
			draw_circle(s - Vector2(0, 26), 20.0 * (1.0 - k), Color(f.color, 0.5))
		"shield":
			draw_arc(s - Vector2(0, 26), 40.0 + 10.0 * k, 0.0, TAU, 40, Color(f.color, 1.0 - k), 4.0)

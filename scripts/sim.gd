class_name Sim
extends RefCounted
## 战斗模拟:不依赖任何节点,渲染层(battle.gd)与无头测试(tests/bot_run.gd)共用。

const PR := 14.0            # 玩家碰撞半径
const CELL := 72.0          # 空间网格边长
const MAX_ENEMIES := 240
const BOSS_TIME := 360.0
const ELITE_TIMES := [90.0, 180.0, 270.0]

class Enemy:
	var id := 0
	var kind := ""
	var pos := Vector2.ZERO
	var kb := Vector2.ZERO
	var hp := 1.0
	var max_hp := 1.0
	var r := 12.0
	var speed := 60.0
	var dmg := 5.0
	var xp := 1
	var elite := false
	var boss := false
	var slow_t := 0.0
	var slow_amt := 0.0
	var freeze_t := 0.0
	var burn_t := 0.0
	var burn_dps := 0.0
	var burn_acc := 0.0
	var touch_cd := 0.0
	var orb_cd := 0.0
	var flash := 0.0
	var state := 0          # 0 追击 1 蓄力 2 冲刺/施法
	var state_t := 0.0
	var aim := Vector2.RIGHT
	var shoot_t := 2.0
	var phase := 0
	var dead := false

class Proj:
	var kind := ""
	var skill := ""
	var elem := ""
	var pos := Vector2.ZERO
	var vel := Vector2.ZERO
	var r := 8.0
	var dmg := 0.0
	var pierce := 0
	var life := 1.5
	var age := 0.0
	var out_t := 0.0        # 回旋刃飞出时长
	var hits := {}
	var dead := false

class Bullet:
	var pos := Vector2.ZERO
	var vel := Vector2.ZERO
	var r := 7.0
	var dmg := 6.0
	var life := 5.0

class Zone:
	var kind := ""
	var skill := ""
	var elem := ""
	var pos := Vector2.ZERO
	var r := 80.0
	var t := 3.0
	var dur := 3.0
	var acc := 0.0
	var dmg := 5.0
	var slow := 0.0

class Pickup:
	var kind := "xp"        # xp / heart / magnet / chest
	var pos := Vector2.ZERO
	var value := 1
	var pull := false

class Fx:
	var kind := ""          # boom / ring / line / warn / slash / bolt
	var pos := Vector2.ZERO
	var pos2 := Vector2.ZERO
	var r := 0.0
	var t := 0.0
	var dur := 0.3
	var color := Color.WHITE

class FText:
	var pos := Vector2.ZERO
	var s := ""
	var t := 0.0
	var crit := false

var rng := RandomNumberGenerator.new()
var state := "play"         # play / choose / won / lost
var time := 0.0
var view := Vector2(1280, 720)

# 玩家
var cls := "mage"
var ppos := Vector2.ZERO
var pface := Vector2.RIGHT
var php := 100.0
var pmax := 100.0
var pspeed := 220.0
var pinv := 0.0
var hurt_flash := 0.0
var dash_cd := 0.0
var dash_cd_max := 4.0
var dash_t := 0.0
var dash_vel := Vector2.ZERO
var dash_hits := {}
var haste_t := 0.0
var dmg_mult := 1.0
var cd_mult := 1.0
var area_mult := 1.0
var crit := 0.05
var crit_dmg := 1.5
var pickup_r := 90.0
var armor := 0.0
var regen := 0.0
var proj_bonus := 0

var level := 1
var xp := 0
var xp_need := 10
var kills := 0
var skills := {}            # id -> 等级
var skill_order: Array = []
var cds := {}
var passives := {}
var passive_order: Array = []
var res_tier := {"fire": 0, "frost": 0, "storm": 0, "blade": 0}
var dmg_by := {}
var dmg_taken := 0.0
var orb_angle := 0.0
var static_acc := 0.0

var enemies: Array = []
var projs: Array = []
var ebullets: Array = []
var zones: Array = []
var pickups: Array = []
var timers: Array = []
var fx: Array = []
var texts: Array = []
var spawn_queue: Array = []
var grid := {}
var next_id := 1
var boss: Enemy = null
var boss_spawned := false
var bosses_killed := 0

# 导演
var spawn_acc := 0.0
var elite_i := 0
var next_swarm := 45.0

# 升级三选一
var offer_queue: Array = [] # 每项是 bool:是否宝箱(稀有)
var offer: Array = []
var offer_ver := 0
var rerolls := 2
var announce: Array = []    # HUD 横幅文字(渲染层取走)
var peak_enemies := 0


func start(p_cls: String, p_seed: int = 0) -> void:
	cls = p_cls
	if p_seed != 0:
		rng.seed = p_seed
	else:
		rng.randomize()
	var c: Dictionary = GData.CLASSES[cls]
	dash_cd_max = c["dash_cd"]
	_learn_skill(c["start"], 1)
	recalc()
	php = pmax


# ───────────────────────── 属性 ─────────────────────────

func pl(id: String) -> int:
	return int(passives.get(id, 0))


func elem_points(elem: String) -> int:
	var n := 0
	for id in skills:
		if GData.SKILLS[id]["elem"] == elem:
			n += int(skills[id])
	return n


func recalc() -> void:
	for e in GData.ELEM_ORDER:
		var pts := elem_points(e)
		var t := 2 if pts >= GData.RES_T2 else (1 if pts >= GData.RES_T1 else 0)
		if t > int(res_tier[e]):
			var info: Dictionary = GData.ELEMS[e]
			announce.append("%s共鸣 %s阶:%s" % [info["name"], "一" if t == 1 else "二", info["t1"] if t == 1 else info["t2"]])
		res_tier[e] = t
	var c: Dictionary = GData.CLASSES[cls]
	var old_max := pmax
	pmax = float(c["hp"]) + 20.0 * pl("vigor")
	if pmax > old_max:
		php += pmax - old_max
	pspeed = float(c["speed"]) * (1.0 + 0.07 * pl("swift"))
	dmg_mult = 1.0 + 0.10 * pl("might")
	cd_mult = pow(0.92, pl("haste"))
	area_mult = (1.0 + 0.10 * pl("reach")) * float(c.get("area", 1.0))
	crit = 0.05 + float(c.get("crit", 0.0)) + 0.06 * pl("crit") + (0.15 if res_tier["blade"] >= 1 else 0.0)
	crit_dmg = 1.5 + (0.6 if res_tier["blade"] >= 2 else 0.0)
	pickup_r = 90.0 * (1.0 + 0.3 * pl("magnet"))
	armor = 1.0 - (1.0 - float(c.get("armor", 0.0))) * pow(0.93, pl("armor"))
	regen = float(c.get("regen", 0.0)) + 0.6 * pl("regen")
	proj_bonus = pl("multishot")


func sv(id: String, key: String) -> float:
	return GData.skill_value(id, key, int(skills[id]))


func _learn_skill(id: String, lv: int) -> void:
	if not skills.has(id):
		skill_order.append(id)
		cds[id] = 0.4
	skills[id] = lv


# ───────────────────────── 主循环 ─────────────────────────

func step(dt: float, move: Vector2, want_dash: bool) -> void:
	if state != "play":
		return
	time += dt
	_update_player(dt, move, want_dash)
	_director(dt)
	_build_grid()
	_update_skills(dt)
	_update_projs(dt)
	_update_zones(dt)
	_update_timers(dt)
	_update_enemies(dt)
	_update_ebullets(dt)
	_update_pickups(dt)
	_flush(dt)
	if state == "play" and not offer_queue.is_empty():
		_make_offer()


func _flush(dt: float) -> void:
	for s in spawn_queue:
		enemies.append(s)
	spawn_queue.clear()
	enemies = enemies.filter(func(e): return not e.dead)
	projs = projs.filter(func(p): return not p.dead)
	peak_enemies = maxi(peak_enemies, enemies.size())
	for f: Fx in fx:
		f.t += dt
	fx = fx.filter(func(f): return f.t < f.dur)
	for t: FText in texts:
		t.t += dt
	texts = texts.filter(func(t): return t.t < 0.7)


func _update_timers(dt: float) -> void:
	var due: Array = []
	var keep: Array = []
	for t in timers:
		t[0] -= dt
		if t[0] <= 0.0:
			due.append(t[1])
		else:
			keep.append(t)
	timers = keep
	for c in due:
		c.call()


func after(delay: float, c: Callable) -> void:
	timers.append([delay, c])


# ───────────────────────── 玩家 ─────────────────────────

func _update_player(dt: float, move: Vector2, want_dash: bool) -> void:
	pinv = maxf(0.0, pinv - dt)
	hurt_flash = maxf(0.0, hurt_flash - dt)
	dash_cd = maxf(0.0, dash_cd - dt)
	haste_t = maxf(0.0, haste_t - dt)
	if move.length() > 0.1:
		pface = move.normalized()
	if want_dash and dash_cd <= 0.0 and dash_t <= 0.0:
		_dash()
	if dash_t > 0.0:
		dash_t -= dt
		ppos += dash_vel * dt
		if cls == "guardian":
			for e: Enemy in query(ppos, 36.0):
				if not dash_hits.has(e.id):
					dash_hits[e.id] = true
					knock(e, (e.pos - ppos).normalized() * 320.0)
					hit(e, 40.0 + level * 2.0, "blade", "dash")
	else:
		ppos += move.limit_length(1.0) * pspeed * dt
	php = minf(pmax, php + regen * dt)


func _dash() -> void:
	dash_cd = dash_cd_max
	match cls:
		"mage":
			var from := ppos
			ppos += pface * 210.0
			pinv = maxf(pinv, 0.4)
			add_fx("ring", from, 100.0 * area_mult, 0.35, GData.ELEMS["fire"]["color"])
			add_fx("ring", ppos, 30.0, 0.25, Color.WHITE)
			_build_grid()
			explode(from, 100.0 * area_mult, 30.0 + level * 3.0, "fire", "dash")
		"ranger":
			dash_t = 0.2
			dash_vel = pface * 900.0
			pinv = maxf(pinv, 0.3)
			haste_t = 2.2
		"guardian":
			dash_t = 0.25
			dash_vel = pface * 960.0
			pinv = maxf(pinv, 0.35)
			dash_hits = {}


func damage_player(d: float) -> void:
	if pinv > 0.0 or state != "play":
		return
	var real := d * (1.0 - armor)
	php -= real
	dmg_taken += real
	pinv = 0.3
	hurt_flash = 0.25
	if php <= 0.0:
		php = 0.0
		state = "lost"


func heal(v: float) -> void:
	php = minf(pmax, php + v)


# ───────────────────────── 网格与查询 ─────────────────────────

func _build_grid() -> void:
	grid.clear()
	for e: Enemy in enemies:
		if e.dead:
			continue
		var k := Vector2i(floori(e.pos.x / CELL), floori(e.pos.y / CELL))
		if grid.has(k):
			grid[k].append(e)
		else:
			grid[k] = [e]


func query(pos: Vector2, radius: float) -> Array:
	var out: Array = []
	var pad := radius + 56.0   # 最大敌人半径
	var x0 := floori((pos.x - pad) / CELL)
	var x1 := floori((pos.x + pad) / CELL)
	var y0 := floori((pos.y - pad) / CELL)
	var y1 := floori((pos.y + pad) / CELL)
	for cx in range(x0, x1 + 1):
		for cy in range(y0, y1 + 1):
			var cell = grid.get(Vector2i(cx, cy))
			if cell == null:
				continue
			for e in cell:
				if e.dead:
					continue
				var rr: float = radius + e.r
				if pos.distance_squared_to(e.pos) <= rr * rr:
					out.append(e)
	return out


func nearest(pos: Vector2, max_d: float, skip: Dictionary = {}) -> Enemy:
	var best: Enemy = null
	var bd := max_d * max_d
	for e: Enemy in enemies:
		if e.dead or skip.has(e.id):
			continue
		var d := pos.distance_squared_to(e.pos)
		if d < bd:
			bd = d
			best = e
	return best


func pick_random(pos: Vector2, max_d: float, n: int) -> Array:
	var pool: Array = []
	var md := max_d * max_d
	for e: Enemy in enemies:
		if not e.dead and pos.distance_squared_to(e.pos) <= md:
			pool.append(e)
	var out: Array = []
	while out.size() < n and not pool.is_empty():
		var i := rng.randi_range(0, pool.size() - 1)
		out.append(pool[i])
		pool[i] = pool[pool.size() - 1]
		pool.pop_back()
	return out


# ───────────────────────── 伤害 ─────────────────────────

func add_fx(kind: String, pos: Vector2, r: float, dur: float, color: Color, pos2: Vector2 = Vector2.ZERO) -> void:
	if fx.size() > 160:
		return
	var f := Fx.new()
	f.kind = kind
	f.pos = pos
	f.pos2 = pos2
	f.r = r
	f.dur = dur
	f.color = color
	fx.append(f)


func slow(e: Enemy, amt: float, t: float) -> void:
	if e.boss:
		amt *= 0.4
	elif e.elite:
		amt *= 0.6
	if amt >= e.slow_amt or e.slow_t <= 0.0:
		e.slow_amt = amt
	e.slow_t = maxf(e.slow_t, t)


func freeze(e: Enemy, t: float) -> void:
	if e.boss or e.elite:
		slow(e, 0.6, t)
		return
	e.freeze_t = maxf(e.freeze_t, t)


func knock(e: Enemy, v: Vector2) -> void:
	if e.boss:
		return
	e.kb = v * (0.4 if e.elite else 1.0)


func hit(e: Enemy, dmg: float, elem: String, skill: String, proc: bool = true) -> void:
	if e.dead:
		return
	var d := dmg * dmg_mult
	var is_crit := rng.randf() < crit
	if is_crit:
		d *= crit_dmg
	if res_tier["frost"] >= 2 and (e.slow_t > 0.0 or e.freeze_t > 0.0):
		d *= 1.4
	_apply(e, d, skill, is_crit)
	if e.dead or not proc:
		return
	match elem:
		"fire":
			if res_tier["fire"] >= 1:
				e.burn_t = 3.0
				e.burn_dps = maxf(e.burn_dps, d * 0.1)
		"frost":
			if res_tier["frost"] >= 1:
				slow(e, 0.5 if res_tier["frost"] >= 2 else 0.35, 2.0)
		"storm":
			if res_tier["storm"] >= 1:
				var t2: bool = res_tier["storm"] >= 2
				if rng.randf() < (0.5 if t2 else 0.25):
					var o := nearest(e.pos, 170.0, {e.id: true})
					if o != null:
						add_fx("bolt", e.pos, 0.0, 0.15, GData.ELEMS["storm"]["color"], o.pos)
						hit(o, dmg * 0.5, "storm", "res_storm", false)
				if t2 and rng.randf() < 0.10:
					freeze(e, 0.5)


func _apply(e: Enemy, d: float, skill: String, is_crit: bool = false) -> void:
	e.hp -= d
	e.flash = 0.1
	dmg_by[skill] = float(dmg_by.get(skill, 0.0)) + d
	if texts.size() < 50 and d >= 3.0:
		var t := FText.new()
		t.pos = e.pos + Vector2(rng.randf_range(-8, 8), -e.r - 4.0)
		t.s = str(int(roundf(d)))
		t.crit = is_crit
		texts.append(t)
	if e.hp <= 0.0:
		_kill(e)


func _kill(e: Enemy) -> void:
	e.dead = true
	kills += 1
	add_fx("boom", e.pos, e.r * 1.4, 0.2, GData.ENEMIES[e.kind]["color"])
	if res_tier["blade"] >= 2:
		heal(0.3)
	if e.burn_t > 0.0 and res_tier["fire"] >= 2:
		var p := e.pos
		after(0.08, func(): _burst(p))
	if e.boss:
		bosses_killed += 1
		boss = null
		state = "won"
		return
	if e.elite:
		_drop("chest", e.pos, 0)
		for i in 6:
			_drop("xp", e.pos + Vector2.from_angle(i * TAU / 6.0) * 26.0, 4)
		return
	_drop("xp", e.pos, e.xp)
	var roll := rng.randf()
	if roll < 0.012:
		_drop("heart", e.pos + Vector2(10, 0), 0)
	elif roll < 0.016:
		_drop("magnet", e.pos + Vector2(10, 0), 0)


func _burst(p: Vector2) -> void:
	add_fx("ring", p, 70.0, 0.25, GData.ELEMS["fire"]["color"])
	for o: Enemy in query(p, 70.0):
		hit(o, 12.0 + level, "fire", "res_fire", false)


func explode(pos: Vector2, radius: float, dmg: float, elem: String, skill: String) -> Array:
	var hit_list := query(pos, radius)
	for e: Enemy in hit_list:
		hit(e, dmg, elem, skill)
	return hit_list


func _drop(kind: String, pos: Vector2, value: int) -> void:
	if kind == "xp" and pickups.size() > 360:
		# 太多就并到已有的经验球里,免得越攒越卡
		var g: Pickup = pickups[rng.randi_range(0, pickups.size() - 1)]
		if g.kind == "xp":
			g.value += value
			return
	var p := Pickup.new()
	p.kind = kind
	p.pos = pos
	p.value = value
	pickups.append(p)


# ───────────────────────── 技能 ─────────────────────────

func _update_skills(dt: float) -> void:
	var haste := 0.6 if haste_t > 0.0 else 1.0
	for id in skill_order:
		if id == "orbs" or id == "static":
			continue
		cds[id] -= dt
		if cds[id] <= 0.0:
			if _cast(id):
				cds[id] = sv(id, "cd") * cd_mult * haste
			else:
				cds[id] = 0.12
	if skills.has("orbs"):
		_update_orbs(dt)
	if skills.has("static"):
		_update_static(dt)


func _shoot(kind: String, skill: String, dir: Vector2, speed: float, r: float, dmg: float, pierce: int, life: float) -> Proj:
	var p := Proj.new()
	p.kind = kind
	p.skill = skill
	p.elem = GData.SKILLS[skill]["elem"]
	p.pos = ppos + dir * 12.0
	p.vel = dir * speed
	p.r = r
	p.dmg = dmg
	p.pierce = pierce
	p.life = life
	projs.append(p)
	return p


func _cast(id: String) -> bool:
	var ec: Color = GData.ELEMS[GData.SKILLS[id]["elem"]]["color"]
	match id:
		"fireball":
			var t := nearest(ppos, 540.0)
			if t == null:
				return false
			var n := int(sv(id, "count")) + proj_bonus
			var base := (t.pos - ppos).angle()
			for i in n:
				var a := base + (i - (n - 1) * 0.5) * 0.22
				_shoot("fireball", id, Vector2.from_angle(a), 430.0, 9.0, sv(id, "dmg"), 0, 1.4)
		"meteor":
			var ts := pick_random(ppos, 480.0, int(sv(id, "count")))
			if ts.is_empty():
				return false
			var rad := sv(id, "radius") * area_mult
			var dmg := sv(id, "dmg")
			var stun: bool = skills[id] >= 5
			for t: Enemy in ts:
				var p: Vector2 = t.pos
				add_fx("warn", p, rad, 0.7, ec)
				after(0.7, func():
					add_fx("boom", p, rad, 0.35, ec)
					for e: Enemy in explode(p, rad, dmg, "fire", "meteor"):
						if stun and not e.dead:
							freeze(e, 1.0))
		"shard":
			var t := nearest(ppos, 470.0)
			if t == null:
				return false
			var n := int(sv(id, "count")) + proj_bonus
			var base := (t.pos - ppos).angle()
			for i in n:
				var a := base + (i - (n - 1) * 0.5) * 0.16
				_shoot("shard", id, Vector2.from_angle(a), 540.0, 7.0, sv(id, "dmg"), int(sv(id, "pierce")), 0.9)
		"nova":
			var rad := sv(id, "radius") * area_mult
			if nearest(ppos, rad * 1.15) == null:
				return false
			_nova(rad)
			if skills[id] >= 5:
				after(0.5, func(): _nova(rad))
		"blizzard":
			var n := 2 if skills[id] >= 5 else 1
			var ts := pick_random(ppos, 450.0, n)
			if ts.is_empty():
				return false
			for t: Enemy in ts:
				var z := Zone.new()
				z.kind = "blizzard"
				z.skill = id
				z.elem = "frost"
				z.pos = t.pos
				z.r = sv(id, "radius") * area_mult
				z.dur = sv(id, "dur")
				z.t = z.dur
				z.dmg = sv(id, "dmg")
				z.slow = 0.4
				zones.append(z)
		"chain":
			var t := nearest(ppos, 430.0)
			if t == null:
				return false
			_chain(t, int(sv(id, "bounce")), sv(id, "dmg"))
			if skills[id] >= 5:
				var t2 := nearest(ppos, 430.0, {t.id: true})
				_chain(t2 if t2 != null else t, int(sv(id, "bounce")), sv(id, "dmg"))
		"storm":
			var ts := pick_random(ppos, 440.0, int(sv(id, "count")))
			if ts.is_empty():
				return false
			var stun: bool = skills[id] >= 5
			for t: Enemy in ts:
				add_fx("bolt", t.pos + Vector2(rng.randf_range(-30, 30), -260.0), 0.0, 0.18, ec, t.pos)
				add_fx("ring", t.pos, 45.0 * area_mult, 0.2, ec)
				for e: Enemy in explode(t.pos, 45.0 * area_mult, sv(id, "dmg"), "storm", id):
					if stun and not e.dead:
						freeze(e, 0.6)
		"arrows":
			var t := nearest(ppos, 540.0)
			if t == null:
				return false
			var n := int(sv(id, "count")) + proj_bonus
			var base := (t.pos - ppos).angle()
			for i in n:
				var a := base + (i - (n - 1) * 0.5) * 0.09
				_shoot("arrow", id, Vector2.from_angle(a), 720.0, 6.0, sv(id, "dmg"), int(sv(id, "pierce")), 0.8)
		"whirl":
			var rad := sv(id, "radius") * area_mult
			if nearest(ppos, rad * 1.2) == null:
				return false
			_whirl(rad)
			if skills[id] >= 5:
				after(0.3, func(): _whirl(rad))
		"glaive":
			var t := nearest(ppos, 500.0)
			if t == null:
				return false
			var n := int(sv(id, "count")) + proj_bonus
			var base := (t.pos - ppos).angle()
			for i in n:
				var a := base + (i - (n - 1) * 0.5) * 0.5
				var p := _shoot("glaive", id, Vector2.from_angle(a), 520.0, 16.0, sv(id, "dmg"), 9999, 3.0)
				p.out_t = 0.55
	return true


func _nova(rad: float) -> void:
	add_fx("ring", ppos, rad, 0.4, GData.ELEMS["frost"]["color"])
	var fr := sv("nova", "freeze")
	for e: Enemy in explode(ppos, rad, sv("nova", "dmg"), "frost", "nova"):
		if not e.dead:
			freeze(e, fr)


func _whirl(rad: float) -> void:
	add_fx("slash", ppos, rad, 0.25, GData.ELEMS["blade"]["color"])
	for e: Enemy in explode(ppos, rad, sv("whirl", "dmg"), "blade", "whirl"):
		if not e.dead:
			knock(e, (e.pos - ppos).normalized() * 260.0)


func _chain(first: Enemy, bounces: int, dmg: float) -> void:
	var seen := {}
	var cur := first
	var from := ppos
	var c: Color = GData.ELEMS["storm"]["color"]
	for i in bounces + 1:
		if cur == null:
			break
		seen[cur.id] = true
		add_fx("bolt", from, 0.0, 0.18, c, cur.pos)
		from = cur.pos
		hit(cur, dmg, "storm", "chain")
		cur = nearest(from, 180.0, seen)


func _update_orbs(dt: float) -> void:
	var evo: bool = skills["orbs"] >= 5
	orb_angle += dt * (3.6 if evo else 2.6)
	var n := int(sv("orbs", "count")) + proj_bonus
	var rad := sv("orbs", "radius") * area_mult
	var orb_r := 20.0 if evo else 13.0
	for i in n:
		var p := ppos + Vector2.from_angle(orb_angle + i * TAU / n) * rad
		for e: Enemy in query(p, orb_r):
			if e.orb_cd <= 0.0:
				e.orb_cd = 0.45
				hit(e, sv("orbs", "dmg"), "fire", "orbs")


func _update_static(dt: float) -> void:
	static_acc += dt
	if static_acc < 0.5 * cd_mult:
		return
	static_acc = 0.0
	var rad := sv("static", "radius") * area_mult
	var left := int(sv("static", "targets"))
	var c: Color = GData.ELEMS["storm"]["color"]
	for e: Enemy in query(ppos, rad):
		if left <= 0:
			break
		left -= 1
		add_fx("bolt", ppos, 0.0, 0.12, c, e.pos)
		hit(e, sv("static", "dmg"), "storm", "static")


func _update_projs(dt: float) -> void:
	for p: Proj in projs:
		p.age += dt
		p.life -= dt
		if p.kind == "glaive":
			if p.age > p.out_t:
				# 折返:朝玩家加速
				var to := ppos - p.pos
				p.vel = p.vel.move_toward(to.normalized() * 620.0, 2600.0 * dt)
				if p.age > p.out_t + 0.25 and to.length() < 26.0:
					p.dead = true
		p.pos += p.vel * dt
		if p.life <= 0.0:
			p.dead = true
			continue
		for e: Enemy in query(p.pos, p.r):
			if p.kind == "glaive":
				if time - float(p.hits.get(e.id, -9.0)) < 0.35:
					continue
				p.hits[e.id] = time
				hit(e, p.dmg, p.elem, p.skill)
				continue
			if p.hits.has(e.id):
				continue
			p.hits[e.id] = true
			if p.kind == "fireball":
				var rad := sv("fireball", "radius") * area_mult
				add_fx("boom", p.pos, rad, 0.25, GData.ELEMS["fire"]["color"])
				explode(p.pos, rad, p.dmg, "fire", "fireball")
				if skills["fireball"] >= 5:
					var z := Zone.new()
					z.kind = "burn"
					z.skill = "fireball"
					z.elem = "fire"
					z.pos = p.pos
					z.r = rad * 0.8
					z.dur = 3.0
					z.t = 3.0
					z.dmg = p.dmg * 0.2
					zones.append(z)
				p.dead = true
				break
			hit(e, p.dmg, p.elem, p.skill)
			if p.kind == "shard":
				slow(e, 0.3, 1.5)
				if skills["shard"] >= 5 and not e.dead:
					freeze(e, 0.6)
			p.pierce -= 1
			if p.pierce < 0:
				p.dead = true
				break


func _update_zones(dt: float) -> void:
	for z: Zone in zones:
		z.t -= dt
		z.acc += dt
		if z.acc >= 0.5:
			z.acc -= 0.5
			for e: Enemy in query(z.pos, z.r):
				hit(e, z.dmg, z.elem, z.skill)
				if z.slow > 0.0 and not e.dead:
					slow(e, z.slow, 0.8)
	zones = zones.filter(func(z): return z.t > 0.0)


# ───────────────────────── 敌人 ─────────────────────────

func hp_scale() -> float:
	return 1.0 + time / 45.0 + pow(time / 190.0, 2.0)


func spawn(kind: String, pos: Vector2) -> Enemy:
	var d: Dictionary = GData.ENEMIES[kind]
	var e := Enemy.new()
	e.id = next_id
	next_id += 1
	e.kind = kind
	e.pos = pos
	e.max_hp = float(d["hp"]) * (hp_scale() if kind != "boss" else 1.0)
	e.hp = e.max_hp
	e.r = d["r"]
	e.speed = float(d["speed"]) * rng.randf_range(0.92, 1.08) * (1.0 + time / 500.0)
	e.dmg = float(d["dmg"]) * (1.0 + time / 240.0)
	e.xp = d["xp"]
	e.elite = kind == "elite"
	e.boss = kind == "boss"
	e.shoot_t = rng.randf_range(1.5, 3.0)
	spawn_queue.append(e)
	return e


func ring_pos() -> Vector2:
	return ppos + Vector2.from_angle(rng.randf() * TAU) * (view.length() * 0.5 + 70.0)


func _pick_kind() -> String:
	var w := {"slime": 1.0}
	if time > 40.0:
		w["bat"] = 0.35
	if time > 90.0:
		w["brute"] = 0.18
	if time > 150.0:
		w["spitter"] = 0.10
	if time > 210.0:
		w["charger"] = 0.16
	var total := 0.0
	for k in w:
		total += w[k]
	var roll := rng.randf() * total
	for k in w:
		roll -= w[k]
		if roll <= 0.0:
			return k
	return "slime"


func _director(dt: float) -> void:
	var rate := 2.0 + time * 0.05
	if boss != null:
		rate *= 0.35
	spawn_acc += rate * dt
	var alive := enemies.size() + spawn_queue.size()
	while spawn_acc >= 1.0:
		spawn_acc -= 1.0
		if alive < MAX_ENEMIES:
			spawn(_pick_kind(), ring_pos())
			alive += 1
	if elite_i < ELITE_TIMES.size() and time >= ELITE_TIMES[elite_i]:
		elite_i += 1
		spawn("elite", ring_pos())
		announce.append("精英出现:雾巨人")
	if time >= next_swarm and boss == null:
		next_swarm += 60.0
		var n := 14 + int(time / 20.0)
		var rad := view.length() * 0.5 + 60.0
		var a0 := rng.randf() * TAU
		for i in n:
			spawn("bat", ppos + Vector2.from_angle(a0 + i * TAU / n) * rad)
		announce.append("雾蝠群合围!")
	if not boss_spawned and time >= BOSS_TIME:
		boss_spawned = true
		boss = spawn("boss", ring_pos())
		announce.append("首领降临:雾潮之主")


func _bullet(pos: Vector2, vel: Vector2, dmg: float, r: float = 7.0) -> void:
	if ebullets.size() > 220:
		return
	var b := Bullet.new()
	b.pos = pos
	b.vel = vel
	b.dmg = dmg
	b.r = r
	ebullets.append(b)


func _update_enemies(dt: float) -> void:
	var far := view.length() * 0.5 + 500.0
	for e: Enemy in enemies:
		if e.dead:
			continue
		e.flash = maxf(0.0, e.flash - dt)
		e.touch_cd = maxf(0.0, e.touch_cd - dt)
		e.orb_cd = maxf(0.0, e.orb_cd - dt)
		if e.slow_t > 0.0:
			e.slow_t -= dt
			if e.slow_t <= 0.0:
				e.slow_amt = 0.0
		if e.burn_t > 0.0:
			e.burn_t -= dt
			e.burn_acc += dt
			if e.burn_acc >= 0.5:
				e.burn_acc -= 0.5
				_apply(e, e.burn_dps * 0.5, "res_fire")
				if e.dead:
					continue
			if e.burn_t <= 0.0:
				e.burn_dps = 0.0
		var to := ppos - e.pos
		var dist := to.length()
		var dir := to / maxf(dist, 0.001)
		if e.kb != Vector2.ZERO:
			e.pos += e.kb * dt
			e.kb = e.kb.move_toward(Vector2.ZERO, 900.0 * dt)
		if e.freeze_t > 0.0:
			e.freeze_t -= dt
		else:
			var sp := e.speed * (1.0 - e.slow_amt)
			match e.kind:
				"spitter":
					if dist > 300.0:
						e.pos += dir * sp * dt
					elif dist < 190.0:
						e.pos -= dir * sp * 0.7 * dt
					e.shoot_t -= dt
					if e.shoot_t <= 0.0 and dist < 430.0:
						e.shoot_t = 3.2
						_bullet(e.pos, dir * 170.0, e.dmg)
				"charger":
					_charger(e, dt, dir, dist, sp)
				"elite":
					e.pos += dir * sp * dt
					e.shoot_t -= dt
					if e.shoot_t <= 0.0:
						e.shoot_t = 3.5
						for i in 10:
							_bullet(e.pos, Vector2.from_angle(i * TAU / 10.0 + time) * 150.0, e.dmg * 0.6)
				"boss":
					_boss_ai(e, dt, dir, dist, sp)
				_:
					e.pos += dir * sp * dt
		# 互相挤开(只看同格,够用且便宜)
		var cell = grid.get(Vector2i(floori(e.pos.x / CELL), floori(e.pos.y / CELL)))
		if cell != null and not e.boss:
			var n := 0
			for o: Enemy in cell:
				if o == e or o.dead:
					continue
				var dv: Vector2 = e.pos - o.pos
				var md: float = (e.r + o.r) * 0.9
				var l2 := dv.length_squared()
				if l2 < md * md and l2 > 0.01:
					var l := sqrt(l2)
					e.pos += dv / l * (md - l) * 0.5
				n += 1
				if n >= 6:
					break
		# 碰到玩家
		var touch := e.r + PR
		if dist < touch and e.touch_cd <= 0.0:
			e.touch_cd = 0.6
			damage_player(e.dmg)
		# 被甩太远的小怪直接换到屏幕外圈重新包抄
		if dist > far and not e.elite and not e.boss:
			e.pos = ring_pos()


func _charger(e: Enemy, dt: float, dir: Vector2, dist: float, sp: float) -> void:
	e.state_t -= dt
	match e.state:
		0:
			e.pos += dir * sp * dt
			if dist < 250.0 and e.state_t <= 0.0:
				e.state = 1
				e.state_t = 0.7
				e.aim = dir
		1:
			if e.state_t <= 0.0:
				e.state = 2
				e.state_t = 0.55
		2:
			e.pos += e.aim * 430.0 * (1.0 - e.slow_amt) * dt
			if e.state_t <= 0.0:
				e.state = 0
				e.state_t = 2.0


func _boss_ai(e: Enemy, dt: float, dir: Vector2, dist: float, sp: float) -> void:
	var rage := e.hp < e.max_hp * 0.5
	e.state_t -= dt
	match e.state:
		0:
			e.pos += dir * sp * (1.2 if rage else 1.0) * dt
			if e.state_t <= 0.0:
				e.phase = (e.phase + 1) % 3
				match e.phase:
					0:  # 环形弹幕
						e.state = 2
						e.state_t = 1.8
						var n := 24 if rage else 18
						for v in 3:
							after(0.2 + v * 0.5, func():
								if e.dead:
									return
								for i in n:
									_bullet(e.pos, Vector2.from_angle(i * TAU / n + v * 0.17) * 190.0, e.dmg * 0.5, 8.0))
					1:  # 冲撞
						e.state = 1
						e.state_t = 0.9
						e.aim = dir
						add_fx("line", e.pos, 60.0, 0.9, Color(1, 0.3, 0.3), e.pos + dir * 620.0)
					2:  # 召唤
						e.state = 2
						e.state_t = 1.0
						add_fx("ring", e.pos, 150.0, 0.5, Color("b48ad6"))
						for i in (12 if rage else 8):
							spawn("bat" if i % 2 == 0 else "slime", e.pos + Vector2.from_angle(i * TAU / 8.0) * 110.0)
		1:
			if e.state_t <= 0.0:
				e.state = 3
				e.state_t = 0.75
		3:
			e.pos += e.aim * 560.0 * dt
			if e.state_t <= 0.0:
				e.state = 0
				e.state_t = 2.6 if rage else 3.4
		2:
			if e.state_t <= 0.0:
				e.state = 0
				e.state_t = 2.6 if rage else 3.4


func _update_ebullets(dt: float) -> void:
	var keep: Array = []
	for b: Bullet in ebullets:
		b.pos += b.vel * dt
		b.life -= dt
		if b.life <= 0.0:
			continue
		if b.pos.distance_squared_to(ppos) < (b.r + PR - 3.0) * (b.r + PR - 3.0):
			if pinv <= 0.0:
				damage_player(b.dmg)
				continue
		keep.append(b)
	ebullets = keep


# ───────────────────────── 掉落与升级 ─────────────────────────

func _update_pickups(dt: float) -> void:
	var keep: Array = []
	var pr2 := pickup_r * pickup_r
	for g: Pickup in pickups:
		var to: Vector2 = ppos - g.pos
		var d2 := to.length_squared()
		if not g.pull and d2 < pr2:
			g.pull = true
		if g.pull:
			g.pos += to.normalized() * minf(sqrt(d2), 640.0 * dt)
			if d2 < 22.0 * 22.0:
				_collect(g)
				continue
		keep.append(g)
	pickups = keep


func _collect(g: Pickup) -> void:
	match g.kind:
		"xp":
			xp += g.value
			while xp >= xp_need:
				xp -= xp_need
				level += 1
				xp_need = 6 + 4 * level + int(0.45 * level * level)
				offer_queue.append(false)
		"heart":
			heal(pmax * 0.25)
		"magnet":
			for o: Pickup in pickups:
				if o.kind == "xp":
					o.pull = true
		"chest":
			offer_queue.append(true)
			heal(pmax * 0.2)


func _make_offer() -> void:
	var rare_all: bool = offer_queue[0]
	var pool: Array = []    # [权重, 卡]
	var owned_elems := {}
	for id in skills:
		owned_elems[GData.SKILLS[id]["elem"]] = true
	for id in GData.SKILL_ORDER:
		var lv := int(skills.get(id, 0))
		if lv >= 5:
			continue
		if lv > 0:
			pool.append([3.0, {"type": "skill", "id": id, "from": lv}])
		elif skills.size() < GData.MAX_SKILLS:
			pool.append([2.0 if owned_elems.has(GData.SKILLS[id]["elem"]) else 1.0, {"type": "skill", "id": id, "from": 0}])
	for id in GData.PASSIVE_ORDER:
		var lv := pl(id)
		if lv >= int(GData.PASSIVES[id]["max"]):
			continue
		if lv > 0:
			pool.append([1.5, {"type": "passive", "id": id, "from": lv}])
		elif passives.size() < GData.MAX_PASSIVES:
			pool.append([0.5 if id == "multishot" else 1.0, {"type": "passive", "id": id, "from": 0}])
	offer = []
	while offer.size() < 3 and not pool.is_empty():
		var total := 0.0
		for it in pool:
			total += it[0]
		var roll := rng.randf() * total
		var idx := 0
		for i in pool.size():
			roll -= pool[i][0]
			if roll <= 0.0:
				idx = i
				break
		var card: Dictionary = pool[idx][1]
		pool.remove_at(idx)
		var mx := 5 if card["type"] == "skill" else int(GData.PASSIVES[card["id"]]["max"])
		var rare: bool = (rare_all or rng.randf() < 0.12) and int(card["from"]) + 2 <= mx
		card["rare"] = rare
		card["to"] = int(card["from"]) + (2 if rare else 1)
		offer.append(card)
	if offer.is_empty():
		offer.append({"type": "heal", "id": "heal", "from": 0, "to": 0, "rare": false})
	offer_ver += 1
	state = "choose"


func choose(i: int) -> void:
	if state != "choose" or i < 0 or i >= offer.size():
		return
	var c: Dictionary = offer[i]
	match c["type"]:
		"skill":
			_learn_skill(c["id"], c["to"])
		"passive":
			if not passives.has(c["id"]):
				passive_order.append(c["id"])
			passives[c["id"]] = c["to"]
		"heal":
			heal(pmax * 0.4)
	recalc()
	offer_queue.pop_front()
	offer = []
	state = "play"
	if not offer_queue.is_empty():
		_make_offer()


func reroll() -> void:
	if state != "choose" or rerolls <= 0:
		return
	rerolls -= 1
	_make_offer()

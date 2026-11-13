class_name BossAI
extends RefCounted
## 首领生成与行为(玩法文档 §5、§13.7)。所有技能先放地面预警(Sim.Zone kind=warn),
## 预警结束时 resolve() 结算:站在预警里就挨打,首领再接冲刺/跳跃/藤蔓等后续动作。

const TEMPLATES := {
	"colossus": {"speed": 115.0, "r": 46.0, "acts": {"charge": 7.0, "summon5": 12.0}},
	"knight": {"speed": 135.0, "r": 40.0, "acts": {"thrust3": 8.0, "summon6": 10.0}},
	"eye": {"speed": 100.0, "r": 44.0, "acts": {"radial": 3.0, "beam": 9.0, "summon8": 10.0}},
	"final": {"speed": 130.0, "r": 52.0, "acts": {"teleport": 6.0}},
	"treant": {"speed": 55.0, "r": 50.0, "acts": {"vine": 9.0, "summon4": 14.0}},
	"frog": {"speed": 40.0, "r": 44.0, "acts": {"jump": 5.0}},
	"twin_a": {"speed": 70.0, "r": 36.0, "acts": {"fan": 2.5}},
	"twin_b": {"speed": 80.0, "r": 36.0, "acts": {"dive": 6.0}},
	"raven": {"speed": 90.0, "r": 42.0, "acts": {"dive": 6.0, "bats": 12.0}},
	"minieye": {"speed": 70.0, "r": 26.0, "acts": {"radial": 3.0}},
}

static func _make(sim: Sim, tpl: String, name: String, p: Vector2, hp: float, dmg: float) -> Sim.Enemy:
	var t: Dictionary = TEMPLATES[tpl]
	var e := Sim.Enemy.new()
	e.id = sim.next_id
	sim.next_id += 1
	e.beh = "boss"
	e.name = name
	e.pos = p
	e.maxhp = hp
	e.hp = hp
	e.dmg = dmg
	e.speed = t.speed
	e.r = t.r
	e.xp = 0
	var acts := {}
	for a in t.acts:
		acts[a] = t.acts[a] * sim.rng.randf_range(0.4, 0.8)
	e.boss = {"tpl": tpl, "acts": acts, "asleep": false, "enraged": false, "done": {}}
	sim.enemies.append(e)
	return e

## 定时首领:i = 0..3 为本图 4 只,≥4 为无尽(循环;生命以最终首领的 70% 起,每只 ×1.5)。
static func spawn_timed(sim: Sim, i: int) -> void:
	var m: Dictionary = WorldData.MAPS[sim.map_i]
	var d: Dictionary = WorldData.DIFFICULTY[sim.diff]
	var k := i % 4
	var base: float = WorldData.TIMED_HP[k] if i < 4 else WorldData.TIMED_HP[3] * 0.7 * pow(1.5, i - 4)
	var hp: float = base * m.scale * d.hp
	var dmg: float = WorldData.TIMED_DMG[k] * m.scale * d.dmg * (1.0 + 0.15 * maxi(0, i - 3))
	var e := _make(sim, WorldData.TIMED_TEMPLATE[k], m.timed[k], sim._ring_pos(), hp, dmg)
	e.boss["kind"] = "timed"
	e.boss["idx"] = i
	if sim.diff >= 2:
		e.boss.enraged = true
	sim.bosses_alive.append(e)
	sim.announce.append(Lang.t("首领降临:%s") % e.name)
	if k == 3 and sim.diff >= 5 and i == 3:
		var c := _make(sim, "knight", m.timed[1], sim._ring_pos(), WorldData.TIMED_HP[1] * m.scale * d.hp, WorldData.TIMED_DMG[1] * m.scale * d.dmg)
		c.boss["kind"] = "timed"
		c.boss["idx"] = 1
		c.boss["escort"] = true
		sim.bosses_alive.append(c)

## 巢穴首领(双子为 2 只)。等级 n 时生命 ×1.5^(n−1)、伤害 ×1.2^(n−1)。
static func spawn_lair(sim: Sim, l: Sim.Lair) -> Array:
	var m: Dictionary = WorldData.MAPS[sim.map_i]
	var d: Dictionary = WorldData.DIFFICULTY[sim.diff]
	var hp: float = WorldData.LAIR_HP[l.idx] * m.scale * d.hp * pow(1.5, l.level - 1)
	var dmg: float = WorldData.LAIR_DMG[l.idx] * m.scale * d.dmg * pow(1.2, l.level - 1)
	var name: String = m.lairs[l.idx]
	var out: Array = []
	if WorldData.LAIR_TEMPLATE[l.idx] == "twins":
		for side in [-1.0, 1.0]:
			var e := _make(sim, "twin_a" if side < 0 else "twin_b", name, l.pos + Vector2(side * 70.0, 0), hp, dmg)
			e.boss["side"] = side
			out.append(e)
	else:
		out.append(_make(sim, WorldData.LAIR_TEMPLATE[l.idx], name, l.pos, hp, dmg))
	for e in out:
		e.boss["kind"] = "lair"
		e.boss["lair"] = l.idx
		e.boss.asleep = true
		e.name = "%s Lv%d" % [name, l.level]
	return out

static func tick(sim: Sim, e: Sim.Enemy, dt: float) -> void:
	var b: Dictionary = e.boss
	if b.asleep:
		return
	if not b.enraged and e.hp < e.maxhp * 0.3:
		b.enraged = true
		sim.announce.append(Lang.t("%s 狂暴了!") % e.name)
	var cdk := 0.67 if b.enraged else 1.0
	var spd := e.speed * (1.2 if b.enraged else 1.0) * (1.0 - e.slow * 0.5)
	if e.freeze_t > 0.0 or e.stun_t > 0.0:
		return
	var to := sim.ppos - e.pos
	var dist := to.length()
	var dir := to / maxf(dist, 0.01)
	e.face = signf(dir.x) if absf(dir.x) > 0.1 else e.face
	# 进行中的动作
	match e.state:
		"dash":
			e.pos += e.dir * 700.0 * dt
			e.state_t -= dt
			if e.pos.distance_to(sim.ppos) < e.r + Sim.PR + 6.0 and e.touch <= 0.0:
				e.touch = 0.6
				sim.hurt(e.dmg * 1.5, e, true)
			if e.state_t <= 0.0:
				e.state = ""
				if b.get("then", "") == "cleave":
					b.then = ""
					_cleave(sim, e)
			return
		"wait":
			e.state_t -= dt
			if e.state_t <= 0.0:
				e.state = ""
			return
		"whirl":
			e.state_t -= dt
			e.pos += dir * spd * dt
			e.atk -= dt
			if e.atk <= 0.0:
				e.atk = 0.4
				sim._fx("ring", e.pos, 150.0, 0.25, Color("ffd0a0"))
				if dist < 150.0:
					sim.hurt(e.dmg * 0.35, e, true)
			if e.state_t <= 0.0:
				e.state = ""
			return
	_phases(sim, e)
	# 冷却与选动作
	for a in b.acts:
		b.acts[a] -= dt
	for a in b.acts:
		if b.acts[a] <= 0.0 and dist < 900.0:
			b.acts[a] = float(_act_cd(b.tpl, a, b)) * cdk
			_act(sim, e, a, dir)
			return
	e.pos += dir * spd * dt

## 阶段触发(只触发一次的技能和终焉的阶段切换)。
static func _phases(sim: Sim, e: Sim.Enemy) -> void:
	var b: Dictionary = e.boss
	var f := e.hp / e.maxhp
	match b.tpl:
		"colossus":
			if f < 0.5 and not b.done.has("stomp"):
				b.done["stomp"] = true
				var z := sim._warn_circle(e.pos, 260.0, 1.0, e, e.dmg * 1.5)
				z.data["knock"] = true
				z.follow = "owner"
		"knight":
			for th in [0.66, 0.33]:
				var key := "whirl%s" % th
				if f < th and not b.done.has(key):
					b.done[key] = true
					e.state = "whirl"
					e.state_t = 3.0
		"eye":
			if f < 0.5 and not b.done.has("split"):
				b.done["split"] = true
				for s in [-1.0, 1.0]:
					var m := _make(sim, "minieye", Lang.t("小魔眼"), e.pos + Vector2(s * 80.0, 0), e.maxhp * 0.15, e.dmg * 0.6)
					m.boss["kind"] = "minion"
		"final":
			if f < 0.66 and not b.done.has("p2"):
				b.done["p2"] = true
				b.acts["rings"] = 2.0
				sim.announce.append(Lang.t("%s 进入第二阶段") % e.name)
			if f < 0.33 and not b.done.has("p3"):
				b.done["p3"] = true
				b.acts["summon12"] = 1.0
				b.acts["traps"] = 3.0
				sim.announce.append(Lang.t("%s 进入最终阶段") % e.name)

static func _act_cd(tpl: String, a: String, b: Dictionary) -> float:
	if TEMPLATES[tpl].acts.has(a):
		return TEMPLATES[tpl].acts[a]
	return {"rings": 7.0, "summon12": 12.0, "traps": 10.0}.get(a, 8.0)

static func _act(sim: Sim, e: Sim.Enemy, a: String, dir: Vector2) -> void:
	var b: Dictionary = e.boss
	match a:
		"charge", "dive":
			var z := sim._warn_line(e.pos, dir, 520.0, 90.0, 0.9, e, 0.0)
			z.data["then"] = "dash"
			z.data["cleave"] = a == "charge"
			e.state = "wait"
			e.state_t = 0.95
		"summon4", "summon5", "summon6", "summon8", "summon12":
			var n := int(a.substr(6))
			for i in n:
				var p: Vector2 = e.pos + Vector2.RIGHT.rotated(TAU * i / n) * (e.r + 40.0)
				sim.spawn_enemy("bat" if i % 2 == 0 else "swarm", sim._clamp_map(p))
			sim._fx("ring", e.pos, e.r + 60.0, 0.4, Color("c08cff"))
		"thrust3":
			for i in 3:
				var d := dir
				sim.after(0.65 * i, func():
					if not e.alive:
						return
					var dd := (sim.ppos - e.pos).normalized()
					var z := sim._warn_line(e.pos, dd, 320.0, 70.0, 0.6, e, e.dmg * 1.5)
					z.data["then"] = "lunge")
			e.state = "wait"
			e.state_t = 2.2
		"radial":
			var n := 12 if e.hp < e.maxhp * 0.5 and b.tpl == "eye" else 8
			for i in n:
				sim._bullet(e.pos, Vector2.RIGHT.rotated(TAU * i / n + sim.time) * 210.0, e.dmg * 0.7)
		"beam":
			var z := sim._zone("warn", e.pos, 650.0, 1.0, e.dmg * 1.6, 99.0)
			z.shape = "cone"
			z.dir = dir
			z.arc = 0.5
			z.owner = e
			e.state = "wait"
			e.state_t = 1.0
		"teleport":
			var p := sim._clamp_map(sim.ppos + Vector2.RIGHT.rotated(sim.rng.randf() * TAU) * 200.0)
			sim._fx("dash", e.pos, e.r, 0.3, Color("c08cff"))
			e.pos = sim._push_out(p, e.r)
			_cleave(sim, e)
		"rings":
			b["ring_flip"] = not b.get("ring_flip", false)
			if b.ring_flip:
				var z := sim._zone("warn", e.pos, 340.0, 1.3, e.dmg * 1.6, 99.0)
				z.shape = "ring"
				z.r2 = 110.0
				z.owner = e
			else:
				sim._warn_circle(e.pos, 220.0, 1.3, e, e.dmg * 1.6)
			e.state = "wait"
			e.state_t = 1.3
		"traps":
			for i in 6:
				var p := sim.ppos + Vector2(sim.rng.randf_range(-250, 250), sim.rng.randf_range(-250, 250))
				sim._warn_circle(p, 80.0, 1.4, e, e.dmg * 1.5)
		"vine":
			var z := sim._warn_circle(sim.ppos, 170.0, 1.0, e, 0.0)
			z.data["then"] = "vine"
		"jump":
			var z := sim._warn_circle(sim.ppos, 150.0, 1.2, e, e.dmg * 1.6)
			z.data["then"] = "land"
			e.state = "wait"
			e.state_t = 1.2
		"fan":
			for i in 5:
				sim._bullet(e.pos, dir.rotated((i - 2) * 0.22) * 240.0, e.dmg * 0.7)
		"bats":
			for i in 16:
				sim.spawn_enemy("bat", sim._clamp_map(sim.ppos + Vector2.RIGHT.rotated(TAU * i / 16.0) * 420.0))

static func _cleave(sim: Sim, e: Sim.Enemy) -> void:
	var z := sim._zone("warn", e.pos, 230.0, 1.2, e.dmg * 1.6, 99.0)
	z.shape = "cone"
	z.dir = (sim.ppos - e.pos).normalized()
	z.arc = 2.1
	z.owner = e
	z.follow = "owner"
	e.state = "wait"
	e.state_t = 1.2

## 预警结束:结算伤害与后续动作。
static func resolve(sim: Sim, z: Sim.Zone) -> void:
	var e := z.owner
	if z.dmg > 0.0 and sim.in_zone(z, sim.ppos, Sim.PR * 0.5):
		sim.hurt(z.dmg, e, true)
		if z.data.get("knock", false):
			sim.ppos = sim._push_out(sim._clamp_map(sim.ppos + (sim.ppos - z.pos).normalized() * 140.0), Sim.PR)
	sim._fx("slam", z.pos, z.r, 0.25, Color("ff5050"), z.dir)
	if e == null or not e.alive:
		return
	match z.data.get("then", ""):
		"dash":
			e.state = "dash"
			e.dir = z.dir
			e.state_t = z.length / 700.0
			e.boss["then"] = "cleave" if z.data.get("cleave", false) else ""
		"lunge":
			e.pos = sim._push_out(sim._clamp_map(e.pos + z.dir * z.length), e.r)
		"land":
			e.pos = sim._push_out(z.pos, e.r)
		"vine":
			var v := sim._zone("vine", z.pos, z.r, 4.0, e.dmg * 0.4, 0.5)
			v.owner = e

class_name Bot
extends RefCounted
## 自动试玩用的简易 AI:躲最近的怪和子弹、顺手捡经验。只用来冒烟和粗看数值,不代表真人水平。


static func move(sim: Sim) -> Vector2:
	var v := Vector2.ZERO
	for e: Sim.Enemy in sim.enemies:
		var d: Vector2 = sim.ppos - e.pos
		var l := d.length() - e.r
		var reach := 300.0 if (e.boss or e.elite) else (70.0 if sim.cls == "guardian" else 190.0)
		if l < reach:
			v += d.normalized() * pow((reach - l) / reach, 2.0) * (4.0 if e.boss else 1.0)
	for b: Sim.Bullet in sim.ebullets:
		var d: Vector2 = sim.ppos - b.pos
		var l := d.length()
		if l < 110.0:
			# 垂直于弹道闪开
			var side: Vector2 = b.vel.normalized().orthogonal()
			if side.dot(d) < 0.0:
				side = -side
			v += side * (110.0 - l) / 110.0 * 2.0
	var best: Sim.Pickup = null
	var bd := 420.0 * 420.0
	for g: Sim.Pickup in sim.pickups:
		var d2: float = sim.ppos.distance_squared_to(g.pos)
		var w := d2 * (0.25 if g.kind != "xp" else 1.0)
		if w < bd:
			bd = w
			best = g
	if best != null:
		v += (best.pos - sim.ppos).normalized() * 0.45
	if v.length() < 0.05:
		v = Vector2.from_angle(sim.time * 0.4) * 0.5
	return v.normalized()


static func dash(sim: Sim) -> bool:
	for e: Sim.Enemy in sim.enemies:
		if sim.ppos.distance_to(e.pos) < e.r + 30.0:
			return true
	return false


static func pick(sim: Sim) -> int:
	var best := 0
	var bs := -1.0
	for i in sim.offer.size():
		var c: Dictionary = sim.offer[i]
		var s := sim.rng.randf()
		if c["type"] == "skill":
			s += 2.0 if int(c["from"]) > 0 else 1.5
		if c["rare"]:
			s += 1.0
		if s > bs:
			bs = s
			best = i
	return best

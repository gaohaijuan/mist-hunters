class_name Bot
extends RefCounted
## 自动试玩:躲怪、躲预警、捡经验、开宝箱、按需去打巢穴;选卡按简单的估值。用于调数值和截图。

var lair_ok := true              # 是否主动去打巢穴

func drive(s: Sim) -> void:
	if s.state == "choose":
		s.choose(_best_card(s))
		return
	s.move_dir = _move(s)
	s.want_dash = _danger_here(s) and s.dash_cd <= 0.0

func _move(s: Sim) -> Vector2:
	# 试 16 个方向,各自往前看 90 像素打分:离怪越近、在预警/子弹里、撞障碍、贴地图边都扣分;朝目标加分。
	var goal := _goal(s)
	var threats := s.near(s.ppos, 420.0)
	var best := Vector2.ZERO
	var bs := INF
	for i in 16:
		var dir := Vector2.RIGHT.rotated(TAU * i / 16.0)
		var p := s.ppos + dir * 90.0
		var score := 0.0
		for e in threats:
			var d: float = maxf(p.distance_to(e.pos) - e.r, 1.0)
			var w: float = (4.0 if not e.boss.is_empty() else 1.0) * (1.0 + e.dmg / 8.0) * (1.0 + e.speed / 150.0)
			score += w * 60.0 / d
		for b in s.bullets:
			var d2: float = p.distance_to(b.pos)
			if d2 < 120.0:
				score += 40.0 / maxf(d2, 5.0)
		var p2 := s.ppos + dir * 170.0
		for z in s.zones:
			if (z.kind == "warn" and z.dmg > 0.0 and s.in_zone(z, p, 25.0)) or (z.kind == "vine" and p.distance_to(z.pos) < z.r):
				score += 60.0
				if z.kind == "warn" and s.in_zone(z, p2, 25.0):
					score += 30.0
		for l in s.lairs:
			if not l.boss.is_empty() and goal.distance_to(l.pos) > 200.0 and p.distance_to(l.pos) < 700.0:
				score += 6.0
		if s._in_obstacle(p, Sim.PR + 6.0):
			score += 12.0
		if p.length() > WorldData.MAP_SIZE / 2.0 - 300.0:
			score += 10.0
		if goal != Vector2.INF:
			score -= dir.dot((goal - s.ppos).normalized()) * (1.5 if s.php > s.pmax * 0.5 else 0.5)
		if s.php < s.pmax * 0.5:
			for z in s.zones:
				if z.kind == "well":
					score -= dir.dot((z.pos - s.ppos).normalized()) * 3.0
		if score < bs:
			bs = score
			best = dir
	return best

func _goal(s: Sim) -> Vector2:
	# 宝箱(买得起)> 巢穴(等级够)> 最近的经验
	var best := Vector2.INF
	var bd := INF
	for c in s.chests:
		if c.free or s.gold >= c.price:
			var d: float = c.pos.distance_to(s.ppos)
			if d < bd:
				bd = d
				best = c.pos
	if best != Vector2.INF:
		return best
	# 定时首领在场:保持 350 左右的距离输出
	for e in s.bosses_alive:
		var d: float = e.pos.distance_to(s.ppos)
		if d > 520.0:
			return e.pos
		if d < 360.0:
			return s.ppos + (s.ppos - e.pos).normalized() * 200.0
		return Vector2.INF
	if lair_ok and s.php > s.pmax * 0.6 and s.bosses_alive.is_empty():
		for l in s.lairs:
			if not l.boss.is_empty() and s.level >= s.lair_rec_level(l):
				return l.pos
	for g in s.pickups:
		var d: float = g.pos.distance_to(s.ppos)
		if d < bd and d < 600.0:
			bd = d
			best = g.pos
	return best

func _danger_here(s: Sim) -> bool:
	for z in s.zones:
		if z.kind == "warn" and z.t > z.dur - 0.25 and z.dmg > 0.0 and s.in_zone(z, s.ppos, 10.0):
			return true
	return s.php < s.pmax * 0.25 and s.near(s.ppos, 60.0).size() > 3

## 选卡估值:先补满 6 格;已有技能里优先威力/急速/数量;星泉生命低时优先。
func _best_card(s: Sim) -> int:
	var best := 0
	var bv := -INF
	for i in s.offer.size():
		var c: Dictionary = s.offer[i]
		var v := float(c.get("q", 0)) * 2.0
		match c.kind:
			"new":
				v += 10.0 if s.slots.size() < 6 else 0.0
				if c.skill == "starwell":
					v += 4.0
				elif c.skill in ["mirror", "barrier"]:
					v -= 3.0
			"branch":
				v += 6.0
				if c.branch in ["power", "haste", "multi", "pierce", "twin", "chain", "again"]:
					v += 3.0
			"legend":
				v += 20.0
			"gear":
				v += 7.0 + float(c.get("rank", 1))
				if GearData.LEGENDS.has(c.type):
					v += 10.0
			"heal":
				v += 8.0 if s.php < s.pmax * 0.5 else 1.0
			_:
				v += 1.0
		if v > bv:
			bv = v
			best = i
	return best

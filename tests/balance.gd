extends SceneTree
## 自动试玩调数值:跑若干局完整 8 分钟,打印节奏指标(玩法文档 §9)。
## 用法:godot --headless --path . --script res://tests/balance.gd -- --runs=3 --map=0 --diff=0 --nolair

func _init() -> void:
	var runs := 3
	var map := 0
	var dif := 0
	var lair := true
	var until := 480.0
	var talents := 0
	var gear_q := -1
	var stars := 0
	var endless := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--runs="): runs = int(a.get_slice("=", 1))
		elif a.begins_with("--map="): map = int(a.get_slice("=", 1))
		elif a.begins_with("--diff="): dif = int(a.get_slice("=", 1))
		elif a == "--nolair": lair = false
		elif a.begins_with("--until="): until = float(a.get_slice("=", 1))
		elif a.begins_with("--talents="): talents = int(a.get_slice("=", 1))
		elif a.begins_with("--gear="): gear_q = int(a.get_slice("=", 1))
		elif a.begins_with("--stars="): stars = int(a.get_slice("=", 1))
		elif a == "--endless": endless = true
	var prof := _meta_profile(talents, gear_q, stars, map)
	if talents > 0 or gear_q >= 0:
		print("meta: talents=%d gear_q=%d stars=%d -> " % [talents, gear_q, stars], prof.run_config(map, dif).meta)
	for r in runs:
		var s := Sim.new()
		var cfg := prof.run_config(map, dif, 1000 + r)
		cfg.day = 0
		s.start(cfg)
		var bot := Bot.new()
		bot.lair_ok = lair
		var marks := {}
		var hp60 := -1.0
		var boss_t := {}
		var t0 := Time.get_ticks_msec()
		var frames := 0
		while s.state == "play" or s.state == "choose" or (endless and s.state == "won"):
			if s.state == "won":
				s.continue_endless()
			bot.drive(s)
			s.step(1.0 / 30.0)
			frames += 1
			for m in [90.0, 120.0, 240.0, 360.0, 480.0]:
				if s.time >= m and not marks.has(m):
					marks[m] = "%d/%dk" % [s.level, s.kills]
			if s.time >= 60.0 and hp60 < 0.0:
				hp60 = s.dmg_taken
			var alive_ids := {}
			for e in s.bosses_alive:
				alive_ids[e.id] = true
				if not boss_t.has(e.id):
					boss_t[e.id] = [s.time, e.name, -1.0]
			for id in boss_t:
				if boss_t[id][2] < 0.0 and not alive_ids.has(id):
					boss_t[id][2] = s.time - boss_t[id][0]
			if s.time >= until:
				break
		var res := s.results()
		var ms := Time.get_ticks_msec() - t0
		print("run %d: %s t=%.0f lv=%d kills=%d chests=%d gold=%d lairs=%d timed=%d taken60=%.0f peak=%d | lv@1:30=%s 2:00=%s 4:00=%s 6:00=%s 8:00=%s | skills=%s | %.1f ms/frame" % [
			r, s.state, s.time, s.level, s.kills, s.chests_opened, s.gold_total, s.lair_kills, s.timed_kills, hp60, s.peak_enemies,
			marks.get(90.0, "-"), marks.get(120.0, "-"), marks.get(240.0, "-"), marks.get(360.0, "-"), marks.get(480.0, "-"),
			s.slots, float(ms) / maxf(1, frames)])
		var top: Array = []
		for k in res.dmg_by:
			top.append([k, int(res.dmg_by[k])])
		top.sort_custom(func(a, b): return a[1] > b[1])
		print("   dmg: ", top.slice(0, 7), "  keep=", res.keep.size(), " txp=", res.talent_xp)
		var bh: Array = []
		for e in s.bosses_alive:
			bh.append("%s %d%%" % [e.name, int(100.0 * e.hp / e.maxhp)])
		print("   bosses alive: ", bh)
		var bk: Array = []
		for id in boss_t:
			bk.append("%s@%d %s" % [boss_t[id][1], int(boss_t[id][0]), ("%ds" % int(boss_t[id][2])) if boss_t[id][2] >= 0.0 else "-"])
		print("   boss kill time: ", bk)
		print("   taken: ", s.taken_by, " hp_max=", s.pmax, " gear=", s.gear.keys())
		s.dispose()
	quit()

## 模拟有养成的存档:天赋点按“烈焰 → 霜华 → 星辉”逐行加满;6 件同品质存档装备(本图套装,伤害/首领词条)。
static func _meta_profile(points: int, q: int, stars: int, map_i: int) -> Profile:
	var p := Profile.new("user://balance_tmp.json")
	p.data.talent_points = points
	for tree in ["fire", "frost", "arcane"]:
		for t in MetaData.TALENTS:
			if t.tree == tree:
				while p.add_talent(t.id):
					pass
	if q >= 0:
		for slot in MetaData.KEEP_SLOTS:
			p.data.keep.append({"slot": slot, "q": q, "set": WorldData.MAPS[map_i].set,
				"affixes": ["boss_dmg", "dmg_fire"].slice(0, mini(2, q)), "stars": stars})
			p.equip(p.data.keep.size() - 1)
	return p

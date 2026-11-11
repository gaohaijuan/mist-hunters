extends SceneTree
## 自动试玩调数值:跑若干局完整 8 分钟,打印节奏指标(玩法文档 §9)。
## 用法:godot --headless --path . --script res://tests/balance.gd -- --runs=3 --map=0 --diff=0 --nolair

func _init() -> void:
	var runs := 3
	var map := 0
	var dif := 0
	var lair := true
	var until := 480.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--runs="): runs = int(a.get_slice("=", 1))
		elif a.begins_with("--map="): map = int(a.get_slice("=", 1))
		elif a.begins_with("--diff="): dif = int(a.get_slice("=", 1))
		elif a == "--nolair": lair = false
		elif a.begins_with("--until="): until = float(a.get_slice("=", 1))
	for r in runs:
		var s := Sim.new()
		s.start({"seed": 1000 + r, "map": map, "diff": dif})
		var bot := Bot.new()
		bot.lair_ok = lair
		var marks := {}
		var hp60 := -1.0
		var boss_t := {}
		var t0 := Time.get_ticks_msec()
		var frames := 0
		while s.state == "play" or s.state == "choose":
			bot.drive(s)
			s.step(1.0 / 30.0)
			frames += 1
			for m in [90.0, 120.0, 240.0, 360.0, 480.0]:
				if s.time >= m and not marks.has(m):
					marks[m] = "%d/%dk" % [s.level, s.kills]
			if s.time >= 60.0 and hp60 < 0.0:
				hp60 = s.dmg_taken
			for e in s.bosses_alive:
				if not boss_t.has(e.id):
					boss_t[e.id] = [s.time, e.name]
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
		print("   taken: ", s.taken_by, " hp_max=", s.pmax, " gear=", s.gear.keys())
	quit()

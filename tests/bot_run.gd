extends SceneTree
## 无头自动试玩:godot --headless -s tests/bot_run.gd [-- --runs=3]
## 每个职业跑若干局,打印结果;任何脚本错误都会直接暴露。


func _init() -> void:
	var runs := 3
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--runs="):
			runs = int(a.get_slice("=", 1))
	var failures := 0
	for cls in GData.CLASS_ORDER:
		for r in runs:
			var sim := Sim.new()
			sim.start(cls, 1000 + r * 7 + cls.hash() % 100)
			var t0 := Time.get_ticks_usec()
			var steps := 0
			var hp_marks := {}
			while sim.state != "won" and sim.state != "lost" and sim.time < 600.0:
				if sim.state == "choose":
					sim.choose(Bot.pick(sim))
					continue
				sim.step(1.0 / 30.0, Bot.move(sim), Bot.dash(sim))
				steps += 1
				var m := int(sim.time / 60.0)
				if not hp_marks.has(m):
					hp_marks[m] = "%d:L%d/%d怪/hp%d" % [m, sim.level, sim.enemies.size(), int(sim.php)]
			var ms := float(Time.get_ticks_usec() - t0) / 1000.0 / maxi(steps, 1)
			var top: Array = sim.dmg_by.keys()
			top.sort_custom(func(a, b): return sim.dmg_by[a] > sim.dmg_by[b])
			var tops := ""
			for k in top.slice(0, 5):
				tops += "%s=%d " % [k, int(sim.dmg_by[k])]
			print("%s #%d → %s t=%.0f lv=%d kills=%d peak=%d step=%.2fms 受伤=%d | %s| %s" % [
				cls, r, sim.state, sim.time, sim.level, sim.kills, sim.peak_enemies, ms, int(sim.dmg_taken),
				" ".join(hp_marks.values()), tops])
			if sim.state == "play":
				failures += 1
	print("bot_run failures=%d" % failures)
	quit(1 if failures > 0 else 0)

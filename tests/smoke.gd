extends SceneTree
## 无头冒烟:跑一局 60 秒(自动选第一张卡),只看会不会报错。

func _init() -> void:
	var s := Sim.new()
	s.start({"seed": 7})
	var t := 0
	while t < 3600 and s.state != "lost" and s.state != "won":
		if s.state == "choose":
			s.choose(0)
		s.move_dir = Vector2.RIGHT.rotated(t * 0.01)
		s.step(1.0 / 60.0)
		t += 1
	print("smoke t=%.1f lv=%d kills=%d hp=%.0f enemies=%d skills=%s state=%s" % [s.time, s.level, s.kills, s.php, s.enemies.size(), s.slots, s.state])
	quit()

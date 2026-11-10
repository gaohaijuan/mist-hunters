extends Node2D
## 战斗场景:负责输入、镜头与占位图形渲染。所有规则在 Sim 里。
## 调试参数(放在 -- 之后):--class=mage|ranger|guardian --seed=N --autoplay --speed=N
##   --shots=<目录> --shot-at=30,120,300 --quit

const TILE := 96.0
const GROUND_A := Color("47596b")
const GROUND_B := Color("4c5f72")
const OUTLINE := Color("1c2430")
const PR_SHADOW := 13.0

var sim: Sim = null
var hud: Hud
var font: Font
var cam := Vector2.ZERO
var shake := 0.0
var paused := false

var joy_id := -1
var joy_origin := Vector2.ZERO
var joy_vec := Vector2.ZERO
var want_dash := false

var autoplay := false
var speed := 1
var cls_arg := ""
var seed_arg := 0
var shot_dir := ""
var shot_times: Array = []
var shot_n := 0
var want_offer_shot := false
var hold_frames := 0
var quit_at_end := false
var end_frames := 0
var frame := 0


func _ready() -> void:
	font = ThemeDB.fallback_font
	for a in OS.get_cmdline_user_args():
		if a == "--autoplay":
			autoplay = true
		elif a == "--quit":
			quit_at_end = true
		elif a.begins_with("--class="):
			cls_arg = a.get_slice("=", 1)
		elif a.begins_with("--seed="):
			seed_arg = int(a.get_slice("=", 1))
		elif a.begins_with("--speed="):
			speed = maxi(1, int(a.get_slice("=", 1)))
		elif a.begins_with("--shots="):
			shot_dir = a.get_slice("=", 1)
			DirAccess.make_dir_recursive_absolute(shot_dir)
		elif a.begins_with("--shot-at="):
			for s in a.get_slice("=", 1).split(","):
				shot_times.append(float(s))
	hud = Hud.new()
	hud.battle = self
	add_child(hud)
	if GData.CLASSES.has(cls_arg):
		start(cls_arg)
	else:
		hud.show_class_select()


func start(cls: String) -> void:
	sim = Sim.new()
	sim.view = get_viewport_rect().size
	sim.start(cls, seed_arg)
	cam = sim.ppos
	paused = false
	joy_id = -1
	joy_vec = Vector2.ZERO
	hud.on_start()


func back_to_menu() -> void:
	sim = null
	paused = false
	hud.show_class_select()


func set_paused(p: bool) -> void:
	if sim == null or sim.state != "play":
		return
	paused = p
	if p:
		joy_id = -1
		joy_vec = Vector2.ZERO
		hud.show_pause()
	else:
		hud.close_modal()


func _move_input() -> Vector2:
	var v := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		v.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		v.x += 1.0
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		v.y -= 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		v.y += 1.0
	if v != Vector2.ZERO:
		return v.normalized()
	if joy_vec.length() > 0.15:
		return joy_vec
	return Vector2.ZERO


func _input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and not ev.echo:
		match ev.physical_keycode:
			KEY_SPACE:
				want_dash = true
			KEY_ESCAPE:
				if sim != null and sim.state == "play":
					set_paused(not paused)
			KEY_1, KEY_KP_1:
				hud.pick(0)
			KEY_2, KEY_KP_2:
				hud.pick(1)
			KEY_3, KEY_KP_3:
				hud.pick(2)
			KEY_R:
				hud.do_reroll()
			KEY_F11:
				var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
		return
	if sim == null or sim.state != "play" or paused or hud.modal != null:
		return
	if ev is InputEventScreenTouch:
		if ev.pressed:
			if hud.dash_hit(ev.position):
				want_dash = true
			elif hud.pause_hit(ev.position):
				pass
			elif joy_id == -1:
				joy_id = ev.index
				joy_origin = ev.position
				joy_vec = Vector2.ZERO
		elif ev.index == joy_id:
			joy_id = -1
			joy_vec = Vector2.ZERO
	elif ev is InputEventScreenDrag and ev.index == joy_id:
		joy_vec = ((ev.position - joy_origin) / 60.0).limit_length(1.0)


func _process(delta: float) -> void:
	frame += 1
	if sim != null:
		sim.view = get_viewport_rect().size
		if not paused:
			var dt := minf(delta, 1.0 / 30.0)
			for i in speed:
				if sim.state != "play":
					break
				if autoplay:
					sim.step(dt, Bot.move(sim), Bot.dash(sim))
				else:
					sim.step(dt, _move_input(), want_dash)
			want_dash = false
			if sim.state != "play":
				joy_id = -1
				joy_vec = Vector2.ZERO
		cam = cam.lerp(sim.ppos, 1.0 - exp(-14.0 * delta))
		if sim.hurt_flash > 0.2:
			shake = 7.0
		shake = maxf(0.0, shake - delta * 40.0)
		_debug_tick()
	elif shot_dir != "" and frame == 6:
		_shot("menu")
		if quit_at_end:
			end_frames = 1
	if end_frames > 0:
		end_frames += 1
		if end_frames > 6:
			get_tree().quit()
	hud.sync(delta)
	queue_redraw()


func _debug_tick() -> void:
	if not shot_times.is_empty() and sim.time >= shot_times[0] and sim.state == "play":
		shot_times.pop_front()
		_shot("t%03d" % int(sim.time))
		want_offer_shot = true
	if autoplay and sim.state == "choose":
		if hold_frames == 0:
			hold_frames = 5 if (want_offer_shot and shot_dir != "") else 1
		hold_frames -= 1
		if hold_frames == 2:
			want_offer_shot = false
			_shot("offer_t%03d" % int(sim.time))
		if hold_frames <= 0:
			hold_frames = 0
			sim.choose(Bot.pick(sim))
	if (sim.state == "won" or sim.state == "lost") and (autoplay or quit_at_end) and end_frames == 0 and hud.modal_kind == "result":
		if shot_dir != "":
			_shot("result")
		print("RESULT %s cls=%s t=%.0f lv=%d kills=%d" % [sim.state, sim.cls, sim.time, sim.level, sim.kills])
		if quit_at_end:
			end_frames = 1
		else:
			end_frames = -1


func _shot(tag: String) -> void:
	if shot_dir == "":
		return
	shot_n += 1
	var path := "%s/%02d_%s.png" % [shot_dir, shot_n, tag]
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	print("SHOT ", path)


# ───────────────────────── 渲染 ─────────────────────────

func _draw() -> void:
	var vs := get_viewport_rect().size
	if sim == null:
		_draw_ground(Rect2(Vector2.ZERO, vs))
		return
	var off := vs * 0.5 - cam
	if shake > 0.0:
		off += Vector2(randf_range(-shake, shake), randf_range(-shake, shake))
	draw_set_transform(off.round())
	var rect := Rect2(cam - vs * 0.5, vs).grow(70.0)
	_draw_ground(rect)

	for z: Sim.Zone in sim.zones:
		var a := clampf(z.t / 0.5, 0.0, 1.0)
		if z.kind == "blizzard":
			draw_circle(z.pos, z.r, Color(0.55, 0.85, 1.0, 0.22 * a))
			draw_arc(z.pos, z.r, 0, TAU, 48, Color(0.75, 0.93, 1.0, 0.7 * a), 2.0)
			for i in 8:
				var p := z.pos + Vector2.from_angle(i * 2.4 + sim.time * 1.7) * z.r * (0.2 + 0.09 * i)
				draw_circle(p, 3.0, Color(1, 1, 1, 0.8 * a))
		else:
			draw_circle(z.pos, z.r, Color(1.0, 0.45, 0.1, 0.28 * a))
			draw_arc(z.pos, z.r, 0, TAU, 40, Color(1.0, 0.7, 0.2, 0.6 * a), 2.0)

	for f: Sim.Fx in sim.fx:
		if f.kind == "warn":
			var k := f.t / f.dur
			draw_circle(f.pos, f.r, Color(1.0, 0.35, 0.15, 0.12))
			draw_circle(f.pos, f.r * k, Color(1.0, 0.35, 0.15, 0.22))
			draw_arc(f.pos, f.r, 0, TAU, 48, Color(1.0, 0.5, 0.2, 0.9), 2.0)
		elif f.kind == "line":
			var k := f.t / f.dur
			draw_line(f.pos, f.pos2, Color(1.0, 0.25, 0.25, 0.18 + 0.25 * k), f.r * 2.0)

	if sim.skills.has("static"):
		var sr: float = sim.sv("static", "radius") * sim.area_mult
		draw_circle(sim.ppos, sr, Color(0.79, 0.64, 1.0, 0.07))
		draw_arc(sim.ppos, sr, 0, TAU, 48, Color(0.79, 0.64, 1.0, 0.35), 1.5)

	for g: Sim.Pickup in sim.pickups:
		if rect.has_point(g.pos):
			_draw_pickup(g)

	for e: Sim.Enemy in sim.enemies:
		if rect.has_point(e.pos):
			_draw_enemy(e)

	_draw_player()

	if sim.skills.has("orbs"):
		var evo: bool = sim.skills["orbs"] >= 5
		var n: int = int(sim.sv("orbs", "count")) + sim.proj_bonus
		var rad: float = sim.sv("orbs", "radius") * sim.area_mult
		var orr := 20.0 if evo else 13.0
		for i in n:
			var p := sim.ppos + Vector2.from_angle(sim.orb_angle + i * TAU / n) * rad
			draw_circle(p, orr, Color("ff7a2f"))
			draw_circle(p, orr * 0.55, Color("ffe28a"))

	for p: Sim.Proj in sim.projs:
		_draw_proj(p)

	for b: Sim.Bullet in sim.ebullets:
		draw_circle(b.pos, b.r + 2.0, Color("7a1f5c"))
		draw_circle(b.pos, b.r, Color("ff5fb0"))
		draw_circle(b.pos, b.r * 0.45, Color.WHITE)

	for f: Sim.Fx in sim.fx:
		_draw_fx(f)

	for t: Sim.FText in sim.texts:
		var size := 22 if t.crit else 15
		var col := Color("ffd84a") if t.crit else Color.WHITE
		col.a = clampf(1.6 - t.t * 2.3, 0.0, 1.0)
		var w := font.get_string_size(t.s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		var p := t.pos + Vector2(-w * 0.5, -t.t * 46.0)
		draw_string_outline(font, p, t.s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4, Color(0, 0, 0, col.a * 0.8))
		draw_string(font, p, t.s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)

	draw_set_transform(Vector2.ZERO)
	if sim.hurt_flash > 0.0:
		draw_rect(Rect2(Vector2.ZERO, vs), Color(1, 0.1, 0.1, 0.22 * sim.hurt_flash / 0.25))
	if sim.php < sim.pmax * 0.3 and sim.state == "play":
		var pulse := 0.08 + 0.05 * sin(sim.time * 6.0)
		draw_rect(Rect2(Vector2.ZERO, vs), Color(0.8, 0.0, 0.0, pulse), false, 26.0)


func _draw_ground(rect: Rect2) -> void:
	var x0 := floori(rect.position.x / TILE)
	var x1 := floori(rect.end.x / TILE)
	var y0 := floori(rect.position.y / TILE)
	var y1 := floori(rect.end.y / TILE)
	for cx in range(x0, x1 + 1):
		for cy in range(y0, y1 + 1):
			var p := Vector2(cx, cy) * TILE
			draw_rect(Rect2(p, Vector2(TILE, TILE)), GROUND_A if (cx + cy) % 2 == 0 else GROUND_B)
			var h := hash(Vector2i(cx, cy))
			var o := p + Vector2(float(h % 67) + 12.0, float((h >> 8) % 61) + 14.0)
			match h % 9:
				0:  # 石头
					draw_circle(o, 11.0, Color("3a4857"))
					draw_circle(o + Vector2(-3, -3), 7.0, Color("5e7187"))
				1, 2:  # 草丛
					for i in 3:
						draw_line(o + Vector2(i * 5 - 5, 6), o + Vector2(i * 7 - 7, -7), Color("6f8a7a"), 2.5)
				3:  # 小花
					draw_circle(o, 4.0, Color("d8c9f0"))
					draw_circle(o, 1.8, Color("f5d06b"))


func _eyes(pos: Vector2, r: float, look: Vector2) -> void:
	var c := pos + look * r * 0.25
	var side := look.orthogonal() * r * 0.34
	var er := maxf(2.2, r * 0.2)
	for s in [-1.0, 1.0]:
		var p: Vector2 = c + side * s
		draw_circle(p, er, Color.WHITE)
		draw_circle(p + look * er * 0.4, er * 0.55, Color.BLACK)


func _draw_enemy(e: Sim.Enemy) -> void:
	var col: Color = GData.ENEMIES[e.kind]["color"]
	if e.freeze_t > 0.0:
		col = col.lerp(Color("bfeeff"), 0.75)
	elif e.slow_t > 0.0:
		col = col.lerp(Color("9fe3ff"), 0.35)
	if e.flash > 0.0:
		col = Color.WHITE
	var dark := col.darkened(0.5)
	var look := (sim.ppos - e.pos).normalized()
	var r := e.r
	match e.kind:
		"slime":
			var wob := 1.0 + 0.08 * sin(sim.time * 7.0 + e.id)
			draw_circle(e.pos, r + 2.0, dark)
			draw_circle(e.pos + Vector2(0, (1.0 - wob) * 3.0), r, col)
			_eyes(e.pos, r, look)
		"bat":
			var flap := sin(sim.time * 18.0 + e.id) * 5.0
			var side := look.orthogonal()
			draw_colored_polygon(PackedVector2Array([e.pos + side * 4.0, e.pos + side * (r + 9.0) + Vector2(0, flap - 6.0), e.pos + side * (r + 3.0) + Vector2(0, 6.0)]), dark)
			draw_colored_polygon(PackedVector2Array([e.pos - side * 4.0, e.pos - side * (r + 9.0) + Vector2(0, flap - 6.0), e.pos - side * (r + 3.0) + Vector2(0, 6.0)]), dark)
			draw_circle(e.pos, r, col)
			_eyes(e.pos, r, look)
		"brute":
			var half := Vector2(r, r)
			draw_rect(Rect2(e.pos - half - Vector2(2, 2), half * 2.0 + Vector2(4, 4)), dark)
			draw_rect(Rect2(e.pos - half, half * 2.0), col)
			draw_rect(Rect2(e.pos - half, Vector2(r * 2.0, r * 0.5)), col.lightened(0.18))
			_eyes(e.pos, r, look)
		"spitter":
			draw_circle(e.pos, r + 2.0, dark)
			draw_circle(e.pos, r, col)
			draw_circle(e.pos + look * r, r * 0.5, dark)
			draw_circle(e.pos + look * r, r * 0.3, Color("ff5fb0"))
			_eyes(e.pos - look * 3.0, r, look)
		"charger":
			var aim := e.aim if e.state != 0 else look
			var side := aim.orthogonal()
			if e.state == 1:
				draw_line(e.pos, e.pos + aim * 240.0, Color(1, 0.25, 0.2, 0.35), r * 1.6)
			var pts := PackedVector2Array([e.pos + aim * (r + 8.0), e.pos - aim * r + side * (r + 1.0), e.pos - aim * r - side * (r + 1.0)])
			draw_colored_polygon(pts, dark)
			draw_circle(e.pos, r - 2.0, col)
			_eyes(e.pos, r, aim)
		"elite":
			draw_circle(e.pos, r + 5.0, Color("ffd84a"))
			draw_circle(e.pos, r + 2.0, dark)
			draw_circle(e.pos, r, col)
			for s in [-1.0, 1.0]:
				var b: Vector2 = e.pos + Vector2(s * r * 0.6, -r * 0.7)
				draw_colored_polygon(PackedVector2Array([b + Vector2(-7, 0), b + Vector2(7, 0), b + Vector2(s * 6.0, -18)]), Color("fff1b8"))
			_eyes(e.pos, r, look)
		"boss":
			draw_circle(e.pos, r + 6.0, Color("ff5fb0") if e.hp < e.max_hp * 0.5 else Color("c9a2ff"))
			draw_circle(e.pos, r + 2.0, dark)
			draw_circle(e.pos, r, col)
			draw_circle(e.pos, r * 0.6, col.lightened(0.15))
			for i in 5:
				var b := e.pos + Vector2((i - 2) * r * 0.36, -r * 0.82)
				draw_colored_polygon(PackedVector2Array([b + Vector2(-8, 4), b + Vector2(8, 4), b + Vector2(0, -22)]), Color("ffd84a"))
			_eyes(e.pos, r, look)
	if e.burn_t > 0.0:
		draw_circle(e.pos + Vector2(0, -r - 5.0), 4.0 + sin(sim.time * 20.0 + e.id), Color("ff7a2f"))
	if e.freeze_t > 0.0:
		draw_arc(e.pos, r + 3.0, 0, TAU, 20, Color("e8fbff"), 2.0)
	if (r >= 20.0 and not e.boss) and e.hp < e.max_hp:
		var w := r * 2.0
		var p := e.pos + Vector2(-r, -r - 12.0)
		draw_rect(Rect2(p, Vector2(w, 5)), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(p, Vector2(w * e.hp / e.max_hp, 5)), Color("ff5a5a"))


func _draw_player() -> void:
	var c: Dictionary = GData.CLASSES[sim.cls]
	var col: Color = c["color"]
	var p := sim.ppos
	var f := sim.pface
	if sim.pinv > 0.0 and int(sim.time * 30.0) % 2 == 0:
		col.a = 0.55
	draw_circle(p + Vector2(0, 10), PR_SHADOW, Color(0, 0, 0, 0.25))
	if sim.haste_t > 0.0:
		draw_arc(p, 22.0, 0, TAU, 24, Color("fff1a8"), 2.0)
	draw_circle(p, Sim.PR + 2.5, OUTLINE)
	draw_circle(p, Sim.PR, col)
	draw_circle(p + Vector2(0, -3), 8.0, Color("ffe3c4"))  # 脸
	_eyes(p + Vector2(0, -3), 9.0, f)
	match sim.cls:
		"mage":
			draw_colored_polygon(PackedVector2Array([p + Vector2(-15, -9), p + Vector2(15, -9), p + Vector2(3, -36)]), col.darkened(0.25))
			draw_line(p + Vector2(-17, -9), p + Vector2(17, -9), OUTLINE, 3.0)
			draw_circle(p + f * 20.0, 4.0, Color("ffb347"))
		"ranger":
			draw_arc(p + Vector2(0, -3), 10.0, PI, TAU, 12, col.darkened(0.3), 5.0)
			var side := f.orthogonal()
			draw_arc(p + f * 12.0, 13.0, f.angle() - 1.1, f.angle() + 1.1, 10, Color("8a5a2b"), 3.0)
			draw_line(p + f * 12.0 + side * 0.0 - f * 2.0, p + f * 24.0, Color("e9edf2"), 2.0)
		"guardian":
			draw_arc(p + Vector2(0, -3), 10.0, PI, TAU, 12, Color("c9d6df"), 5.0)
			draw_circle(p + f * 15.0, 9.5, OUTLINE)
			draw_circle(p + f * 15.0, 7.5, Color("c9d6df"))
			draw_circle(p + f * 15.0, 3.0, Color("ffd84a"))
	# 头顶血条
	var w := 44.0
	var bp := p + Vector2(-w * 0.5, 22.0)
	draw_rect(Rect2(bp - Vector2(1, 1), Vector2(w + 2, 7)), Color(0, 0, 0, 0.7))
	draw_rect(Rect2(bp, Vector2(w * clampf(sim.php / sim.pmax, 0.0, 1.0), 5)), Color("5fe07a") if sim.php > sim.pmax * 0.3 else Color("ff5a5a"))


func _draw_pickup(g: Sim.Pickup) -> void:
	match g.kind:
		"xp":
			var big := g.value >= 3
			var s := 7.0 if big else 5.0
			var col := Color("59b8ff") if big else Color("6ff0c0")
			draw_colored_polygon(PackedVector2Array([g.pos + Vector2(0, -s), g.pos + Vector2(s * 0.75, 0), g.pos + Vector2(0, s), g.pos + Vector2(-s * 0.75, 0)]), col)
		"heart":
			draw_circle(g.pos + Vector2(-4, -2), 6.0, Color("ff5a7a"))
			draw_circle(g.pos + Vector2(4, -2), 6.0, Color("ff5a7a"))
			draw_colored_polygon(PackedVector2Array([g.pos + Vector2(-10, 0), g.pos + Vector2(10, 0), g.pos + Vector2(0, 11)]), Color("ff5a7a"))
		"magnet":
			draw_arc(g.pos, 8.0, 0, PI, 12, Color("ff4fd8"), 5.0)
			draw_rect(Rect2(g.pos + Vector2(-10.5, -6), Vector2(5, 6)), Color.WHITE)
			draw_rect(Rect2(g.pos + Vector2(5.5, -6), Vector2(5, 6)), Color.WHITE)
		"chest":
			var bob := sin(sim.time * 4.0) * 2.0
			var p := g.pos + Vector2(0, bob)
			draw_circle(p, 22.0, Color(1, 0.85, 0.3, 0.25))
			draw_rect(Rect2(p + Vector2(-14, -10), Vector2(28, 20)), Color("8a5a2b"))
			draw_rect(Rect2(p + Vector2(-14, -10), Vector2(28, 8)), Color("ffd84a"))
			draw_rect(Rect2(p + Vector2(-3, -5), Vector2(6, 8)), Color("fff1b8"))


func _draw_proj(p: Sim.Proj) -> void:
	var d := p.vel.normalized()
	match p.kind:
		"fireball":
			draw_circle(p.pos - d * 8.0, p.r * 0.8, Color(1.0, 0.5, 0.15, 0.5))
			draw_circle(p.pos, p.r + 2.0, Color("ff7a2f"))
			draw_circle(p.pos, p.r * 0.55, Color("ffe28a"))
		"shard":
			var s := d.orthogonal() * 5.0
			draw_colored_polygon(PackedVector2Array([p.pos + d * 13.0, p.pos + s, p.pos - d * 9.0, p.pos - s]), Color("bfeeff"))
		"arrow":
			draw_line(p.pos - d * 14.0, p.pos + d * 8.0, Color("f3ead2"), 2.5)
			var s := d.orthogonal() * 4.0
			draw_colored_polygon(PackedVector2Array([p.pos + d * 13.0, p.pos + d * 5.0 + s, p.pos + d * 5.0 - s]), Color("e9edf2"))
		"glaive":
			var a := p.age * 22.0
			for i in 3:
				var v := Vector2.from_angle(a + i * TAU / 3.0)
				draw_colored_polygon(PackedVector2Array([p.pos + v * 18.0, p.pos + v.orthogonal() * 6.0, p.pos - v.orthogonal() * 6.0]), Color("e9edf2"))
			draw_circle(p.pos, 5.0, Color("8fa3b5"))


func _draw_fx(f: Sim.Fx) -> void:
	var k := clampf(f.t / f.dur, 0.0, 1.0)
	var col := f.color
	match f.kind:
		"boom":
			col.a = 0.55 * (1.0 - k)
			draw_circle(f.pos, f.r * (0.45 + 0.55 * k), col)
		"ring":
			col.a = 1.0 - k
			draw_arc(f.pos, f.r * (0.25 + 0.75 * k), 0, TAU, 48, col, 5.0 * (1.0 - k) + 1.5)
			col.a = 0.18 * (1.0 - k)
			draw_circle(f.pos, f.r * (0.25 + 0.75 * k), col)
		"slash":
			col.a = 0.9 * (1.0 - k)
			var a0 := k * TAU * 1.2
			draw_arc(f.pos, f.r * 0.85, a0, a0 + 4.2, 32, col, 12.0 * (1.0 - k) + 2.0)
			col.a = 0.12 * (1.0 - k)
			draw_circle(f.pos, f.r, col)
		"bolt":
			col.a = 1.0 - k * 0.7
			var pts := PackedVector2Array([f.pos])
			var seg := 5
			var d := f.pos2 - f.pos
			var n := d.orthogonal().normalized()
			for i in range(1, seg):
				var h := hash(Vector3(f.pos.x, f.pos2.y, i))
				pts.append(f.pos + d * (float(i) / seg) + n * (float(h % 21) - 10.0))
			pts.append(f.pos2)
			draw_polyline(pts, col, 3.0)
			draw_polyline(pts, Color(1, 1, 1, col.a), 1.2)

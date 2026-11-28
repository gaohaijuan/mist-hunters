class_name Sim
extends RefCounted
## 一局战斗的全部规则(玩法文档 v2 + §13)。渲染、输入、存档都不在这里:
## 外部设置 move_dir / want_dash,调用 step(dt);选卡调用 choose(i) / reroll() / banish(i) / skip()。

const PR := 14.0                 # 玩家碰撞半径
const CELL := 80.0               # 空间网格边长
const BASE_HP := 100.0
## 每升一级所有技能伤害 +3%(机器人试玩:只靠卡牌追不上怪物血量)。
const LEVEL_DMG := 0.06
const BASE_SPEED := 220.0
const BASE_PICKUP := 90.0
const DASH_DIST := 220.0
const DASH_CD := 8.0
const MAX_TEXTS := 60
const AREA_PER_RANK := 0.15
## 经验与金币改为击杀即到账后(以前有不少没捡到),普通怪的经验按这个比例压回原来的升级节奏。
const KILL_XP := 0.55

class Enemy:
	var id := 0
	var beh := "swarm"           # 行为;首领为 boss
	var name := ""
	var pos := Vector2.ZERO
	var hp := 10.0
	var maxhp := 10.0
	var dmg := 5.0
	var speed := 60.0
	var r := 14.0
	var xp := 1
	var alive := true
	var elite := false
	var boss: Dictionary = {}    # 首领数据:tpl、kind(timed/lair)、idx、acts、phase……
	var slow := 0.0
	var slow_t := 0.0
	var freeze_t := 0.0
	var stun_t := 0.0
	var burn_t := 0.0
	var burn_dps := 0.0
	var burn_tick := 0.0
	var mark_t := 0.0
	var mark := 0.0
	var brittle := 0.0
	var flash := 0.0
	var knock := Vector2.ZERO
	var state := ""
	var state_t := 0.0
	var dir := Vector2.ZERO
	var atk := 0.0               # 攻击/射击计时
	var touch := 0.0             # 接触伤害冷却
	var bolster := 0
	var hidden := false
	var orb := false             # 爆裂球
	var face := 1.0

class Proj:
	var pos := Vector2.ZERO
	var vel := Vector2.ZERO
	var skill := ""
	var school := ""
	var dmg := 10.0
	var r := 8.0
	var life := 1.5
	var pierce := 0
	var hit := {}
	var target: Enemy = null     # 追踪
	var bounce := 0
	var blast := 0.0             # 命中爆炸半径
	var ignite := 0.0            # 点燃总伤害比例
	var slow := 0.0
	var freeze := 0.0
	var returns := false
	var returned := false
	var origin := Vector2.ZERO
	var big := false
	var orbit_t := 0.0           # 星环风暴:先绕身
	var split := false
	var trail := false           # 燃心火矛沿途灼烧、寒锋冰面
	var focus := false

class Bullet:
	var pos := Vector2.ZERO
	var vel := Vector2.ZERO
	var dmg := 5.0
	var r := 8.0
	var life := 4.0

## 区域:火雨、暴风雪、星泉、熔岩、冰面、血池、藤蔓、预警。
class Zone:
	var kind := ""
	var pos := Vector2.ZERO
	var r := 100.0
	var r2 := 0.0                # 环形预警内半径
	var t := 0.0
	var dur := 1.0
	var tick := 0.5
	var tick_t := 0.0
	var dmg := 0.0
	var slow := 0.0
	var follow := ""             # player / crowd
	var shape := "circle"        # circle / cone / line / ring
	var dir := Vector2.RIGHT
	var arc := 0.0
	var length := 0.0
	var owner: Enemy = null
	var data := {}

class Pickup:
	var kind := "xp"             # xp / gold / magnet / fruit
	var pos := Vector2.ZERO
	var value := 1
	var flying := false

class Chest:
	var pos := Vector2.ZERO
	var price := 20
	var life := 60.0
	var free := false
	var floor_q := 0
	var stand := 0.0

class Lair:
	var idx := 0
	var pos := Vector2.ZERO
	var level := 1
	var boss: Array = []         # 当前首领(双子为 2 只)
	var respawn_t := 0.0
	var awake := false

class Clone:
	var pos := Vector2.ZERO
	var t := 0.0
	var dur := 8.0
	var cd := 0.0
	var ang := 0.0
	var spirit := false          # 霜灵(常驻)

class Fx:
	var kind := ""
	var pos := Vector2.ZERO
	var r := 40.0
	var t := 0.0
	var dur := 0.3
	var color := Color.WHITE
	var dir := Vector2.ZERO

class FText:
	var pos := Vector2.ZERO
	var text := ""
	var kind := ""               # 空 = 伤害数字;xp / gold / heal = 击杀奖励
	var t := 0.0
	var color := Color.WHITE
	var big := false

# ------------------------------------------------------------------ 状态
var rng := RandomNumberGenerator.new()
var cfg := {}
var state := "play"              # play / choose / won / lost / done
var time := 0.0
var view := Vector2(1280, 720)
var map_i := 0
var diff := 0
var affixes: Array = []
var endless := false
var cap := 400

var move_dir := Vector2.ZERO
var want_dash := false

var ppos := Vector2.ZERO
var pface := Vector2.RIGHT
var cast_seq := 0                  # 主角每施放一次 +1(只给画面播施法动作用)
var php := 100.0
var pmax := 100.0
var shield := 0.0
var shield_t := 0.0
var shield_src := ""             # barrier / core / well
var pinv := 0.0
var hurt_cd := 0.0
var dash_cd := 0.0
var dash_max := DASH_CD
var revives := 0
## 激励广告(Ads):倒下时可看广告满血复活(每局一次);免费重掷用完后可看广告重掷。
## 只有 cfg 打开时才有(main 在有广告的版本里打开),机器人和测试默认没有。
var ad_revive := false
var ad_revive_used := false
var ad_rerolls := 0
var phoenix_used := false
var phoenix_t := 0.0
var core_t := 20.0
var set_nova_t := 0.0
var frost_nova_t := 0.0
var ult_fire_window := 0.0
var ult_fire_count := 0

var st := {}                     # 汇总后的属性
var flags := {}                  # 天赋/套装开关
var level := 1
var xp := 0
var xp_need := 8
var pending_levels := 0
var gold := 0
var gold_total := 0
var kills := 0
var elite_kills := 0
var lair_kills := 0
var timed_kills := 0
var dmg_by := {}
var dmg_taken := 0.0
var taken_by := {}
var chests_opened := 0
var orange_cards := 0

## 技能:id → {q_bonus, tiers:{分支: 阶}, vals:{分支: 值}, haste:乘数, legend, cd, casts, focus_id, focus_n}
var skills := {}
var slots: Array = []
## 局内装备:部位 → {type, q, rank}
var gear := {}
var offer: Array = []
var offer_kind := ""             # level / chest
var offer_queue: Array = []      # 待开的宝箱三选一(floor_q)
var offer_ver := 0
var rerolls := 3
var reroll_cost := 30
var banishes := 0
var can_skip := false
var banished := {}
var first_offer := true
var well_seen := false

var enemies: Array = []
var projs: Array = []
var bullets: Array = []
var zones: Array = []
var pickups: Array = []
var chests: Array = []
var lairs: Array = []
var clones: Array = []
var obstacles: Array = []        # [Vector3(x, y, r)]
var fx: Array = []
var texts: Array = []
var timers: Array = []           # [{t, f: Callable}]
var announce: Array = []
var grid := {}
var ogrid := {}
var next_id := 1

var spawn_acc := 0.0
var kill_log: Array = []
var next_elite := 60.0
var next_chest := 25.0
var chest_price := 20
var timed_i := 0
var next_timed := 120.0
var warned_timed := -1
var bosses_alive: Array = []
var final_dead := false
var next_explosive := 20.0
var keep_drops: Array = []
var keep_pity := 0
var peak_enemies := 0
var ember_count := 0
var ember_window := 0.0

# ------------------------------------------------------------------ 开局
## cfg:map、diff、seed、meta(属性)、flags(天赋/套装/成就开关)、pity、owned(本套已收集部位)、day、cap、view
func start(p_cfg: Dictionary) -> void:
	cfg = p_cfg
	rng.seed = int(cfg.get("seed", 0)) if int(cfg.get("seed", 0)) != 0 else int(Time.get_ticks_usec())
	map_i = int(cfg.get("map", 0))
	diff = int(cfg.get("diff", 0))
	cap = int(cfg.get("cap", 400))
	view = cfg.get("view", Vector2(1280, 720))
	flags = cfg.get("flags", {}).duplicate()
	keep_pity = int(cfg.get("pity", 0))
	var n_aff := 0 if diff < 3 else (1 if diff < 5 else 2)
	affixes = WorldData.affixes_for(int(cfg.get("day", 0)), n_aff)
	xp_need = WorldData.xp_need(1)
	rerolls = 3 + int(flags.get("extra_rerolls", 0)) + (1 if flags.has("opening_hand") else 0)
	if diff >= 3:
		rerolls = 1
	banishes = 3 if flags.has("banish") else 0
	ad_revive = bool(cfg.get("ad_revive", false))
	ad_revive_used = false
	ad_rerolls = int(cfg.get("ad_rerolls", 0))
	can_skip = flags.has("skip")
	chest_price = int(flags.get("chest_start", 20))
	gold = int(flags.get("start_gold", 0))
	_make_map()
	recalc()
	php = pmax
	var first := "fireball"
	if flags.has("ult_frost"):
		first = "frostbolt"
	elif flags.has("ult_arcane"):
		first = "missiles"
	_learn(first, 0)
	if flags.has("ult_fire"):
		_learn("pyroblast", 0)
	if flags.has("start_barrier"):
		_learn("barrier", 0)
	if flags.has("ult_frost"):
		var c := Clone.new()
		c.spirit = true
		c.dur = INF
		clones.append(c)

func _make_map() -> void:
	var h := WorldData.MAP_SIZE / 2.0
	for i in 4:
		var l := Lair.new()
		l.idx = i
		var a := PI / 4.0 + i * PI / 2.0
		l.pos = Vector2(cos(a), sin(a)) * WorldData.LAIR_DIST
		lairs.append(l)
		_spawn_lair_boss(l)
	var tries := 0
	while obstacles.size() < 150 and tries < 2000:
		tries += 1
		var p := Vector2(rng.randf_range(-h + 100, h - 100), rng.randf_range(-h + 100, h - 100))
		var r := rng.randf_range(36, 100)
		if p.length() < 450:
			continue
		var bad := false
		for l in lairs:
			if p.distance_to(l.pos) < 520:
				bad = true
		for o in obstacles:
			if p.distance_to(Vector2(o.x, o.y)) < r + o.z + 120:
				bad = true
		if bad:
			continue
		obstacles.append(Vector3(p.x, p.y, r))
		var c := Vector2i(floori(p.x / 200.0), floori(p.y / 200.0))
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				var k := c + Vector2i(dx, dy)
				if not ogrid.has(k):
					ogrid[k] = []
				ogrid[k].append(obstacles.size() - 1)

# ------------------------------------------------------------------ 属性
## 把局外属性、局内装备、天赋、套装汇总到 st。
func recalc() -> void:
	var s: Dictionary = cfg.get("meta", {}).duplicate()
	for slot in gear:
		var g: Dictionary = gear[slot]
		if GearData.TYPES.has(g.type):
			var gs := GearData.stats_of(g.type, g.q, g.rank)
			for k in gs:
				s[k] = s.get(k, 0.0) + gs[k]
	st = s
	var old_max := pmax
	pmax = (BASE_HP + 6.0 * (level - 1)) * (1.0 + stat("hp_pct"))   # 每升一级生命上限 +6
	if old_max > 0.0 and pmax > old_max:
		php += pmax - old_max
	php = minf(php, pmax)
	dash_max = DASH_CD * maxf(0.3, 1.0 - stat("dash_cd"))
	revives = int(stat("revive")) - (1 if flags.has("revived") else 0)

func stat(k: String) -> float:
	return float(st.get(k, 0.0))

func speed() -> float:
	var v := BASE_SPEED * (1.0 + stat("speed"))
	if shield > 0.0 and has_legend("barrier"):
		v *= 1.25
	return v

func pickup_r() -> float:
	return BASE_PICKUP * (1.0 + stat("pickup"))

func luck() -> float:
	return stat("luck")

func area_mult() -> float:
	return 1.0 + stat("area")

## 技能持续时间倍率(时之沙、永冬天赋)。
func dur_mult() -> float:
	return 1.0 + stat("dur")

func cdr_mult(school: String) -> float:
	return maxf(0.5, 1.0 - stat("cdr") - stat("cdr_" + school))

func has_legend(skill_id: String) -> bool:
	return skills.has(skill_id) and skills[skill_id].legend

func necklace_is(id: String) -> bool:
	return gear.has("necklace") and gear.necklace.type == id

func heal_mult() -> float:
	return 0.5 if diff >= 5 else 1.0

# ------------------------------------------------------------------ 技能数值
func _learn(id: String, q: int) -> void:
	skills[id] = {"q": q, "q_bonus": SkillData.NEW_SKILL_BONUS[q], "tiers": {}, "vals": {}, "haste": 1.0,
		"legend": false, "cd": 0.3, "casts": 0, "focus_id": -1, "focus_n": 0}
	slots.append(id)
	if id == "starwell":
		well_seen = true

func sk(id: String) -> Dictionary:
	return SkillData.SKILLS[id]

func sv(id: String, bid: String) -> float:
	return float(skills[id].vals.get(bid, 0.0))

func skill_level(id: String) -> int:
	var n := 1
	for b in skills[id].tiers:
		n += int(skills[id].tiers[b])
	return n

func sk_dmg(id: String) -> float:
	var s: Dictionary = sk(id)
	var school: String = s.school
	return float(s.get("dmg", 0.0)) * (1.0 + sv(id, "power") + float(skills[id].q_bonus)) \
		* (1.0 + stat("dmg") + stat("dmg_" + school) + LEVEL_DMG * (level - 1))

func sk_cd(id: String) -> float:
	var s: Dictionary = sk(id)
	var v: float = float(s.cd) * maxf(0.35, float(skills[id].haste)) * cdr_mult(s.school)
	if id == "nova" and necklace_is("lg_nova"):
		v *= 1.3
	return v

## 范围技能每强化一阶范围再 +15%,升得越多越看得出变大。
func sk_r(id: String, base: float) -> float:
	var v := base * area_mult() * (1.0 + sv(id, "wide")) * (1.0 + AREA_PER_RANK * (skill_level(id) - 1))
	if id == "nova" or id == "blizzard":
		v *= 1.0 + stat("frost_area")
	return v

func cc_mult() -> float:
	return 1.0 + stat("cc_dur")

func slow_amt(base: float) -> float:
	return clampf(base + stat("slow"), 0.0, 0.85)

# ------------------------------------------------------------------ 主循环
func step(dt: float) -> void:
	if state != "play":
		return
	time += dt
	_run_timers(dt)
	_player(dt)
	_build_grid()
	_skills(dt)
	_clones(dt)
	_spawning(dt)
	_enemies(dt)
	_projs(dt)
	_bullets(dt)
	_zones(dt)
	_pickups(dt)
	_chests(dt)
	_lairs(dt)
	_decay(dt)
	if state == "play" and (pending_levels > 0 or not offer_queue.is_empty()):
		_open_offer()

func after(t: float, f: Callable) -> void:
	timers.append({"t": t, "f": f})

func _run_timers(dt: float) -> void:
	var due: Array = []
	for i in range(timers.size() - 1, -1, -1):
		timers[i].t -= dt
		if timers[i].t <= 0.0:
			due.append(timers[i].f)
			timers.remove_at(i)
	for f in due:
		f.call()

# ------------------------------------------------------------------ 玩家
func _player(dt: float) -> void:
	pinv = maxf(0.0, pinv - dt)
	hurt_cd = maxf(0.0, hurt_cd - dt)
	dash_cd = maxf(0.0, dash_cd - dt)
	phoenix_t = maxf(0.0, phoenix_t - dt)
	var dir := move_dir.limit_length(1.0)
	if dir.length() > 0.05:
		pface = dir.normalized()
	if want_dash and dash_cd <= 0.0:
		want_dash = false
		var d := pface if dir.length() < 0.05 else dir.normalized()
		var from := ppos
		ppos = _clamp_map(ppos + d * DASH_DIST)
		ppos = _push_out(ppos, PR)
		pinv = maxf(pinv, 0.4 + stat("dash_inv"))
		dash_cd = dash_max
		_fx("dash", from, 30.0, 0.3, Color("c9a2ff"), d)
	want_dash = false
	var spd := speed()
	for z in zones:
		if z.kind == "vine" and ppos.distance_to(z.pos) < z.r:
			spd *= 0.35
	ppos = _clamp_map(ppos + dir * spd * dt)
	ppos = _push_out(ppos, PR)
	# 基础回复每秒 0.4% 最大生命(机器人试玩:没有回复时被小怪慢慢磨死)
	php = minf(pmax, php + pmax * (0.004 + stat("regen")) * dt * heal_mult())
	if stat("shield_core") > 0.0:
		core_t -= dt
		if core_t <= 0.0:
			core_t = 20.0
			_give_shield(pmax * stat("shield_core"), 10.0, "core")
	if shield > 0.0:
		shield_t -= dt
		if shield_t <= 0.0:
			_shield_break(false)
	var setlv := int(flags.get("set_frost", 0))
	if setlv > 0:
		set_nova_t -= dt
		if set_nova_t <= 0.0:
			set_nova_t = 6.0 if setlv >= 2 else 10.0
			_nova(ppos, 1.0, false, 0.5 if setlv >= 2 else 0.0)
	if flags.has("ult_frost"):
		frost_nova_t -= dt
		if frost_nova_t <= 0.0:
			frost_nova_t = 8.0
			_nova(ppos, 1.0, false, 0.0)
	ult_fire_window -= dt
	if ult_fire_window <= 0.0:
		ult_fire_window = 1.0
		ult_fire_count = 0
		ember_count = 0

func _give_shield(v: float, dur: float, src: String) -> void:
	if v >= shield:
		shield = v
		shield_src = src
	shield_t = maxf(shield_t, dur)

func _shield_break(by_damage: bool) -> void:
	var src := shield_src
	shield = 0.0
	shield_t = 0.0
	shield_src = ""
	if src == "barrier" and skills.has("barrier"):
		var burst := sv("barrier", "burst")
		var tiers := int(skills.barrier.tiers.get("burst", 0))
		var r := sk_r("barrier", 120.0) * (1.0 + 0.15 * tiers) * (1.5 if necklace_is("lg_barrier") else 1.0)
		_area(ppos, r, sk_dmg("barrier") * (1.0 + burst), "frost", "barrier", {"slow": 0.5})
		_fx("ring", ppos, r, 0.35, Color("9fe6ff"))
		if has_legend("barrier") and by_damage:
			pinv = maxf(pinv, 2.0)

## 玩家受伤。src 为造成伤害的敌人(可空)。
func hurt(amount: float, src: Enemy = null, mech := false) -> void:
	if pinv > 0.0 or phoenix_t > 0.0 or state != "play":
		return
	if rng.randf() < stat("dodge"):
		_text(ppos + Vector2(0, -30), Lang.t("闪避"), Color("cfe8ff"))
		return
	var d := amount * (1.0 - minf(0.6, stat("armor")))
	if mech and diff >= 4:
		d *= 3.0
	for z in zones:
		if z.kind == "well" and ppos.distance_to(z.pos) < z.r:
			d *= 1.0 - minf(0.7, float(z.data.get("sanctum", 0.0)))
			break
	if src != null and src.alive:
		if stat("thorns") > 0.0 and not src.boss.has("tpl"):
			hit(src, d * stat("thorns") + 5.0, "", "thorns")
		if shield > 0.0 and shield_src == "barrier" and sv("barrier", "frostarmor") > 0.0:
			src.slow = maxf(src.slow, 0.5)
			src.slow_t = 2.0
	if shield > 0.0:
		var a := minf(shield, d)
		shield -= a
		d -= a
		if shield <= 0.01:
			_shield_break(true)
	if d <= 0.0:
		return
	php -= d
	dmg_taken += d
	var why := Lang.t("首领技能") if mech else (src.beh if src != null else Lang.t("子弹"))
	taken_by[why] = taken_by.get(why, 0.0) + d
	hurt_cd = 0.3 if src != null else hurt_cd   # 接触伤害之间 0.3 秒间隔
	if php <= 0.0:
		_die()

func _die() -> void:
	if revives > 0:
		revives -= 1
		flags["revived"] = true
		php = pmax * 0.5
		pinv = 2.0
		_area(ppos, 400.0, 0.0, "", "", {"knock": 400.0})
		announce.append(Lang.t("复活十字:复活!"))
		return
	if necklace_is("lg_phoenix") and not phoenix_used:
		phoenix_used = true
		php = pmax * 0.5
		phoenix_t = 3.0
		announce.append(Lang.t("不死鸟:浴火重生!"))
		return
	php = 0.0
	if ad_revive and not ad_revive_used:
		state = "down"      # 等玩家选:看广告复活(ad_revive_now)或放弃(give_up)
		return
	state = "lost"

## 看完复活广告:满血、3 秒无敌、震退周围怪物。
func ad_revive_now() -> void:
	if state != "down":
		return
	ad_revive_used = true
	php = pmax
	pinv = 3.0
	_area(ppos, 400.0, 0.0, "", "", {"knock": 400.0})
	announce.append(Lang.t("满血复活!"))
	state = "play"

func give_up() -> void:
	if state == "down":
		state = "lost"

func heal(v: float) -> void:
	php = minf(pmax, php + v * heal_mult())

# ------------------------------------------------------------------ 施放
func _skills(dt: float) -> void:
	for id in slots:
		var s: Dictionary = skills[id]
		s.cd -= dt
		if s.cd > 0.0:
			continue
		if not _want_cast(id):
			s.cd = 0.0
			continue
		s.cd = sk_cd(id)
		s.casts += 1
		_cast_with_echo(id)

func _want_cast(id: String) -> bool:
	match id:
		"starwell":
			return php < pmax * 0.85 or has_legend("starwell")
		"barrier":
			return shield <= 0.0 and _nearest(ppos, 600.0) != null
		"nova":
			return _nearest(ppos, sk_r("nova", 160.0) * 0.9) != null
		"flameshock":
			return _nearest(ppos, sk_r("flameshock", 140.0) * 0.9) != null
		"arcblast":
			return _nearest(ppos, sk_r("arcblast", 120.0)) != null
		"mirror":
			return _nearest(ppos, 700.0) != null
		_:
			return _nearest(ppos, 750.0) != null

## 施放并处理连放(双重咒符、双生法杖、奥术强化)。
func _cast_with_echo(id: String) -> void:
	cast_seq += 1
	cast(id, ppos, 1.0)
	_mirror_echo(id)
	var chance := stat("double") + (0.2 if flags.has("ult_arcane") else 0.0)
	if chance <= 0.0 or id == "barrier" or id == "starwell" or id == "mirror":
		return
	var chain := 3 if flags.has("ult_arcane") else 1
	var delay := 0.12
	for i in chain:
		if rng.randf() >= chance:
			break
		after(delay, func(): cast(id, ppos, 1.0))
		delay += 0.12

## 镜像分身跟着放:模仿 = 冷却最长的技能;镜界项链 = 全部伤害技能。
func _mirror_echo(id: String) -> void:
	if not skills.has("mirror") or id == "mirror" or id == "starwell" or id == "barrier":
		return
	var all := necklace_is("lg_mirror")
	var mimic := sv("mirror", "mimic") > 0.0 and id == _longest_cd_skill()
	if not all and not mimic:
		return
	for c in clones:
		if not c.spirit:
			cast(id, c.pos, 0.4 if all else 0.5)

## 分身施放的主攻技能:优先火球、冰箭、飞弹里先学的那个,否则冷却最短的伤害技能。
func _main_attack() -> String:
	for id in slots:
		if id in ["fireball", "frostbolt", "missiles"]:
			return id
	var best := ""
	for id in slots:
		if id in ["mirror", "starwell", "barrier"]:
			continue
		if best == "" or float(sk(id).cd) < float(sk(best).cd):
			best = id
	return best

## 技能每升 every 级多 1 个(发、支、颗、处、个)。
func _per_lv(id: String, every: int) -> int:
	return (skill_level(id) - 1) / every

## n 发的出射角度:7 发以内按 step 摆成扇形,8 发起均匀环射一圈。
func _spread(n: int, step: float) -> Array:
	var out: Array = []
	for i in n:
		out.append(TAU * i / n if n >= 8 else (i - (n - 1) / 2.0) * step)
	return out

func _longest_cd_skill() -> String:
	var best := ""
	var bcd := -1.0
	for id in slots:
		if id in ["mirror", "starwell", "barrier"]:
			continue
		var c := float(sk(id).cd)
		if c > bcd:
			bcd = c
			best = id
	return best

## 从 origin 施放技能,伤害 × k(分身与霜灵用小于 1 的 k)。
func cast(id: String, origin: Vector2, k: float) -> void:
	if state != "play" or not skills.has(id):
		return
	var crit_force := false
	if flags.has("fire_master") and sk(id).school == "fire" and k >= 1.0:
		crit_force = int(skills[id].casts) % 5 == 0
	var opt := {"crit": crit_force}
	match id:
		"fireball": _fireball(origin, k, opt)
		"pyroblast": _pyroblast(k, opt)
		"flameshock": _flameshock(origin, k, opt)
		"firerain": _firerain(k)
		"frostbolt": _frostbolt(origin, k, opt)
		"nova": _nova(origin, k, true, 0.0)
		"blizzard": _blizzard(k)
		"barrier": _barrier()
		"missiles": _missiles(origin, k, opt)
		"arcblast": _arcblast(origin, k, opt)
		"starfall": _starfall(k, opt)
		"mirror": _mirror()
		"starwell": _starwell()

func _aim(origin: Vector2) -> Vector2:
	var e := _nearest(origin, 750.0)
	return (e.pos - origin).normalized() if e != null else pface

func _new_proj(id: String, origin: Vector2, dir: Vector2, spd: float, dmg: float) -> Proj:
	var p := Proj.new()
	p.skill = id
	p.school = sk(id).school
	p.pos = origin
	p.origin = origin
	p.vel = dir * spd
	p.dmg = dmg
	projs.append(p)
	return p

func _fireball(origin: Vector2, k: float, opt: Dictionary) -> void:
	var setlv := int(flags.get("set_mist", 0))
	var n := 1 + int(sv("fireball", "multi")) + setlv + _per_lv("fireball", 2)
	var dir := _aim(origin)
	var lance := necklace_is("lg_fireball")
	var blast: float = 50.0 * area_mult() * (1.0 + sv("fireball", "blast")) * (1.0 + stat("blast")) \
		* (1.0 + [0.0, 0.30, 0.45][setlv])
	# 传说「炽焰连珠」:每第 4 次向四周连射 3 圈
	var waves := 3 if has_legend("fireball") and int(skills.fireball.casts) % 4 == 0 and k >= 1.0 else 1
	if waves > 1:
		n = maxi(n, 12)
	for w in waves:
		if w == 0:
			_fireball_volley(origin, dir.rotated(0.13 * w), n, k, opt, lance, blast)
		else:
			after(0.15 * w, func(): _fireball_volley(ppos, dir.rotated(0.13 * w), n, k, opt, lance, blast))

func _fireball_volley(origin: Vector2, dir: Vector2, n: int, k: float, opt: Dictionary, lance: bool, blast: float) -> void:
	for a in _spread(n, 0.16):
		var p := _new_proj("fireball", origin, dir.rotated(a), 600.0 if lance else 520.0, sk_dmg("fireball") * k * (1.5 if opt.crit else 1.0))
		p.r = 10.0
		p.life = 1.5
		p.ignite = sv("fireball", "ignite")
		if p.ignite <= 0.0 and rng.randf() < stat("fb_ignite"):
			p.ignite = 0.2
		if lance:
			p.pierce = 3
			p.trail = true
			p.ignite += 0.3
			p.big = true
		else:
			p.blast = blast

func _pyroblast(k: float, opt: Dictionary) -> void:
	var n := 1 + int(sv("pyroblast", "chain")) + (1 if necklace_is("lg_pyroblast") else 0) + _per_lv("pyroblast", 2)
	var targets := _highest(n, 800.0)
	if targets.is_empty():
		return
	var r := sk_r("pyroblast", 90.0) * (1.0 + stat("blast"))
	var dmg := sk_dmg("pyroblast") * k * (1.5 if opt.crit else 1.0)
	var hunter := sv("pyroblast", "hunter")
	var after_k := sv("pyroblast", "after")
	var legend := has_legend("pyroblast")
	var lava := necklace_is("lg_pyroblast")
	for t in targets:
		var at: Vector2 = t.pos
		_fx("charge", at, r, 0.8, Color("ff5a1f"))
		after(0.8, func():
			var hit_at: Vector2 = t.pos if t.alive else at
			_area(hit_at, r, dmg, "fire", "pyroblast", {"hunter": hunter, "stun": 1.5 if legend else 0.0})
			_fx("boom", hit_at, r, 0.4, Color("ff7a2f"))
			if after_k > 0.0:
				after(1.0, func():
					_area(hit_at, r, dmg * after_k, "fire", "pyroblast", {"hunter": hunter})
					_fx("boom", hit_at, r * 0.8, 0.3, Color("ffb05a")))
			if legend or lava:
				_zone("lava", hit_at, r * 0.9, 3.0 if legend else 2.0, dmg * 0.15, 0.5))

func _flameshock(origin: Vector2, k: float, opt: Dictionary) -> void:
	var r := sk_r("flameshock", 140.0)
	var shock := sv("flameshock", "shock")
	var o := {"knock": 160.0 * (1.0 + shock), "stun": 0.3 if shock > 0.0 else 0.0, "ignite": sv("flameshock", "ignite"), "crit": opt.crit}
	var dmg := sk_dmg("flameshock") * k
	_area(origin, r, dmg, "fire", "flameshock", o)
	_fx("ring", origin, r, 0.3, Color("ff7a2f"))
	if has_legend("flameshock"):
		after(0.4, func():
			_area(ppos, r, dmg, "fire", "flameshock", {"knock": -220.0, "ignite": o.ignite})
			_fx("ring", ppos, r, 0.3, Color("ffb05a")))
	if necklace_is("lg_flameshock"):
		after(0.25, func():
			_area(ppos, r * 1.6, dmg * 0.7, "fire", "flameshock", {"knock": 120.0})
			_fx("ring", ppos, r * 1.6, 0.3, Color("ff9a4d")))

func _firerain(k: float) -> void:
	var n := 1 + int(sv("firerain", "twin")) + _per_lv("firerain", 3)
	var r := sk_r("firerain", 130.0) * (1.5 if necklace_is("lg_firerain") else 1.0)
	var dur := (4.0 + sv("firerain", "last")) * dur_mult()
	for i in n:
		var at := _densest(700.0)
		if i > 0:
			at = ppos + Vector2.RIGHT.rotated(TAU * i / n + rng.randf() * 0.5) * rng.randf_range(200.0, 420.0)
		var z := _zone("rain", at, r, dur, sk_dmg("firerain") * k, 0.5)
		z.data["school"] = "fire"
		if has_legend("firerain") and i == 0:
			z.follow = "player"
		if necklace_is("lg_firerain"):
			z.data["end_boom"] = sk_dmg("firerain") * k * 4.0

func _frostbolt(origin: Vector2, k: float, opt: Dictionary) -> void:
	var n := 1 + int(sv("frostbolt", "multi")) + _per_lv("frostbolt", 2)
	var dir := _aim(origin)
	var legend := has_legend("frostbolt")
	for a in _spread(n, 0.2):
		var p := _new_proj("frostbolt", origin, dir.rotated(a), 560.0, sk_dmg("frostbolt") * k * (1.5 if opt.crit else 1.0))
		p.r = 18.0 if legend else 8.0
		p.big = legend
		p.life = 1.4
		p.pierce = 1 + int(sv("frostbolt", "pierce")) + (99 if legend else 0)
		p.slow = slow_amt(0.30)
		p.freeze = 0.8 if legend else 0.0
		p.returns = legend
		p.trail = necklace_is("lg_frostbolt")

func _nova(origin: Vector2, k: float, from_skill: bool, extra_freeze: float) -> void:
	var have := skills.has("nova")
	var r := sk_r("nova", 160.0) if have else 160.0 * area_mult() * (1.0 + stat("frost_area"))
	var fr := (1.2 + (sv("nova", "deep") if have else 0.0) + extra_freeze) * cc_mult()
	if necklace_is("lg_nova"):
		fr *= 2.0
	var dmg := (sk_dmg("nova") if have else 25.0 * (1.0 + stat("dmg") + stat("dmg_frost"))) * k
	_area(origin, r, dmg, "frost", "nova" if have else "set_nova", {"freeze": fr, "brittle": sv("nova", "brittle") if have else 0.0})
	_fx("ring", origin, r, 0.35, Color("bfefff"))
	if from_skill and have and has_legend("nova"):
		after(fr, func():
			_area(ppos, r, dmg, "frost", "nova", {"freeze": fr * 0.5})
			_fx("ring", ppos, r, 0.35, Color("bfefff")))

## 暴风雪落在敌人身上;变强靠持续、范围、冷却三条线:持续比冷却长时同时存在好几场,
## 新的一场优先落在还没被暴风雪罩住的敌群上,叠满了就铺满整个屏幕。
func _blizzard(k: float) -> void:
	var n := 2 if necklace_is("lg_blizzard") else 1
	var r := sk_r("blizzard", 160.0)
	var dur := 5.0 * (1.0 + sv("blizzard", "last")) * dur_mult() * (2.0 if has_legend("blizzard") else 1.0)
	for i in n:
		var z := _zone("blizzard", _blizzard_spot(r), r, dur, sk_dmg("blizzard") * k, 0.5)
		z.slow = slow_amt(0.40 + sv("blizzard", "chill"))
		z.data["school"] = "frost"

## 750 内的敌人里,挑周围敌人最多、又不在已有暴风雪中心区的那个;都罩住了就落在最密处。
func _blizzard_spot(r: float) -> Vector2:
	var best := Vector2.INF
	var score := 0
	for e in _near_list(ppos, 750.0, 40):
		var covered := false
		for z in zones:
			if z.kind == "blizzard" and z.pos.distance_to(e.pos) < z.r * 0.7:
				covered = true
				break
		if covered:
			continue
		var c := near(e.pos, r * 0.6).size()
		if c > score:
			score = c
			best = e.pos
	return best if best != Vector2.INF else _densest(700.0)

func _barrier() -> void:
	var v := pmax * (0.20 + sv("barrier", "thick")) * (1.0 + stat("shield_amp")) * (2.0 if necklace_is("lg_barrier") else 1.0)
	_give_shield(v, 8.0, "barrier")
	_fx("shield", ppos, 40.0, 0.4, Color("9fe6ff"))

func _missiles(origin: Vector2, k: float, opt: Dictionary) -> void:
	var n := 3 + int(sv("missiles", "multi")) + _per_lv("missiles", 1)
	var pool := _near_list(origin, 750.0, 24)
	if pool.is_empty():
		return
	var legend := has_legend("missiles")
	for i in n:
		var t: Enemy = pool[i % pool.size()]
		var a := TAU * i / n
		var p := _new_proj("missiles", origin, Vector2.RIGHT.rotated(a), 420.0, sk_dmg("missiles") * k * (1.5 if opt.crit else 1.0))
		p.target = t
		p.r = 7.0
		p.life = 3.0
		p.bounce = int(sv("missiles", "bounce"))
		p.focus = sv("missiles", "focus") > 0.0
		p.split = necklace_is("lg_missiles")
		if legend:
			p.orbit_t = 0.7
			p.life = 3.7

func _arcblast(origin: Vector2, k: float, opt: Dictionary) -> void:
	var r := sk_r("arcblast", 120.0) * (1.4 if necklace_is("lg_arcblast") else 1.0)
	var dmg := sk_dmg("arcblast") * k
	var wave := has_legend("arcblast") and int(skills.arcblast.casts) % 3 == 0 and k >= 1.0
	if wave:
		r = 900.0
	var o := {"knock": 140.0 if necklace_is("lg_arcblast") else 0.0, "crit": opt.crit}
	var hits := _area(origin, r, dmg, "arcane", "arcblast", o)
	_fx("ring", origin, r, 0.3, Color("d9b8ff"))
	var surge := sv("arcblast", "surge")
	if surge > 0.0 and hits > 0:
		var cut := minf(0.5, hits * surge)
		for id in slots:
			if id != "arcblast":
				skills[id].cd -= cut
	for i in int(sv("arcblast", "again")):
		after(0.25 * (i + 1), func():
			_area(ppos, r, dmg, "arcane", "arcblast", {})
			_fx("ring", ppos, r, 0.3, Color("d9b8ff")))

func _starfall(k: float, opt: Dictionary) -> void:
	var n := 3 + int(sv("starfall", "multi")) + _per_lv("starfall", 1)
	var r := sk_r("starfall", 60.0)
	var dmg := sk_dmg("starfall") * k * (1.5 if opt.crit else 1.0)
	var mark := sv("starfall", "mark")
	var pool := _near_list(ppos, 800.0, 40)
	var spots: Array = []
	for i in n:
		if pool.is_empty():
			spots.append(ppos + Vector2(rng.randf_range(-300, 300), rng.randf_range(-300, 300)))
		else:
			# 先砸不同的敌人,敌人不够再重复
			spots.append(pool[(i * 7 + rng.randi() % 3) % pool.size()].pos if i >= pool.size() else pool[i].pos)
	if necklace_is("lg_starfall") and not pool.is_empty():
		spots.append({"giant": pool[0].pos})
	var small := has_legend("starfall")
	for s in spots:
		var giant: bool = s is Dictionary
		var at: Vector2 = s.giant if giant else s
		var rr := r * (2.0 if giant else 1.0)
		var dd := dmg * (2.0 if giant else 1.0)
		_fx("star", at, rr, 0.35, Color("fff2a8"))
		after(0.35, func():
			_area(at, rr, dd, "arcane", "starfall", {"mark": mark})
			_fx("boom", at, rr, 0.3, Color("fff2a8")))
		if small:
			var at2: Vector2 = at + Vector2(rng.randf_range(-90, 90), rng.randf_range(-90, 90))
			after(0.5, func():
				_area(at2, rr * 0.6, dd * 0.5, "arcane", "starfall", {"mark": mark})
				_fx("boom", at2, rr * 0.6, 0.25, Color("fff2a8")))

func _mirror() -> void:
	var n := 1 + int(sv("mirror", "twin")) + _per_lv("mirror", 2)
	if has_legend("mirror"):
		n *= 2
	for c in clones:
		if not c.spirit:
			c.t = c.dur
	for i in n:
		var c := Clone.new()
		c.dur = (10.0 + sv("mirror", "last")) * dur_mult()
		c.ang = TAU * i / n
		c.cd = 0.3 + 0.2 * i
		c.pos = ppos
		clones.append(c)
		_fx("ring", ppos, 90.0, 0.35, Color("d9b8ff"))

func _starwell() -> void:
	var legend := has_legend("starwell")
	var z := _zone("well", ppos, sk_r("starwell", 100.0), (4.0 + (2.0 if legend else 0.0)) * dur_mult(), 0.0, 0.25)
	z.data["heal"] = (0.04 + sv("starwell", "spring")) * (1.3 if flags.has("well_haven") else 1.0)
	z.data["sanctum"] = sv("starwell", "sanctum")
	z.data["overheal"] = legend
	if legend:
		z.follow = "player"

func _clones(dt: float) -> void:
	for i in range(clones.size() - 1, -1, -1):
		var c: Clone = clones[i]
		c.t += dt
		c.ang += dt * 1.2
		var orbit := 70.0 if c.spirit else 90.0 + 12.0 * clones.size()
		c.pos = ppos + Vector2(cos(c.ang), sin(c.ang)) * orbit
		c.cd -= dt
		if c.spirit:
			if c.cd <= 0.0 and skills.has("frostbolt"):
				c.cd = 1.6
				cast("frostbolt", c.pos, 0.6)
			elif c.cd <= 0.0 and not skills.has("frostbolt"):
				c.cd = 1.6
		elif c.cd <= 0.0:
			var main := _main_attack()
			c.cd = maxf(0.6, sk_cd(main)) if main != "" else 1.0
			if main != "":
				cast(main, c.pos, 0.5)
		if c.t >= c.dur:
			if has_legend("mirror"):
				_area(c.pos, 120.0, sk_dmg("fireball") * 3.0 if skills.has("fireball") else 60.0, "arcane", "mirror", {})
				_fx("boom", c.pos, 120.0, 0.3, Color("d9b8ff"))
			clones.remove_at(i)

# ------------------------------------------------------------------ 查询
func _build_grid() -> void:
	grid.clear()
	for e in enemies:
		if not e.alive:
			continue
		var k := Vector2i(floori(e.pos.x / CELL), floori(e.pos.y / CELL))
		if not grid.has(k):
			grid[k] = []
		grid[k].append(e)

func near(p: Vector2, r: float) -> Array:
	var out: Array = []
	var c0 := Vector2i(floori((p.x - r) / CELL), floori((p.y - r) / CELL))
	var c1 := Vector2i(floori((p.x + r) / CELL), floori((p.y + r) / CELL))
	for x in range(c0.x, c1.x + 1):
		for y in range(c0.y, c1.y + 1):
			var k := Vector2i(x, y)
			if not grid.has(k):
				continue
			for e in grid[k]:
				if e.alive and e.pos.distance_to(p) <= r + e.r:
					out.append(e)
	return out

func _nearest(p: Vector2, r: float) -> Enemy:
	var best: Enemy = null
	var bd := INF
	for e in near(p, r):
		if e.hidden:
			continue
		var d: float = e.pos.distance_squared_to(p)
		if d < bd:
			bd = d
			best = e
	return best

func _near_list(p: Vector2, r: float, n: int) -> Array:
	var list: Array = []
	for e in near(p, r):
		if not e.hidden:
			list.append(e)
	list.sort_custom(func(a, b): return a.pos.distance_squared_to(p) < b.pos.distance_squared_to(p))
	return list.slice(0, n)

func _highest(n: int, r: float) -> Array:
	var list: Array = []
	for e in near(ppos, r):
		if not e.hidden and not e.orb:
			list.append(e)
	list.sort_custom(func(a, b): return a.hp > b.hp)
	return list.slice(0, n)

## 敌群最密处:抽样若干敌人,数它们附近的同伴。
func _densest(r: float) -> Vector2:
	var pool := near(ppos, r)
	if pool.is_empty():
		return ppos + pface * 200.0
	var best: Vector2 = pool[0].pos
	var bn := -1
	for i in mini(16, pool.size()):
		var e: Enemy = pool[rng.randi() % pool.size()]
		var n := near(e.pos, 110.0).size()
		if n > bn:
			bn = n
			best = e.pos
	return best

# ------------------------------------------------------------------ 伤害
## 对半径内所有敌人造成伤害,返回命中数。o:knock、stun、freeze、slow、ignite、mark、brittle、hunter、crit
func _area(p: Vector2, r: float, dmg: float, school: String, src: String, o: Dictionary) -> int:
	var n := 0
	for e in near(p, r):
		n += 1
		if o.get("knock", 0.0) != 0.0 and not e.boss.has("tpl"):
			var d: Vector2 = (e.pos - p)
			e.knock += (d.normalized() if d.length() > 1.0 else Vector2.RIGHT) * float(o.knock)
		if o.get("stun", 0.0) > 0.0:
			e.stun_t = maxf(e.stun_t, float(o.stun) * (0.3 if e.boss.has("tpl") else 1.0))
		if o.get("freeze", 0.0) > 0.0:
			e.freeze_t = maxf(e.freeze_t, float(o.freeze) * (0.25 if e.boss.has("tpl") else 1.0))
			e.brittle = maxf(e.brittle, float(o.get("brittle", 0.0)))
		if o.get("slow", 0.0) > 0.0:
			e.slow = maxf(e.slow, float(o.slow))
			e.slow_t = maxf(e.slow_t, 1.5 * cc_mult())
		if o.get("mark", 0.0) > 0.0:
			e.mark = maxf(e.mark, float(o.mark))
			e.mark_t = 4.0
		if dmg > 0.0:
			hit(e, dmg, school, src, o)
	return n

func hit(e: Enemy, dmg: float, school: String, src: String, o: Dictionary = {}) -> void:
	if not e.alive:
		return
	if e.orb and o.get("zone", false):
		return
	var frozen := e.freeze_t > 0.0
	var crit := bool(o.get("crit", false)) or rng.randf() < 0.05 + stat("crit") + (stat("crit_frozen") if frozen else 0.0)
	var d := dmg * ((1.5 + stat("crit_dmg")) if crit else 1.0)
	var amp := 1.0
	if e.mark_t > 0.0:
		amp += e.mark
	if frozen:
		amp += e.brittle + (0.2 if flags.has("frost_heart") else 0.0)
	if e.boss.has("tpl"):
		amp += stat("boss_dmg")
	if e.boss.has("tpl") or e.elite:
		amp += float(o.get("hunter", 0.0))
	d *= amp
	if e.boss.get("asleep", false) and e.pos.distance_to(ppos) < 700.0:
		e.boss.asleep = false
	e.hp -= d
	e.flash = 0.08
	dmg_by[src] = dmg_by.get(src, 0.0) + d
	if stat("lifesteal") > 0.0:
		heal(d * stat("lifesteal"))
	if o.get("ignite", 0.0) > 0.0 and not e.orb:
		e.burn_dps = maxf(e.burn_dps, d * float(o.ignite) * (1.0 + stat("ignite_dmg")) / 3.0)
		e.burn_t = 3.0
	if texts.size() < MAX_TEXTS and (crit or d >= 30.0 or rng.randf() < 0.25):
		_text(e.pos + Vector2(rng.randf_range(-10, 10), -e.r - 10), str(int(d)), Color("ffd84a") if crit else Color.WHITE, crit)
	if e.hp <= 0.0:
		_kill(e, school, src)

func _kill(e: Enemy, school: String, src: String) -> void:
	e.alive = false
	if e.orb:
		return
	if e.boss.has("tpl"):
		_boss_dead(e)
		return
	kills += 1
	kill_log.append(time)
	var xpk := 1.0 + stat("xp") + stat("pickup") * 0.5
	_drop("xp", e.pos, maxi(1, int(round(e.xp * (1.5 + time / 300.0) * xpk * KILL_XP))))
	if e.elite:
		elite_kills += 1
		_drop("gold", e.pos, rng.randi_range(8, 15))
		_drop("magnet", e.pos + Vector2(20, 0), 1)
		offer_queue.append(1)
		announce.append(Lang.t("精英倒下:免费宝箱!"))
		if "sanguine" in affixes:
			var z := _zone("blood", e.pos, 120.0, 6.0, 0.0, 0.5)
			z.data["enemy_heal"] = 0.05
	else:
		if rng.randf() < 0.12:
			_drop("gold", e.pos, rng.randi_range(1, 3))
		if rng.randf() < 0.002:
			_drop("magnet", e.pos, 1)
		elif rng.randf() < 0.005:
			_drop("fruit", e.pos, 1)
	if "bolster" in affixes:
		for o in near(e.pos, 150.0):
			if o.bolster < 5 and not o.boss.has("tpl"):
				o.bolster += 1
				o.maxhp *= 1.08
				o.hp *= 1.08
				o.dmg *= 1.08
	if school == "fire":
		if flags.has("ult_fire") and ult_fire_count < 3:
			ult_fire_count += 1
			after(0.05, func(): _area(e.pos, 70.0, e.maxhp * 0.25, "", "ult_fire", {}))
			_fx("boom", e.pos, 70.0, 0.25, Color("ff6a2a"))
		elif flags.has("ember") and ember_count < 5 and rng.randf() < 0.25:
			ember_count += 1
			after(0.05, func(): _area(e.pos, 60.0, e.maxhp * 0.15, "", "ember", {}))
			_fx("boom", e.pos, 60.0, 0.25, Color("ff9a4d"))
	var setlv := int(flags.get("set_ember", 0))
	if setlv > 0 and e.burn_t > 0.0:
		var rr := 120.0 if setlv >= 2 else 80.0
		after(0.05, func(): _area(e.pos, rr, e.maxhp * 0.2, "", "set_ember", {"ignite": 0.3 if setlv >= 2 else 0.0}))
		_fx("boom", e.pos, rr, 0.25, Color("ff6a2a"))
	if src == "frostbolt" and skills.has("frostbolt") and sv("frostbolt", "shatter") > 0.0:
		var d0 := sk_dmg("frostbolt") * sv("frostbolt", "shatter")
		for i in 3:
			var p := _new_proj("frostbolt", e.pos, Vector2.RIGHT.rotated(TAU * i / 3.0 + rng.randf()), 480.0, d0)
			p.r = 6.0
			p.life = 0.5
			p.hit[e.id] = true
			p.skill = "shatter"

## 击杀奖励直接到账(不再掉落在地上让人捡),死亡位置飘出 “+数字”(魔兽争霸赏金样式)。
## 旧的拾取范围属性折半算进经验加成;磁铁不再需要。
func _drop(kind: String, p: Vector2, v: int) -> void:
	match kind:
		"xp":
			gain_xp(v)
			_reward_text(p, "+%d" % v, "xp")
		"gold":
			var g := int(round(v * (1.0 + stat("gold"))))
			gold += g
			gold_total += g
			_reward_text(p, "+%d" % g, "gold")
		"fruit":
			heal(pmax * 0.15)
			_reward_text(p, "+%d" % int(pmax * 0.15), "heal")

func _reward_text(p: Vector2, s: String, kind: String) -> void:
	if texts.size() >= MAX_TEXTS + 40 and kind == "xp":
		return
	var t := FText.new()
	t.pos = p + Vector2(rng.randf_range(-6, 6), -24.0)
	t.text = s
	t.kind = kind
	t.color = {"xp": Color("b9a4ff"), "gold": Color("ffd84a"), "heal": Color("7dff8a")}[kind]
	t.big = kind != "xp"
	texts.append(t)

# ------------------------------------------------------------------ 刷怪
func _ring_pos() -> Vector2:
	var rr := view.length() / 2.0 + 80.0
	var h := WorldData.MAP_SIZE / 2.0 - 40.0
	for i in 8:
		var p := ppos + Vector2.RIGHT.rotated(rng.randf() * TAU) * rr
		if absf(p.x) < h and absf(p.y) < h and not _in_obstacle(p, 20.0):
			return p
	return _clamp_map(ppos + Vector2.RIGHT.rotated(rng.randf() * TAU) * rr)

func _pick_behavior() -> String:
	var total := 0.0
	for b in WorldData.BEHAVIOR_ORDER:
		if time >= WorldData.BEHAVIORS[b].from:
			total += WorldData.BEHAVIORS[b].weight
	var r := rng.randf() * total
	for b in WorldData.BEHAVIOR_ORDER:
		if time >= WorldData.BEHAVIORS[b].from:
			r -= WorldData.BEHAVIORS[b].weight
			if r <= 0.0:
				return b
	return "swarm"

func spawn_enemy(beh: String, p: Vector2, elite := false) -> Enemy:
	var b: Dictionary = WorldData.BEHAVIORS[beh]
	var m: Dictionary = WorldData.MAPS[map_i]
	var d: Dictionary = WorldData.DIFFICULTY[diff]
	var e := Enemy.new()
	e.id = next_id
	next_id += 1
	e.beh = beh
	e.name = m.enemies[beh]
	e.pos = p
	e.maxhp = b.hp * m.scale * d.hp * WorldData.hp_scale(time) * (15.0 if elite else 1.0)
	e.hp = e.maxhp
	e.dmg = b.dmg * m.scale * d.dmg * WorldData.dmg_scale(time) * (1.6 if elite else 1.0)
	e.speed = b.speed * (0.85 if elite else 1.0) * rng.randf_range(0.92, 1.08)
	e.r = b.r * (1.8 if elite else 1.0)
	e.xp = b.xp * (12 if elite else 1)
	e.elite = elite
	e.atk = rng.randf_range(1.0, 3.0)
	if elite:
		e.name = Lang.t("精英 · ") + e.name
	enemies.append(e)
	return e

func _spawning(dt: float) -> void:
	var normal := 0
	for e in enemies:
		if e.alive and not e.elite and e.boss.is_empty() and not e.orb:
			normal += 1
	peak_enemies = maxi(peak_enemies, normal)
	while not kill_log.is_empty() and kill_log[0] < time - 5.0:
		kill_log.pop_front()
	var rate := WorldData.base_rate(time) * (0.5 if not bosses_alive.is_empty() else 1.0)
	if time > 30.0:
		rate += kill_log.size() / 5.0 * 0.5
	spawn_acc += rate * dt
	var floor_n := WorldData.floor_count(time)
	while (spawn_acc >= 1.0 or normal < floor_n) and normal < cap:
		if spawn_acc >= 1.0:
			spawn_acc -= 1.0
		spawn_enemy(_pick_behavior(), _ring_pos())
		normal += 1
	spawn_acc = minf(spawn_acc, 5.0)
	# 合围事件:1:30 起每 45 秒。
	if time >= 90.0 and fmod(time - 90.0, 45.0) < dt:
		var n := 10 + int(time / 15.0)
		var rr := view.length() / 2.0 + 60.0
		for i in mini(n, cap - normal):
			var p := _clamp_map(ppos + Vector2.RIGHT.rotated(TAU * i / n) * rr)
			spawn_enemy("bat" if time >= 30.0 else "swarm", p)
		announce.append(Lang.t("雾潮合围!"))
	if time >= next_elite:
		next_elite += 40.0
		for i in (2 if diff >= 1 else 1):
			spawn_enemy(_pick_behavior(), _ring_pos(), true)
	if time >= next_chest:
		next_chest += 25.0
		if chests.size() < 3:
			_spawn_chest()
	if "explosive" in affixes and time >= next_explosive:
		next_explosive += 20.0
		for i in 3:
			var o := spawn_enemy("swarm", _clamp_map(ppos + Vector2.RIGHT.rotated(rng.randf() * TAU) * rng.randf_range(150, 300)))
			o.orb = true
			o.name = Lang.t("爆裂球")
			o.maxhp = 12.0 * WorldData.hp_scale(time) * 0.3
			o.hp = o.maxhp
			o.speed = 0.0
			o.state_t = 4.0
			o.r = 16.0
	# 定时首领
	# 第 4 只(最终首领)之后只在选择无尽后继续,每 1 分钟一只(§2 第 6 条)
	var timed_open := timed_i < 4 or endless
	if timed_open and time >= next_timed - 10.0 and warned_timed != timed_i:
		warned_timed = timed_i
		var nm: String = WorldData.MAPS[map_i].timed[timed_i % 4]
		announce.append(Lang.t("10 秒后降临:%s") % nm)
	if timed_open and time >= next_timed:
		BossAI.spawn_timed(self, timed_i)
		timed_i += 1
		next_timed = WorldData.TIMED_AT[timed_i] if timed_i < 4 else next_timed + 60.0
	# 远离的普通怪放回圆环
	var far := view.length() / 2.0 + 600.0
	for e in enemies:
		if e.alive and e.boss.is_empty() and not e.elite and not e.orb and e.pos.distance_to(ppos) > far:
			e.pos = _ring_pos()

func _spawn_chest() -> void:
	var h := WorldData.MAP_SIZE / 2.0 - 100.0
	for i in 12:
		var p := ppos + Vector2.RIGHT.rotated(rng.randf() * TAU) * rng.randf_range(700, 1400)
		if absf(p.x) > h or absf(p.y) > h or _in_obstacle(p, 50.0):
			continue
		var bad := false
		for l in lairs:
			if p.distance_to(l.pos) < 450.0:
				bad = true
		if bad:
			continue
		var c := Chest.new()
		c.pos = p
		c.price = chest_price
		if diff >= 3:
			c.price = int(c.price * 1.25)
		chests.append(c)
		announce.append(Lang.t("宝箱出现了"))
		return

# ------------------------------------------------------------------ 敌人
func _enemies(dt: float) -> void:
	for e in enemies:
		if not e.alive:
			continue
		e.flash = maxf(0.0, e.flash - dt)
		e.touch = maxf(0.0, e.touch - dt)
		e.mark_t = maxf(0.0, e.mark_t - dt)
		if e.slow_t > 0.0:
			e.slow_t -= dt
			if e.slow_t <= 0.0:
				e.slow = 0.0
		if e.burn_t > 0.0:
			e.burn_t -= dt
			e.burn_tick -= dt
			if e.burn_tick <= 0.0:
				e.burn_tick = 0.5
				hit(e, e.burn_dps * 0.5, "fire", "ignite", {"zone": true})
				if not e.alive:
					continue
		var frozen: bool = e.freeze_t > 0.0
		e.freeze_t = maxf(0.0, e.freeze_t - dt)
		e.stun_t = maxf(0.0, e.stun_t - dt)
		if e.knock.length() > 1.0:
			e.pos += e.knock * dt * 6.0
			e.knock = e.knock.lerp(Vector2.ZERO, minf(1.0, dt * 8.0))
		if e.boss.has("tpl"):
			BossAI.tick(self, e, dt)
		elif e.orb:
			e.state_t -= dt
			if e.state_t <= 0.0:
				e.alive = false
				_fx("boom", e.pos, 120.0, 0.35, Color("ff4a4a"))
				if ppos.distance_to(e.pos) < 120.0:
					hurt(pmax * 0.2, null, true)
			continue
		elif not frozen and e.stun_t <= 0.0:
			_ai(e, dt)
		e.pos = _clamp_map(_push_out(e.pos, e.r * 0.8))
		if e.alive and hurt_cd <= 0.0 and e.pos.distance_to(ppos) < e.r + PR and e.touch <= 0.0 and not frozen and not e.boss.get("asleep", false):
			e.touch = 0.6
			hurt(e.dmg * (0.6 if e.beh == "boss" else 1.0), e)
	if enemies.size() > 64:
		var alive: Array = []
		for e in enemies:
			if e.alive:
				alive.append(e)
		enemies = alive
	_separate()

func _ai(e: Enemy, dt: float) -> void:
	var to := ppos - e.pos
	var dist := to.length()
	var dir := to / maxf(dist, 0.01)
	var spd := e.speed * (1.0 - e.slow)
	e.face = signf(dir.x) if absf(dir.x) > 0.1 else e.face
	e.atk -= dt
	if e.elite and e.atk <= 0.0:
		e.atk = 5.0
		for i in 8:
			_bullet(e.pos, Vector2.RIGHT.rotated(TAU * i / 8.0 + time) * 170.0, e.dmg * 0.25)
	match e.beh:
		"shroom":
			if dist > 320.0:
				e.pos += dir * spd * dt
			elif dist < 240.0:
				e.pos -= dir * spd * 0.6 * dt
			if e.atk <= 0.0 and dist < 600.0:
				e.atk = 3.2
				_bullet(e.pos, dir * 200.0, e.dmg * 0.55)
		"charger":
			match e.state:
				"aim":
					e.state_t -= dt
					if e.state_t <= 0.0:
						e.state = "dash"
						e.state_t = 0.5
				"dash":
					e.pos += e.dir * 520.0 * dt
					e.state_t -= dt
					if e.state_t <= 0.0:
						e.state = ""
						e.atk = 3.0
				_:
					e.pos += dir * spd * dt
					if dist < 380.0 and e.atk <= 0.0:
						e.state = "aim"
						e.state_t = 0.7 * (0.85 if diff >= 1 else 1.0)
						e.dir = dir
						var z := _warn_line(e.pos, dir, 260.0, 40.0, e.state_t, e, 0.0)
						z.follow = "owner"
		"assassin":
			if e.state == "lunge":
				e.pos += e.dir * 600.0 * dt
				e.state_t -= dt
				if e.state_t <= 0.0:
					e.state = "done"
			else:
				e.hidden = e.state != "done" and dist > 160.0
				e.pos += dir * spd * dt
				if e.state == "" and dist <= 160.0:
					e.state = "lunge"
					e.state_t = 0.25
					e.dir = dir
					e.hidden = false
		_:
			e.pos += dir * spd * dt

## 简单的互相推开,避免叠成一个点。
func _separate() -> void:
	for k in grid:
		var list: Array = grid[k]
		var n := list.size()
		if n < 2:
			continue
		for i in mini(n, 12):
			var a: Enemy = list[i]
			var b: Enemy = list[(i + 1) % n]
			if a == b or not a.alive or not b.alive:
				continue
			var d := a.pos - b.pos
			var l := d.length()
			var need := (a.r + b.r) * 0.8
			if l < need and l > 0.01:
				var push := d / l * (need - l) * 0.5
				if a.boss.is_empty():
					a.pos += push
				if b.boss.is_empty():
					b.pos -= push

func _bullet(p: Vector2, v: Vector2, dmg: float) -> void:
	if bullets.size() >= 250:
		return
	var b := Bullet.new()
	b.pos = p
	b.vel = v
	b.dmg = dmg
	bullets.append(b)

# ------------------------------------------------------------------ 弹道
func _projs(dt: float) -> void:
	for i in range(projs.size() - 1, -1, -1):
		var p: Proj = projs[i]
		p.life -= dt
		if p.orbit_t > 0.0:
			p.orbit_t -= dt
			var a := atan2(p.pos.y - ppos.y, p.pos.x - ppos.x) + dt * 7.0
			p.pos = ppos + Vector2(cos(a), sin(a)) * 90.0
			for e in near(p.pos, p.r):
				if not p.hit.has(e.id):
					p.hit[e.id] = true
					hit(e, p.dmg * 0.5, p.school, p.skill)
			continue
		if p.target != null:
			if not p.target.alive:
				p.target = _nearest(p.pos, 500.0)
			if p.target != null:
				var want := (p.target.pos - p.pos).normalized() * p.vel.length()
				p.vel = p.vel.lerp(want, minf(1.0, dt * 9.0))
		if p.returns and not p.returned and p.life < 0.7:
			p.returned = true
			p.vel = -p.vel
			p.hit.clear()
		p.pos += p.vel * dt
		if p.trail and Engine.get_process_frames() % 6 == 0:
			if p.skill == "fireball":
				var z := _zone("embers", p.pos, 40.0, 1.5, p.dmg * 0.15, 0.5)
				z.data["school"] = "fire"
			else:
				_zone("ice", p.pos, 40.0, 2.0, 0.0, 0.3)
		var dead := p.life <= 0.0 or _in_obstacle(p.pos, 2.0)
		if not dead:
			for e in near(p.pos, p.r):
				if p.hit.has(e.id):
					continue
				p.hit[e.id] = true
				var d := p.dmg
				if p.focus and skills.has("missiles"):
					var s: Dictionary = skills.missiles
					if s.focus_id == e.id:
						s.focus_n += 1
					else:
						s.focus_id = e.id
						s.focus_n = 0
					d *= 1.0 + sv("missiles", "focus") * mini(s.focus_n, 10)
				var o := {"ignite": p.ignite}
				if p.slow > 0.0:
					e.slow = maxf(e.slow, p.slow)
					e.slow_t = 1.5 * cc_mult()
				if p.freeze > 0.0:
					e.freeze_t = maxf(e.freeze_t, p.freeze * cc_mult() * (0.25 if e.boss.has("tpl") else 1.0))
				hit(e, d, p.school, p.skill, o)
				if p.blast > 0.0:
					_area(p.pos, p.blast, p.dmg * 0.6, p.school, p.skill, {"ignite": p.ignite})
					_fx("boom", p.pos, p.blast, 0.25, Color("ff7a2f"))
				if p.split:
					p.split = false
					for k in 2:
						var s2 := _new_proj("missiles", p.pos, p.vel.normalized().rotated(0.8 * (k * 2 - 1)), 380.0, p.dmg * 0.4)
						s2.r = 5.0
						s2.life = 1.2
						s2.target = _nearest(p.pos, 400.0)
						s2.hit[e.id] = true
				if p.bounce > 0:
					p.bounce -= 1
					var nx := _near_list(e.pos, 300.0, 4)
					for c in nx:
						if not p.hit.has(c.id):
							p.target = c
							break
					continue
				if p.pierce > 0:
					p.pierce -= 1
					continue
				dead = true
				break
		if dead:
			projs.remove_at(i)

func _bullets(dt: float) -> void:
	for i in range(bullets.size() - 1, -1, -1):
		var b: Bullet = bullets[i]
		b.pos += b.vel * dt
		b.life -= dt
		if b.pos.distance_to(ppos) < b.r + PR:
			hurt(b.dmg)
			bullets.remove_at(i)
		elif b.life <= 0.0 or _in_obstacle(b.pos, 0.0):
			bullets.remove_at(i)

# ------------------------------------------------------------------ 区域
func _zone(kind: String, p: Vector2, r: float, dur: float, dmg: float, tick: float) -> Zone:
	var z := Zone.new()
	z.kind = kind
	z.pos = p
	z.r = r
	z.dur = dur
	z.dmg = dmg
	z.tick = tick
	zones.append(z)
	return z

func _warn_circle(p: Vector2, r: float, dur: float, owner: Enemy, dmg: float) -> Zone:
	var z := _zone("warn", p, r, dur * (0.85 if diff >= 1 else 1.0), dmg, 99.0)
	z.owner = owner
	return z

func _warn_line(p: Vector2, dir: Vector2, length: float, width: float, dur: float, owner: Enemy, dmg: float) -> Zone:
	var z := _zone("warn", p, width, dur, dmg, 99.0)
	z.shape = "line"
	z.dir = dir
	z.length = length
	z.owner = owner
	return z

func in_zone(z: Zone, p: Vector2, pad := 0.0) -> bool:
	var d := p - z.pos
	match z.shape:
		"line":
			var along := d.dot(z.dir)
			var side := absf(d.dot(z.dir.orthogonal()))
			return along >= -pad and along <= z.length + pad and side <= z.r / 2.0 + pad
		"cone":
			return d.length() <= z.r + pad and absf(z.dir.angle_to(d)) <= z.arc / 2.0
		"ring":
			return d.length() <= z.r + pad and d.length() >= z.r2 - pad
		_:
			return d.length() <= z.r + pad

func _zones(dt: float) -> void:
	for i in range(zones.size() - 1, -1, -1):
		var z: Zone = zones[i]
		z.t += dt
		if z.follow == "player":
			z.pos = z.pos.lerp(ppos, minf(1.0, dt * 6.0))
		elif z.follow == "crowd":
			var e := _nearest(z.pos, 600.0)
			if e != null:
				z.pos = z.pos.move_toward(e.pos, 90.0 * dt)
		elif z.follow == "owner" and z.owner != null and z.owner.alive:
			z.pos = z.owner.pos
		z.tick_t -= dt
		if z.tick_t <= 0.0 and z.kind != "warn":
			z.tick_t = z.tick
			_zone_tick(z)
		if z.t >= z.dur:
			if z.kind == "warn":
				BossAI.resolve(self, z)
			elif z.data.has("end_boom"):
				_area(z.pos, z.r, float(z.data.end_boom), "fire", "firerain", {})
				_fx("boom", z.pos, z.r, 0.4, Color("ff7a2f"))
			zones.remove_at(i)

func _zone_tick(z: Zone) -> void:
	match z.kind:
		"rain", "blizzard", "lava", "embers":
			var src := "firerain" if z.kind == "rain" else ("blizzard" if z.kind == "blizzard" else ("fireball" if z.kind == "embers" else "pyroblast"))
			_area(z.pos, z.r, z.dmg, z.data.get("school", "fire"), src, {"slow": z.slow, "zone": true})
		"well":
			if ppos.distance_to(z.pos) < z.r:
				var h := pmax * float(z.data.heal) * z.tick * heal_mult()
				var over := php + h - pmax
				php = minf(pmax, php + h)
				if over > 0.0 and z.data.get("overheal", false):
					_give_shield(minf(pmax * 0.3, shield + over), 3.0, "well")
		"ice":
			for e in near(z.pos, z.r):
				if not z.data.has(e.id):
					z.data[e.id] = true
					e.freeze_t = maxf(e.freeze_t, 0.5 * (0.25 if e.boss.has("tpl") else 1.0))
		"blood":
			for e in near(z.pos, z.r):
				e.hp = minf(e.maxhp, e.hp + e.maxhp * float(z.data.enemy_heal) * z.tick)
		"vine":
			if ppos.distance_to(z.pos) < z.r:
				hurt(z.dmg, null, true)
		"pool":
			if ppos.distance_to(z.pos) < z.r:
				hurt(z.dmg, null, true)

# ------------------------------------------------------------------ 拾取、宝箱、巢穴
func _pickups(dt: float) -> void:
	var pr := pickup_r()
	if pickups.size() > 400:
		_merge_xp()
	for i in range(pickups.size() - 1, -1, -1):
		var g: Pickup = pickups[i]
		var d := g.pos.distance_to(ppos)
		if not g.flying and d < pr:
			g.flying = true
		if g.flying:
			g.pos = g.pos.move_toward(ppos, maxf(600.0, d * 4.0) * dt)
			if g.pos.distance_to(ppos) < PR + 6.0:
				_collect(g)
				pickups.remove_at(i)

func _collect(g: Pickup) -> void:
	match g.kind:
		"xp":
			gain_xp(g.value)
		"gold":
			var v := int(round(g.value * (1.0 + stat("gold"))))
			gold += v
			gold_total += v
		"magnet":
			for o in pickups:
				if o.kind == "xp":
					o.flying = true
			announce.append(Lang.t("磁铁:经验全部吸过来!"))
		"fruit":
			heal(pmax * 0.15)

func gain_xp(v: int) -> void:
	if level >= 100:
		return
	xp += v
	while xp >= xp_need and level < 100:
		xp -= xp_need
		level += 1
		pending_levels += 1
		xp_need = WorldData.xp_need(level)
		recalc()

func _merge_xp() -> void:
	var keep: Array = []
	var total := 0
	for g in pickups:
		if g.kind == "xp" and not g.flying and g.pos.distance_to(ppos) > 500.0:
			total += g.value
		else:
			keep.append(g)
	pickups = keep
	if total > 0:
		_drop("xp", ppos + Vector2(rng.randf_range(-400, 400), rng.randf_range(-400, 400)), total)

func _chests(dt: float) -> void:
	for i in range(chests.size() - 1, -1, -1):
		var c: Chest = chests[i]
		c.life -= dt
		if c.life <= 0.0:
			chests.remove_at(i)
			continue
		if c.pos.distance_to(ppos) < 60.0:
			c.stand += dt
			if c.stand >= 0.5 and (c.free or gold >= c.price):
				if not c.free:
					gold -= c.price
					chest_price = int(chest_price * 1.3 + 5)
					for o in chests:
						if not o.free:
							o.price = int(chest_price * (1.25 if diff >= 3 else 1.0))
				chests_opened += 1
				offer_queue.append(c.floor_q)
				chests.remove_at(i)
		else:
			c.stand = 0.0

func _spawn_lair_boss(l: Lair) -> void:
	l.boss = BossAI.spawn_lair(self, l)
	l.awake = false

func _lairs(dt: float) -> void:
	for l in lairs:
		if l.boss.is_empty():
			l.respawn_t -= dt
			if l.respawn_t <= 0.0:
				l.level += 1
				_spawn_lair_boss(l)
			continue
		var d := ppos.distance_to(l.pos)
		var any_awake := false
		for b in l.boss:
			if b.alive and not b.boss.asleep:
				any_awake = true
		if not any_awake and d < 450.0:
			for b in l.boss:
				b.boss.asleep = false
			any_awake = true
			announce.append(Lang.t("%s 苏醒了!") % l.boss[0].name)
		if any_awake and d > 900.0:
			for b in l.boss:
				if b.alive:
					b.boss.asleep = true
					b.hp = b.maxhp
					b.pos = l.pos + Vector2(b.boss.get("side", 0.0) * 70.0, 0)
			announce.append(Lang.t("首领回巢,生命回满"))

func lair_rec_level(l: Lair) -> int:
	return WorldData.LAIR_LEVEL[l.idx] + 6 * (l.level - 1)

# ------------------------------------------------------------------ 杂项
func _decay(dt: float) -> void:
	for i in range(fx.size() - 1, -1, -1):
		fx[i].t += dt
		if fx[i].t >= fx[i].dur:
			fx.remove_at(i)
	for i in range(texts.size() - 1, -1, -1):
		texts[i].t += dt
		var rw: bool = texts[i].kind != ""
		texts[i].pos.y -= (28.0 if rw else 40.0) * dt
		if texts[i].t >= (1.1 if rw else 0.7):
			texts.remove_at(i)

func _fx(kind: String, p: Vector2, r: float, dur: float, c: Color, dir := Vector2.ZERO) -> void:
	if fx.size() > 160:
		return
	var f := Fx.new()
	f.kind = kind
	f.pos = p
	f.r = r
	f.dur = dur
	f.color = c
	f.dir = dir
	fx.append(f)

func _text(p: Vector2, s: String, c: Color, big := false) -> void:
	var t := FText.new()
	t.pos = p
	t.text = s
	t.color = c
	t.big = big
	texts.append(t)

func _clamp_map(p: Vector2) -> Vector2:
	var h := WorldData.MAP_SIZE / 2.0 - 20.0
	return Vector2(clampf(p.x, -h, h), clampf(p.y, -h, h))

func _in_obstacle(p: Vector2, pad: float) -> bool:
	var k := Vector2i(floori(p.x / 200.0), floori(p.y / 200.0))
	if not ogrid.has(k):
		return false
	for i in ogrid[k]:
		var o: Vector3 = obstacles[i]
		if p.distance_to(Vector2(o.x, o.y)) < o.z + pad:
			return true
	return false

func _push_out(p: Vector2, r: float) -> Vector2:
	var k := Vector2i(floori(p.x / 200.0), floori(p.y / 200.0))
	if not ogrid.has(k):
		return p
	for i in ogrid[k]:
		var o: Vector3 = obstacles[i]
		var c := Vector2(o.x, o.y)
		var d := p - c
		var need := o.z + r
		if d.length() < need:
			p = c + (d.normalized() if d.length() > 0.01 else Vector2.RIGHT) * need
	return p

# ------------------------------------------------------------------ 选卡(玩法文档 §2.3、§3.4)
## 卡片:{kind: new/branch/legend/gear/heal/gold, skill, branch, q, slot, type, rank, replace}
func _open_offer() -> void:
	if pending_levels > 0:
		offer_kind = "level"
		offer = _level_cards(_card_count())
	else:
		offer_kind = "chest"
		offer = _gear_cards(int(offer_queue[0]))
	offer_ver += 1
	state = "choose"

func _card_count() -> int:
	if not first_offer:
		return 3
	if flags.has("opening_hand"):
		return 5
	return 4 if flags.has("first_win") else 3

func _level_cards(n: int) -> Array:
	var out: Array = []
	var used := {}
	var force_well := not well_seen and not skills.has("starwell") and not banished.has("new:starwell") \
		and slots.size() < 6 and (level >= 6 or (first_offer and flags.has("well_haven")))
	for i in n:
		var q := SkillData.roll_quality(rng, luck())
		var card := {}
		if force_well:
			force_well = false
			card = {"kind": "new", "skill": "starwell", "q": q}
		else:
			while q >= 0 and card.is_empty():
				card = _pick_level_card(q, used)
				if card.is_empty():
					q -= 1
		if card.is_empty():
			card = {"kind": "heal", "q": 0} if not used.has("heal") else {"kind": "gold", "q": 0}
		used[_card_key(card)] = true
		out.append(card)
	return out

func _card_key(c: Dictionary) -> String:
	match c.kind:
		"new": return "new:" + c.skill
		"branch", "legend": return c.skill + ":" + c.get("branch", "legend")
		_: return c.kind

func _pick_level_card(q: int, used: Dictionary) -> Dictionary:
	var cands: Array = []
	var weights: Array = []
	if slots.size() < 6:
		for id in SkillData.ORDER:
			if skills.has(id) or used.has("new:" + id) or banished.has("new:" + id):
				continue
			var w := 1.0
			if id == "starwell" and php < pmax * 0.4:
				w *= 3.0
			cands.append({"kind": "new", "skill": id, "q": q})
			weights.append(w)
	for id in slots:
		var s: Dictionary = skills[id]
		for b in SkillData.branches_of(id):
			var key: String = id + ":" + b.id
			var t := int(s.tiers.get(b.id, 0))
			if t >= int(b.max) or used.has(key) or banished.has(key) or q < int(b.get("min_q", 0)):
				continue
			cands.append({"kind": "branch", "skill": id, "branch": b.id, "q": q})
			weights.append(1.5 * (1.3 if t > 0 else 1.0))
		if q == 4 and not s.legend and skill_level(id) >= 6 and not used.has(id + ":legend") and not banished.has(id + ":legend"):
			cands.append({"kind": "legend", "skill": id, "q": 4})
			weights.append(3.0)
	if cands.is_empty():
		return {}
	var total := 0.0
	for w in weights:
		total += w
	var r := rng.randf() * total
	for i in cands.size():
		r -= weights[i]
		if r <= 0.0:
			return cands[i]
	return cands[-1]

func _gear_cards(floor_q: int) -> Array:
	var out: Array = []
	var used_slots := {}
	var open: Array = []
	for slot in GearData.SLOTS:
		if not gear.has(slot):
			open.append(slot)
		elif slot == "necklace":
			open.append(slot)
		elif int(gear[slot].rank) < GearData.MAX_RANK and not GearData.TYPES[gear[slot].type].get("no_rank", false):
			open.append(slot)
	for i in 3:
		var q := SkillData.roll_quality(rng, luck(), floor_q)
		var choices: Array = open.filter(func(s): return not used_slots.has(s))
		if choices.is_empty():
			choices = open
		if choices.is_empty():
			out.append({"kind": "gold", "q": 0, "amount": 100} if i != 1 else {"kind": "heal", "q": 0, "amount": 0.4})
			continue
		var slot: String = choices[rng.randi() % choices.size()]
		used_slots[slot] = true
		out.append(_gear_card(slot, q))
	return out

func _gear_card(slot: String, q: int) -> Dictionary:
	if slot == "necklace":
		var types := GearData.types_of("necklace")
		if q == 4:
			for id in GearData.LEGENDS:
				var need: String = GearData.LEGENDS[id].skill
				if (need == "" or skills.has(need)) and not necklace_is(id):
					types.append(id)
					types.append(id)
		var t: String = types[rng.randi() % types.size()]
		if gear.has("necklace") and gear.necklace.type == t:
			return {"kind": "gear", "slot": slot, "type": t, "q": maxi(q, int(gear.necklace.q)), "rank": int(gear.necklace.rank) + 1}
		return {"kind": "gear", "slot": slot, "type": t, "q": q, "rank": 1, "replace": gear.get("necklace", {}).get("type", "")}
	if gear.has(slot):
		var g: Dictionary = gear[slot]
		return {"kind": "gear", "slot": slot, "type": g.type, "q": maxi(q, int(g.q)), "rank": int(g.rank) + 1}
	var list := GearData.types_of(slot)
	if flags.has("revived"):
		list.erase("tk_cross")
	return {"kind": "gear", "slot": slot, "type": list[rng.randi() % list.size()], "q": q, "rank": 1}

func choose(i: int) -> void:
	if state != "choose" or i < 0 or i >= offer.size():
		return
	_apply_card(offer[i])
	_close_offer()

func _close_offer() -> void:
	if offer_kind == "level":
		pending_levels -= 1
		first_offer = false
	else:
		offer_queue.pop_front()
	offer = []
	state = "play"
	if pending_levels > 0 or not offer_queue.is_empty():
		_open_offer()

func _apply_card(c: Dictionary) -> void:
	var q := int(c.get("q", 0))
	if q == 4:
		orange_cards += 1
	match c.kind:
		"new":
			_learn(c.skill, q)
		"branch":
			var s: Dictionary = skills[c.skill]
			var b := SkillData.branch(c.skill, c.branch)
			s.tiers[c.branch] = int(s.tiers.get(c.branch, 0)) + 1
			var v := SkillData.tier_value(b, q)
			if c.branch == "haste":
				s.haste = float(s.haste) * (1.0 - v)
			else:
				s.vals[c.branch] = float(s.vals.get(c.branch, 0.0)) + v
			if b.kind == "int" and q >= 2:
				s.vals["power"] = float(s.vals.get("power", 0.0)) + 0.05 * SkillData.QUALITY_MULT[q]
		"legend":
			skills[c.skill].legend = true
		"gear":
			gear[c.slot] = {"type": c.type, "q": q, "rank": int(c.rank)}
			recalc()
		"heal":
			heal(pmax * float(c.get("amount", 0.3)))
		"gold":
			gold += int(c.get("amount", 50))
			gold_total += int(c.get("amount", 50))

## 调试(截图、试特效):直接带上技能。spec 形如 "fireball:12:L,mirror:8" = 技能:等级:L 为质变;
## 多出的等级按分支轮流加(蓝色品质),不超过各分支上限。
func debug_loadout(spec: String) -> void:
	for part in spec.split(",", false):
		var a := part.split(":")
		var id := a[0]
		if not SkillData.SKILLS.has(id):
			continue
		if not skills.has(id):
			_learn(id, 2)
		var want := int(a[1]) if a.size() > 1 else 1
		var guard := 0
		while skill_level(id) < want and guard < 200:
			guard += 1
			for b in SkillData.branches_of(id):
				if skill_level(id) < want and int(skills[id].tiers.get(b.id, 0)) < int(b.max):
					_apply_card({"kind": "branch", "skill": id, "branch": b.id, "q": 2})
		if a.size() > 2 and a[2] == "L":
			skills[id].legend = true

## 重掷:每局免费若干次,之后花金币(30 起,每次 +15)。
func reroll() -> bool:
	if state != "choose":
		return false
	if rerolls > 0:
		rerolls -= 1
	elif gold >= reroll_cost:
		gold -= reroll_cost
		reroll_cost += 15
	else:
		return false
	_reroll_offer()
	return true

func _reroll_offer() -> void:
	offer = _level_cards(offer.size()) if offer_kind == "level" else _gear_cards(int(offer_queue[0]))
	offer_ver += 1

## 免费重掷用完后,看广告重掷(每局 ad_rerolls 次)。
func can_ad_reroll() -> bool:
	return state == "choose" and rerolls <= 0 and ad_rerolls > 0

func ad_reroll() -> bool:
	if not can_ad_reroll():
		return false
	ad_rerolls -= 1
	_reroll_offer()
	return true

func reroll_price() -> int:
	return 0 if rerolls > 0 else reroll_cost

## 放逐:把这张卡从本局卡池移除并补一张(只对升级卡)。
func banish(i: int) -> bool:
	if state != "choose" or offer_kind != "level" or banishes <= 0 or i >= offer.size():
		return false
	var c: Dictionary = offer[i]
	if c.kind not in ["new", "branch", "legend"]:
		return false
	banishes -= 1
	banished[_card_key(c)] = true
	var used := {}
	for o in offer:
		used[_card_key(o)] = true
	var q := SkillData.roll_quality(rng, luck())
	var nc := {}
	while q >= 0 and nc.is_empty():
		nc = _pick_level_card(q, used)
		q -= 1
	offer[i] = nc if not nc.is_empty() else {"kind": "gold", "q": 0}
	offer_ver += 1
	return true

## 跳过:不选,换 10 + 等级 金币。
func skip() -> bool:
	if state != "choose" or not can_skip:
		return false
	var v := 10 + level
	gold += v
	gold_total += v
	_close_offer()
	return true

## 卡面文字:标题、副标题、数值行。
func card_text(c: Dictionary) -> Dictionary:
	var q := int(c.get("q", 0))
	match c.kind:
		"new":
			var s: Dictionary = sk(c.skill)
			var bonus: float = SkillData.NEW_SKILL_BONUS[q]
			return {"title": s.name, "sub": Lang.t("新技能 · %s · 占用技能栏 %d/6") % [SkillData.SCHOOLS[s.school].name, slots.size() + 1],
				"lines": [s.desc] + ([Lang.t("初始伤害 +%d%%") % int(bonus * 100.0)] if bonus > 0.0 else [])}
		"branch":
			var b := SkillData.branch(c.skill, c.branch)
			var t := int(skills[c.skill].tiers.get(c.branch, 0))
			var v := SkillData.tier_value(b, q)
			var lines: Array = [SkillData.branch_text(b, v)]
			if c.branch == "haste":
				var now := sk_cd(c.skill)
				lines.append(Lang.t("冷却 %.1f → %.1f 秒") % [now, now * (1.0 - v)])
			if b.kind == "int" and q >= 2:
				lines.append(Lang.t("附带 伤害 +%d%%") % int(round(0.05 * SkillData.QUALITY_MULT[q] * 100.0)))
			return {"title": sk(c.skill).name, "sub": Lang.t("%s · 第 %d 阶") % [b.name, t + 1], "lines": lines}
		"legend":
			var lg: Dictionary = sk(c.skill).legend
			return {"title": sk(c.skill).name, "sub": Lang.t("传说质变 · ") + lg.name, "lines": [lg.desc]}
		"gear":
			var name := GearData.name_of(c.type)
			var lines: Array = []
			if GearData.LEGENDS.has(c.type):
				lines.append(GearData.LEGENDS[c.type].desc)
			else:
				var gs := GearData.stats_of(c.type, q, int(c.rank))
				for k in gs:
					lines.append(GearData.stat_text(k, gs[k]))
			var sub: String = GearData.SLOT_NAMES[c.slot]
			if int(c.rank) > 1:
				sub += Lang.t(" · 升到 %d 阶") % int(c.rank)
			elif c.get("replace", "") != "":
				sub += Lang.t(" · 替换:") + GearData.name_of(c.replace)
			else:
				sub += Lang.t(" · 新装备")
			return {"title": name, "sub": sub, "lines": lines}
		"heal":
			return {"title": Lang.t("急救"), "sub": Lang.t("回复"), "lines": [Lang.t("回复 %d%% 生命") % int(float(c.get("amount", 0.3)) * 100.0)]}
		_:
			return {"title": Lang.t("金币"), "sub": Lang.t("补给"), "lines": [Lang.t("金币 +%d") % int(c.get("amount", 50))]}

# ------------------------------------------------------------------ 结束
## 一局结束后断开内部互相引用(计时器里的 Callable 持有自己、首领字典互指),否则对象泄漏。
func dispose() -> void:
	for e in enemies:
		e.boss = {}
	for z in zones:
		z.owner = null
	for l in lairs:
		l.boss = []
	for a in [enemies, projs, bullets, zones, pickups, chests, lairs, clones, fx, texts, timers, announce,
			kill_log, bosses_alive, offer, offer_queue]:
		a.clear()
	grid.clear()
	ogrid.clear()

func continue_endless() -> void:
	if state == "won":
		endless = true
		state = "play"
		next_timed = maxf(next_timed, time + 60.0)

func finish() -> void:
	state = "done"

## 结算(§13.9)。天赋经验与雾晶按难度倍率。
func results() -> Dictionary:
	var won := final_dead
	var mult: float = WorldData.DIFFICULTY[diff].reward * (1.0 + stat("talent_xp"))
	var parts := {Lang.t("存活"): time * 0.4, Lang.t("击杀"): kills * 0.1, Lang.t("定时首领"): timed_kills * 30.0, Lang.t("巢穴首领"): lair_kills * 15.0, Lang.t("胜利"): 60.0 if won else 0.0}
	var txp := 0.0
	for k in parts:
		parts[k] = int(round(parts[k] * mult))
		txp += parts[k]
	return {"won": won, "endless": endless, "time": time, "level": level, "kills": kills, "elites": elite_kills,
		"lairs": lair_kills, "timed": timed_kills, "dmg_by": dmg_by.duplicate(), "taken": dmg_taken,
		"gold": gold_total, "chests": chests_opened, "keep": keep_drops.duplicate(), "pity": keep_pity,
		"talent_xp": int(txp), "talent_parts": parts, "crystals": int(txp / 4.0 * (1.0 + stat("crystal_bonus"))),
		"orange": orange_cards, "map": map_i, "diff": diff, "levels_gained": level - 1}

# ------------------------------------------------------------------ 首领奖励
func _boss_dead(e: Enemy) -> void:
	var b: Dictionary = e.boss
	_fx("boom", e.pos, e.r * 3.0, 0.6, Color("ffd84a"))
	match b.get("kind", ""):
		"minion":
			return
		"lair":
			var l: Lair = lairs[int(b.lair)]
			for o in l.boss:
				if o.alive:
					o.boss.enraged = true
					o.speed *= 1.5
					announce.append(Lang.t("%s 失去了同伴,狂暴了!") % o.name)
					return
			l.boss = []
			l.respawn_t = 50.0 if diff >= 2 else WorldData.LAIR_RESPAWN
			lair_kills += 1
			_drop("xp", e.pos, int(xp_need * 0.6))   # 巢穴首领:大半级,奖励主要是装备与金币
			_drop("gold", e.pos + Vector2(30, 0), WorldData.LAIR_GOLD[l.idx] + 40 * (l.level - 1))
			offer_queue.append(WorldData.LAIR_FLOOR_Q[l.idx] if l.level == 1 else mini(4, WorldData.LAIR_FLOOR_Q[l.idx] + 1))
			announce.append(Lang.t("击败巢穴首领!%d 秒后更强的首领归来") % int(l.respawn_t))
		"timed":
			bosses_alive.erase(e)
			if b.get("escort", false):
				return
			timed_kills += 1
			var i := int(b.idx)
			var k := i % 4
			_drop("gold", e.pos, [80, 120, 160, 200][k])
			_drop("xp", e.pos + Vector2(-30, 0), xp_need)   # 定时首领:一级
			if rng.randf() < WorldData.TIMED_GEAR[k]:
				offer_queue.append(1 + k / 2)
			_keep_roll(i)
			if i == 3 and not endless:
				final_dead = true
				state = "won"
				announce.append(Lang.t("胜利!"))

## 存档装备掉落:几率 × 难度倍率;收集保护优先未收集部位;连续 4 只没掉,第 5 只必掉。
func _keep_roll(i: int) -> void:
	var chance: float = (0.2 if i >= 4 else WorldData.TIMED_KEEP[i]) * WorldData.DIFFICULTY[diff].reward
	if i == 3 and not cfg.get("final_done", false):
		chance = 1.0
	if keep_pity >= 4 or rng.randf() < chance:
		keep_pity = 0
		var owned: Array = cfg.get("owned", [])
		var free_slots: Array = MetaData.KEEP_SLOTS.filter(func(s): return not owned.has(s))
		var slot: String = (free_slots if not free_slots.is_empty() else MetaData.KEEP_SLOTS)[rng.randi() % (free_slots.size() if not free_slots.is_empty() else 6)]
		owned.append(slot)
		cfg["owned"] = owned
		var q := SkillData.roll_quality(rng, luck())
		var pool: Array = MetaData.KEEP_AFFIXES.keys().filter(func(a): return a != "pickup")
		var aff: Array = []
		for n in mini(q, 3):
			var a: String = pool[rng.randi() % pool.size()]
			pool.erase(a)
			aff.append(a)
		var item := {"slot": slot, "q": q, "set": WorldData.MAPS[map_i].set, "affixes": aff, "stars": 0}
		if q == 4:
			var sp: Array = MetaData.KEEP_SPECIALS.keys()
			item["special"] = sp[rng.randi() % sp.size()]
		keep_drops.append(item)
		announce.append(Lang.t("获得存档装备:%s %s") % [SkillData.QUALITY_NAMES[q], MetaData.KEEP_SLOT_NAMES[slot]])
	else:
		keep_pity += 1

class_name SkillData
extends RefCounted
## 烬语法师 13 个技能与各自的强化分支(玩法文档 §2.1、§2.2)。
## 分支 kind:pct = 百分比(吃品质倍率) / sec = 秒数(吃品质倍率) / int = 整数(不吃倍率,只在蓝及以上出现)。
## per 是每阶基础值;min_q 是最低品质(0 白 … 4 橙)。一局约升 25 级,每张卡要给得足。

static var SCHOOLS := {
	"fire": {"name": "烈焰", "color": Color("ff7a2f")},
	"frost": {"name": "霜华", "color": Color("6fd3ff")},
	"arcane": {"name": "星辉", "color": Color("c9a2ff")},
}

## 每个技能都有的两条通用分支。
static var COMMON := [
	{"id": "power", "name": "威力", "kind": "pct", "per": 0.24, "max": 8, "desc": "伤害 +%s"},
	{"id": "haste", "name": "急速", "kind": "pct", "per": 0.12, "max": 8, "desc": "冷却 −%s"},
]

const ORDER := ["fireball", "pyroblast", "flameshock", "firerain", "frostbolt", "nova", "blizzard", "barrier",
	"missiles", "arcblast", "starfall", "mirror", "starwell"]

static var SKILLS := {
	"fireball": {"name": "火球术", "school": "fire", "cd": 1.2, "dmg": 26.0, "radius": 50.0,
		"desc": "射出火球,命中爆炸;每 3 级多 1 发,8 发起向四周环射",
		"branches": [
			{"id": "multi", "name": "多重", "kind": "int", "per": 2, "max": 3, "min_q": 2, "desc": "火球 +%s 发"},
			{"id": "blast", "name": "爆燃", "kind": "pct", "per": 0.29, "max": 5, "desc": "爆炸半径 +%s"},
			{"id": "ignite", "name": "灼烧", "kind": "pct", "per": 0.48, "max": 5, "desc": "点燃 3 秒,共 +%s 伤害"},
		],
		"legend": {"name": "炽焰连珠", "desc": "每第 4 次施放向四周连射 3 圈火球"}},
	"pyroblast": {"name": "炎爆术", "school": "fire", "cd": 6.0, "dmg": 100.0, "radius": 90.0,
		"desc": "蓄力 0.8 秒,巨型火球砸向生命最高的敌人;每 4 级多 1 个目标",
		"branches": [
			{"id": "chain", "name": "连爆", "kind": "int", "per": 1, "max": 3, "min_q": 2, "desc": "目标 +%s"},
			{"id": "after", "name": "余震", "kind": "pct", "per": 0.72, "max": 3, "desc": "1 秒后再爆一次,伤害 %s"},
			{"id": "hunter", "name": "猎首", "kind": "pct", "per": 0.48, "max": 5, "desc": "对精英与首领伤害 +%s"},
		],
		"legend": {"name": "陨灭", "desc": "改为陨石:落点击晕 1.5 秒,留下 3 秒熔岩"}},
	"flameshock": {"name": "烈焰冲击", "school": "fire", "cd": 5.0, "dmg": 45.0, "radius": 140.0,
		"desc": "以自身为中心爆出火环,击退敌人",
		"branches": [
			{"id": "wide", "name": "广域", "kind": "pct", "per": 0.29, "max": 5, "desc": "半径 +%s"},
			{"id": "shock", "name": "震荡", "kind": "pct", "per": 0.60, "max": 3, "desc": "击退 +%s,并眩晕 0.3 秒"},
			{"id": "ignite", "name": "灼烧", "kind": "pct", "per": 0.48, "max": 5, "desc": "点燃 3 秒,共 +%s 伤害"},
		],
		"legend": {"name": "双环", "desc": "间隔 0.4 秒连放两次,第二环把敌人向内吸"}},
	"firerain": {"name": "流星火雨", "school": "fire", "cd": 9.0, "dmg": 13.0, "radius": 130.0, "dur": 4.0,
		"desc": "在敌群最密处落火,每 0.5 秒伤害一次;每 6 级多 1 处",
		"branches": [
			{"id": "last", "name": "持久", "kind": "sec", "per": 2.4, "max": 4, "desc": "持续 +%s"},
			{"id": "wide", "name": "广域", "kind": "pct", "per": 0.29, "max": 5, "desc": "半径 +%s"},
			{"id": "twin", "name": "双落", "kind": "int", "per": 1, "max": 2, "min_q": 2, "desc": "+%s 处"},
		],
		"legend": {"name": "随身火雨", "desc": "火雨跟着角色移动"}},
	"frostbolt": {"name": "寒冰箭", "school": "frost", "cd": 1.6, "dmg": 24.0, "pierce": 1, "slow": 0.30,
		"desc": "射出冰箭,穿透并减速 1.5 秒;每 3 级多 1 支",
		"branches": [
			{"id": "pierce", "name": "穿透", "kind": "int", "per": 1, "max": 4, "min_q": 2, "desc": "穿透 +%s"},
			{"id": "multi", "name": "多重", "kind": "int", "per": 2, "max": 3, "min_q": 2, "desc": "冰箭 +%s 支(扇形)"},
			{"id": "shatter", "name": "碎冰", "kind": "pct", "per": 0.84, "max": 3, "desc": "击杀时溅射 3 片冰,伤害 %s"},
		],
		"legend": {"name": "冰川之矛", "desc": "冰箭变巨大,命中必冻结 0.8 秒,到尽头折返"}},
	"nova": {"name": "冰霜新星", "school": "frost", "cd": 7.0, "dmg": 35.0, "radius": 160.0, "freeze": 1.2,
		"desc": "冻结自身周围的敌人",
		"branches": [
			{"id": "wide", "name": "广域", "kind": "pct", "per": 0.29, "max": 5, "desc": "半径 +%s"},
			{"id": "deep", "name": "深冻", "kind": "sec", "per": 0.72, "max": 4, "desc": "冻结 +%s"},
			{"id": "brittle", "name": "碎裂", "kind": "pct", "per": 0.36, "max": 4, "desc": "被冻结的敌人受伤 +%s"},
		],
		"legend": {"name": "余波", "desc": "冻结结束时再爆一次新星"}},
	"blizzard": {"name": "暴风雪", "school": "frost", "cd": 10.0, "dmg": 8.0, "radius": 160.0, "dur": 5.0, "slow": 0.40,
		"desc": "在敌人处降下暴风雪,持续伤害并减速;持续比冷却长时,会同时下好几场",
		"branches": [
			{"id": "last", "name": "持久", "kind": "pct", "per": 0.60, "max": 5, "desc": "持续 +%s"},
			{"id": "chill", "name": "寒彻", "kind": "pct", "per": 0.19, "max": 4, "desc": "减速 +%s"},
			{"id": "wide", "name": "广域", "kind": "pct", "per": 0.29, "max": 5, "desc": "半径 +%s"},
		],
		"legend": {"name": "无尽寒冬", "desc": "暴风雪持续时间翻倍"}},
	"barrier": {"name": "寒冰护盾", "school": "frost", "cd": 14.0, "dmg": 30.0, "radius": 120.0, "shield": 0.20, "dur": 8.0,
		"desc": "护盾吸收 20% 最大生命;破碎时冰爆",
		"branches": [
			{"id": "thick", "name": "厚冰", "kind": "pct", "per": 0.12, "max": 5, "desc": "吸收 +%s 最大生命"},
			{"id": "burst", "name": "冰爆", "kind": "pct", "per": 0.96, "max": 4, "desc": "冰爆伤害 +%s"},
			{"id": "frostarmor", "name": "霜甲", "kind": "int", "per": 1, "max": 1, "min_q": 0, "desc": "护盾期间近身攻击者减速 50%"},
		],
		"legend": {"name": "永冻之心", "desc": "护盾存在时移速 +25%;破碎后 2 秒无敌"}},
	"missiles": {"name": "奥术飞弹", "school": "arcane", "cd": 2.0, "dmg": 16.0, "count": 3,
		"desc": "多发追踪飞弹;每 2 级多 1 发",
		"branches": [
			{"id": "multi", "name": "弹幕", "kind": "int", "per": 2, "max": 4, "min_q": 2, "desc": "飞弹 +%s 发"},
			{"id": "bounce", "name": "弹跳", "kind": "int", "per": 1, "max": 3, "min_q": 0, "desc": "命中后弹向下一个敌人 +%s 次"},
			{"id": "focus", "name": "奥能", "kind": "pct", "per": 0.19, "max": 5, "desc": "连续命中同一目标伤害 +%s"},
		],
		"legend": {"name": "星环风暴", "desc": "飞弹先绕身转一圈再追敌,沿途伤害"}},
	"arcblast": {"name": "奥术爆裂", "school": "arcane", "cd": 2.5, "dmg": 36.0, "radius": 120.0,
		"desc": "自身周围爆发奥能",
		"branches": [
			{"id": "wide", "name": "广域", "kind": "pct", "per": 0.29, "max": 5, "desc": "半径 +%s"},
			{"id": "again", "name": "连发", "kind": "int", "per": 1, "max": 2, "min_q": 2, "desc": "额外再爆 %s 次"},
			{"id": "surge", "name": "奥术涌动", "kind": "pct", "per": 0.12, "max": 3, "desc": "每命中 1 敌,其他技能冷却 −%s 秒"},
		],
		"legend": {"name": "奥术新星", "desc": "每第 3 次爆裂变成全屏冲击波"}},
	"starfall": {"name": "星落", "school": "arcane", "cd": 4.0, "dmg": 30.0, "radius": 60.0, "count": 3,
		"desc": "星辰坠落在随机敌人处;每 2 级多 1 颗",
		"branches": [
			{"id": "multi", "name": "群星", "kind": "int", "per": 2, "max": 5, "min_q": 2, "desc": "+%s 颗"},
			{"id": "wide", "name": "广域", "kind": "pct", "per": 0.29, "max": 5, "desc": "半径 +%s"},
			{"id": "mark", "name": "星痕", "kind": "pct", "per": 0.24, "max": 3, "desc": "被砸中的敌人 4 秒内受伤 +%s"},
		],
		"legend": {"name": "流星雨", "desc": "每次额外落下等量小星"}},
	"mirror": {"name": "镜像分身", "school": "arcane", "cd": 15.0, "dmg": 0.5, "dur": 10.0, "count": 1,
		"desc": "召唤镜像分身,施放你的主攻技能(伤害 50%);每 4 级多 1 个",
		"branches": [
			{"id": "last", "name": "同在", "kind": "sec", "per": 4.8, "max": 4, "desc": "持续 +%s"},
			{"id": "twin", "name": "双生", "kind": "int", "per": 1, "max": 2, "min_q": 2, "desc": "分身 +%s"},
			{"id": "mimic", "name": "模仿", "kind": "int", "per": 1, "max": 1, "min_q": 0, "desc": "分身也释放你冷却最长的技能"},
		],
		"legend": {"name": "群镜", "desc": "分身数 ×2,消失时爆炸"}},
	"starwell": {"name": "星泉", "school": "arcane", "cd": 12.0, "heal": 0.04, "radius": 100.0, "dur": 4.0, "heal_skill": true,
		"desc": "脚下涌出星泉,站在里面每秒回复 4% 最大生命",
		"branches": [
			{"id": "spring", "name": "甘泉", "kind": "pct", "per": 0.02, "max": 5, "desc": "每秒回复 +%s 最大生命"},
			{"id": "wide", "name": "广域", "kind": "pct", "per": 0.36, "max": 4, "desc": "半径 +%s"},
			{"id": "sanctum", "name": "庇护", "kind": "pct", "per": 0.24, "max": 3, "desc": "站在泉中减伤 %s"},
		],
		"legend": {"name": "随行之泉", "desc": "星泉跟随角色,持续 +2 秒,溢出治疗转为护盾"}},
}

## 品质(玩法文档 §2.4)。
static var QUALITY_NAMES := ["普通", "优秀", "稀有", "史诗", "传说"]
const QUALITY_COLORS := [Color("d8dde3"), Color("5fd16b"), Color("4d9cff"), Color("b26bff"), Color("ff9f2e")]
const QUALITY_MULT := [1.0, 1.4, 1.8, 2.4, 3.2]
const QUALITY_WEIGHT := [55.0, 27.0, 12.0, 5.0, 1.0]
## 新技能卡的初始伤害加成(§2.3)。
const NEW_SKILL_BONUS := [0.0, 0.15, 0.25, 0.40, 0.60]

static func branches_of(id: String) -> Array:
	return COMMON + SKILLS[id].branches

static func branch(id: String, bid: String) -> Dictionary:
	for b in branches_of(id):
		if b.id == bid:
			return b
	return {}

## 某条分支一阶在给定品质下的数值(整数分支不吃倍率)。
static func tier_value(b: Dictionary, q: int) -> float:
	if b.kind == "int":
		return float(b.per)
	return float(b.per) * QUALITY_MULT[q]

## 卡面上的数值文字。
## 分支说明:带 %s 的填入数值;其它照原文(原文里的 % 是字面百分号)。
static func branch_text(b: Dictionary, v: float) -> String:
	var d := String(b.desc)
	return d.replace("%s", value_text(b, v)) if "%s" in d else d

static func value_text(b: Dictionary, v: float) -> String:
	match b.kind:
		"int":
			return str(int(round(v)))
		"sec":
			return Lang.t("%.1f 秒") % v
		_:
			if b.id == "surge":
				return "%.2f" % v
			return "%d%%" % int(round(v * 100.0))

## 品质权重 × 幸运(§2.4):第 t 档权重 × (1 + L/100)^t。
static func roll_quality(rng: RandomNumberGenerator, luck: float, floor_q: int = 0) -> int:
	var w: Array = []
	var total := 0.0
	for t in 5:
		var x: float = 0.0 if t < floor_q else QUALITY_WEIGHT[t] * pow(1.0 + luck, t)
		w.append(x)
		total += x
	var r := rng.randf() * total
	for t in 5:
		r -= w[t]
		if r <= 0.0:
			return t
	return 4

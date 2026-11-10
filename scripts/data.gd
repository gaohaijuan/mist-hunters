class_name GData
extends RefCounted
## 静态数据:流派(元素)、职业、技能、被动、敌人。数值都在这里,方便调。

const MAX_SKILLS := 6
const MAX_PASSIVES := 6
const RES_T1 := 4   # 同系技能等级之和达到 4 → 一阶共鸣
const RES_T2 := 9   # 达到 9 → 二阶共鸣

const ELEM_ORDER := ["fire", "frost", "storm", "blade"]
const ELEMS := {
	"fire": {"name": "烈焰", "short": "火", "color": Color("ff7a2f"),
		"t1": "火系命中点燃敌人,3 秒内追加 30% 伤害", "t2": "燃烧中的敌人死亡时爆炸"},
	"frost": {"name": "寒霜", "short": "霜", "color": Color("6fd3ff"),
		"t1": "霜系命中减速 35%", "t2": "对减速/冻结目标伤害 +40%,减速提高到 50%"},
	"storm": {"name": "雷霆", "short": "雷", "color": Color("c9a2ff"),
		"t1": "雷系命中 25% 几率弹射到附近敌人", "t2": "弹射几率 50%,并有 10% 几率麻痹"},
	"blade": {"name": "锋刃", "short": "刃", "color": Color("e9edf2"),
		"t1": "全技能暴击率 +15%", "t2": "暴击伤害 +60%,击杀回复生命"},
}

const CLASSES := {
	"mage": {"name": "烬语法师", "role": "远程 · 范围爆发", "color": Color("ff9a4d"),
		"hp": 80.0, "speed": 225.0, "start": "fireball", "area": 1.15,
		"trait": "技能范围 +15%", "dash": "闪现", "dash_cd": 5.0,
		"dash_desc": "瞬移一段距离,原地留下一次爆炸"},
	"ranger": {"name": "逐风游侠", "role": "远程 · 高速穿透", "color": Color("77d36b"),
		"hp": 90.0, "speed": 245.0, "start": "arrows", "crit": 0.10,
		"trait": "暴击率 +10%", "dash": "翻滚", "dash_cd": 3.0,
		"dash_desc": "无敌翻滚,之后 2 秒攻速 +40%"},
	"guardian": {"name": "铁誓卫士", "role": "近战 · 聚怪硬吃", "color": Color("6aa0e0"),
		"hp": 140.0, "speed": 210.0, "start": "whirl", "armor": 0.15, "regen": 0.5,
		"trait": "减伤 15%,每秒回复 0.5 生命", "dash": "冲锋", "dash_cd": 5.0,
		"dash_desc": "撞开并伤害路径上的敌人"},
}
const CLASS_ORDER := ["mage", "ranger", "guardian"]

## lv 里每个数组 5 项 = 1~5 级的数值;labels 决定卡面上写哪些变化。
const SKILLS := {
	"fireball": {"name": "火球术", "elem": "fire", "desc": "向最近的敌人发射火球,命中后爆炸",
		"evo": "质变:爆炸处留下燃烧地面",
		"lv": {"dmg": [18, 24, 30, 36, 44], "cd": [1.2, 1.2, 1.1, 1.0, 0.9], "count": [1, 1, 2, 2, 3], "radius": [55, 60, 65, 70, 80]},
		"labels": {"dmg": "伤害", "cd": "冷却", "count": "火球", "radius": "爆炸范围"}},
	"meteor": {"name": "陨火", "elem": "fire", "desc": "陨石砸向随机敌人,大范围高伤害",
		"evo": "质变:落点击晕 1 秒",
		"lv": {"dmg": [36, 44, 52, 62, 74], "cd": [4.0, 3.8, 3.6, 3.3, 3.0], "count": [1, 2, 2, 3, 4], "radius": [80, 85, 90, 95, 105]},
		"labels": {"dmg": "伤害", "cd": "冷却", "count": "陨石", "radius": "范围"}},
	"orbs": {"name": "炎环", "elem": "fire", "desc": "火球环绕自身旋转,灼烧碰到的敌人",
		"evo": "质变:火球变大并加速旋转",
		"lv": {"dmg": [10, 13, 16, 19, 24], "count": [2, 3, 3, 4, 5], "radius": [85, 90, 95, 100, 110]},
		"labels": {"dmg": "伤害", "count": "火球", "radius": "环绕半径"}},
	"shard": {"name": "冰锥", "elem": "frost", "desc": "扇形射出冰锥,穿透并减速",
		"evo": "质变:命中冻结 0.6 秒",
		"lv": {"dmg": [10, 13, 16, 19, 23], "cd": [1.6, 1.5, 1.4, 1.3, 1.2], "count": [3, 3, 4, 5, 6], "pierce": [1, 2, 2, 3, 4]},
		"labels": {"dmg": "伤害", "cd": "冷却", "count": "冰锥", "pierce": "穿透"}},
	"nova": {"name": "霜环", "elem": "frost", "desc": "以自身为中心爆发冰环,冻结周围敌人",
		"evo": "质变:连续爆发两次",
		"lv": {"dmg": [22, 30, 38, 46, 56], "cd": [5.0, 4.7, 4.4, 4.1, 3.6], "radius": [150, 165, 180, 195, 215], "freeze": [1.0, 1.1, 1.2, 1.3, 1.5]},
		"labels": {"dmg": "伤害", "cd": "冷却", "radius": "范围", "freeze": "冻结秒数"}},
	"blizzard": {"name": "暴风雪", "elem": "frost", "desc": "在敌群中降下暴风雪,持续伤害并减速",
		"evo": "质变:同时降下两处",
		"lv": {"dmg": [7, 9, 11, 13, 16], "cd": [6.0, 6.0, 5.5, 5.5, 5.0], "radius": [110, 120, 130, 140, 155], "dur": [4.0, 4.0, 4.5, 4.5, 5.0]},
		"labels": {"dmg": "每跳伤害", "cd": "冷却", "radius": "范围", "dur": "持续秒数"}},
	"chain": {"name": "连锁闪电", "elem": "storm", "desc": "闪电在敌人之间弹跳",
		"evo": "质变:同时放出两道闪电",
		"lv": {"dmg": [16, 21, 26, 31, 38], "cd": [1.8, 1.7, 1.6, 1.5, 1.3], "bounce": [3, 4, 5, 6, 8]},
		"labels": {"dmg": "伤害", "cd": "冷却", "bounce": "弹跳"}},
	"storm": {"name": "落雷", "elem": "storm", "desc": "雷电劈中随机敌人,小范围溅射",
		"evo": "质变:落雷麻痹 0.6 秒",
		"lv": {"dmg": [26, 33, 40, 48, 58], "cd": [2.5, 2.4, 2.2, 2.0, 1.8], "count": [3, 4, 5, 6, 8]},
		"labels": {"dmg": "伤害", "cd": "冷却", "count": "落雷"}},
	"static": {"name": "静电场", "elem": "storm", "desc": "身边的电场不断电击靠近的敌人",
		"evo": "质变:电击范围内全部敌人",
		"lv": {"dmg": [6, 8, 10, 12, 15], "radius": [110, 120, 130, 140, 155], "targets": [4, 5, 6, 8, 99]},
		"labels": {"dmg": "每跳伤害", "radius": "范围", "targets": "目标数"}},
	"arrows": {"name": "连珠箭", "elem": "blade", "desc": "向最近的敌人快速射箭,可穿透",
		"evo": "质变:三箭齐发,穿透 5 个",
		"lv": {"dmg": [12, 15, 18, 21, 25], "cd": [0.55, 0.52, 0.48, 0.44, 0.40], "count": [1, 1, 2, 2, 3], "pierce": [2, 2, 3, 3, 5]},
		"labels": {"dmg": "伤害", "cd": "冷却", "count": "箭", "pierce": "穿透"}},
	"whirl": {"name": "旋风斩", "elem": "blade", "desc": "横扫周围一圈敌人并击退",
		"evo": "质变:连斩两次",
		"lv": {"dmg": [24, 31, 38, 46, 56], "cd": [1.3, 1.25, 1.2, 1.1, 1.0], "radius": [100, 110, 120, 130, 145]},
		"labels": {"dmg": "伤害", "cd": "冷却", "radius": "范围"}},
	"glaive": {"name": "回旋刃", "elem": "blade", "desc": "掷出飞刃,飞出再折返,来回切割",
		"evo": "质变:四刃齐出",
		"lv": {"dmg": [18, 23, 28, 33, 40], "cd": [3.0, 2.9, 2.8, 2.6, 2.4], "count": [1, 2, 2, 3, 4]},
		"labels": {"dmg": "伤害", "cd": "冷却", "count": "飞刃"}},
}
const SKILL_ORDER := ["fireball", "meteor", "orbs", "shard", "nova", "blizzard", "chain", "storm", "static", "arrows", "whirl", "glaive"]

## fmt 里的 %s 填 per × 等级。
const PASSIVES := {
	"might": {"name": "蛮力", "max": 5, "fmt": "伤害 +%s%%", "per": 10},
	"haste": {"name": "急速", "max": 5, "fmt": "冷却 -%s%%", "per": 8},
	"reach": {"name": "广域", "max": 5, "fmt": "范围 +%s%%", "per": 10},
	"swift": {"name": "轻灵", "max": 5, "fmt": "移速 +%s%%", "per": 7},
	"vigor": {"name": "体魄", "max": 5, "fmt": "生命上限 +%s", "per": 20},
	"regen": {"name": "回春", "max": 5, "fmt": "每秒回复 %s 生命", "per": 0.6},
	"magnet": {"name": "磁石", "max": 5, "fmt": "拾取范围 +%s%%", "per": 30},
	"crit": {"name": "精准", "max": 5, "fmt": "暴击率 +%s%%", "per": 6},
	"armor": {"name": "坚甲", "max": 5, "fmt": "减伤 %s%%", "per": 7},
	"multishot": {"name": "分裂", "max": 2, "fmt": "投射物 +%s", "per": 1},
}
const PASSIVE_ORDER := ["might", "haste", "reach", "swift", "vigor", "regen", "magnet", "crit", "armor", "multishot"]

const ENEMIES := {
	"slime": {"name": "雾灵", "hp": 14.0, "speed": 72.0, "dmg": 6.0, "r": 13.0, "xp": 1, "color": Color("b48ad6")},
	"bat": {"name": "雾蝠", "hp": 8.0, "speed": 135.0, "dmg": 5.0, "r": 10.0, "xp": 1, "color": Color("7a5bb5")},
	"brute": {"name": "石躯", "hp": 70.0, "speed": 48.0, "dmg": 12.0, "r": 22.0, "xp": 3, "color": Color("9c7a5a")},
	"spitter": {"name": "吐雾者", "hp": 28.0, "speed": 60.0, "dmg": 6.0, "r": 14.0, "xp": 2, "color": Color("3fb8a5")},
	"charger": {"name": "冲角兽", "hp": 45.0, "speed": 65.0, "dmg": 14.0, "r": 16.0, "xp": 3, "color": Color("d2553f")},
	"elite": {"name": "雾巨人", "hp": 520.0, "speed": 62.0, "dmg": 18.0, "r": 34.0, "xp": 25, "color": Color("d9a441")},
	"boss": {"name": "雾潮之主", "hp": 16000.0, "speed": 78.0, "dmg": 25.0, "r": 52.0, "xp": 0, "color": Color("4b3475")},
}


static func skill_value(id: String, key: String, level: int) -> float:
	return float(SKILLS[id]["lv"][key][clampi(level, 1, 5) - 1])


static func fmt_num(v: float) -> String:
	if absf(v - roundf(v)) < 0.001:
		return str(int(roundf(v)))
	return "%.2f" % v if absf(v * 10.0 - roundf(v * 10.0)) > 0.001 else "%.1f" % v


## 技能从 from 级升到 to 级时卡面要写的数值变化。
static func skill_lines(id: String, from: int, to: int) -> Array:
	var out: Array = []
	var s: Dictionary = SKILLS[id]
	if from <= 0:
		out.append(s["desc"])
		from = 1
		if to <= 1:
			return out
	for key in s["labels"]:
		var a := skill_value(id, key, from)
		var b := skill_value(id, key, to)
		if a != b:
			out.append("%s %s → %s" % [s["labels"][key], fmt_num(a), fmt_num(b)])
	if to >= 5:
		out.append(s["evo"])
	return out


static func passive_lines(id: String, from: int, to: int) -> Array:
	var p: Dictionary = PASSIVES[id]
	var b: String = p["fmt"] % fmt_num(p["per"] * to)
	if from <= 0:
		return [b]
	return ["%s → %s" % [p["fmt"] % fmt_num(p["per"] * from), fmt_num(p["per"] * to)]]

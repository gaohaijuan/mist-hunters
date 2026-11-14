class_name GearData
extends RefCounted
## 局内装备(玩法文档 §3.3~§3.5、§13.6)。stats 是白色首件的数值;别的品质 × 品质倍率,
## 升阶按 M(r) = 3 − 2 × 0.9^(r−1) 递减成长。

const SLOTS := ["staff", "crown", "robe", "ring", "trinket", "necklace"]
static var SLOT_NAMES := {"staff": "法杖", "crown": "头冠", "robe": "法袍", "ring": "戒指", "trinket": "饰品", "necklace": "项链"}
const MAX_RANK := 5

## 属性键的显示名(百分比属性以小数存)。
static var STAT_NAMES := {
	"dmg": "全伤害", "dmg_fire": "烈焰系伤害", "dmg_frost": "霜华系伤害", "dmg_arcane": "星辉系伤害",
	"slow": "减速", "cdr": "冷却缩减", "double": "连放几率", "xp": "经验", "luck": "幸运", "crit": "暴击率",
	"area": "范围", "armor": "减伤", "hp_pct": "生命上限", "regen": "每秒回复", "speed": "移速", "dodge": "闪避",
	"thorns": "反伤", "lifesteal": "吸血", "gold": "金币", "pickup": "拾取范围", "shield_core": "每 20 秒护盾",
	"dash_cd": "闪现冷却缩减", "dash_inv": "闪现无敌", "revive": "复活", "boss_dmg": "首领伤害", "dur": "技能持续时间",
}

static var TYPES := {
	# 法杖
	"st_fire": {"slot": "staff", "name": "烈焰法杖", "stats": {"dmg_fire": 0.15}},
	"st_frost": {"slot": "staff", "name": "霜心法杖", "stats": {"dmg_frost": 0.12, "slow": 0.08}},
	"st_star": {"slot": "staff", "name": "星辰法杖", "stats": {"dmg_arcane": 0.15}},
	"st_twin": {"slot": "staff", "name": "双生法杖", "stats": {"double": 0.06}},
	"st_haste": {"slot": "staff", "name": "急咒法杖", "stats": {"cdr": 0.06}},
	# 头冠
	"cr_wise": {"slot": "crown", "name": "智慧头冠", "stats": {"xp": 0.10}},
	"cr_seer": {"slot": "crown", "name": "先知之冠", "stats": {"luck": 0.15}},
	"cr_focus": {"slot": "crown", "name": "专注头环", "stats": {"crit": 0.05}},
	"cr_wide": {"slot": "crown", "name": "广域头冠", "stats": {"area": 0.10}},
	# 法袍
	"rb_guard": {"slot": "robe", "name": "守护法袍", "stats": {"armor": 0.06}},
	"rb_life": {"slot": "robe", "name": "生命法袍", "stats": {"hp_pct": 0.15, "regen": 0.003}},
	"rb_wind": {"slot": "robe", "name": "疾风法袍", "stats": {"speed": 0.06, "dodge": 0.04}},
	"rb_thorn": {"slot": "robe", "name": "荆棘法袍", "stats": {"thorns": 0.6}},
	# 戒指
	"rg_power": {"slot": "ring", "name": "力量之戒", "stats": {"dmg": 0.12}},
	"rg_swift": {"slot": "ring", "name": "迅捷之戒", "stats": {"cdr": 0.06}},
	"rg_leech": {"slot": "ring", "name": "吸血之戒", "stats": {"lifesteal": 0.008}},
	"rg_greed": {"slot": "ring", "name": "贪婪之戒", "stats": {"gold": 0.25}},
	"rg_pull": {"slot": "ring", "name": "智识之戒", "stats": {"xp": 0.15}},
	# 饰品
	"tk_double": {"slot": "trinket", "name": "双重咒符", "stats": {"double": 0.05}},
	"tk_core": {"slot": "trinket", "name": "护盾核心", "stats": {"shield_core": 0.08}},
	"tk_sand": {"slot": "trinket", "name": "时之沙", "stats": {"dur": 0.15, "dash_cd": 0.10}},
	"tk_cross": {"slot": "trinket", "name": "复活十字", "stats": {"revive": 1.0}, "no_rank": true},
	# 普通项链(数值型,可替换)
	"nk_power": {"slot": "necklace", "name": "力量项链", "stats": {"dmg": 0.10}},
	"nk_luck": {"slot": "necklace", "name": "幸运四叶", "stats": {"luck": 0.12}},
	"nk_life": {"slot": "necklace", "name": "生命项链", "stats": {"hp_pct": 0.15}},
	"nk_wise": {"slot": "necklace", "name": "智者项链", "stats": {"xp": 0.10}},
	"nk_crit": {"slot": "necklace", "name": "锐目项链", "stats": {"crit": 0.05}},
	"nk_swift": {"slot": "necklace", "name": "迅捷项链", "stats": {"cdr": 0.05}},
}

## 传说项链(只在橙色出现;skill 为空表示不依赖技能)。效果在规则层按 id 判断。
static var LEGENDS := {
	"lg_fireball": {"name": "燃心项链", "skill": "fireball", "desc": "火球术改为穿透的火矛,沿途灼烧"},
	"lg_pyroblast": {"name": "陨星坠饰", "skill": "pyroblast", "desc": "炎爆术多砸一颗,落点留 2 秒熔岩"},
	"lg_flameshock": {"name": "环焰项链", "skill": "flameshock", "desc": "烈焰冲击额外推出第二道火环"},
	"lg_firerain": {"name": "熔雨项链", "skill": "firerain", "desc": "流星火雨范围 ×1.5,结束时整片爆炸"},
	"lg_frostbolt": {"name": "寒锋项链", "skill": "frostbolt", "desc": "寒冰箭命中处留冰面,经过的敌人冻结 0.5 秒"},
	"lg_nova": {"name": "霜语项链", "skill": "nova", "desc": "冰霜新星冻结时间翻倍,冷却 +30%"},
	"lg_blizzard": {"name": "冰暴项链", "skill": "blizzard", "desc": "暴风雪同时存在 2 片"},
	"lg_barrier": {"name": "冰心项链", "skill": "barrier", "desc": "寒冰护盾吸收 ×2,冰爆半径 ×1.5"},
	"lg_missiles": {"name": "星辉项链", "skill": "missiles", "desc": "奥术飞弹命中后分裂出 2 发小飞弹(40%)"},
	"lg_arcblast": {"name": "奥爆项链", "skill": "arcblast", "desc": "奥术爆裂半径 ×1.4,并把敌人推开"},
	"lg_starfall": {"name": "星辰项链", "skill": "starfall", "desc": "星落每次多落一颗巨星(半径 ×2,伤害 ×2)"},
	"lg_mirror": {"name": "镜界项链", "skill": "mirror", "desc": "镜像分身继承你全部伤害技能(40%)"},
	"lg_phoenix": {"name": "不死鸟项链", "skill": "", "desc": "受致命伤时化为火鸟无敌 3 秒并回复 50%(每局 1 次)"},
}

static func rank_mult(r: int) -> float:
	return 3.0 - 2.0 * pow(0.9, r - 1)

## 一件装备(类型、品质、阶数)给的属性。
static func stats_of(type_id: String, q: int, rank: int) -> Dictionary:
	var out := {}
	if not TYPES.has(type_id):
		return out
	var t: Dictionary = TYPES[type_id]
	var k: float = SkillData.QUALITY_MULT[q] * (1.0 if t.get("no_rank", false) else rank_mult(rank))
	for s in t.stats:
		out[s] = t.stats[s] * (1.0 if s == "revive" else k)
	return out

static func types_of(slot: String) -> Array:
	var out: Array = []
	for id in TYPES:
		if TYPES[id].slot == slot:
			out.append(id)
	return out

static func name_of(id: String) -> String:
	if LEGENDS.has(id):
		return LEGENDS[id].name
	return TYPES[id].name if TYPES.has(id) else id

static func stat_text(s: String, v: float) -> String:
	match s:
		"revive":
			return Lang.t("死亡时复活 1 次")
		"regen":
			return Lang.t("%s +%.1f%%/秒") % [STAT_NAMES[s], v * 100.0]
		"lifesteal":
			return "%s %.1f%%" % [STAT_NAMES[s], v * 100.0]
		"dash_inv":
			return Lang.t("%s +%.1f 秒") % [STAT_NAMES[s], v]
		"thorns":
			return "%s %d%%" % [STAT_NAMES[s], int(round(v * 100.0))]
		"shield_core":
			return Lang.t("每 20 秒获得 %d%% 生命护盾") % int(round(v * 100.0))
		"cdr", "dash_cd":
			return "%s %d%%" % [STAT_NAMES[s], int(round(v * 100.0))]
		_:
			return "%s +%d%%" % [STAT_NAMES[s], int(round(v * 100.0))]

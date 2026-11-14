class_name MetaData
extends RefCounted
## 局外:天赋树、存档装备、套装、成就(玩法文档 §6、§13.1、§13.4、§13.5)。

# ------------------------------------------------------------------ 天赋
const TALENT_TREES := ["fire", "frost", "arcane"]
static var TALENT_TREE_NAMES := {"fire": "烈焰", "frost": "霜华", "arcane": "星辉"}
const TALENT_MAX_POINTS := 51
const TALENT_ROWS := [0, 5, 10, 15, 20, 25, 30]

## stats:每级给的属性(键与 GearData.STAT_NAMES 及规则层的特殊键一致);flag:1 级的开关。
static var TALENTS := [
	{"id": "f_heat", "tree": "fire", "row": 0, "max": 5, "name": "炽热", "desc": "烈焰系伤害 +4%/级", "stats": {"dmg_fire": 0.04}},
	{"id": "f_kindle", "tree": "fire", "row": 0, "max": 5, "name": "引燃", "desc": "火球术命中点燃几率 +6%/级", "stats": {"fb_ignite": 0.06}},
	{"id": "f_heart", "tree": "fire", "row": 1, "max": 3, "name": "燃烧之心", "desc": "生命上限 +4%/级", "stats": {"hp_pct": 0.04}},
	{"id": "f_speed", "tree": "fire", "row": 1, "max": 3, "name": "火焰速度", "desc": "烈焰系冷却 −3%/级", "stats": {"cdr_fire": 0.03}},
	{"id": "f_ember", "tree": "fire", "row": 2, "max": 1, "name": "余烬", "desc": "里程碑:烈焰系击杀 25% 几率原地爆炸(死者最大生命 15%)", "flag": "ember"},
	{"id": "f_molten", "tree": "fire", "row": 3, "max": 3, "name": "熔火", "desc": "点燃伤害 +15%/级", "stats": {"ignite_dmg": 0.15}},
	{"id": "f_burst", "tree": "fire", "row": 3, "max": 3, "name": "爆裂", "desc": "爆炸半径 +5%/级", "stats": {"blast": 0.05}},
	{"id": "f_master", "tree": "fire", "row": 4, "max": 1, "name": "火焰掌控", "desc": "里程碑:烈焰系技能每第 5 次施放必暴击", "flag": "fire_master"},
	{"id": "f_lord", "tree": "fire", "row": 5, "max": 5, "name": "灰烬之主", "desc": "对首领伤害 +5%/级", "stats": {"boss_dmg": 0.05}},
	{"id": "f_ult", "tree": "fire", "row": 6, "max": 1, "name": "火成碎石", "desc": "终极:开局多带炎爆术;烈焰系击杀产生爆炸(死者最大生命 25%,每秒最多 3 次)", "flag": "ult_fire"},
	{"id": "i_chill", "tree": "frost", "row": 0, "max": 5, "name": "寒意", "desc": "霜华系伤害 +4%/级", "stats": {"dmg_frost": 0.04}},
	{"id": "i_long", "tree": "frost", "row": 0, "max": 5, "name": "冰封延展", "desc": "冻结与减速时长 +6%/级", "stats": {"cc_dur": 0.06}},
	{"id": "i_armor", "tree": "frost", "row": 1, "max": 3, "name": "冰甲", "desc": "减伤 +2%/级", "stats": {"armor": 0.02}},
	{"id": "i_shard", "tree": "frost", "row": 1, "max": 3, "name": "碎冰", "desc": "对冻结目标暴击率 +8%/级", "stats": {"crit_frozen": 0.08}},
	{"id": "i_wall", "tree": "frost", "row": 2, "max": 1, "name": "寒霜屏障", "desc": "里程碑:开局自带寒冰护盾", "flag": "start_barrier"},
	{"id": "i_bite", "tree": "frost", "row": 3, "max": 3, "name": "霜噬", "desc": "减速效果 +5%/级", "stats": {"slow": 0.05}},
	{"id": "i_glacier", "tree": "frost", "row": 3, "max": 3, "name": "冰川", "desc": "护盾吸收量 +8%/级", "stats": {"shield_amp": 0.08}},
	{"id": "i_heart", "tree": "frost", "row": 4, "max": 1, "name": "冰霜之心", "desc": "里程碑:被冻结的敌人受伤 +20%", "flag": "frost_heart"},
	{"id": "i_winter", "tree": "frost", "row": 5, "max": 5, "name": "永冬", "desc": "暴风雪与冰霜新星范围 +6%/级,技能持续时间 +6%/级", "stats": {"frost_area": 0.06, "dur": 0.06}},
	{"id": "i_ult", "tree": "frost", "row": 6, "max": 1, "name": "霜灵", "desc": "终极:开局用寒冰箭替代火球术;常驻霜灵发射寒冰箭;每 8 秒自动冰霜新星", "flag": "ult_frost"},
	{"id": "a_power", "tree": "arcane", "row": 0, "max": 5, "name": "奥能", "desc": "星辉系伤害 +4%/级", "stats": {"dmg_arcane": 0.04}},
	{"id": "a_wise", "tree": "arcane", "row": 0, "max": 5, "name": "奥术智慧", "desc": "经验 +3%/级", "stats": {"xp": 0.03}},
	{"id": "a_keen", "tree": "arcane", "row": 1, "max": 3, "name": "奥术敏锐", "desc": "幸运 +4%/级", "stats": {"luck": 0.04}},
	{"id": "a_flow", "tree": "arcane", "row": 1, "max": 3, "name": "法力涌流", "desc": "全部冷却 −2%/级", "stats": {"cdr": 0.02}},
	{"id": "a_hand", "tree": "arcane", "row": 2, "max": 1, "name": "开局之手", "desc": "里程碑:每局多 1 次免费重掷,首次升级 5 选一", "flag": "opening_hand"},
	{"id": "a_pull", "tree": "arcane", "row": 3, "max": 3, "name": "星辰启迪", "desc": "经验 +4%/级", "stats": {"xp": 0.04}},
	{"id": "a_twice", "tree": "arcane", "row": 3, "max": 3, "name": "双重施法", "desc": "技能重复施放几率 +3%/级", "stats": {"double": 0.03}},
	{"id": "a_haven", "tree": "arcane", "row": 4, "max": 1, "name": "星辉庇护", "desc": "里程碑:星泉回复 +30%,并必出现在第一次升级", "flag": "well_haven"},
	{"id": "a_warp", "tree": "arcane", "row": 5, "max": 5, "name": "时间扭曲", "desc": "闪现冷却 −6%/级", "stats": {"dash_cd": 0.06}},
	{"id": "a_ult", "tree": "arcane", "row": 6, "max": 1, "name": "奥术强化", "desc": "终极:开局用奥术飞弹替代火球术;重复施放几率 +20%,可连锁 3 次", "flag": "ult_arcane"},
]

static func talent(id: String) -> Dictionary:
	for t in TALENTS:
		if t.id == id:
			return t
	return {}

## 第 n 个天赋点(从 1 开始)需要的经验。
static func talent_cost(n: int) -> int:
	return 80 + 15 * (n - 1)

# ------------------------------------------------------------------ 存档装备
const KEEP_SLOTS := ["weapon", "head", "chest", "gloves", "legs", "boots"]
static var KEEP_SLOT_NAMES := {"weapon": "武器", "head": "头部", "chest": "胸甲", "gloves": "手套", "legs": "护腿", "boots": "靴子"}
## 主属性:白色 0 星的值;每星 +20%,品质倍率同技能卡。
const KEEP_MAIN := {"weapon": {"dmg": 0.055}, "head": {"crit": 0.016}, "chest": {"hp_pct": 0.078},
	"gloves": {"cdr": 0.019}, "legs": {"armor": 0.019}, "boots": {"speed": 0.019}}
const KEEP_AFFIXES := {"luck": 0.03, "xp": 0.04, "gold": 0.06, "pickup": 0.08, "regen": 0.001, "dash_cd": 0.04,
	"dmg_fire": 0.04, "dmg_frost": 0.04, "dmg_arcane": 0.04, "boss_dmg": 0.05}
## 橙色特效。
static var KEEP_SPECIALS := {
	"sp_reroll": "每局 +1 次免费重掷",
	"sp_gold": "每局开局 +50 金币",
	"sp_chest": "宝箱起价 −5",
}
const STAR_COST := [[10, 20, 30, 40, 300], [20, 40, 60, 80, 300], [30, 60, 90, 120, 300], [40, 80, 120, 160, 300], [60, 120, 180, 240, 300]]
const STAR_STEP := 0.20

static var SETS := {
	"mistwalker": {"name": "雾行者套", "map": 0,
		"t3": "金币 +25%、经验 +10%", "t3_stats": {"gold": 0.25, "xp": 0.10},
		"t6": "火球术 +1 发、爆炸半径 +30%", "t6x": "火球术 +2 发、爆炸半径 +45%"},
	"emberheart": {"name": "熔心套", "map": 1,
		"t3": "烈焰系伤害 +12%", "t3_stats": {"dmg_fire": 0.12},
		"t6": "点燃的敌人死亡时引爆(半径 80)", "t6x": "引爆半径 120,并点燃周围"},
	"frostoath": {"name": "霜誓套", "map": 2,
		"t3": "减伤 +8%、生命 +10%", "t3_stats": {"armor": 0.08, "hp_pct": 0.10},
		"t6": "每 10 秒自动冰霜新星", "t6x": "每 6 秒自动冰霜新星,冻结 +0.5 秒"},
}

static func keep_main(slot: String, q: int, stars: int) -> Dictionary:
	var out := {}
	for k in KEEP_MAIN[slot]:
		out[k] = KEEP_MAIN[slot][k] * SkillData.QUALITY_MULT[q] * (1.0 + STAR_STEP * stars)
	return out

## 一件存档装备的全部属性(主属性 + 词条)。
static func keep_stats(item: Dictionary) -> Dictionary:
	var out := keep_main(item.slot, int(item.q), int(item.get("stars", 0)))
	for a in item.get("affixes", []):
		out[a] = out.get(a, 0.0) + KEEP_AFFIXES[a] * SkillData.QUALITY_MULT[int(item.q)]
	return out

## 分解得到的雾晶。
static func salvage_value(item: Dictionary) -> int:
	var v := 10 * (int(item.q) + 1)
	for s in int(item.get("stars", 0)):
		v += int(STAR_COST[int(item.q)][s] * 0.5)
	return v

# ------------------------------------------------------------------ 成就
static var ACHIEVEMENTS := [
	{"id": "first_win", "name": "初次胜利", "desc": "任意地图打死终焉首领", "reward": "首次升级 4 选一"},
	{"id": "kills_1000", "name": "千人斩", "desc": "累计击杀 1000", "reward": "每局 +1 次免费重掷", "stat": "kills", "need": 1000},
	{"id": "chests_30", "name": "寻宝人", "desc": "累计开宝箱 30 个", "reward": "解锁放逐(每局 3 次)", "stat": "chests", "need": 30},
	{"id": "levels_200", "name": "取舍", "desc": "累计升级 100 次", "reward": "解锁跳过(不选卡换金币)", "stat": "levels", "need": 100},
	{"id": "lairs_20", "name": "巢穴猎手", "desc": "累计击杀巢穴首领 20 只", "reward": "宝箱起价 20 → 15", "stat": "lairs", "need": 20},
	{"id": "lucky", "name": "幸运星", "desc": "一局拿到 3 张橙卡", "reward": "幸运永久 +5%"},
	{"id": "endless_25", "name": "无尽 25", "desc": "无尽存活到 25:00", "reward": "天赋经验 +10%"},
	{"id": "endless_30", "name": "无尽 30", "desc": "无尽存活到 30:00", "reward": "雾晶 +20%"},
	{"id": "endless_40", "name": "无尽 40", "desc": "无尽存活到 40:00", "reward": "称号:兽潮不灭"},
	{"id": "hero_1", "name": "英雄征途 I", "desc": "任意地图通关英雄 I", "reward": "存档装备可升到 2 星"},
	{"id": "hero_2", "name": "英雄征途 II", "desc": "任意地图通关英雄 II", "reward": "存档装备可升到 3 星"},
	{"id": "hero_3", "name": "英雄征途 III", "desc": "任意地图通关英雄 III", "reward": "存档装备可升到 4 星"},
	{"id": "hero_4", "name": "英雄征途 IV", "desc": "任意地图通关英雄 IV", "reward": "存档装备可升到 5 星"},
	{"id": "hero_5", "name": "英雄征途 V", "desc": "任意地图通关英雄 V", "reward": "称号:兽潮英雄"},
	{"id": "collector", "name": "收藏家", "desc": "集齐一套 6 件", "reward": "套装图鉴点亮"},
]

class_name WorldData
extends RefCounted
## 地图、怪物、首领、难度与词缀(玩法文档 §4、§5、§13.2、§13.3、§13.7)。

const MAP_SIZE := 6000.0
const RUN_TIME := 480.0                  # 一局 8 分钟
const TIMED_AT := [120.0, 240.0, 360.0, 480.0]
const LAIR_DIST := 2000.0

## 六种行为(第 2、3 张图换皮换数值)。hp/dmg 是第 1 张图 0 秒时的基础值。
const BEHAVIORS := {
	"swarm": {"hp": 10.0, "speed": 70.0, "dmg": 3.0, "r": 14.0, "xp": 1, "from": 0.0, "weight": 10.0},
	"bat": {"hp": 6.0, "speed": 125.0, "dmg": 2.0, "r": 11.0, "xp": 1, "from": 30.0, "weight": 6.0},
	"golem": {"hp": 45.0, "speed": 50.0, "dmg": 6.0, "r": 22.0, "xp": 3, "from": 60.0, "weight": 3.0},
	"shroom": {"hp": 20.0, "speed": 60.0, "dmg": 4.5, "r": 15.0, "xp": 2, "from": 120.0, "weight": 1.0},
	"charger": {"hp": 30.0, "speed": 80.0, "dmg": 6.5, "r": 18.0, "xp": 2, "from": 180.0, "weight": 2.0},
	"assassin": {"hp": 22.0, "speed": 110.0, "dmg": 5.0, "r": 15.0, "xp": 2, "from": 270.0, "weight": 2.0},
}
const BEHAVIOR_ORDER := ["swarm", "bat", "golem", "shroom", "charger", "assassin"]

## 首领模板:hp 为普通难度第 1 张图的生命。
## 定时首领 timed 0..3 = 巨像 / 骑士 / 魔眼 / 终焉;巢穴 lair 0..3 = 树妖 / 巨蛙 / 双子 / 鸦后。
const TIMED_HP := [400.0, 1800.0, 4500.0, 14000.0]
const TIMED_DMG := [12.0, 15.0, 18.0, 22.0]
const TIMED_TEMPLATE := ["colossus", "knight", "eye", "final"]
const TIMED_GEAR := [0.60, 0.75, 0.90, 1.00]          # 局内装备三选一的几率
const TIMED_KEEP := [0.10, 0.15, 0.25, 0.50]          # 存档装备几率
const LAIR_HP := [1800.0, 5400.0, 6000.0, 18000.0]
const LAIR_DMG := [12.0, 16.0, 16.0, 22.0]
const LAIR_TEMPLATE := ["treant", "frog", "twins", "raven"]
const LAIR_LEVEL := [7, 13, 18, 24]
const LAIR_GOLD := [40, 70, 100, 140]
const LAIR_FLOOR_Q := [1, 2, 2, 3]
const LAIR_RESPAWN := 75.0

static var MAPS := [
	{"id": "mist", "name": "雾林废墟", "scale": 1.0, "ground": Color("4b5d4f"), "ground2": Color("506454"),
		"enemies": {"swarm": "雾灵", "bat": "雾蝠", "golem": "石躯傀儡", "shroom": "孢雾菇", "charger": "冲角兽", "assassin": "雾影刺客"},
		"timed": ["腐沼巨像", "寒骨骑士", "雾裂魔眼", "雾潮之主"],
		"lairs": ["腐根树妖", "熔岩巨蛙", "双子石像", "雾翼鸦后"],
		"tint": Color("a58cff"), "set": "mistwalker"},
	{"id": "ember", "name": "熔烬峡谷", "scale": 1.25, "ground": Color("5b4a42"), "ground2": Color("634f45"),
		"enemies": {"swarm": "火苗精", "bat": "灰烬蝠", "golem": "熔岩傀儡", "shroom": "硫磺菇", "charger": "熔角兽", "assassin": "灰烬刺客"},
		"timed": ["熔核魔像", "灰烬猎犬王", "炽翼女妖", "熔火领主"],
		"lairs": ["岩浆蠕虫", "火山巨蛙", "双生熔像", "烬羽凤凰"],
		"tint": Color("ff8a4a"), "set": "emberheart"},
	{"id": "frost", "name": "霜骨冰原", "scale": 1.5, "ground": Color("51606e"), "ground2": Color("586878"),
		"enemies": {"swarm": "冰魄", "bat": "雪蝠", "golem": "冰岩傀儡", "shroom": "霜菇", "charger": "冰角兽", "assassin": "雪影刺客"},
		"timed": ["冰牙狼王", "霜骨巨人", "冰晶魔眼", "永冬女王"],
		"lairs": ["雪原巨熊", "冰川巨蛙", "双子冰像", "霜翼鹰王"],
		"tint": Color("8fd8ff"), "set": "frostoath"},
]

## 难度 0 = 普通,1..5 = 英雄 I..V(§13.3)。
static var DIFFICULTY := [
	{"name": "普通", "hp": 1.0, "dmg": 1.0, "reward": 1.0},
	{"name": "英雄 I", "hp": 1.79, "dmg": 1.65, "reward": 1.3},
	{"name": "英雄 II", "hp": 1.97, "dmg": 1.77, "reward": 1.4},
	{"name": "英雄 III", "hp": 2.16, "dmg": 1.88, "reward": 1.5},
	{"name": "英雄 IV", "hp": 2.45, "dmg": 2.01, "reward": 1.6},
	{"name": "英雄 V", "hp": 2.72, "dmg": 2.16, "reward": 1.7},
]

static var AFFIXES := {
	"bolster": {"name": "激励", "desc": "普通怪死亡时,附近的怪生命与伤害 +8%(最多 5 层)"},
	"sanguine": {"name": "血池", "desc": "精英死亡留下血池,站在里面的怪每秒回复 5% 生命"},
	"explosive": {"name": "爆裂", "desc": "每 20 秒出现 3 颗爆裂球,4 秒后爆炸,只能被直接命中打掉"},
}
const AFFIX_ORDER := ["bolster", "sanguine", "explosive"]

## 按日期轮换的词缀(同一天所有局一样)。n = 0/1/2。
static func affixes_for(day: int, n: int) -> Array:
	var out: Array = []
	for i in n:
		out.append(AFFIX_ORDER[(day + i * 2) % AFFIX_ORDER.size()])
	return out

## 普通怪生命/伤害随时间的倍率(§4.3;机器人试玩后放缓:8 分钟生命约 ×10、伤害 ×3.7)。
static func hp_scale(t: float) -> float:
	return 1.0 + t / 110.0 + pow(t / 220.0, 2.0)

static func dmg_scale(t: float) -> float:
	return 1.0 + t / 180.0

## 刷怪时间底速(只/秒,§4.2)。
static func base_rate(t: float) -> float:
	# 机器人试玩后下调(文档原值 0.6→8 只/秒时怪越积越多):0:00 0.5 → 2:00 1.2 → 4:00 2.0 → 8:00 3.5,无尽每分钟 +0.5
	if t <= 120.0:
		return lerpf(0.5, 1.2, t / 120.0)
	if t <= 240.0:
		return lerpf(1.2, 2.0, (t - 120.0) / 120.0)
	if t <= RUN_TIME:
		return lerpf(2.0, 3.5, (t - 240.0) / 240.0)
	return 3.5 + (t - RUN_TIME) / 120.0

static func floor_count(t: float) -> int:
	return 8 + int(8.0 * t / 60.0)

## 经验曲线(§9):升到 L+1 级所需经验。
## 前几级和以前差不多快,之后按三次方变慢,20 级起每级再 ×1.15:8 分钟大约 25 级,
## 杀得特别多的流派也只多几级,不会滚到 40 级。
static func xp_need(level: int) -> int:
	return int(5.0 + 3.0 * level + 0.07 * level * level * level * pow(1.15, maxi(0, level - 20)))

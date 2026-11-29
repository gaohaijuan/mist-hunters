class_name Profile
extends RefCounted
## 存档:天赋、存档装备、雾晶、成就、累计统计、地图与难度进度(玩法文档 §6、§13)。
## 存在 user://mist_save.json;测试可传别的路径。

var path := "user://mist_save.json"
var data := {}

func _init(p := "") -> void:
	if p != "":
		path = p
	data = _fresh()

static func _fresh() -> Dictionary:
	return {"version": 1, "talent_xp": 0, "talent_points": 0, "talents": {}, "crystals": 0,
		"keep": [], "equipped": {}, "achievements": {}, "stats": {"kills": 0, "chests": 0, "levels": 0, "lairs": 0, "runs": 0},
		"maps": {}, "pity": {}, "final_done": {}, "best_endless": 0.0, "lang": "", "analytics": true, "age": ""}

## 改名前(雾境猎团 · Mistbound)的存档在引擎默认的 app_userdata 目录里,第一次启动时搬过来。
## Windows/macOS 是 Godot/,Linux 是 godot/。
const OLD_DIRS := ["Godot/app_userdata/雾境猎团 · Mistbound", "godot/app_userdata/雾境猎团 · Mistbound"]

func load_file() -> void:
	if not FileAccess.file_exists(path) and path == "user://mist_save.json":
		for d in OLD_DIRS:
			var old := OS.get_data_dir().path_join(d).path_join("mist_save.json")
			if FileAccess.file_exists(old):
				DirAccess.copy_absolute(old, ProjectSettings.globalize_path(path))
				break
	if not FileAccess.file_exists(path):
		return
	var v = JSON.parse_string(FileAccess.get_file_as_string(path))
	if v is Dictionary:
		var f := _fresh()
		for k in f:
			if v.has(k):
				f[k] = v[k]
		data = f

func save() -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data, "\t"))

# ------------------------------------------------------------------ 进度
func map_cleared(i: int) -> int:
	return int(data.maps.get(str(i), -1))

func map_unlocked(i: int) -> bool:
	return i == 0 or map_cleared(i - 1) >= 0

func diff_unlocked(i: int, d: int) -> bool:
	return map_unlocked(i) and (d == 0 or map_cleared(i) >= d - 1)

func has_ach(id: String) -> bool:
	return data.achievements.has(id)

# ------------------------------------------------------------------ 天赋
func points_spent() -> int:
	var n := 0
	for k in data.talents:
		n += int(data.talents[k])
	return n

func points_free() -> int:
	return int(data.talent_points) - points_spent()

func tree_points(tree: String) -> int:
	var n := 0
	for t in MetaData.TALENTS:
		if t.tree == tree:
			n += int(data.talents.get(t.id, 0))
	return n

func talent_level(id: String) -> int:
	return int(data.talents.get(id, 0))

func can_add_talent(id: String) -> bool:
	var t := MetaData.talent(id)
	if t.is_empty() or points_free() <= 0 or talent_level(id) >= int(t.max):
		return false
	return tree_points(t.tree) >= MetaData.TALENT_ROWS[int(t.row)]

func add_talent(id: String) -> bool:
	if not can_add_talent(id):
		return false
	data.talents[id] = talent_level(id) + 1
	return true

func reset_talents() -> void:
	data.talents = {}

## 下一点还差多少经验。
func talent_progress() -> Vector2i:
	var n := int(data.talent_points)
	if n >= MetaData.TALENT_MAX_POINTS:
		return Vector2i(0, 0)
	var spent := 0
	for i in n:
		spent += MetaData.talent_cost(i + 1)
	return Vector2i(int(data.talent_xp) - spent, MetaData.talent_cost(n + 1))

# ------------------------------------------------------------------ 存档装备
func star_cap() -> int:
	var won := false
	for k in data.maps:
		if int(data.maps[k]) >= 0:
			won = true
	if not won:
		return 0
	var n := 1
	for i in range(1, 5):
		if has_ach("hero_%d" % i):
			n = i + 1
	return n

func equip(idx: int) -> void:
	if idx < 0 or idx >= data.keep.size():
		return
	data.equipped[data.keep[idx].slot] = idx

func unequip(slot: String) -> void:
	data.equipped.erase(slot)

func equipped_items() -> Array:
	var out: Array = []
	for slot in data.equipped:
		var i := int(data.equipped[slot])
		if i >= 0 and i < data.keep.size():
			out.append(data.keep[i])
	return out

func star_cost(idx: int) -> int:
	var it: Dictionary = data.keep[idx]
	var s := int(it.get("stars", 0))
	if s >= 5:
		return -1
	return MetaData.STAR_COST[int(it.q)][s]

func star_up(idx: int) -> bool:
	var c := star_cost(idx)
	var it: Dictionary = data.keep[idx]
	if c < 0 or int(it.get("stars", 0)) >= star_cap() or int(data.crystals) < c:
		return false
	data.crystals = int(data.crystals) - c
	it["stars"] = int(it.get("stars", 0)) + 1
	return true

func salvage(idx: int) -> int:
	if idx < 0 or idx >= data.keep.size():
		return 0
	var v := MetaData.salvage_value(data.keep[idx])
	data.crystals = int(data.crystals) + v
	data.keep.remove_at(idx)
	var eq := {}
	for slot in data.equipped:
		var i := int(data.equipped[slot])
		if i == idx:
			continue
		eq[slot] = i - 1 if i > idx else i
	data.equipped = eq
	return v

## 套装件数:{set: [件数, 各件最低星]}(只算穿着的)。
func set_status() -> Dictionary:
	var out := {}
	for it in equipped_items():
		var s: String = it.get("set", "")
		if s == "":
			continue
		if not out.has(s):
			out[s] = [0, 5]
		out[s][0] += 1
		out[s][1] = mini(out[s][1], int(it.get("stars", 0)))
	return out

## 某套已收集过的部位(收集保护用)。
func owned_slots(set_id: String) -> Array:
	var out: Array = []
	for it in data.keep:
		if it.get("set", "") == set_id and not out.has(it.slot):
			out.append(it.slot)
	return out

# ------------------------------------------------------------------ 开局配置
func run_config(map_i: int, diff: int, seed := 0) -> Dictionary:
	var meta := {}
	var flags := {}
	for t in MetaData.TALENTS:
		var lv := talent_level(t.id)
		if lv <= 0:
			continue
		if t.has("flag"):
			flags[t.flag] = true
		for k in t.get("stats", {}):
			meta[k] = meta.get(k, 0.0) + t.stats[k] * lv
	var specials := {}
	for it in equipped_items():
		var ks := MetaData.keep_stats(it)
		for k in ks:
			meta[k] = meta.get(k, 0.0) + ks[k]
		if it.has("special"):
			specials[it.special] = specials.get(it.special, 0) + 1
	var sets := set_status()
	var set_flag := {"mistwalker": "set_mist", "emberheart": "set_ember", "frostoath": "set_frost"}
	for s in sets:
		var n: int = sets[s][0]
		var low: int = sets[s][1]
		if n >= 3 and low >= 1:
			for k in MetaData.SETS[s].t3_stats:
				meta[k] = meta.get(k, 0.0) + MetaData.SETS[s].t3_stats[k]
		if n >= 6 and low >= 3:
			flags[set_flag[s]] = 2 if low >= 5 else 1
	if has_ach("lucky"):
		meta["luck"] = meta.get("luck", 0.0) + 0.05
	if has_ach("endless_25"):
		meta["talent_xp"] = 0.10
	if has_ach("endless_30"):
		meta["crystal_bonus"] = 0.20
	if has_ach("first_win"):
		flags["first_win"] = true
	if has_ach("chests_30"):
		flags["banish"] = true
	if has_ach("levels_200"):
		flags["skip"] = true
	flags["extra_rerolls"] = (1 if has_ach("kills_1000") else 0) + int(specials.get("sp_reroll", 0))
	flags["chest_start"] = (15 if has_ach("lairs_20") else 20) - 5 * int(specials.get("sp_chest", 0))
	flags["start_gold"] = 50 * int(specials.get("sp_gold", 0))
	var set_id: String = WorldData.MAPS[map_i].set
	return {"map": map_i, "diff": diff, "seed": seed, "meta": meta, "flags": flags,
		"pity": int(data.pity.get(str(map_i), 0)), "owned": owned_slots(set_id),
		"final_done": data.final_done.get(str(map_i), false), "day": int(Time.get_unix_time_from_system() / 86400.0)}

# ------------------------------------------------------------------ 结算入账
## 激励广告的额外雾晶(结算页翻倍)。
func add_crystals(n: int) -> void:
	data.crystals = int(data.crystals) + maxi(0, n)

## 返回 {points: 新得天赋点, achievements: [新成就名]}。
func apply_results(r: Dictionary) -> Dictionary:
	var before := int(data.talent_points)
	data.talent_xp = int(data.talent_xp) + int(r.talent_xp)
	while int(data.talent_points) < MetaData.TALENT_MAX_POINTS:
		var p := talent_progress()
		if p.x >= p.y:
			data.talent_points = int(data.talent_points) + 1
		else:
			break
	data.crystals = int(data.crystals) + int(r.crystals)
	for it in r.keep:
		data.keep.append(it)
	var st: Dictionary = data.stats
	st.kills = int(st.kills) + int(r.kills)
	st.chests = int(st.chests) + int(r.chests)
	st.levels = int(st.levels) + int(r.levels_gained)
	st.lairs = int(st.lairs) + int(r.lairs)
	st.runs = int(st.runs) + 1
	var mk := str(r.map)
	data.pity[mk] = int(r.pity)
	if r.won:
		data.maps[mk] = maxi(map_cleared(int(r.map)), int(r.diff))
		data.final_done[mk] = true
	if r.endless:
		data.best_endless = maxf(float(data.best_endless), float(r.time))
	var new_ach: Array = []
	var check := func(id: String, ok: bool):
		if ok and not has_ach(id):
			data.achievements[id] = true
			for a in MetaData.ACHIEVEMENTS:
				if a.id == id:
					new_ach.append(a.name)
	check.call("first_win", r.won)
	for a in MetaData.ACHIEVEMENTS:
		if a.has("stat"):
			check.call(a.id, int(st[a.stat]) >= int(a.need))
	check.call("lucky", int(r.orange) >= 3)
	check.call("endless_25", r.endless and float(r.time) >= 1500.0)
	check.call("endless_30", r.endless and float(r.time) >= 1800.0)
	check.call("endless_40", r.endless and float(r.time) >= 2400.0)
	for d in range(1, 6):
		check.call("hero_%d" % d, r.won and int(r.diff) >= d)
	for s in MetaData.SETS:
		check.call("collector", owned_slots(s).size() >= 6)
	return {"points": int(data.talent_points) - before, "achievements": new_ach}

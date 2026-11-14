class_name UnitArt
extends RefCounted
## 战场单位的序列帧(tools/pack_units.gd 打的图集,assets/units/<模型>/<动作>.png + units.json)。
## 每张图 8 行 = 画面朝向 0..7(0 朝右,顺时针每格 45°,2 朝镜头),列 = 帧;脚底点在格内固定。

const DIR := "res://assets/units/"

static var _meta := {}
static var _tex := {}

static func meta() -> Dictionary:
	if _meta.is_empty() and FileAccess.file_exists(DIR + "units.json"):
		_meta = JSON.parse_string(FileAccess.get_file_as_string(DIR + "units.json"))
	return _meta

static func has(id: String, act := "") -> bool:
	var m := meta()
	return m.has(id) and (act == "" or m[id].has(act))

static func info(id: String, act: String) -> Dictionary:
	return meta()[id][act]

static func tex(id: String, act: String) -> Texture2D:
	var key := id + "/" + act
	if not _tex.has(key):
		_tex[key] = load(DIR + key + ".png")
	return _tex[key]

## 世界里的移动方向 → 画面朝向 0..7(地面纵向压扁 tilt)。
static func dir_of(v: Vector2, tilt: float) -> int:
	return posmod(roundi(atan2(v.y * tilt, v.x) / (PI / 4.0)), 8)

## 动作时长(秒)。
static func length(id: String, act: String) -> float:
	var a := info(id, act)
	return float(a.frames) / float(a.fps)

## 在 foot(屏幕坐标)画第 time 秒的帧;k 为额外缩放。返回画出的高度(屏幕像素),给血条等定位。
static func draw(ci: CanvasItem, id: String, act: String, d: int, time: float, foot: Vector2, k := 1.0, mod := Color.WHITE) -> float:
	var a := info(id, act)
	var n: int = a.frames
	var f := int(time * float(a.fps))
	f = posmod(f, n) if a.loop else clampi(f, 0, n - 1)
	var cell := Vector2(a.cell[0], a.cell[1])
	var s: float = float(a.scale) * k
	var pivot := Vector2(a.pivot[0], a.pivot[1])
	ci.draw_texture_rect_region(tex(id, act), Rect2(foot - pivot * s, cell * s), Rect2(Vector2(f, d) * cell, cell), mod)
	return pivot.y * s

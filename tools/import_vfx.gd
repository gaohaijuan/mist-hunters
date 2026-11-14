extends SceneTree
## 把黑底发光特效图(加法混合用)转成带透明度的贴图:alpha = 最亮通道,颜色除回去,
## 这样按普通混合叠上去接近“加法”效果,也不用单独的混合层。徽章(透明底)只缩小。
## 用法:godot --headless -s tools/import_vfx.gd -- <vfx 源目录> <徽章源目录>

const SMALL := ["ember", "spark", "snowflake", "ice_shard", "star", "fire_drop"]
const BIG := ["fire_ring", "frost_ring", "arcane_ring", "shockwave", "frost_ground", "blizzard_swirl",
	"magic_circle", "heal_well", "lava_pool", "fire_burst", "star_burst", "shield_bubble"]

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out := ProjectSettings.globalize_path("res://assets/vfx")
	DirAccess.make_dir_recursive_absolute(out)
	for nm in DirAccess.get_files_at(args[0]):
		if not nm.ends_with(".png"):
			continue
		var id := nm.get_basename()
		var im := Image.load_from_file(args[0].path_join(nm))
		im.convert(Image.FORMAT_RGBA8)
		var s := 128 if id in SMALL else (512 if id in BIG else 256)
		im.resize(s, s, Image.INTERPOLATE_LANCZOS)
		var data := im.get_data()
		for i in range(0, data.size(), 4):
			var a := maxi(data[i], maxi(data[i + 1], data[i + 2]))
			if a < 3:
				data[i] = 0
				data[i + 1] = 0
				data[i + 2] = 0
				data[i + 3] = 0
				continue
			for c in 3:
				data[i + c] = mini(255, data[i + c] * 255 / a)
			data[i + 3] = a
		im.set_data(s, s, false, Image.FORMAT_RGBA8, data)
		im.save_png(out.path_join(nm))
		var u := im.get_used_rect()
		print("%s %d used %s" % [id, s, u])
	var bout := ProjectSettings.globalize_path("res://assets/icons/badges")
	DirAccess.make_dir_recursive_absolute(bout)
	for nm in DirAccess.get_files_at(args[1]):
		if not nm.ends_with(".png"):
			continue
		var im := Image.load_from_file(args[1].path_join(nm))
		im.convert(Image.FORMAT_RGBA8)
		im.premultiply_alpha()
		im.resize(128, 128, Image.INTERPOLATE_LANCZOS)
		var data := im.get_data()
		for i in range(0, data.size(), 4):
			var a := data[i + 3]
			if a > 0 and a < 255:
				for c in 3:
					data[i + c] = mini(255, data[i + c] * 255 / a)
		im.set_data(128, 128, false, Image.FORMAT_RGBA8, data)
		im.save_png(bout.path_join(nm))
	quit()

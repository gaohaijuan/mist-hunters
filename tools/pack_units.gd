extends SceneTree
## 把 Blender 渲出的 1024 透明底序列帧(dir_<k>_<帧>.png,k=0..7 画面朝向)打成游戏用的图集。
## 用法:godot --headless -s tools/pack_units.gd -- <spec.json>
## spec:{"out": "res://assets/units", "models": {"<id>": {"ortho": 渲染正交宽(Blender 单位), "foot": [x, y] 脚底像素,
##        "height": 显示高度(世界像素,对应模型归一化高度 2.0), "tex_k": 贴图相对世界像素的倍数,
##        "actions": {"<动作>": {"dir": 帧目录, "step": 隔几帧取一帧, "drop_last": 循环去掉与首帧重复的末帧,
##                               "fps": 原始帧率, "loop": true/false}}}}}
## 每个动作一张图:8 行(朝向 0..7)× 帧数列;同一动作所有帧共用一个裁切框,脚底点在格子里位置固定。
## 结果写进 <out>/units.json:每个动作的格子尺寸、帧数、帧率、是否循环、脚底点(格内像素)与 scale(世界像素/贴图像素)。

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var spec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var out_dir: String = spec.out
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	var meta := {}
	for id in spec.models:
		var m: Dictionary = spec.models[id]
		# 源图 1024 像素 = ortho 个 Blender 单位;显示时 2.0 单位 = height 世界像素
		var k: float = float(m.height) / 2.0 * float(m.ortho) / 1024.0 * float(m.tex_k)
		var foot := Vector2(m.foot[0], m.foot[1])
		var acts := {}
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("%s/%s" % [out_dir, id]))
		for act in m.actions:
			var a: Dictionary = m.actions[act]
			var frames := _frames(a)
			var imgs: Array = []
			var box := Rect2i()
			for d in 8:
				var row: Array = []
				for f in frames[d]:
					var im := Image.load_from_file(f)
					im.convert(Image.FORMAT_RGBA8)
					var used := im.get_used_rect()
					if used.size.x > 0:
						box = used if box.size.x == 0 else box.merge(used)
					row.append(im)
				imgs.append(row)
			# 裁切框往外留 2 像素,缩放后取整
			box = box.grow(2).intersection(Rect2i(0, 0, 1024, 1024))
			var cw := maxi(1, int(ceil(box.size.x * k)))
			var ch := maxi(1, int(ceil(box.size.y * k)))
			var n: int = imgs[0].size()
			var sheet := Image.create(cw * n, ch * 8, false, Image.FORMAT_RGBA8)
			for d in 8:
				for i in n:
					var im: Image = imgs[d][i].get_region(box)
					# 先预乘再缩小,透明处的黑色不会混进边缘;缩完再除回去
					im.premultiply_alpha()
					im.resize(cw, ch, Image.INTERPOLATE_LANCZOS)
					_unpremultiply(im)
					sheet.blit_rect(im, Rect2i(0, 0, cw, ch), Vector2i(i * cw, d * ch))
			var path := "%s/%s/%s.png" % [out_dir, id, act]
			sheet.save_png(ProjectSettings.globalize_path(path))
			acts[act] = {"cell": [cw, ch], "frames": n, "fps": float(a.fps) / float(a.get("step", 1)),
				"loop": a.get("loop", true), "pivot": [(foot.x - box.position.x) * k, (foot.y - box.position.y) * k],
				"scale": 1.0 / float(m.tex_k)}
			print("%s/%s %dx%d cells %dx%d frames %d" % [id, act, cw * n, ch * 8, cw, ch, n])
		meta[id] = acts
	var f := FileAccess.open("%s/units.json" % out_dir, FileAccess.WRITE)
	f.store_string(JSON.stringify(meta, " "))
	quit()

## 每个朝向按帧号排好的文件列表(step 抽帧,drop_last 去掉循环末尾的重复帧)。
func _frames(a: Dictionary) -> Array:
	var names := DirAccess.get_files_at(a.dir)
	var out: Array = []
	for d in 8:
		var l: Array = []
		for nm in names:
			if (nm.begins_with("dir_%d_" % d) and nm.ends_with(".png")) or nm == "dir_%d.png" % d:
				l.append(nm)
		l.sort()
		if a.get("drop_last", false):
			l.pop_back()
		var picked: Array = []
		var step: int = a.get("step", 1)
		for i in range(0, l.size(), step):
			picked.append(a.dir.path_join(l[i]))
		out.append(picked)
	return out

func _unpremultiply(im: Image) -> void:
	var data := im.get_data()
	for i in range(0, data.size(), 4):
		var a := data[i + 3]
		if a > 0 and a < 255:
			for c in 3:
				data[i + c] = mini(255, data[i + c] * 255 / a)
	im.set_data(im.get_width(), im.get_height(), false, Image.FORMAT_RGBA8, data)

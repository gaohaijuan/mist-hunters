extends SceneTree
## 逐个加载全部脚本,报告解析错误(出错的脚本不会让本检查卡住)。

func _init() -> void:
	var bad := 0
	for dir in ["res://scripts/data", "res://scripts/sim", "res://scripts/meta", "res://scripts/ui", "res://tests"]:
		for f in DirAccess.get_files_at(dir):
			if f.ends_with(".gd") and f != "check.gd":
				var s = load(dir + "/" + f)
				if s == null or not s.can_instantiate():
					print("BAD ", dir, "/", f)
					bad += 1
	print("check done, bad=", bad)
	quit()

extends SceneTree
## 从 btn_back.png 里抠出金色箭头,存成单独图标 ico_back.png(只按颜色抠图,不画):
## 金色(红明显高于蓝)保留,按色差给边缘半透明,蓝底变透明。
## 用法:godot --headless -s tools/cut_back_icon.gd

func _init() -> void:
	var src := Image.load_from_file(ProjectSettings.globalize_path("res://assets/ui/menu/btn_back.png"))
	src.convert(Image.FORMAT_RGBA8)
	var im := src.get_region(Rect2i(38, 40, 64, 62))
	for y in im.get_height():
		for x in im.get_width():
			var c := im.get_pixel(x, y)
			c.a *= clampf((c.r - c.b - 0.15) / 0.3, 0.0, 1.0)
			im.set_pixel(x, y, c)
	var out := Image.create(96, 96, false, Image.FORMAT_RGBA8)
	out.blit_rect(im, Rect2i(Vector2i.ZERO, im.get_size()), Vector2i(16, 17))
	out.save_png(ProjectSettings.globalize_path("res://assets/ui/menu/ico_back.png"))
	quit()

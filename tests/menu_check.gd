extends SceneTree
## 无头:外围每一页在横屏与竖屏各搭一遍,逐个按下页面上的每个按钮(开战按钮只记一次),只看会不会报错。
## 用临时存档,带几件存档装备和天赋,覆盖穿脱、升星、分解、洗点、学习、切页签、切语言。

class FakeMain extends Node:
	var starts := 0
	func start_battle(_m: int, _d: int) -> void:
		starts += 1

var presses := 0

func _init() -> void:
	Lang.use("en")
	var path := "user://menu_check_save.json"
	var p := Profile.new(path)
	p.data.crystals = 5000
	p.data.talent_xp = 4000
	p.data.talent_points = 12
	p.data.maps = {"0": 2}
	for i in 8:
		p.data.keep.append({"slot": MetaData.KEEP_SLOTS[i % 6], "set": ["mistwalker", "emberheart", "frostoath"][i % 3], "q": i % 5, "stars": i % 3, "affixes": ["luck"]})
	p.data.equipped = {"weapon": 0, "head": 1}
	var fm := FakeMain.new()
	root.add_child(fm)
	var m := Menu.new()
	m.main = fm
	m.profile = p
	root.add_child(m)
	for sz in [Vector2(1280, 720), Vector2(720, 1600)]:
		m.size = sz
		for page in ["home", "settings", "maps", "talents", "armory", "ach"]:
			m.show_page(page)
			await process_frame
			# 每轮重新取按钮:按下后页面会重建
			for round in 30:
				var buttons := _buttons(m)
				if round >= buttons.size():
					break
				var b: Button = buttons[round]
				b.pressed.emit()
				presses += 1
				await process_frame
				if m.page != page:
					m.show_page(page)
					await process_frame
	print("menu_check presses=%d starts=%d lang=%s" % [presses, fm.starts, Lang.code])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	quit()

func _buttons(n: Node) -> Array:
	var out: Array = []
	for c in n.get_children():
		if c is Button:
			out.append(c)
		out.append_array(_buttons(c))
	return out

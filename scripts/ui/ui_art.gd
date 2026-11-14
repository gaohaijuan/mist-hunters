class_name UIArt
extends RefCounted
## 正式美术(horde-ui-slices-b / horde-icons / horde-logo-en)的摆放工具。
## 页面按效果图坐标(横屏 1920×1080、竖屏 1080×1920)摆在一块“画布”上,画布整体等比缩放进屏幕。
## 素材是显示尺寸的 2~4 倍:skin.json 记着每张的显示尺寸、主体外框(align)与九宫格边距(nine,按原图像素)。
## 摆放一律让主体外框对齐目标矩形,透明留边不参与定位。

const TEXT := Color("fff4dc")
const GOLD := Color("ffd76a")
const DIM := Color("c3c9d6")
const OUTLINE := Color(0.08, 0.05, 0.12, 0.95)

static var _meta := {}
static var _tex := {}

static func meta(path: String) -> Dictionary:
	if _meta.is_empty():
		var f := FileAccess.open("res://assets/ui/skin.json", FileAccess.READ)
		_meta = JSON.parse_string(f.get_as_text())
	return _meta.get(path, {})

static func tex(path: String) -> Texture2D:
	if not _tex.has(path):
		var full := path if path.begins_with("res://") else "res://assets/" + (path if path.begins_with("icons/") or path.begins_with("logo/") else "ui/" + path)
		_tex[path] = load(full)
	return _tex[path]

## 素材 path(相对 assets/ui,如 "menu/menu_btn.png";icons/、logo/ 开头则相对 assets)的主体放进 r。
## 九宫格素材按 r 拉伸;其余等比放进 r 并居中(stretch=true 时铺满 r)。
static func art(parent: Control, path: String, r: Rect2, stretch := false) -> Control:
	var t := tex(path)
	var m := meta(path)
	var sz := Vector2(t.get_width(), t.get_height())
	var al := Rect2(0, 0, sz.x, sz.y)
	if m.has("align"):
		al = Rect2(m.align[0], m.align[1], m.align[2], m.align[3])
	var c: Control
	if m.has("cells"):
		c = _cells(t, m, al, r)
	elif m.get("nine") != null:
		# 九宫格:整块放大 f 倍画再缩回。f 取两个方向里更紧的那个,
		# 这样一边正好是原图比例、另一边只拉中段,角上的装饰(箭头、图标位)不变形
		var f: float = maxf(al.size.x / r.size.x, al.size.y / r.size.y)
		var n := NinePatchRect.new()
		n.texture = t
		n.patch_margin_left = int(m.nine.left)
		n.patch_margin_top = int(m.nine.top)
		n.patch_margin_right = int(m.nine.right)
		n.patch_margin_bottom = int(m.nine.bottom)
		var pad_l := al.position.x
		var pad_t := al.position.y
		var pad_r := sz.x - al.end.x
		var pad_b := sz.y - al.end.y
		n.position = r.position - Vector2(pad_l, pad_t) / f
		n.size = r.size * f + Vector2(pad_l + pad_r, pad_t + pad_b)
		n.scale = Vector2.ONE / f
		c = n
	else:
		var tr := TextureRect.new()
		tr.texture = t
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_SCALE
		var s := Vector2(r.size.x / al.size.x, r.size.y / al.size.y)
		if not stretch:
			var k := minf(s.x, s.y)
			s = Vector2(k, k)
		var body := al.size * s
		var origin := r.position + (r.size - body) / 2.0
		tr.position = origin - al.position * s
		tr.size = sz * s
		c = tr
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)
	return c

## 三段九宫格(大面板、统计条):中段 fixed 时宽度不变(保住中央宝石),两侧按原宽比例分剩下的宽度。
static func _cells(t: Texture2D, m: Dictionary, al: Rect2, r: Rect2) -> Control:
	var sz := Vector2(t.get_width(), t.get_height())
	var f: float = maxf(al.size.x / r.size.x, al.size.y / r.size.y)
	var pad_l := al.position.x
	var pad_t := al.position.y
	var w_px := r.size.x * f + pad_l + (sz.x - al.end.x)
	var h_px := r.size.y * f + pad_t + (sz.y - al.end.y)
	var fixed := 0.0
	var flex := 0.0
	for cell in m.cells:
		if cell.fixed:
			fixed += float(cell.src[2])
		else:
			flex += float(cell.src[2])
	var holder := Control.new()
	holder.position = r.position - Vector2(pad_l, pad_t) / f
	holder.scale = Vector2.ONE / f
	var x := 0.0
	for cell in m.cells:
		var src := Rect2(cell.src[0], cell.src[1], cell.src[2], cell.src[3])
		var w: float = src.size.x if cell.fixed else (w_px - fixed) * src.size.x / flex
		var n := NinePatchRect.new()
		n.texture = t
		n.region_rect = src
		n.patch_margin_left = int(cell.nine.left)
		n.patch_margin_top = int(cell.nine.top)
		n.patch_margin_right = int(cell.nine.right)
		n.patch_margin_bottom = int(cell.nine.bottom)
		n.position = Vector2(x, 0)
		n.size = Vector2(w, h_px)
		n.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(n)
		x += w
	return holder

## 文字放进矩形 r:字号从 size 起往下缩到放得下(最小 min_size),带深色描边与阴影,与框体融为一体。
static func text(parent: Control, s: String, r: Rect2, size := 40, col := TEXT, align := HORIZONTAL_ALIGNMENT_CENTER, wrap := false, min_size := 18, outline := true) -> Label:
	var l := Label.new()
	# 先定换行/裁切再放字:否则 Label 会先按整行字宽把自己撑大
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	else:
		l.clip_text = true
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.text = Lang.check(s)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", OUTLINE if outline else Color(0, 0, 0, 0))
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55 if outline else 0.0))
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", 3)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fs := fit_size(l.text, r.size, size, min_size, wrap)
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_constant_override("outline_size", maxi(4, fs / 6) if outline else 0)
	l.position = r.position
	l.size = r.size
	parent.add_child(l)
	return l

static var _font: Font

## 项目字体下,从 size 起往下缩到放得进 box 的字号。
static func fit_size(s: String, box: Vector2, size: int, min_size: int, wrap: bool) -> int:
	if _font == null:
		_font = load(ProjectSettings.get_setting("gui/theme/custom_font"))
	var fs := size
	if wrap:
		while fs > min_size and _font.get_multiline_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, box.x, fs).y > box.y:
			fs -= 2
	else:
		while fs > min_size and _font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > box.x:
			fs -= 2
	return fs

## 项目字体下一行字的宽度。
static func text_width(s: String, size: int) -> float:
	if _font == null:
		_font = load(ProjectSettings.get_setting("gui/theme/custom_font"))
	return _font.get_string_size(Lang.check(s), HORIZONTAL_ALIGNMENT_LEFT, -1, size).x

## 透明点击区:按下时整组素材压暗一点,松开触发 cb。
static func hit(parent: Control, r: Rect2, cb: Callable, dim: Array = []) -> Button:
	var b := Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.position = r.position
	b.size = r.size
	for st in ["normal", "hover", "pressed", "disabled", "focus"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	b.button_down.connect(func():
		for d in dim:
			if is_instance_valid(d):
				d.modulate = Color(0.8, 0.8, 0.85))
	b.button_up.connect(func():
		for d in dim:
			if is_instance_valid(d):
				d.modulate = Color.WHITE)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b

## 带字按钮:框体 + 文字 + 点击区。disabled 时整组变灰、不响应。
static func button(parent: Control, path: String, r: Rect2, label: String, text_r: Rect2, cb: Callable, size := 40, disabled := false) -> Array:
	var a := art(parent, path, r)
	var nodes: Array = [a]
	if label != "":
		nodes.append(text(parent, label, text_r, size))
	if disabled:
		for n in nodes:
			n.modulate = Color(0.55, 0.55, 0.6)
	else:
		hit(parent, r, cb, nodes)
	return nodes

## 局外装备图标:keep/<套装>_<部位>.png(数据里 gloves/boots 对应图里的 hands/feet)
static func keep_icon(it: Dictionary) -> String:
	var slot: String = {"gloves": "hands", "boots": "feet"}.get(it.slot, it.slot)
	return "icons/keep/%s_%s.png" % [it.set, slot]

## 品质 0..4 → 框颜色后缀
static func q_suffix(q: int) -> String:
	return ["white", "green", "blue", "purple", "orange"][clampi(q, 0, 4)]

# ------------------------------------------------------------------ 每帧画的(战斗界面的条、图标)
static var _sb := {}

## 非九宫格素材:主体等比放进 r 居中,返回整张图应画的矩形。
static func fit_rect(path: String, r: Rect2) -> Rect2:
	var t := tex(path)
	var m := meta(path)
	var sz := Vector2(t.get_width(), t.get_height())
	var al := Rect2(0, 0, sz.x, sz.y)
	if m.has("align"):
		al = Rect2(m.align[0], m.align[1], m.align[2], m.align[3])
	var k := minf(r.size.x / al.size.x, r.size.y / al.size.y)
	var origin := r.position + (r.size - al.size * k) / 2.0
	return Rect2(origin - al.position * k, sz * k)

static func draw(ci: CanvasItem, path: String, r: Rect2, mod := Color.WHITE) -> void:
	ci.draw_texture_rect(tex(path), fit_rect(path, r), false, mod)

## 九宫格素材每帧画进 r(条的填充等):与 art() 同样的取比例办法。
static func draw_nine(ci: CanvasItem, path: String, r: Rect2, mod := Color.WHITE) -> void:
	if r.size.x <= 0.5 or r.size.y <= 0.5:
		return
	var t := tex(path)
	var m := meta(path)
	if not _sb.has(path):
		var sb := StyleBoxTexture.new()
		sb.texture = t
		sb.texture_margin_left = m.nine.left
		sb.texture_margin_top = m.nine.top
		sb.texture_margin_right = m.nine.right
		sb.texture_margin_bottom = m.nine.bottom
		_sb[path] = sb
	var sz := Vector2(t.get_width(), t.get_height())
	var al := Rect2(m.align[0], m.align[1], m.align[2], m.align[3])
	var f: float = maxf(al.size.x / r.size.x, al.size.y / r.size.y)
	# 太短时九宫格两端会重叠:按两端边距的最小宽度截住
	var min_w: float = float(m.nine.left + m.nine.right) / f - (al.position.x + sz.x - al.end.x) / f
	if r.size.x < min_w:
		r.size.x = min_w
	var pad := al.position
	var full := r.size * f + Vector2(pad.x + sz.x - al.end.x, pad.y + sz.y - al.end.y)
	ci.draw_set_transform(r.position - pad / f, 0.0, Vector2.ONE / f)
	_sb[path].modulate_color = mod
	ci.draw_style_box(_sb[path], Rect2(Vector2.ZERO, full))
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

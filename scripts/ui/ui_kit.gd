class_name UIKit
extends RefCounted
## 界面小工具:圆角面板、按钮、文字(占位风格:深底、亮边、圆角)。

const BG := Color(0.09, 0.11, 0.16, 0.94)
const EDGE := Color("6f7f99")
const GOLD := Color("ffd84a")
const TEXT := Color("eef2f8")
const DIM := Color("9aa6b8")

static func sb(bg: Color, border: Color, bw := 2, radius := 14) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	s.content_margin_left = 12
	s.content_margin_right = 12
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	return s

## 界面放大倍数:手机横屏(宽高比 ≥ 1.95,或移动端横屏)1.55,竖屏 1.15,其余 1。
## 配合最小字号 MIN_FONT,手机横屏正文 ≥ 屏宽 1.6%(mist-qa-1 Q05)。
## 调试可用 --ui-scale=N 覆盖。
const MIN_FONT := 17

static func ui_scale(vs: Vector2) -> float:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--ui-scale="):
			return maxf(0.5, float(a.get_slice("=", 1)))
	if vs.y > vs.x:
		return 1.15
	if vs.x / maxf(1.0, vs.y) >= 1.95 or OS.has_feature("mobile"):
		return 1.55
	return 1.0

static func button(text: String, size := 22, border := EDGE, min_size := Vector2(0, 52)) -> Button:
	var b := Button.new()
	b.text = Lang.check(text)
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = min_size
	b.add_theme_font_size_override("font_size", maxi(size, MIN_FONT))
	b.add_theme_stylebox_override("normal", sb(Color(0.16, 0.19, 0.26), border))
	b.add_theme_stylebox_override("hover", sb(Color(0.22, 0.26, 0.35), border.lightened(0.3)))
	b.add_theme_stylebox_override("pressed", sb(Color(0.12, 0.14, 0.2), border))
	b.add_theme_stylebox_override("disabled", sb(Color(0.12, 0.13, 0.16), Color(0.3, 0.32, 0.36)))
	b.add_theme_color_override("font_color", TEXT)
	b.add_theme_color_override("font_disabled_color", Color(0.45, 0.48, 0.52))
	return b

static func label(text: String, size := 20, col := TEXT, center := true) -> Label:
	var l := Label.new()
	l.text = Lang.check(text)
	l.add_theme_font_size_override("font_size", maxi(size, MIN_FONT))
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("outline_size", 4)
	if center:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l

static func panel(border := EDGE) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", sb(BG, border, 2, 18))
	return p

static func q_color(q: int) -> Color:
	return SkillData.QUALITY_COLORS[clampi(q, 0, 4)]

static func mmss(t: float) -> String:
	return "%d:%02d" % [int(t) / 60, int(t) % 60]

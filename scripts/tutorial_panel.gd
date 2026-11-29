extends Control
## 首次启动教程：3 页操作引导，完成/跳过都会发 finished

signal finished

const AppCfg = preload("res://scripts/app_config.gd")
const PANEL_SIZE := Vector2(1120, 660)
const BTN_SIZE := Vector2(220, 72)

const PAGES := [
	{
		"title": "选择与生成",
		"body": "按【退出键】呼出桌板\n用方向键选择表情或应用\n按【确认键】把它丢进屏幕",
	},
	{
		"title": "调节弹珠",
		"body": "方向键把焦点移到弹珠上\n长按【确认键】0.8 秒或按【菜单键】\n即可调节它的大小与速度",
	},
	{
		"title": "收放桌板",
		"body": "再次按【退出键】收起桌板\n弹珠会继续在屏幕上自由游走\n随时按【菜单键】继续调整",
	},
]

var _page := 0
var _title: Label
var _body: Label
var _indicator: Label
var _skip_btn: Button
var _next_btn: Button
var _style_normal: StyleBoxFlat
var _style_focus: StyleBoxFlat


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	hide()
	_build()


func is_open() -> bool:
	return visible


func open() -> void:
	_page = 0
	refresh()
	show()
	_next_btn.grab_focus()


func close() -> void:
	if not visible:
		return
	hide()


func set_focus_enabled(enabled: bool) -> void:
	var mode := Control.FOCUS_ALL if enabled else Control.FOCUS_NONE
	_skip_btn.focus_mode = mode
	_next_btn.focus_mode = mode


func refresh() -> void:
	var page: Dictionary = PAGES[clampi(_page, 0, PAGES.size() - 1)]
	_title.text = String(page["title"])
	_body.text = String(page["body"])
	_indicator.text = "%d / %d" % [_page + 1, PAGES.size()]
	_next_btn.get_node("CellLabel").text = "开始" if _page == PAGES.size() - 1 else "下一步"


func _on_next() -> void:
	if _page < PAGES.size() - 1:
		_page += 1
		refresh()
		if _page == PAGES.size() - 1:
			_next_btn.grab_focus()
		return
	finish()


func _on_skip() -> void:
	finish()


## 完成/跳过/返回键统一出口：标记已完成并通知 main
func finish() -> void:
	hide()
	AppCfg.set_tutorial_done(true, true)
	finished.emit()


func _build() -> void:
	_style_normal = StyleBoxFlat.new()
	_style_normal.bg_color = Color(0.16, 0.17, 0.2, 1.0)
	_style_normal.set_border_width_all(2)
	_style_normal.border_color = Color(0.42, 0.45, 0.5, 1.0)
	_style_normal.set_corner_radius_all(10)

	_style_focus = StyleBoxFlat.new()
	_style_focus.bg_color = Color(0.22, 0.24, 0.28, 1.0)
	_style_focus.set_border_width_all(3)
	_style_focus.border_color = Color(1.0, 0.84, 0.0, 1.0)
	_style_focus.set_corner_radius_all(10)

	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0, 0, 0, 0.82)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var panel := Panel.new()
	panel.name = "Panel"
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -PANEL_SIZE.x * 0.5
	panel.offset_top = -PANEL_SIZE.y * 0.5
	panel.offset_right = PANEL_SIZE.x * 0.5
	panel.offset_bottom = PANEL_SIZE.y * 0.5
	var ps := StyleBoxFlat.new()
	ps.bg_color = Color(0.1, 0.11, 0.14, 0.98)
	ps.set_border_width_all(2)
	ps.border_color = Color(0.55, 0.58, 0.65, 1.0)
	ps.set_corner_radius_all(10)
	panel.add_theme_stylebox_override("panel", ps)
	add_child(panel)

	var badge := _make_label("操作指南", 22, Color(1.0, 0.84, 0.0, 1.0))
	badge.name = "Badge"
	badge.set_anchors_preset(Control.PRESET_TOP_WIDE)
	badge.offset_top = 40.0
	badge.offset_bottom = 70.0
	panel.add_child(badge)

	_title = _make_label("", 52)
	_title.name = "Title"
	_title.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_title.offset_top = 84.0
	_title.offset_bottom = 154.0
	panel.add_child(_title)

	_body = _make_label("", 30, Color(0.82, 0.84, 0.9, 1.0))
	_body.name = "Body"
	_body.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_body.offset_top = 190.0
	_body.offset_bottom = 400.0
	_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_body.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	panel.add_child(_body)

	_indicator = _make_label("", 24, Color(0.65, 0.68, 0.74, 1.0))
	_indicator.name = "Indicator"
	_indicator.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_indicator.offset_top = 420.0
	_indicator.offset_bottom = 452.0
	panel.add_child(_indicator)

	var row := HBoxContainer.new()
	row.name = "Buttons"
	row.set_anchors_preset(Control.PRESET_CENTER)
	row.offset_left = -260.0
	row.offset_top = 170.0
	row.offset_right = 260.0
	row.offset_bottom = 170.0 + BTN_SIZE.y
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 60)
	panel.add_child(row)

	_skip_btn = _make_button("跳过", "SkipButton")
	_next_btn = _make_button("下一步", "NextButton")
	row.add_child(_skip_btn)
	row.add_child(_next_btn)

	_skip_btn.pressed.connect(_on_skip)
	_next_btn.pressed.connect(_on_next)
	_skip_btn.focus_neighbor_left = _skip_btn.get_path_to(_skip_btn)
	_skip_btn.focus_neighbor_right = _skip_btn.get_path_to(_next_btn)
	_next_btn.focus_neighbor_left = _next_btn.get_path_to(_skip_btn)
	_next_btn.focus_neighbor_right = _next_btn.get_path_to(_next_btn)


func _make_button(text: String, node_name: String) -> Button:
	var b := Button.new()
	b.name = node_name
	b.custom_minimum_size = BTN_SIZE
	b.focus_mode = Control.FOCUS_ALL
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	b.add_theme_stylebox_override("normal", _style_normal)
	b.add_theme_stylebox_override("hover", _style_normal)
	b.add_theme_stylebox_override("pressed", _style_focus)
	b.add_theme_stylebox_override("focus", _style_focus)
	var lbl := _make_label(text, 28)
	lbl.name = "CellLabel"
	lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_child(lbl)
	return b


func _make_label(text: String, size: int, color := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

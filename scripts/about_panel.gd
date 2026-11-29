extends Control
## 关于页：仅正式版（release）可进入，内容为只读信息展示

signal closed

const PANEL_SIZE := Vector2(900, 620)
const BTN_SIZE := Vector2(240, 72)

var _info: Label
var _close_btn: Button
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
	_info.text = _build_info()
	show()
	_close_btn.grab_focus()


func close() -> void:
	if not visible:
		return
	hide()
	closed.emit()


func _build_info() -> String:
	var version := String(ProjectSettings.get_setting("application/config/version", "0.0.0"))
	var build_type := "正式版" if OS.has_feature("release") else "测试版"
	var lines := [
		"应用名称：%s" % String(ProjectSettings.get_setting("application/config/name", "NoSignal_Emoji_Pinball")),
		"版本：v%s" % version,
		"构建类型：%s" % build_type,
		"游戏引擎：Godot %s" % String(Engine.get_version_info().get("string", "")),
		"系统版本：%s %s" % [OS.get_name(), OS.get_version()],
		"",
		"本应用仅在本机运行，不采集、不上传任何数据。",
		"已安装应用列表仅用于生成本地弹珠，不会离开设备。",
	]
	return "\n".join(lines)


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
	dim.color = Color(0, 0, 0, 0.78)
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
	ps.border_color = Color(1, 1, 1, 0.85)
	ps.set_corner_radius_all(8)
	panel.add_theme_stylebox_override("panel", ps)
	add_child(panel)

	var title := Label.new()
	title.name = "Title"
	title.text = "关于"
	title.set_anchors_preset(Control.PRESET_TOP_WIDE)
	title.offset_top = 36.0
	title.offset_bottom = 92.0
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 42)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(title)

	_info = Label.new()
	_info.name = "Info"
	_info.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_info.offset_left = 80.0
	_info.offset_right = -80.0
	_info.offset_top = 112.0
	_info.offset_bottom = 470.0
	_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_info.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.add_theme_font_size_override("font_size", 24)
	_info.add_theme_color_override("font_color", Color(0.82, 0.84, 0.9, 1.0))
	_info.add_theme_constant_override("line_spacing", 10)
	_info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(_info)

	_close_btn = Button.new()
	_close_btn.name = "CloseButton"
	_close_btn.custom_minimum_size = BTN_SIZE
	_close_btn.focus_mode = Control.FOCUS_ALL
	_close_btn.mouse_filter = Control.MOUSE_FILTER_STOP
	_close_btn.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_close_btn.offset_left = -BTN_SIZE.x * 0.5
	_close_btn.offset_right = BTN_SIZE.x * 0.5
	_close_btn.offset_top = -BTN_SIZE.y - 34.0
	_close_btn.offset_bottom = -34.0
	_close_btn.add_theme_stylebox_override("normal", _style_normal)
	_close_btn.add_theme_stylebox_override("hover", _style_normal)
	_close_btn.add_theme_stylebox_override("pressed", _style_focus)
	_close_btn.add_theme_stylebox_override("focus", _style_focus)
	var lbl := Label.new()
	lbl.name = "CellLabel"
	lbl.text = "关闭"
	lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 28)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_close_btn.add_child(lbl)
	_close_btn.pressed.connect(close)
	_close_btn.focus_neighbor_left = _close_btn.get_path_to(_close_btn)
	_close_btn.focus_neighbor_right = _close_btn.get_path_to(_close_btn)
	_close_btn.focus_neighbor_top = _close_btn.get_path_to(_close_btn)
	_close_btn.focus_neighbor_bottom = _close_btn.get_path_to(_close_btn)
	panel.add_child(_close_btn)

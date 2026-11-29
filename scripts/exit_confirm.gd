extends Control
## 阶段四：退出确认弹窗（纯代码绘制，无外部图片资源）
## 结构：全屏半透明遮罩（阻断下层点击）+ 居中面板（白边深底）+ 取消/退出 两按钮
## 焦点策略：默认落在「取消」；四方向互相指向，按键不会逃出弹窗（防焦点死锁）

signal confirmed
signal canceled

const PANEL_SIZE := Vector2(640, 300)
const BTN_SIZE := Vector2(220, 72)

var _cancel_btn: Button
var _confirm_btn: Button
var _open := false
var _style_btn_normal: StyleBoxFlat
var _style_btn_focus: StyleBoxFlat


func _ready() -> void:
	# 铺满视口（本节点直接挂在 CanvasLayer 下，锚点以视口为基准）
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	hide()
	_build()


func is_open() -> bool:
	return _open


func open() -> void:
	_open = true
	show()
	# 默认焦点「取消」，避免误按确认直接退出
	_cancel_btn.grab_focus()


## 取消/关闭：隐藏并广播 canceled（由 main 负责焦点归还）
func close() -> void:
	if not _open:
		return
	_open = false
	hide()
	canceled.emit()


func _build() -> void:
	# 按钮：14px 圆角（与设置页按钮、属性弹窗统一），半透明毛玻璃底
	_style_btn_normal = StyleBoxFlat.new()
	_style_btn_normal.bg_color = Color(0.15, 0.16, 0.20, 0.90)  # 略透毛玻璃底
	_style_btn_normal.set_border_width_all(1)
	_style_btn_normal.border_color = Color(1, 1, 1, 0.18)  # 柔边高光
	_style_btn_normal.set_corner_radius_all(14)
	_style_btn_normal.shadow_color = Color(0, 0, 0, 0.30)
	_style_btn_normal.shadow_size = 4
	_style_btn_normal.shadow_offset = Vector2(0, 2)

	_style_btn_focus = StyleBoxFlat.new()
	_style_btn_focus.bg_color = Color(0.22, 0.24, 0.28, 1.0)
	_style_btn_focus.set_border_width_all(3)
	_style_btn_focus.border_color = Color(1.0, 0.84, 0.0, 1.0)  # 黄色焦点环
	_style_btn_focus.set_corner_radius_all(14)  # 与按钮外形完全一致的圆角

	# 遮罩：全屏半透明黑（玻璃下方暗化，防止看清底）
	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.02, 0.03, 0.35)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	# 面板：玻璃质感（半透明深底 + 大圆角 + 柔边 + 软投影）
	var panel := Panel.new()
	panel.name = "Panel"
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -PANEL_SIZE.x * 0.5
	panel.offset_top = -PANEL_SIZE.y * 0.5
	panel.offset_right = PANEL_SIZE.x * 0.5
	panel.offset_bottom = PANEL_SIZE.y * 0.5
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.03, 0.04, 0.05, 0.50)
	panel_style.border_width_left = 1
	panel_style.border_width_top = 1
	panel_style.border_width_right = 1
	panel_style.border_width_bottom = 1
	panel_style.border_color = Color(1, 1, 1, 0.22)  # 柔边高光
	panel_style.set_corner_radius_all(18)  # 大圆角（与桌板/属性弹窗统一玻璃风格）
	panel_style.shadow_color = Color(0, 0, 0, 0.45)
	panel_style.shadow_size = 12
	panel_style.shadow_offset = Vector2(0, 4)
	panel.add_theme_stylebox_override("panel", panel_style)
	add_child(panel)

	# 标题
	var title := _make_label("确认退出软件？", 40)
	title.name = "Title"
	title.set_anchors_preset(Control.PRESET_TOP_WIDE)
	title.offset_top = 52.0
	title.offset_bottom = 110.0
	panel.add_child(title)

	# 副标题
	var hint := _make_label("退出后所有游走物体将被清空", 24, Color(0.7, 0.72, 0.78, 1.0))
	hint.name = "Hint"
	hint.set_anchors_preset(Control.PRESET_TOP_WIDE)
	hint.offset_top = 122.0
	hint.offset_bottom = 160.0
	panel.add_child(hint)

	# 按钮行
	var row := HBoxContainer.new()
	row.name = "Buttons"
	row.set_anchors_preset(Control.PRESET_CENTER)
	row.offset_left = -260.0
	row.offset_top = 40.0
	row.offset_right = 260.0
	row.offset_bottom = 40.0 + BTN_SIZE.y
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 60)
	panel.add_child(row)

	_cancel_btn = _make_button("取消", "CancelButton")
	_confirm_btn = _make_button("退出", "ConfirmButton")
	row.add_child(_cancel_btn)
	row.add_child(_confirm_btn)

	_cancel_btn.pressed.connect(close)
	_confirm_btn.pressed.connect(_on_confirm)

	# 四方向互相指向，焦点不会逃出弹窗（开发书 §14：模态焦点隔离）
	for pair in [[_cancel_btn, _confirm_btn], [_confirm_btn, _cancel_btn]]:
		var from: Button = pair[0]
		var to: Button = pair[1]
		from.focus_neighbor_left = from.get_path_to(to)
		from.focus_neighbor_right = from.get_path_to(to)
		from.focus_neighbor_top = from.get_path_to(to)
		from.focus_neighbor_bottom = from.get_path_to(to)


func _on_confirm() -> void:
	_open = false
	hide()
	confirmed.emit()


## 文字由独立 Label 承载：规避 Android 上 Button font_color 主题覆盖失效的问题
func _make_button(text: String, node_name: String) -> Button:
	var b := Button.new()
	b.name = node_name
	b.custom_minimum_size = BTN_SIZE
	b.focus_mode = Control.FOCUS_ALL
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	b.add_theme_stylebox_override("normal", _style_btn_normal)
	b.add_theme_stylebox_override("hover", _style_btn_normal)
	b.add_theme_stylebox_override("pressed", _style_btn_focus)
	b.add_theme_stylebox_override("focus", _style_btn_focus)
	var lbl := _make_label(text, 32)
	lbl.name = "CellLabel"
	lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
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

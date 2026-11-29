extends Control
## 通用确认弹窗（带可选倒计时）：
## 全屏遮罩 + 居中面板 + 取消/确认；倒计时归零自动按“取消”处理（用于分辨率回退）。
## 文字由 Label 子节点承载，规避 Android 上 Button font_color 覆盖失效的问题。

signal confirmed
signal canceled

const PANEL_SIZE := Vector2(780, 360)
const BTN_SIZE := Vector2(240, 76)

var _title_label: Label
var _message_label: Label
var _count_label: Label
var _cancel_btn: Button
var _confirm_btn: Button
var _open := false
var _countdown_left := 0.0
var _countdown_total := 0.0
var _style_normal: StyleBoxFlat
var _style_focus: StyleBoxFlat


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	hide()
	_build()


func is_open() -> bool:
	return _open


func open(title: String, message: String, confirm_text: String = "确认", cancel_text: String = "取消", countdown_sec: float = 0.0) -> void:
	_title_label.text = title
	_message_label.text = message
	_confirm_btn.get_node("CellLabel").text = confirm_text
	_cancel_btn.get_node("CellLabel").text = cancel_text
	_countdown_total = countdown_sec
	_countdown_left = countdown_sec
	_count_label.visible = countdown_sec > 0.0
	_update_count_label()
	_open = true
	show()
	# 焦点默认落在「取消」，任何误触都不会造成不可逆操作
	_cancel_btn.grab_focus()


## 取消/关闭：隐藏并广播 canceled（由调用方决定是否回退）
func close() -> void:
	if not _open:
		return
	_open = false
	hide()
	canceled.emit()


func set_countdown_left(value: float) -> void:
	_countdown_left = value
	_update_count_label()


func get_countdown_left() -> float:
	return _countdown_left


func _process(delta: float) -> void:
	if not _open or _countdown_total <= 0.0:
		return
	_countdown_left -= delta
	_update_count_label()
	if _countdown_left <= 0.0:
		close()


func _update_count_label() -> void:
	if _countdown_total <= 0.0:
		_count_label.text = ""
		return
	_count_label.text = "%d 秒后自动回退" % int(ceilf(maxf(_countdown_left, 0.0)))


func _on_confirm() -> void:
	if not _open:
		return
	_open = false
	hide()
	confirmed.emit()


func _build() -> void:
	_style_normal = StyleBoxFlat.new()
	_style_normal.bg_color = Color(0.16, 0.17, 0.2, 1.0)
	_style_normal.set_border_width_all(2)
	_style_normal.border_color = Color(0.45, 0.47, 0.52, 1.0)

	_style_focus = StyleBoxFlat.new()
	_style_focus.bg_color = Color(0.22, 0.24, 0.28, 1.0)
	_style_focus.set_border_width_all(3)
	_style_focus.border_color = Color(1.0, 0.84, 0.0, 1.0)

	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0, 0, 0, 0.7)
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

	_title_label = _make_label("", 38)
	_title_label.name = "Title"
	_title_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_title_label.offset_top = 48.0
	_title_label.offset_bottom = 100.0
	panel.add_child(_title_label)

	_message_label = _make_label("", 24, Color(0.72, 0.74, 0.8, 1.0))
	_message_label.name = "Message"
	_message_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_message_label.offset_top = 112.0
	_message_label.offset_bottom = 148.0
	panel.add_child(_message_label)

	_count_label = _make_label("", 26, Color(1.0, 0.84, 0.0, 1.0))
	_count_label.name = "Countdown"
	_count_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_count_label.offset_top = 158.0
	_count_label.offset_bottom = 194.0
	_count_label.visible = false
	panel.add_child(_count_label)

	var row := HBoxContainer.new()
	row.name = "Buttons"
	row.set_anchors_preset(Control.PRESET_CENTER)
	row.offset_left = -270.0
	row.offset_top = 60.0
	row.offset_right = 270.0
	row.offset_bottom = 60.0 + BTN_SIZE.y
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 60)
	panel.add_child(row)

	_cancel_btn = _make_button("取消", "CancelButton")
	_confirm_btn = _make_button("确认", "ConfirmButton")
	row.add_child(_cancel_btn)
	row.add_child(_confirm_btn)

	_cancel_btn.pressed.connect(close)
	_confirm_btn.pressed.connect(_on_confirm)

	for pair in [[_cancel_btn, _confirm_btn], [_confirm_btn, _cancel_btn]]:
		var from: Button = pair[0]
		var to: Button = pair[1]
		from.focus_neighbor_left = from.get_path_to(to)
		from.focus_neighbor_right = from.get_path_to(to)
		from.focus_neighbor_top = from.get_path_to(to)
		from.focus_neighbor_bottom = from.get_path_to(to)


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
	var lbl := _make_label(text, 32)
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

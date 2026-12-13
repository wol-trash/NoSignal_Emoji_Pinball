extends Control
## 设置中心：清空弹珠 / 游戏分辨率 / 重播教程 / 关于
## 沿用 exit_confirm 的模态范式：遮罩 + 居中面板 + Label 承载按钮文字 + 焦点闭环。

signal closed
signal clear_balls_requested
signal resolution_requested
signal tutorial_requested
signal tutorial_reset_requested
signal about_requested

const AppCfg = preload("res://scripts/app_config.gd")
const PANEL_SIZE := Vector2(880, 660)
const BTN_SIZE := Vector2(600, 76)
const ROW_GAP := 16

var _title: Label
var _rows: Array = []  # [{key, btn}]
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
	refresh()
	show()
	_focus_first()


func close() -> void:
	if not visible:
		return
	hide()
	closed.emit()


## 动态刷新：分辨率文案、正式版才显示的关于
func refresh() -> void:
	_set_row_text("clear", "清空所有弹珠")
	_set_row_text("resolution", "游戏分辨率：%s" % AppCfg.resolution_label(AppCfg.get_resolution_index()))
	_set_row_text("tutorial", "重新播放操作教程")
	# 重置行同时作为状态指示：已完成时显示「已关闭」，重置后提示下次启动弹
	_set_row_text("tutorial_reset", "教程提示：%s" % (
		"已关闭，点击恢复" if AppCfg.is_tutorial_done() else "下次启动自动弹出"
	))
	_set_row_text("about", "关于")
	# 关于页只在正式版（release）构建中显示，测试版隐藏
	_set_row_visible("about", OS.has_feature("release"))
	_apply_focus_chain()


func set_focus_enabled(enabled: bool) -> void:
	var mode := Control.FOCUS_ALL if enabled else Control.FOCUS_NONE
	for row in _rows:
		row.btn.focus_mode = mode
	if not enabled:
		var focus_owner := get_viewport().gui_get_focus_owner()
		if focus_owner != null and is_ancestor_of(focus_owner):
			focus_owner.release_focus()


func _focus_first() -> void:
	for row in _rows:
		if row.btn.visible:
			row.btn.grab_focus()
			return


## 子面板关闭回到设置中心时，把焦点精确还给对应行
func focus_row(key: String) -> void:
	for row in _rows:
		if row.key == key and row.btn.visible:
			row.btn.grab_focus()
			return
	_focus_first()


func _set_row_text(key: String, text: String) -> void:
	for row in _rows:
		if row.key == key:
			row.btn.get_node("CellLabel").text = text
			return


func _set_row_visible(key: String, visible_flag: bool) -> void:
	for row in _rows:
		if row.key == key:
			row.btn.visible = visible_flag
			return


func _visible_rows() -> Array:
	var out: Array = []
	for row in _rows:
		if row.btn.visible:
			out.append(row)
	return out


func _apply_focus_chain() -> void:
	var rows := _visible_rows()
	for i in rows.size():
		var b: Button = rows[i].btn
		var up: int = (i - 1 + rows.size()) % rows.size()
		var down: int = (i + 1) % rows.size()
		b.focus_neighbor_top = b.get_path_to(rows[up].btn)
		b.focus_neighbor_bottom = b.get_path_to(rows[down].btn)
		b.focus_neighbor_left = b.get_path_to(b)
		b.focus_neighbor_right = b.get_path_to(b)


func _on_row_pressed(key: String) -> void:
	match key:
		"clear":
			clear_balls_requested.emit()
		"resolution":
			resolution_requested.emit()
		"tutorial":
			tutorial_requested.emit()
		"tutorial_reset":
			tutorial_reset_requested.emit()
		"about":
			about_requested.emit()


func _build() -> void:
	# 按钮样式：半透明玻璃底 + 大圆角 + 柔边高光
	_style_normal = StyleBoxFlat.new()
	_style_normal.bg_color = Color(0.15, 0.16, 0.20, 0.82)  # 半透明（透出下方暗化遮罩）
	_style_normal.set_border_width_all(1)
	_style_normal.border_color = Color(1, 1, 1, 0.18)  # 柔边高光
	_style_normal.set_corner_radius_all(14)
	_style_normal.shadow_color = Color(0, 0, 0, 0.30)
	_style_normal.shadow_size = 6
	_style_normal.shadow_offset = Vector2(0, 2)

	_style_focus = StyleBoxFlat.new()
	_style_focus.bg_color = Color(0.22, 0.24, 0.28, 0.95)
	_style_focus.set_border_width_all(3)
	_style_focus.border_color = Color(1.0, 0.84, 0.0, 1.0)  # 黄色焦点环
	_style_focus.set_corner_radius_all(14)

	# 遮罩：全屏半透明黑（玻璃下方强暗化）
	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.02, 0.03, 0.38)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	# 面板：毛玻璃质感（半透明深底 + 大圆角 + 柔边高光 + 软投影）
	var panel := Panel.new()
	panel.name = "Panel"
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -PANEL_SIZE.x * 0.5
	panel.offset_top = -PANEL_SIZE.y * 0.5
	panel.offset_right = PANEL_SIZE.x * 0.5
	panel.offset_bottom = PANEL_SIZE.y * 0.5
	var ps := StyleBoxFlat.new()
	ps.bg_color = Color(0.03, 0.04, 0.05, 0.50)
	ps.set_border_width_all(1)
	ps.border_color = Color(1, 1, 1, 0.22)  # 柔边高光
	ps.set_corner_radius_all(20)  # 大圆角
	ps.shadow_color = Color(0, 0, 0, 0.50)
	ps.shadow_size = 16
	ps.shadow_offset = Vector2(0, 6)
	panel.add_theme_stylebox_override("panel", ps)
	add_child(panel)

	_title = _make_label("设置", 42)
	_title.name = "Title"
	_title.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_title.offset_top = 34.0
	_title.offset_bottom = 92.0
	panel.add_child(_title)

	var box := VBoxContainer.new()
	box.name = "Options"
	box.set_anchors_preset(Control.PRESET_TOP_WIDE)
	box.offset_left = (PANEL_SIZE.x - BTN_SIZE.x) * 0.5
	box.offset_right = -(PANEL_SIZE.x - BTN_SIZE.x) * 0.5
	box.offset_top = 112.0
	box.offset_bottom = 112.0 + (BTN_SIZE.y + ROW_GAP) * 5.0  # 删 home 后 5 行
	box.add_theme_constant_override("separation", ROW_GAP)
	panel.add_child(box)

	for key in ["clear", "resolution", "tutorial", "tutorial_reset", "about"]:
		var b := _make_button("", "Row_" + key)
		box.add_child(b)
		_rows.append({"key": key, "btn": b})
		b.pressed.connect(_on_row_pressed.bind(key))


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

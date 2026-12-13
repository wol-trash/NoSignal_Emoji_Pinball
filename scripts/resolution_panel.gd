extends Control
## 分辨率选择面板：三档（720p / 900p / 1080p）
## 选中即预览（只改 content_scale_size），并弹出 10 秒倒计时确认；
## 超时 / 取消 → 回退到调节前的档位。

signal closed

const AppCfg = preload("res://scripts/app_config.gd")
const PANEL_SIZE := Vector2(900, 560)
const BTN_SIZE := Vector2(560, 84)
const CONFIRM_SEC := 10.0

var _buttons: Array = []
var _title: Label
var _hint: Label
var _pending_idx := -1
var _prev_idx := 0
var _confirm: Control = null
var _style_normal: StyleBoxFlat
var _style_focus: StyleBoxFlat


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	hide()
	_build()


func setup(confirm_dialog: Control) -> void:
	_confirm = confirm_dialog
	if _confirm == null:
		return
	if not _confirm.confirmed.is_connected(_on_confirm_ok):
		_confirm.confirmed.connect(_on_confirm_ok)
	if not _confirm.canceled.is_connected(_on_confirm_cancel):
		_confirm.canceled.connect(_on_confirm_cancel)


func is_open() -> bool:
	return visible


func open() -> void:
	_pending_idx = -1
	show()
	refresh()
	_focus_current()


func close() -> void:
	if not visible:
		return
	hide()
	# 关闭时若仍有未决选择，视为回退，避免分辨率停在未确认状态
	if _pending_idx >= 0:
		_revert()
	closed.emit()


func refresh() -> void:
	var cur := AppCfg.get_resolution_index()
	for i in _buttons.size():
		var b: Button = _buttons[i]
		var lbl: Label = b.get_node("CellLabel")
		var mark := "● " if i == cur else "○ "
		lbl.text = "%s%s" % [mark, _option_text(i)]


func _option_text(idx: int) -> String:
	var sz := AppCfg.resolution_size(idx)
	return "%s   %d × %d" % [AppCfg.resolution_label(idx), int(sz.x), int(sz.y)]


func set_focus_enabled(enabled: bool) -> void:
	var mode := Control.FOCUS_ALL if enabled else Control.FOCUS_NONE
	for b in _buttons:
		b.focus_mode = mode
	if not enabled:
		var focus_owner := get_viewport().gui_get_focus_owner()
		if focus_owner != null and is_ancestor_of(focus_owner):
			focus_owner.release_focus()


func _focus_current() -> void:
	var idx := clampi(AppCfg.get_resolution_index(), 0, _buttons.size() - 1)
	_buttons[idx].grab_focus()


func _on_choice(idx: int) -> void:
	if _pending_idx >= 0:
		return
	_prev_idx = AppCfg.get_resolution_index()
	if idx == _prev_idx:
		return
	_pending_idx = idx
	AppCfg.apply_resolution(idx)  # 实时预览：只影响本游戏渲染
	set_focus_enabled(false)
	if _confirm != null:
		_confirm.open(
			"应用 %s 分辨率？" % AppCfg.resolution_label(idx),
			"仅改变游戏内部渲染，不影响电视系统设置",
			"确认",
			"回退",
			CONFIRM_SEC
		)
	else:
		_on_confirm_ok()


func _on_confirm_ok() -> void:
	if _pending_idx < 0:
		return
	AppCfg.set_resolution_index(_pending_idx, true)
	_pending_idx = -1
	set_focus_enabled(true)
	refresh()
	_focus_current()


func _on_confirm_cancel() -> void:
	if _pending_idx < 0:
		return
	_revert()


func _revert() -> void:
	AppCfg.apply_resolution(_prev_idx)
	_pending_idx = -1
	set_focus_enabled(true)
	refresh()
	_focus_current()


func _build() -> void:
	_style_normal = StyleBoxFlat.new()
	_style_normal.bg_color = Color(0.16, 0.17, 0.2, 1.0)
	_style_normal.set_border_width_all(2)
	_style_normal.border_color = Color(0.45, 0.47, 0.52, 1.0)
	_style_normal.set_corner_radius_all(10)

	_style_focus = StyleBoxFlat.new()
	_style_focus.bg_color = Color(0.22, 0.24, 0.28, 1.0)
	_style_focus.set_border_width_all(3)
	_style_focus.border_color = Color(1.0, 0.84, 0.0, 1.0)
	_style_focus.set_corner_radius_all(10)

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

	_title = _make_label("游戏分辨率", 40)
	_title.name = "Title"
	_title.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_title.offset_top = 42.0
	_title.offset_bottom = 96.0
	panel.add_child(_title)

	_hint = _make_label("仅影响本游戏渲染，不修改电视系统分辨率", 22, Color(0.7, 0.72, 0.78, 1.0))
	_hint.name = "Hint"
	_hint.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_hint.offset_top = 100.0
	_hint.offset_bottom = 134.0
	panel.add_child(_hint)

	var box := VBoxContainer.new()
	box.name = "Options"
	box.set_anchors_preset(Control.PRESET_TOP_WIDE)
	box.offset_left = (PANEL_SIZE.x - BTN_SIZE.x) * 0.5
	box.offset_right = -(PANEL_SIZE.x - BTN_SIZE.x) * 0.5
	box.offset_top = 156.0
	box.offset_bottom = 156.0 + BTN_SIZE.y * 3.0 + 40.0
	box.add_theme_constant_override("separation", 18)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(box)

	for i in AppCfg.RESOLUTIONS.size():
		var b := _make_button(_option_text(i), "Res%d" % i)
		box.add_child(b)
		_buttons.append(b)
		b.pressed.connect(_on_choice.bind(i))
	# 焦点邻居需要全部按钮创建完成后统一映射（上下闭环，左右不逃出面板）
	for i in _buttons.size():
		var b: Button = _buttons[i]
		var up: int = (i - 1 + _buttons.size()) % _buttons.size()
		var down: int = (i + 1) % _buttons.size()
		b.focus_neighbor_top = b.get_path_to(_buttons[up])
		b.focus_neighbor_bottom = b.get_path_to(_buttons[down])
		b.focus_neighbor_left = b.get_path_to(b)
		b.focus_neighbor_right = b.get_path_to(b)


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

extends Control
## 物体属性弹窗（纯代码绘制）
## 模式一 ball：游玩态长按确认 / 单点菜单，绑定已生成弹珠实时调节（保留旧能力）
## 模式二 item：桌板内长按确认≥1 秒 / 单点菜单，绑定列表条目做“生成前预设”
##   - 弹窗紧贴被选中目标（条目或弹珠）的侧面弹出，绝不遮挡目标本身；
##   - 右侧放不下则翻到左侧；左右都放不下时改到目标上方/下方；
##   - item 模式不显示遮罩、不关闭桌板；ball 模式保留遮罩；
##   - 参数按 item_id 缓存在 main 的字典里，之后生成该条目时套用。

signal closed

const BASE_SIZE := Vector2(520, 232)

const SIZE_MIN := 0.5
const SIZE_MAX := 3.0
const SIZE_STEP := 0.25
const SPEED_MIN := 60.0
const SPEED_MAX := 400.0
const SPEED_STEP := 15.0

var target: Node2D = null

var _mode := "ball"
var _store: Dictionary = {}
var _item_key := ""
var _scale := 1.0

var _open := false
var _size_value := 1.0
var _speed_value := 120.0

var _dim: ColorRect
var _panel: Panel
var _size_label: Label
var _speed_label: Label
var _size_minus: Button
var _size_plus: Button
var _speed_minus: Button
var _speed_plus: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	hide()

	_dim = ColorRect.new()
	_dim.name = "Dim"
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.color = Color(0, 0, 0, 0.6)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_dim)

	_panel = Panel.new()
	_panel.name = "Panel"
	add_child(_panel)


func is_open() -> bool:
	return _open


## 游玩态：绑定单个弹珠实时修改；弹窗贴在弹珠侧面，不遮挡它
func open(ball: Node2D) -> void:
	_mode = "ball"
	target = ball
	_store = {}
	_item_key = ""
	var vp := get_viewport_rect().size
	_scale = clampf(vp.y / 1080.0, 0.70, 1.0)
	_rebuild_contents(_scale)
	_dim.visible = true
	var sz := BASE_SIZE * _scale
	_panel.size = sz
	_place_panel(_target_rect(ball), sz, vp)
	_size_value = ball.get_size_factor()
	_speed_value = ball.get_speed()
	_refresh_values()
	_open = true
	show()
	_size_minus.grab_focus()


## 桌板内：绑定列表条目，做生成前预设
func open_for_item(item_key: String, anchor: Rect2, store: Dictionary, default_size: float, default_speed: float) -> void:
	_mode = "item"
	target = null
	_store = store
	_item_key = item_key

	var vp := get_viewport_rect().size
	_scale = clampf(vp.y / 1080.0, 0.70, 1.0)
	_rebuild_contents(_scale)
	_dim.visible = false

	var sz := BASE_SIZE * _scale
	_panel.size = sz
	_place_panel(anchor, sz, vp)

	var saved: Dictionary = store.get(item_key, {})
	_size_value = float(saved.get("size", default_size))
	_speed_value = float(saved.get("speed", default_speed))
	_refresh_values()
	_open = true
	show()
	_size_minus.grab_focus()


func close() -> void:
	if not _open:
		return
	_open = false
	hide()
	closed.emit()


# ---------- 布局 ----------

func _rebuild_contents(s: float) -> void:
	for c in _panel.get_children():
		_panel.remove_child(c)
		c.queue_free()

	var ps := StyleBoxFlat.new()
	# 玻璃质感：半透明深色底透出背景 + 加大圆角 + 柔边（不引入暖色）
	ps.bg_color = Color(0.09, 0.10, 0.13, 0.86)
	ps.set_border_width_all(maxi(1, int(round(1.5 * s))))
	ps.border_color = Color(1, 1, 1, 0.22)
	ps.set_corner_radius_all(int(round(14.0 * s)))
	ps.shadow_color = Color(0, 0, 0, 0.45)
	ps.shadow_size = int(round(10.0 * s))
	ps.shadow_offset = Vector2(0, 2.0 * s)
	_panel.add_theme_stylebox_override("panel", ps)

	var title := Label.new()
	title.name = "Title"
	title.text = "物体属性"
	title.position = Vector2(24.0 * s, 8.0 * s)
	title.size = Vector2(BASE_SIZE.x * s - 48.0 * s, 34.0 * s)
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", int(round(26.0 * s)))
	_panel.add_child(title)

	_build_row(0, Vector2(24.0 * s, 52.0 * s), Vector2(BASE_SIZE.x * s - 48.0 * s, 58.0 * s), s)
	_build_row(1, Vector2(24.0 * s, 122.0 * s), Vector2(BASE_SIZE.x * s - 48.0 * s, 58.0 * s), s)
	_apply_focus_loop()


func _build_row(row: int, pos: Vector2, row_size: Vector2, s: float) -> void:
	var caption := Label.new()
	caption.name = "CaptionSize" if row == 0 else "CaptionSpeed"
	caption.text = "大小" if row == 0 else "速度"
	caption.position = Vector2(24.0 * s, pos.y + 6.0 * s)
	caption.size = Vector2(84.0 * s, 46.0 * s)
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	caption.add_theme_font_size_override("font_size", int(round(20.0 * s)))
	_panel.add_child(caption)

	var row_box := HBoxContainer.new()
	row_box.name = "SizeRow" if row == 0 else "SpeedRow"
	row_box.position = pos
	row_box.size = row_size
	row_box.add_theme_constant_override("separation", int(round(10.0 * s)))
	_panel.add_child(row_box)

	var btn_size := Vector2(64.0, 54.0) * s
	var btn_font := int(round(28.0 * s))
	var value_w := 96.0 * s
	var value_font := int(round(24.0 * s))

	var minus := _make_button("ButtonMinus", "-", btn_size, btn_font)
	var value := Label.new()
	value.name = "ValueSize" if row == 0 else "ValueSpeed"
	value.custom_minimum_size = Vector2(value_w, btn_size.y)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	value.add_theme_font_size_override("font_size", value_font)
	var plus := _make_button("ButtonPlus", "+", btn_size, btn_font)

	row_box.add_child(minus)
	row_box.add_child(value)
	row_box.add_child(plus)

	if row == 0:
		_size_minus = minus
		_size_plus = plus
		_size_label = value
		_size_minus.name = "SizeMinus"
		_size_plus.name = "SizePlus"
		_size_label.name = "SizeValue"
		_size_minus.pressed.connect(_adjust_size.bind(-SIZE_STEP))
		_size_plus.pressed.connect(_adjust_size.bind(SIZE_STEP))
	else:
		_speed_minus = minus
		_speed_plus = plus
		_speed_label = value
		_speed_minus.name = "SpeedMinus"
		_speed_plus.name = "SpeedPlus"
		_speed_label.name = "SpeedValue"
		_speed_minus.pressed.connect(_adjust_speed.bind(-SPEED_STEP))
		_speed_plus.pressed.connect(_adjust_speed.bind(SPEED_STEP))


func _make_button(node_name: String, text: String, sz: Vector2, font_size: int) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = text
	b.custom_minimum_size = sz
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_font_size_override("font_size", font_size)

	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.16, 0.17, 0.2, 1)
	normal.set_corner_radius_all(int(sz.y * 0.12))
	b.add_theme_stylebox_override("normal", normal)
	var focus := StyleBoxFlat.new()
	focus.bg_color = Color(0.22, 0.24, 0.28, 1)
	focus.set_border_width_all(2)
	focus.border_color = Color(1, 0.85, 0.25, 1)
	focus.set_corner_radius_all(int(sz.y * 0.12))
	b.add_theme_stylebox_override("focus", focus)
	b.add_theme_stylebox_override("hover", focus)
	b.add_theme_stylebox_override("pressed", focus)
	return b


func _apply_focus_loop() -> void:
	if _size_minus == null or _speed_minus == null:
		return
	# 左右：同一行内互跳
	_size_minus.focus_neighbor_left = _size_minus.get_path_to(_size_plus)
	_size_minus.focus_neighbor_right = _size_minus.get_path_to(_size_plus)
	_size_plus.focus_neighbor_left = _size_plus.get_path_to(_size_minus)
	_size_plus.focus_neighbor_right = _size_plus.get_path_to(_size_minus)
	_speed_minus.focus_neighbor_left = _speed_minus.get_path_to(_speed_plus)
	_speed_minus.focus_neighbor_right = _speed_minus.get_path_to(_speed_plus)
	_speed_plus.focus_neighbor_left = _speed_plus.get_path_to(_speed_minus)
	_speed_plus.focus_neighbor_right = _speed_plus.get_path_to(_speed_minus)
	# 上下：同列跨行，并在最外侧闭环
	_size_minus.focus_neighbor_top = _size_minus.get_path_to(_speed_minus)
	_speed_minus.focus_neighbor_bottom = _speed_minus.get_path_to(_size_minus)
	_size_plus.focus_neighbor_top = _size_plus.get_path_to(_speed_plus)
	_speed_plus.focus_neighbor_bottom = _speed_plus.get_path_to(_size_plus)


## 目标（条目或弹珠）的屏幕矩形
func _target_rect(ball: Node2D) -> Rect2:
	if is_instance_valid(ball):
		var ft = ball.get("focus_target")
		if ft is Control and is_instance_valid(ft):
			return (ft as Control).get_global_rect()
		var half = ball.get("half_size")
		if half is Vector2:
			return Rect2(ball.global_position - half, half * 2.0)
		return Rect2(ball.global_position - Vector2(40, 40), Vector2(80, 80))
	return Rect2()


## 贴边布局：优先目标右侧，其次左侧，再其次上/下；任何情况下都不与目标矩形重叠
func _place_panel(anchor: Rect2, sz: Vector2, vp: Vector2) -> void:
	var gap := maxf(16.0, 24.0 * _scale)
	var pad := maxf(4.0, 6.0 * _scale)
	var safe := anchor.grow(pad)
	var limit_x := maxf(gap, vp.x - sz.x - gap)
	var limit_y := maxf(gap, vp.y - sz.y - gap)
	var x := safe.end.x + gap
	var y := safe.position.y + safe.size.y * 0.5 - sz.y * 0.5
	if x > limit_x:
		x = safe.position.x - gap - sz.x
	if x < gap or x > limit_x:
		# 左右都放不下：改到目标上方，仍放不下则下方；水平居中对齐目标
		x = clampf(safe.position.x + safe.size.x * 0.5 - sz.x * 0.5, gap, limit_x)
		y = safe.position.y - gap - sz.y
		if y < gap:
			y = safe.end.y + gap
	_place_panel_at(Vector2(x, y), sz, vp)


func _place_panel_at(pos: Vector2, sz: Vector2, vp: Vector2) -> void:
	var gap := maxf(16.0, 24.0 * _scale)
	_panel.position = Vector2(
		clampf(pos.x, gap, maxf(gap, vp.x - sz.x - gap)),
		clampf(pos.y, gap, maxf(gap, vp.y - sz.y - gap))
	)


# ---------- 数值 ----------

func _adjust_size(delta: float) -> void:
	_size_value = clampf(snappedf(_size_value + delta, SIZE_STEP), SIZE_MIN, SIZE_MAX)
	_commit_values()
	_refresh_values()


func _adjust_speed(delta: float) -> void:
	_speed_value = clampf(_speed_value + delta, SPEED_MIN, SPEED_MAX)
	_commit_values()
	_refresh_values()


func _commit_values() -> void:
	if _mode == "ball":
		if is_instance_valid(target):
			target.set_size_factor(_size_value)
			target.set_speed(_speed_value)
		return
	if _item_key != "":
		_store[_item_key] = {"size": _size_value, "speed": _speed_value}


func _refresh_values() -> void:
	if _size_label != null:
		_size_label.text = "x%.2f" % _size_value
	if _speed_label != null:
		_speed_label.text = "%d" % int(round(_speed_value))

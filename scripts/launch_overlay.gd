extends Control
## 启动加载遮罩：品牌标题 + 加载文案 + 细进度条，短暂展示后淡出

signal finished

const TITLE_TEXT := "无 信 号"
const SUB_TEXT := "正在装载表情包…"
const MIN_SHOW_SEC := 0.9
const FADE_SEC := 0.3
const BAR_SIZE := Vector2(560, 6)

var _dim: ColorRect
var _title: Label
var _sub: Label
var _bar_fill: ColorRect
var _done := false
var _elapsed := 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()


func is_done() -> bool:
	return _done


## 外部可提前结束（数据装载完成时调用）；最短展示时间仍会保证
func finish() -> void:
	if _done:
		return
	_done = true
	var t := create_tween()
	t.tween_property(self, "modulate:a", 0.0, FADE_SEC)
	t.tween_callback(_on_faded)


func _on_faded() -> void:
	hide()
	finished.emit()


func _process(delta: float) -> void:
	if _done:
		return
	_elapsed += delta
	var p := clampf(_elapsed / MIN_SHOW_SEC, 0.0, 1.0)
	if is_instance_valid(_bar_fill):
		_bar_fill.size = Vector2(BAR_SIZE.x * p, BAR_SIZE.y)
	if _elapsed >= MIN_SHOW_SEC:
		finish()


func _build() -> void:
	_dim = ColorRect.new()
	_dim.name = "Dim"
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.color = Color(0.03, 0.035, 0.045, 1.0)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_dim)

	_title = Label.new()
	_title.name = "Title"
	_title.text = TITLE_TEXT
	_title.set_anchors_preset(Control.PRESET_CENTER)
	_title.offset_left = -500.0
	_title.offset_right = 500.0
	_title.offset_top = -170.0
	_title.offset_bottom = -40.0
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 96)
	_title.add_theme_color_override("font_color", Color(0.93, 0.94, 0.97, 1.0))
	_title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_title.add_theme_constant_override("outline_size", 12)
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_title)

	_sub = Label.new()
	_sub.name = "Sub"
	_sub.text = SUB_TEXT
	_sub.set_anchors_preset(Control.PRESET_CENTER)
	_sub.offset_left = -400.0
	_sub.offset_right = 400.0
	_sub.offset_top = 20.0
	_sub.offset_bottom = 70.0
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sub.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_sub.add_theme_font_size_override("font_size", 28)
	_sub.add_theme_color_override("font_color", Color(0.7, 0.73, 0.8, 1.0))
	_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_sub)

	var bar_bg := ColorRect.new()
	bar_bg.name = "BarBg"
	bar_bg.set_anchors_preset(Control.PRESET_CENTER)
	bar_bg.offset_left = -BAR_SIZE.x * 0.5
	bar_bg.offset_right = BAR_SIZE.x * 0.5
	bar_bg.offset_top = 100.0
	bar_bg.offset_bottom = 100.0 + BAR_SIZE.y
	bar_bg.color = Color(1, 1, 1, 0.12)
	bar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bar_bg)

	_bar_fill = ColorRect.new()
	_bar_fill.name = "BarFill"
	_bar_fill.position = Vector2(0, 0)
	_bar_fill.size = Vector2(0, BAR_SIZE.y)
	_bar_fill.color = Color(1.0, 0.84, 0.0, 1.0)
	_bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_bg.add_child(_bar_fill)

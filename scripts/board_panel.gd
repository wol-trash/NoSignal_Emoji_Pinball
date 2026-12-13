extends Control
## 底部桌板：呼出/收起动画、三分类 Tab、真实数据列表、手动焦点导航（开发书 §10/§11/§13）
## v1.3 阶段三：列表改为「裸 Control 单元格（焦点/命中）+ 单节点自绘（背景/字形）」。
## 真机实测：带文字的 Label 入树约 19ms/格（481 格 ≈ 10s），裸 Control 仅 0.14ms/格；
## 预排版 480 条 TextLine 仅 13ms，单节点绘制可视区 80 格约 3ms/帧。

# ---- 关键常量 ----
const BASE_BOARD_HEIGHT := 270
const ANIM_DURATION := 0.2
const NOISE_ALPHA := 0.05
const NOISE_SIZE := 128
const TAB_SCALE_SELECTED := 1.08
const TAB_TWEEN_TIME := 0.18  # 框选即切换：零点几秒的平滑过渡
# Tab 外观色：未选=深灰底+白字，选中=白底+黑字（颜色过渡走 Tween）
const TAB_COLOR_NORMAL_BG := Color(0.12, 0.13, 0.16, 0.95)
const TAB_COLOR_SELECTED_BG := Color(1, 1, 1, 1)
const TAB_COLOR_NORMAL_TEXT := Color(1, 1, 1, 1)
const TAB_COLOR_SELECTED_TEXT := Color(0, 0, 0, 1)
const GRID_COLUMNS := 8
const ATTR_HOLD_SEC := 1.0  # 桌板内长按确认键打开「物体属性」的阈值
const CELL_HEIGHT := 52.0
const CELL_MIN_WIDTH := 200.0
const GLYPH_FONT_SIZE := 34
const NAME_FONT_SIZE := 24
const TAB_CATEGORIES := ["all", "tv", "emoji", "app"]
const TAB_BASE_SIZE := Vector2(200, 60)
const TAB_BASE_SEPARATION := 40.0

const AppsRepo = preload("res://scripts/apps_repo.gd")

signal item_activated(item: Dictionary)
signal item_attr_requested(item: Dictionary, anchor: Rect2)  # 桌板内长按确认/菜单键 → 生成前属性预设
signal exit_requested  # 阶段四：退出按钮 → 请求 main 弹出 ExitConfirm
signal settings_requested  # 阶段六：设置入口 → 请求 main 弹出 SettingsPanel

enum State { HIDDEN, SHOWN, ANIMATING }


## 文字色过渡代理：Tween 插值 Color 写入此对象的 value，setter 同步到 Label 的主题色覆盖。
## （MethodTweener 对带 bind 的 Callable 传 Color 不兼容，故用属性代理走 tween_property。）
class ColorProxy:
	extends RefCounted
	var target: Label = null
	var _value: Color = Color(1, 1, 1, 1)
	var value: Color:
		get:
			return _value
		set(v):
			_value = v
			if is_instance_valid(target):
				target.add_theme_color_override("font_color", v)


## 自绘层：只绘制可视行；背景/焦点环用 StyleBox，文字用预排版 TextLine。
## 作为 ContentScroll 的子节点，随滚动一起平移，绘制坐标即内容坐标。
class GridPainter:
	extends Control
	var lines: Array = []
	var framed: Array = []
	var icons: Array = []
	var style_normal: StyleBoxFlat = null
	var style_no_signal: StyleBoxFlat = null
	var style_focus: StyleBoxFlat = null
	var columns := 8
	var cell_size := Vector2(200, 52)
	var focus_index := -1
	var scroll_top := 0
	var view_height := 0
	var empty_text := ""

	func _draw() -> void:
		if lines.is_empty():
			if empty_text != "":
				var f: Font = ThemeDB.get_default_theme().get_font("font", "Label")
				var fs := 26
				var text_w: float = f.get_string_size(empty_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
				var x: float = maxf((cell_size.x * columns - text_w) * 0.5, 12.0)
				f.draw_string(get_canvas_item(), Vector2(x, 52.0), empty_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.72, 0.74, 0.8, 1.0))
			return
		var row_h: float = cell_size.y
		var total_rows: int = ceili(float(lines.size()) / columns)
		var first_row: int = maxi(0, int(scroll_top / row_h))
		var last_row: int = mini(total_rows - 1, int((scroll_top + view_height) / row_h) + 1)
		var icon_side: float = clampf(cell_size.y - 16.0, 20.0, 32.0)
		var icon_pad := 8.0
		for row in range(first_row, last_row + 1):
			for col in range(columns):
				var i: int = row * columns + col
				if i >= lines.size():
					break
				var rect := Rect2(Vector2(col * cell_size.x, row * cell_size.y), cell_size)
				var sb: StyleBoxFlat = style_no_signal if (i < framed.size() and framed[i]) else style_normal
				if sb != null:
					draw_style_box(sb, rect)
				var has_icon: bool = i < icons.size() and icons[i] != null
				if has_icon:
					var ir := Rect2(
						rect.position + Vector2(icon_pad, (cell_size.y - icon_side) * 0.5),
						Vector2(icon_side, icon_side)
					)
					draw_texture_rect(icons[i], ir, false)
				var tl: TextLine = lines[i]
				var pos: Vector2
				if has_icon:
					pos = Vector2(
						rect.position.x + icon_pad + icon_side + 10.0,
						rect.position.y + (cell_size.y - tl.get_size().y) * 0.5
					)
				else:
					pos = rect.position + (cell_size - tl.get_size()) * 0.5
				tl.draw(get_canvas_item(), pos, Color(1, 1, 1, 1))
		if style_focus != null and focus_index >= 0 and focus_index < lines.size():
			var frect := Rect2(
				Vector2((focus_index % columns) * cell_size.x, (focus_index / columns) * cell_size.y),
				cell_size
			)
			draw_style_box(style_focus, frect)


var state: State = State.HIDDEN
var current_tab := 0
var painter: GridPainter = null
var _tween: Tween = null
var _tab_tweens: Array = []
var _tab_styleboxes: Array = []  # 每个 Tab 独立的 StyleBoxFlat，用于颜色过渡
var _tab_proxies: Array = []     # 每个 Tab 独立的 ColorProxy，用于文字色过渡
var _style_tab_clear: StyleBoxFlat  # 透明焦点/按下样式：大类型切换不显示橙色框
var _focusables: Array = []
var _bg_gradient: Texture2D = null  # 玻璃磨砂底：垂直渐变纹理（伪模糊，ARM32 零开销）

var _items: Array = []
var _lines: Array = []
var _line_fonts: Array = []
var _framed: Array = []
var _icons: Array = []
var _line_cache := {}
var _focus_index := 0
var _attr_hold_active := false
var _attr_hold_index := -1
var _attr_hold_time := 0.0

@onready var noise_rect: TextureRect = $NoiseRect
@onready var tabs: Array = [$TabBar/TabAll, $TabBar/TabTV, $TabBar/TabEmoji, $TabBar/TabApp]
@onready var content_scroll: ScrollContainer = $ContentScroll
@onready var item_list: Control = $ContentScroll/ItemList
@onready var exit_button: Button = $ExitButton
@onready var settings_button: Button = $SettingsButton

var _style_tab_normal: StyleBoxFlat
var _style_tab_selected: StyleBoxFlat
var _style_focus: StyleBoxFlat
var _style_cell_normal: StyleBoxFlat
var _style_cell_no_signal: StyleBoxFlat
var _built_category := ""  # 已构建的分类，防同一分类重复重建
var _cell_width := CELL_MIN_WIDTH  # 单元格宽：按容器可用宽度均分，铺满整行
var _last_layout_width := -1.0     # 上次布局时的容器宽度，用于变化检测


func _ready() -> void:
	# 初始收起：面板推到屏幕下方（offset_top=0 时锚点在底边，整板在屏外）
	offset_top = 0.0
	_tab_tweens.resize(tabs.size())
	_tab_proxies.resize(tabs.size())
	_apply_ui_scale()
	_build_styles()
	_build_painter()
	_build_tab_labels()  # 独立 Label 子节点承载 Tab 文字（绕过 Button 字体色主题问题）
	_build_noise_texture()
	_build_bg_gradient()  # 玻璃磨砂底（伪模糊）；原 BoardBackground ColorRect 置透明，改由 _draw 绘制
	if has_node("BoardBackground"):
		$BoardBackground.color = Color(0, 0, 0, 0)
	# _rebuild_items 改 call_deferred：避免 EmojiFont.get_font() 同步 load 大字体阻塞 launch_overlay 首帧渲染
	_rebuild_items.call_deferred(TAB_CATEGORIES[current_tab])
	_collect_focusables()
	_set_focus_enabled(false)
	# 延迟到首帧布局后再设初始 Tab：_ready 内布局未完成，scale 会被首次容器排序重置
	select_tab.call_deferred(0, false)
	build_focus_nav()
	# Tab 按钮：框选即切换（焦点进入即切换大类型），确认键保留为冗余触发
	for i in tabs.size():
		tabs[i].focus_entered.connect(_on_tab_focus_entered.bind(i))
		tabs[i].pressed.connect(_on_tab_pressed.bind(i))
	exit_button.pressed.connect(_on_exit_pressed)
	settings_button.pressed.connect(_on_settings_pressed)
	get_viewport().size_changed.connect(_on_viewport_resized)
	# 子节点裁切到 Control 边界（Godot 4.7 无自定义 shape clipping，用 rect 裁切 + 视觉圆角）
	clip_contents = true


func _draw() -> void:
	if _bg_gradient == null:
		return
	var r := get_rect()
	if r.size.x <= 0.0 or r.size.y <= 0.0:
		return
	var s := _ui_scale()
	var Rf := 18.0 * s
	# 1. 完整渐变矩形（底部两角自然直角）
	draw_texture_rect(_bg_gradient, r, false)
	# 2. 顶部两角真圆角：用纯黑 100% 不透明遮罩把渐变在圆角区域盖掉
	#    遮罩色必须完全不透明，不能有 alpha，否则会看到下面的蓝色渐变
	var mask_bg := Color(0.02, 0.02, 0.03, 1.0)
	if Rf > 2.0 and Rf < minf(r.size.x, r.size.y) * 0.4:
		var Ri := int(Rf)
		# 左上遮罩方块
		draw_rect(Rect2(0, 0, Ri, Ri), mask_bg, true)
		draw_circle(Vector2(Rf, Rf), Rf, mask_bg)
		# 右上遮罩
		draw_rect(Rect2(r.size.x - Ri, 0, Ri, Ri), mask_bg, true)
		draw_circle(Vector2(r.size.x - Rf, Rf), Rf, mask_bg)
		# 圆角高光弧（分段 draw_line）
		var segs := 18
		var col := Color(1, 1, 1, 0.40)  # 更亮的高光
		var thick := maxf(1.0, 1.5 * s)
		var prev_pt := Vector2(Rf + cos(PI) * Rf, Rf + sin(PI) * Rf)
		for i in range(1, segs + 1):
			var a := PI + PI * 0.5 * float(i) / float(segs)
			var pt := Vector2(Rf + cos(a) * Rf, Rf + sin(a) * Rf)
			draw_line(prev_pt, pt, col, thick)
			prev_pt = pt
		prev_pt = Vector2(r.size.x - Rf + cos(-PI * 0.5) * Rf, Rf + sin(-PI * 0.5) * Rf)
		for i in range(1, segs + 1):
			var a := -PI * 0.5 + PI * 0.5 * float(i) / float(segs)
			var pt := Vector2(r.size.x - Rf + cos(a) * Rf, Rf + sin(a) * Rf)
			draw_line(prev_pt, pt, col, thick)
			prev_pt = pt
	# 3. 顶部高光线 + 暗线（强化玻璃唇边立体感）
	var hl_h := maxf(1.0, 3.0 * s)  # 略高的高光带
	draw_rect(Rect2(0, 0, r.size.x, hl_h), Color(1, 1, 1, 0.12), true)
	draw_rect(Rect2(0, hl_h, r.size.x, maxf(1.0, 1.5 * s)), Color(0, 0, 0, 0.42), true)


func _process(delta: float) -> void:
	if painter == null:
		return
	_tick_attr_hold(delta)
	# 容器可用宽度变化（首帧布局就绪/窗口变化）→ 重新均分列宽并铺满
	# 注意：绝不能直接读 content_scroll.size.x——它受内容最小尺寸反向撑大，
	# 与列宽形成正反馈（真机/桌面实测每帧 +8px 滚雪球超宽），必须以视口为基准
	var avail := _calc_avail()
	if absf(avail - _last_layout_width) > 0.5:
		_relayout()
	# 滚动位置变化 → 重绘可视行（ScrollContainer 会把子节点整体平移）
	var st := int(-item_list.position.y)
	if st != painter.scroll_top:
		painter.scroll_top = st
		painter.queue_redraw()
	var vh := int(content_scroll.size.y)
	if vh != painter.view_height:
		painter.view_height = vh
		painter.queue_redraw()


func _on_tab_focus_entered(idx: int) -> void:
	# 框选即切换：焦点进入 Tab 立刻切换大类型（仅在桌板稳定显示时响应）
	if state != State.SHOWN:
		return
	if idx == current_tab:
		return
	select_tab(idx, true)


func _on_tab_pressed(idx: int) -> void:
	# 遥控器确认键在 Tab 上的冗余触发：框选已切换，这里兜底保证 ui_accept 有行为
	select_tab(idx, true)


func _on_settings_pressed() -> void:
	settings_requested.emit()


# ---------- 分辨率自适应 ----------

## 以 1080p 为基准的 UI 比例（0.70~1.00）；1080p 下所有数值与旧版完全一致
func _ui_scale() -> float:
	return clampf(get_viewport_rect().size.y / 1080.0, 0.70, 1.0)


func board_height() -> float:
	return BASE_BOARD_HEIGHT * _ui_scale()


func _cell_height() -> float:
	return CELL_HEIGHT * _ui_scale()


## 把桌板内所有固定像素尺寸按逻辑分辨率等比缩放，并重排布局
func _apply_ui_scale() -> void:
	var s := _ui_scale()
	var tabbar: HBoxContainer = $TabBar
	var sep := TAB_BASE_SEPARATION * s
	tabbar.add_theme_constant_override("separation", int(round(sep)))
	var tab_w := TAB_BASE_SIZE.x * s
	var tab_h := TAB_BASE_SIZE.y * s
	var total := tab_w * float(tabs.size()) + sep * float(maxi(tabs.size() - 1, 1))
	tabbar.offset_left = -total * 0.5
	tabbar.offset_right = total * 0.5
	tabbar.offset_top = 14.0 * s
	tabbar.offset_bottom = 14.0 * s + tab_h
	for t in tabs:
		t.custom_minimum_size = Vector2(tab_w, tab_h)
		if t.has_meta("tab_label"):
			var lbl: Label = t.get_meta("tab_label")
			lbl.add_theme_font_size_override("font_size", int(round(28.0 * s)))
	content_scroll.offset_left = 40.0 * s
	content_scroll.offset_top = 88.0 * s
	content_scroll.offset_right = -40.0 * s
	content_scroll.offset_bottom = -8.0 * s
	var btn_w := 200.0 * s
	var btn_h := 50.0 * s
	exit_button.offset_left = -30.0 * s - btn_w
	exit_button.offset_right = -30.0 * s
	exit_button.offset_top = 16.0 * s
	exit_button.offset_bottom = 16.0 * s + btn_h
	settings_button.offset_left = -30.0 * s - btn_w * 2.0 - 10.0 * s
	settings_button.offset_right = -30.0 * s - btn_w - 10.0 * s
	settings_button.offset_top = 16.0 * s
	settings_button.offset_bottom = 16.0 * s + btn_h
	# 设置 / 退出软件 字号放大（默认主题 16 偏小），随 UI 缩放响应式变化
	var btn_font := int(round(26.0 * s))
	exit_button.add_theme_font_size_override("font_size", btn_font)
	settings_button.add_theme_font_size_override("font_size", btn_font)


## 逻辑分辨率变化：重算比例、字号缓存失效、重排单元格与焦点导航
func _on_viewport_resized() -> void:
	_apply_ui_scale()
	_line_cache.clear()
	_built_category = ""
	_rebuild_items(TAB_CATEGORIES[current_tab])
	if state == State.SHOWN:
		offset_top = -board_height()
	elif state == State.HIDDEN:
		offset_top = 0.0
	build_focus_nav()


## 数据源变化（应用列表刷新）后重建当前分类
func rebuild_current() -> void:
	_line_cache.clear()
	_built_category = ""
	_rebuild_items(TAB_CATEGORIES[current_tab])
	build_focus_nav()


# ---------- 外观资源（一次性创建，运行期零分配） ----------

func _build_styles() -> void:
	_style_tab_normal = StyleBoxFlat.new()
	_style_tab_normal.bg_color = TAB_COLOR_NORMAL_BG
	_style_tab_normal.set_corner_radius_all(30)
	_style_tab_normal.content_margin_left = 24
	_style_tab_normal.content_margin_right = 24

	_style_tab_selected = StyleBoxFlat.new()
	_style_tab_selected.bg_color = TAB_COLOR_SELECTED_BG
	_style_tab_selected.set_corner_radius_all(30)
	_style_tab_selected.content_margin_left = 24
	_style_tab_selected.content_margin_right = 24

	# 透明样式：大类型切换靠「选中态」表达，不再绘制橙色焦点框
	_style_tab_clear = StyleBoxFlat.new()
	_style_tab_clear.bg_color = Color(0, 0, 0, 0)
	_style_tab_clear.border_color = Color(0, 0, 0, 0)
	_style_tab_clear.set_border_width_all(0)
	_style_tab_clear.set_corner_radius_all(30)
	_style_tab_clear.content_margin_left = 24
	_style_tab_clear.content_margin_right = 24

	# 焦点样式：亮黄描边——仅用于「需二次确认」的列表单元格，以及设置/退出按钮
	# 颜色保持不变（不引入暖色发光），仅圆角加大以匹配玻璃卡片
	_style_focus = StyleBoxFlat.new()
	_style_focus.bg_color = Color(1, 1, 1, 0.06)
	_style_focus.border_color = Color(1, 0.85, 0.2, 1)
	_style_focus.set_border_width_all(4)
	_style_focus.set_corner_radius_all(16)

	# 每个 Tab 独立 StyleBox 实例（颜色过渡互不干扰），并用透明样式覆盖 focus/hover/pressed
	_tab_styleboxes.resize(tabs.size())
	for i in tabs.size():
		var sb := _style_tab_normal.duplicate() as StyleBoxFlat
		sb.bg_color = TAB_COLOR_NORMAL_BG
		_tab_styleboxes[i] = sb
		var t: Button = tabs[i]
		t.add_theme_stylebox_override("normal", sb)
		t.add_theme_stylebox_override("focus", _style_tab_clear)
		t.add_theme_stylebox_override("hover", _style_tab_clear)
		t.add_theme_stylebox_override("pressed", _style_tab_clear)
	exit_button.add_theme_stylebox_override("focus", _style_focus)
	settings_button.add_theme_stylebox_override("focus", _style_focus)

	# 单元格样式：普通（深底，半透明以透出磨砂玻璃底 + 极细高光边）/ 无信号框
	_style_cell_normal = StyleBoxFlat.new()
	_style_cell_normal.bg_color = Color(0.12, 0.13, 0.16, 0.80)
	_style_cell_normal.border_color = Color(1, 1, 1, 0.06)
	_style_cell_normal.set_border_width_all(1)
	_style_cell_normal.set_corner_radius_all(16)

	_style_cell_no_signal = StyleBoxFlat.new()
	_style_cell_no_signal.bg_color = Color(0.06, 0.07, 0.09, 0.55)
	_style_cell_no_signal.border_color = Color(1, 1, 1, 1)
	_style_cell_no_signal.set_border_width_all(1)
	_style_cell_no_signal.set_corner_radius_all(16)


## 自绘层挂在 ItemList（普通 Control）内部并显式铺满内容矩形。
## 严禁作为 ScrollContainer 直接子节点：多子节点会被纵向堆叠，
## 且零尺寸矩形会触发裁剪/剔除异常（真机“滚动一半白屏”的根因）。
func _build_painter() -> void:
	painter = GridPainter.new()
	painter.name = "GridPainter"
	painter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	painter.position = Vector2.ZERO
	painter.columns = GRID_COLUMNS
	painter.cell_size = Vector2(CELL_MIN_WIDTH, CELL_HEIGHT)
	painter.style_normal = _style_cell_normal
	painter.style_no_signal = _style_cell_no_signal
	painter.style_focus = _style_focus
	item_list.add_child(painter)
	item_list.move_child(painter, 0)


## 为每个 Tab 创建独立 Label 子节点承载文字。
## 真机实证 Godot 4 Button 的 font_color 主题 override 在 Android 上不生效（StyleBox 生效但文字色失效），
## 故用 Label 子节点直接控制颜色，彻底绕过 Button 主题系统。
func _build_tab_labels() -> void:
	for t in tabs:
		var lbl := Label.new()
		lbl.text = t.text
		t.text = ""  # 清空 Button 原生文字，避免双重渲染
		lbl.name = "TabLabel"
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE  # 不拦截按钮点击
		lbl.anchor_left = 0.0
		lbl.anchor_top = 0.0
		lbl.anchor_right = 1.0
		lbl.anchor_bottom = 1.0
		lbl.offset_left = 0.0
		lbl.offset_top = 0.0
		lbl.offset_right = 0.0
		lbl.offset_bottom = 0.0
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", int(round(28.0 * _ui_scale())))
		t.add_child(lbl)
		t.set_meta("tab_label", lbl)


func _build_noise_texture() -> void:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	noise.frequency = 0.35
	var img := Image.create(NOISE_SIZE, NOISE_SIZE, false, Image.FORMAT_L8)
	for y in NOISE_SIZE:
		for x in NOISE_SIZE:
			var v := noise.get_noise_2d(float(x), float(y)) * 0.5 + 0.5
			img.set_pixel(x, y, Color(v, v, v))
	noise_rect.texture = ImageTexture.create_from_image(img)
	noise_rect.modulate = Color(1, 1, 1, NOISE_ALPHA)


## 生成 1×N 垂直渐变纹理，_draw 拉伸铺满桌板：上浅下深、上透下实 → 磨砂玻璃观感
func _build_bg_gradient() -> void:
	const H := 128
	var img := Image.create(1, H, false, Image.FORMAT_RGBA8)
	# 毛玻璃渐变：顶部略透（透出屏幕弹珠画面），底部逐渐实
	var top := Color(0.09, 0.10, 0.14, 0.55)    # 顶部略透（毛玻璃效果）
	var bottom := Color(0.03, 0.04, 0.05, 0.92)  # 底部几乎不透明
	for y in H:
		var t := float(y) / float(H - 1)
		img.set_pixel(0, y, top.lerp(bottom, t))
	_bg_gradient = ImageTexture.create_from_image(img)


# ---------- 列表构建 ----------

## 按分类重建列表（数据源：ItemsDB / data/items.json）
## 单元格只负责焦点与命中，视觉由 GridPainter 单节点绘制（真机性能关键）
func _rebuild_items(category_id: String) -> void:
	_cancel_attr_hold()
	if _built_category == category_id and get_cells().size() > 0:
		return
	_built_category = category_id
	var t0 := Time.get_ticks_msec()

	# 只清单元格，painter 常驻复用
	for c in get_cells():
		item_list.remove_child(c)
		c.queue_free()

	_items = AppsRepo.items() if category_id == "app" else ItemsDB.get_items(category_id)
	_prepare_lines()
	_framed.resize(_items.size())
	_icons.resize(_items.size())
	for i in _items.size():
		_framed[i] = String(_items[i].get("render", "rect")) == "no_signal"
		_icons[i] = AppsRepo.icon(String(_items[i].get("asset", ""))) if String(_items[i].get("render", "rect")) == "app" else null
	# 无原生插件时给出明确降级提示，而不是空白
	painter.empty_text = AppsRepo.last_error() if (category_id == "app" and _items.is_empty()) else ""

	_relayout()  # 计算列宽/内容尺寸/自绘层矩形
	for i in _items.size():
		item_list.add_child(_make_cell(i))

	_focus_index = 0
	content_scroll.scroll_vertical = 0
	_sync_painter()
	_collect_focusables()
	_set_focus_enabled(state == State.SHOWN)

	print("[BoardPanel] 列表重建 category=%s count=%d 耗时=%dms" % [
		category_id, _items.size(), Time.get_ticks_msec() - t0
	])


## 单元格宽 = 容器可用宽度 / 列数（铺满整行）；重排既有单元格与自绘层矩形
func _relayout() -> void:
	var avail := _calc_avail()
	var cell_h := _cell_height()
	_cell_width = floor(avail / GRID_COLUMNS)
	_last_layout_width = avail
	var rows := ceili(float(maxi(_items.size(), 1)) / GRID_COLUMNS)
	var content := Vector2(GRID_COLUMNS * _cell_width, rows * cell_h)
	item_list.custom_minimum_size = content
	var cells := get_cells()
	for i in cells.size():
		var c: Control = cells[i]
		c.position = Vector2((i % GRID_COLUMNS) * _cell_width, (i / GRID_COLUMNS) * cell_h)
		c.size = Vector2(_cell_width, cell_h)
	painter.cell_size = Vector2(_cell_width, cell_h)
	painter.size = content
	painter.queue_redraw()


## 可用宽度：视口宽 - ContentScroll 左右偏移 - 垂直滚动条预留。
## 以视口为基准（而非 ScrollContainer 实测宽），避免内容最小尺寸反向撑大形成正反馈
func _calc_avail() -> float:
	var vp_w := get_viewport_rect().size.x
	var margins := content_scroll.offset_left - content_scroll.offset_right
	return vp_w - margins - 12.0


## 单元格集合（排除常驻自绘层 painter）
func get_cells() -> Array:
	var out: Array = []
	for c in item_list.get_children():
		if c != painter:
			out.append(c)
	return out


## 预排版所有条目文字（Emoji 用字形、其余用名称），按分类 + 字号缓存
func _prepare_lines() -> void:
	var s := _ui_scale()
	var cache_key := "%s@%.2f" % [_built_category, s]
	if _line_cache.has(cache_key) and int(_line_cache[cache_key]["count"]) == _items.size():
		_lines = _line_cache[cache_key]["lines"]
		_line_fonts = _line_cache[cache_key]["fonts"]
		return
	var emoji_font := EmojiFont.get_font()
	var ui_font: Font = ThemeDB.get_default_theme().get_font("font", "Label")
	var glyph_size := int(round(GLYPH_FONT_SIZE * s))
	var name_size := int(round(NAME_FONT_SIZE * s))
	var lines: Array = []
	var fonts: Array = []
	for it in _items:
		var use_glyph := String(it.get("render", "rect")) == "glyph" and emoji_font != null
		var text: String = String(it.get("asset", "")) if use_glyph else String(it.get("name", "无信号"))
		var tl := TextLine.new()
		tl.add_string(text, emoji_font if use_glyph else ui_font, glyph_size if use_glyph else name_size)
		lines.append(tl)
		fonts.append(emoji_font if use_glyph else null)
	_lines = lines
	_line_fonts = fonts
	_line_cache[cache_key] = {"count": _items.size(), "lines": lines, "fonts": fonts}


func _make_cell(index: int) -> Control:
	var c := Control.new()
	c.name = "Cell%d" % index
	var cell_h := _cell_height()
	var cs := Vector2(_cell_width, cell_h)
	c.custom_minimum_size = cs
	c.size = cs
	c.position = Vector2((index % GRID_COLUMNS) * _cell_width, (index / GRID_COLUMNS) * cell_h)
	c.focus_mode = Control.FOCUS_ALL
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	c.focus_entered.connect(_on_cell_focus_entered.bind(index))
	c.focus_exited.connect(_on_cell_focus_exited)
	c.gui_input.connect(_on_cell_gui_input.bind(index))
	return c


func _sync_painter() -> void:
	painter.lines = _lines
	painter.framed = _framed
	painter.icons = _icons
	# 焦点环必须跟随真实焦点，而不是记忆索引（_focus_index）：
	# 重建后新建的单元格不可能持有焦点（焦点在 Tab/退出按钮），若按记忆索引绘制，
	# 就会出现「Tab 已有高亮 + 列表项虚假高亮」的双重焦点框（真机 Bug）
	painter.focus_index = -1
	painter.scroll_top = int(-item_list.position.y)
	painter.view_height = int(content_scroll.size.y)
	painter.queue_redraw()


# ---------- 测试 / 调试查询接口 ----------

func item_count() -> int:
	return _items.size()


func cell_text(index: int) -> String:
	if index < 0 or index >= _items.size():
		return ""
	var it: Dictionary = _items[index]
	if String(it.get("render", "rect")) == "glyph" and _line_fonts[index] != null:
		return String(it.get("asset", ""))
	return String(it.get("name", ""))


func cell_font(index: int) -> Font:
	if index < 0 or index >= _line_fonts.size():
		return null
	return _line_fonts[index]


func cell_stylebox(index: int) -> StyleBoxFlat:
	if index < 0 or index >= _framed.size():
		return null
	return _style_cell_no_signal if _framed[index] else _style_cell_normal


# ---------- 单元格交互 ----------

func _on_cell_focus_entered(index: int) -> void:
	_focus_index = index
	painter.focus_index = index
	painter.queue_redraw()
	# 滚动跟随兜底（§13.2）：焦点项越出可视区则滚动对齐
	var ctrl: Control = get_cells()[index]
	var r := ctrl.get_global_rect()
	var view := content_scroll.get_global_rect()
	if r.position.y < view.position.y:
		content_scroll.scroll_vertical -= int(view.position.y - r.position.y)
	elif r.end.y > view.end.y:
		content_scroll.scroll_vertical += int(r.end.y - view.end.y)


func _on_cell_focus_exited() -> void:
	_cancel_attr_hold()
	# 焦点移出列表（Tab / 退出按钮）：仅隐藏焦点环，保留记忆索引
	painter.focus_index = -1
	painter.queue_redraw()


func _on_cell_gui_input(event: InputEvent, index: int) -> void:
	if index < 0 or index >= _items.size():
		return
	# 键盘 / 遥控器确认键：按下开始计时，松开时短按→生成；长按≥1s→属性预设
	if event is InputEventKey:
		var k := event as InputEventKey
		var is_accept := k.keycode == KEY_ENTER or k.keycode == KEY_KP_ENTER or k.physical_keycode == KEY_ENTER
		if not is_accept:
			return
		accept_event()
		if k.echo:
			return
		if k.pressed:
			_focus_index = index
			_begin_attr_hold(index)
		else:
			_finish_attr_hold(index)
		return
	if event is InputEventAction:
		var a := event as InputEventAction
		if String(a.action) != "ui_accept":
			return
		accept_event()
		if a.pressed:
			_focus_index = index
			_begin_attr_hold(index)
		else:
			_finish_attr_hold(index)
		return
	if event is InputEventMouseButton:
		var m := event as InputEventMouseButton
		if m.pressed and m.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			_focus_index = index
			# 点击条目只派发生成事件，桌板保持呼出（开发书 §11.2）
			item_activated.emit(_items[index])


# ---------- 长按属性预设（生成前）----------

func _begin_attr_hold(index: int) -> void:
	_attr_hold_active = true
	_attr_hold_index = index
	_attr_hold_time = 0.0


func _finish_attr_hold(index: int) -> void:
	if not _attr_hold_active or _attr_hold_index != index:
		return
	_cancel_attr_hold()
	# 未触发长按 → 视为短按，生成弹珠
	item_activated.emit(_items[index])


func _tick_attr_hold(delta: float) -> void:
	if not _attr_hold_active:
		return
	if state != State.SHOWN or _attr_hold_index < 0 or _attr_hold_index >= _items.size():
		_cancel_attr_hold()
		return
	var cells := get_cells()
	if _attr_hold_index >= cells.size():
		_cancel_attr_hold()
		return
	# 焦点跑掉（切 Tab / 关桌板）立即取消，避免迟到的松开误生成
	if get_viewport().gui_get_focus_owner() != cells[_attr_hold_index]:
		_cancel_attr_hold()
		return
	_attr_hold_time += delta
	if _attr_hold_time >= ATTR_HOLD_SEC:
		var idx := _attr_hold_index
		var item: Dictionary = _items[idx]
		var anchor: Rect2 = (cells[idx] as Control).get_global_rect()
		_cancel_attr_hold()
		item_attr_requested.emit(item, anchor)


func _cancel_attr_hold() -> void:
	_attr_hold_active = false
	_attr_hold_index = -1
	_attr_hold_time = 0.0


func cancel_attr_hold() -> void:
	_cancel_attr_hold()


func focused_cell_index() -> int:
	if state != State.SHOWN:
		return -1
	var cells := get_cells()
	var fo := get_viewport().gui_get_focus_owner()
	for i in cells.size():
		if cells[i] == fo:
			return i
	return -1


func item_at(index: int) -> Dictionary:
	if index < 0 or index >= _items.size():
		return {}
	return _items[index]


func cell_global_rect(index: int) -> Rect2:
	var cells := get_cells()
	if index < 0 or index >= cells.size():
		return Rect2()
	return (cells[index] as Control).get_global_rect()


func focus_cell(index: int) -> void:
	var cells := get_cells()
	if index < 0 or index >= cells.size():
		return
	(cells[index] as Control).grab_focus()


# ---------- 呼出 / 收起 ----------

func toggle() -> void:
	match state:
		State.HIDDEN:
			open()
		State.SHOWN:
			close()
		# ANIMATING：吞掉重复触发，防状态错乱


func open() -> void:
	if state != State.HIDDEN:
		return
	_cancel_attr_hold()
	state = State.ANIMATING
	# 呼出时重刷选中样式：_ready 期布局未就绪，scale 会被首次容器排序重置
	select_tab(current_tab, false)
	_kill_tween()
	_tween = create_tween()
	_tween.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	_tween.tween_property(self, "offset_top", -board_height(), ANIM_DURATION)
	_tween.finished.connect(_on_open_finished)


func close() -> void:
	if state != State.SHOWN:
		return
	_cancel_attr_hold()
	state = State.ANIMATING
	_kill_tween()
	_set_focus_enabled(false)  # 动画开始即锁焦点，防中途误触
	tabs[current_tab].release_focus()
	_tween = create_tween()
	_tween.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	_tween.tween_property(self, "offset_top", 0.0, ANIM_DURATION)
	_tween.finished.connect(_on_close_finished)


func _on_open_finished() -> void:
	state = State.SHOWN
	_set_focus_enabled(true)  # 动画结束才恢复交互（§10.1）
	build_focus_nav()  # 此时布局已稳定：按实际水平位置重建焦点链，避免首帧空网格留下的旧映射
	tabs[current_tab].grab_focus()


func _on_close_finished() -> void:
	state = State.HIDDEN


func _kill_tween() -> void:
	if _tween and _tween.is_valid():
		_tween.kill()


# ---------- Tab 切换 ----------

func select_tab(idx: int, animate: bool = true) -> void:
	if idx < 0 or idx >= tabs.size():
		return
	var switching := idx != current_tab
	current_tab = idx
	for i in tabs.size():
		_tween_tab_appearance(i, i == idx, animate)

	# 切换分类：重建列表后刷新可聚焦集合与邻居映射（防止焦点指向已释放节点）
	if switching:
		_rebuild_items(TAB_CATEGORIES[idx])
		_collect_focusables()
		build_focus_nav()


## 单个 Tab 的外观过渡：底色、文字色、缩放三路并行 Tween
func _tween_tab_appearance(i: int, selected: bool, animate: bool) -> void:
	var t: Button = tabs[i]
	var sb: StyleBoxFlat = _tab_styleboxes[i]
	var lbl: Label = t.get_meta("tab_label")
	var target_bg := TAB_COLOR_SELECTED_BG if selected else TAB_COLOR_NORMAL_BG
	var target_text := TAB_COLOR_SELECTED_TEXT if selected else TAB_COLOR_NORMAL_TEXT
	var target_scale := Vector2.ONE * (TAB_SCALE_SELECTED if selected else 1.0)
	# 选中放大：pivot 居中
	t.pivot_offset = t.size * 0.5
	# 取消该 Tab 上尚未完成的旧过渡
	var old_tw = _tab_tweens[i]
	if old_tw != null and is_instance_valid(old_tw) and old_tw.is_valid():
		old_tw.kill()
	if animate:
		var tw := create_tween()
		tw.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tw.set_parallel(true)
		tw.tween_property(sb, "bg_color", target_bg, TAB_TWEEN_TIME)
		# 文字色：经 ColorProxy 走 tween_property（MethodTweener 对 bind+Color 不兼容）
		var from_text: Color = lbl.get_theme_color("font_color")
		var proxy: ColorProxy = _tab_proxies[i]
		if proxy == null:
			proxy = ColorProxy.new()
			_tab_proxies[i] = proxy
		proxy.target = lbl
		proxy.value = from_text
		tw.tween_property(proxy, "value", target_text, TAB_TWEEN_TIME)
		tw.tween_property(t, "scale", target_scale, TAB_TWEEN_TIME)
		_tab_tweens[i] = tw
	else:
		sb.bg_color = target_bg
		lbl.add_theme_color_override("font_color", target_text)
		t.scale = target_scale


# ---------- 手动焦点导航（§13：显式邻居，禁依赖默认寻路） ----------

func build_focus_nav() -> void:
	# Tab 行：左右互指
	for i in tabs.size():
		var t: Button = tabs[i]
		var left_i := i - 1
		var right_i := i + 1
		t.focus_neighbor_left = t.get_path_to(tabs[left_i]) if left_i >= 0 else NodePath("")
		t.focus_neighbor_right = t.get_path_to(tabs[right_i]) if right_i < tabs.size() else NodePath("")

	var items := get_cells()
	var n := items.size()
	var last_tab: Button = tabs[tabs.size() - 1]

	# 底栏右侧横排：末位 Tab → 设置 → 退出（与视觉顺序一致）
	settings_button.focus_neighbor_top = settings_button.get_path_to(tabs[current_tab])
	settings_button.focus_neighbor_left = settings_button.get_path_to(last_tab)
	settings_button.focus_neighbor_right = settings_button.get_path_to(exit_button)
	# exit_button：仅按 ← 跳设置，按 ↑ 跳末行（L908），按 ↓ / → 锁死保持自身焦点（符合用户 2026-11-28 任务 5：仅左方向跳设置）
	exit_button.focus_neighbor_left = exit_button.get_path_to(settings_button)
	exit_button.focus_neighbor_right = exit_button.get_path_to(exit_button)
	exit_button.focus_neighbor_bottom = exit_button.get_path_to(exit_button)

	if n == 0:
		last_tab.focus_neighbor_right = last_tab.get_path_to(settings_button)
		settings_button.focus_neighbor_bottom = settings_button.get_path_to(exit_button)
		return
	var rows := ceili(float(n) / GRID_COLUMNS)

	for i in n:
		var item: Control = items[i]
		var row := i / GRID_COLUMNS
		var col := i % GRID_COLUMNS

		# 左右
		item.focus_neighbor_left = item.get_path_to(items[i - 1]) if col > 0 else NodePath("")
		item.focus_neighbor_right = item.get_path_to(items[i + 1]) if col < GRID_COLUMNS - 1 and i + 1 < n else NodePath("")
		# 上：首行 → 按水平位置取最近的底栏控件（Tab / 设置 / 退出）；其余 → 上一行同列
		if row == 0:
			var vw := get_viewport_rect().size.x
			var cx := (float(col) + 0.5) / float(GRID_COLUMNS) * vw
			item.focus_neighbor_top = item.get_path_to(_nearest_bottom_control(cx))
		else:
			item.focus_neighbor_top = item.get_path_to(items[i - GRID_COLUMNS])
		# 下：末行 → ExitButton；其余 → 下一行同列
		var down_i := i + GRID_COLUMNS
		if row == rows - 1 or down_i >= n:
			item.focus_neighbor_bottom = item.get_path_to(exit_button)
		else:
			item.focus_neighbor_bottom = item.get_path_to(items[down_i])

	# Tab.down → 首行对应列（0/1/2 映射到列 1/4/7，条目不足时钳制到末项）
	for i in tabs.size():
		var col_map: int = clampi(i * 3 + 1, 0, mini(GRID_COLUMNS - 1, n - 1))
		tabs[i].focus_neighbor_bottom = tabs[i].get_path_to(items[col_map])

	# ExitButton.up → 末行中间列
	var last_row_start := (rows - 1) * GRID_COLUMNS
	var mid: int = mini(last_row_start + GRID_COLUMNS / 2, n - 1)
	exit_button.focus_neighbor_top = exit_button.get_path_to(items[mid])

	# 边缘死角映射（开发书 §13.1）：
	# 1) 最后一个 Tab（应用）按右 → 设置按钮；2) 第一行最右（不足 8 项时取末项）按右 → 退出软件
	var first_row_last: int = mini(GRID_COLUMNS - 1, n - 1)
	last_tab.focus_neighbor_right = last_tab.get_path_to(settings_button)
	items[first_row_last].focus_neighbor_right = items[first_row_last].get_path_to(exit_button)
	# 退出软件 按左 → 设置按钮（与视觉顺序一致）；退出 按上 → 列表末行
	exit_button.focus_neighbor_left = exit_button.get_path_to(settings_button)
	# 设置 按下 → 第一行最右侧（离设置按钮最近，items[7]；不足 8 项时钳制到末项）
	settings_button.focus_neighbor_bottom = settings_button.get_path_to(items[first_row_last])


## 首行按 ↑ 时，在底栏可聚焦控件中取「水平中心距离最近」的一个。
## 底栏视觉顺序：[全部][TV][Emoji][应用] …… [设置][退出]，因此首行最右侧会落到设置/退出。
func _nearest_bottom_control(x_center: float) -> Control:
	var cands: Array = [tabs[0], tabs[1], tabs[2], tabs[3], settings_button, exit_button]
	var best: Control = cands[0] as Control
	var best_d := INF
	for c in cands:
		var rect: Rect2 = c.get_global_rect()
		if rect.size.x <= 0.0:
			continue
		var d := absf(rect.position.x + rect.size.x * 0.5 - x_center)
		if d < best_d:
			best_d = d
			best = c
	return best


# ---------- 焦点辅助 ----------

func _collect_focusables() -> void:
	_focusables.clear()
	for t in tabs:
		_focusables.append(t)
	for c in get_cells():
		_focusables.append(c)
	_focusables.append(settings_button)
	_focusables.append(exit_button)


func _set_focus_enabled(enabled: bool) -> void:
	if not enabled:
		_cancel_attr_hold()
	var mode := Control.FOCUS_ALL if enabled else Control.FOCUS_NONE
	for c in _focusables:
		c.focus_mode = mode


func _on_exit_pressed() -> void:
	# 阶段四：交给 main 弹出 ExitConfirm 弹窗（本层不做退出决策）
	exit_requested.emit()

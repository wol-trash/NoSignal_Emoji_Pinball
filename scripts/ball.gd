extends CharacterBody2D
## 游走物体：零重力、无镜面反射、边缘随机扰动（开发书 §7.2 / §9.2）
## v1.5：支持遥控器焦点、黄色焦点框，以及大小/速度实时调节接口

# ---- 关键常量（与 main.gd 同源，禁散落魔法数字）----
## 逻辑视口尺寸改为运行时读取（分辨率可在设置中调节），此处仅作兜底
const FALLBACK_VIEWPORT_SIZE := Vector2(1920, 1080)
const BORDER_MARGIN := 16.0
## 全局反弹偏转（所有类型游走物体共用）：±35°（旧版 ±15° 偏转过小，轨迹近似镜面）
const PERTURB_ANGLE := deg_to_rad(35.0)
## 同类物体初始速度固定：按渲染类型配置，同类每次生成速率完全一致
const TYPE_SPEED := {
	"rect": 150.0,
	"no_signal": 120.0,
	"glyph": 165.0,
	"app": 150.0,
}
const FALLBACK_SPEED := 150.0

# ---- 视觉规格（纯代码绘制，零图片资源）----
const RED_SIZE := Vector2(64, 64)
const NO_SIGNAL_SIZE := Vector2(168, 96)
const EMOJI_SIZE := Vector2(80, 80)
const APP_SIZE := Vector2(96, 96)
const NO_SIGNAL_BG := Color(0.06, 0.07, 0.09, 0.55)
const NO_SIGNAL_BORDER := Color(1, 1, 1, 1)

const AppsRepo = preload("res://scripts/apps_repo.gd")

var wander_velocity: Vector2 = Vector2.ZERO
var target_speed: float = 0.0  # 生成时锁定的速度模长，全程不变
var half_size := Vector2(32, 32)  # 边界反弹半尺寸，按视觉尺寸换算
var size_factor := 1.0
var focus_target: Control = null

var _base_half_size := Vector2(32, 32)


func _ready() -> void:
	_ensure_focus_target()
	# setup() 可能先于 _ready 执行并已按类型定速；此处仅在未初始化时兜底，
	# 避免把类型速度覆盖成默认值（同类同速的关键）
	if wander_velocity == Vector2.ZERO:
		randomize_velocity()


func _ensure_focus_target() -> void:
	if is_instance_valid(focus_target):
		return
	focus_target = Control.new()
	focus_target.name = "FocusTarget"
	focus_target.focus_mode = Control.FOCUS_NONE
	focus_target.mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_target.position = -_base_half_size
	focus_target.size = _base_half_size * 2.0
	focus_target.focus_entered.connect(_on_focus_entered)
	focus_target.focus_exited.connect(_on_focus_exited)
	add_child(focus_target)


func _on_focus_entered() -> void:
	queue_redraw()


func _on_focus_exited() -> void:
	queue_redraw()


func _draw() -> void:
	if not is_instance_valid(focus_target) or not focus_target.has_focus():
		return
	var extents := _base_half_size + Vector2.ONE * 8.0
	draw_rect(Rect2(-extents, extents * 2.0), Color(1.0, 0.84, 0.0, 1.0), false, 4.0)


## item: { render: "no_signal"|"glyph"|"rect", asset, name, size:[w,h] }
func setup(item: Dictionary) -> void:
	var render := String(item.get("render", "rect"))
	var sz := _size_from(item)

	_ensure_focus_target()
	# 清空旧视觉（重复 setup 安全），保留可聚焦子节点
	for c in get_children():
		if c != focus_target:
			c.queue_free()

	match render:
		"no_signal":
			_build_no_signal(sz)
		"glyph":
			_build_glyph(String(item.get("asset", "")), String(item.get("name", "")), sz)
		"app":
			_build_app(String(item.get("asset", "")), String(item.get("name", "")), sz)
		_:
			_build_rect(sz)

	_base_half_size = sz * 0.5
	half_size = _base_half_size
	size_factor = 1.0
	scale = Vector2.ONE
	focus_target.position = -_base_half_size
	focus_target.size = _base_half_size * 2.0
	# 先确定类型再定速：同类物体（同渲染类型）初始速率固定一致
	randomize_velocity(render)


func _size_from(item: Dictionary) -> Vector2:
	var raw = item.get("size", null)
	if typeof(raw) == TYPE_ARRAY and raw.size() >= 2:
		return Vector2(float(raw[0]), float(raw[1]))
	match String(item.get("render", "rect")):
		"no_signal":
			return NO_SIGNAL_SIZE
		"glyph":
			return EMOJI_SIZE
		"app":
			return APP_SIZE
		_:
			return RED_SIZE


func get_size_factor() -> float:
	return size_factor


func set_size_factor(value: float) -> void:
	size_factor = value
	scale = Vector2.ONE * size_factor
	# 物理边界使用缩放后的世界尺寸，避免放大后穿边或缩小后留出隐形边界
	half_size = _base_half_size * size_factor
	queue_redraw()


func get_speed() -> float:
	return target_speed


func set_speed(value: float) -> void:
	target_speed = value
	# 只改变速率，不改变当前运动方向；反弹逻辑仍归一化到 target_speed
	if wander_velocity.length_squared() > 0.0001:
		wander_velocity = wander_velocity.normalized() * target_speed
	else:
		wander_velocity = Vector2.RIGHT * target_speed


func set_focus_enabled(enabled: bool) -> void:
	_ensure_focus_target()
	focus_target.focus_mode = Control.FOCUS_ALL if enabled else Control.FOCUS_NONE
	if not enabled:
		focus_target.release_focus()


func grab_focus() -> void:
	_ensure_focus_target()
	focus_target.grab_focus()


func is_focused() -> bool:
	return is_instance_valid(focus_target) and focus_target.has_focus()


func _build_rect(sz: Vector2) -> void:
	var rect := ColorRect.new()
	rect.position = -sz * 0.5
	rect.size = sz
	rect.color = Color(0.9, 0.15, 0.15, 1.0)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rect)


## 无信号框：1px 白边框 + 深色半透明底 + 居中「无信号」（纯代码绘制）
func _build_no_signal(sz: Vector2) -> void:
	var frame := Panel.new()
	frame.position = -sz * 0.5
	frame.size = sz
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = NO_SIGNAL_BG
	sb.border_color = NO_SIGNAL_BORDER
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(2)
	frame.add_theme_stylebox_override("panel", sb)

	var lbl := Label.new()
	lbl.text = "无信号"
	lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 28)
	lbl.add_theme_color_override("font_color", Color(1, 1, 1, 1))
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(lbl)

	add_child(frame)


## Emoji 字形：系统彩色字体优先，内置单色字体兜底，均不可用则回退中文名
func _build_glyph(glyph: String, fallback_name: String, sz: Vector2) -> void:
	var lbl := Label.new()
	lbl.position = -sz * 0.5
	lbl.size = sz
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var font := EmojiFont.get_font()
	if font != null:
		lbl.text = glyph
		lbl.add_theme_font_override("font", font)
		lbl.add_theme_font_size_override("font_size", 64)
	else:
		lbl.text = fallback_name if fallback_name != "" else glyph
		lbl.add_theme_font_size_override("font_size", 22)
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	add_child(lbl)


## 已安装应用：图标 + 名称（图标来自原生插件，取不到则回退首字母卡片）
func _build_app(package: String, label_text: String, sz: Vector2) -> void:
	var card := ColorRect.new()
	card.position = -sz * 0.5
	card.size = sz
	card.color = Color(0.12, 0.13, 0.17, 0.55)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(card)

	var tex := AppsRepo.icon(package)
	if tex != null:
		var icon := TextureRect.new()
		icon.position = -sz * 0.5 + Vector2(8, 8)
		icon.size = sz - Vector2(16, 16)
		icon.texture = tex
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(icon)
	else:
		var initial := Label.new()
		initial.text = label_text.substr(0, 1) if label_text != "" else "?"
		initial.position = -sz * 0.5
		initial.size = sz
		initial.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		initial.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		initial.add_theme_font_size_override("font_size", 44)
		initial.add_theme_color_override("font_color", Color(0.85, 0.87, 0.92, 1.0))
		initial.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(initial)

	var name_lbl := Label.new()
	name_lbl.text = label_text
	name_lbl.position = Vector2(-80, sz.y * 0.5 - 4)
	name_lbl.size = Vector2(160, 24)
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_lbl.clip_text = true
	name_lbl.add_theme_font_size_override("font_size", 18)
	name_lbl.add_theme_color_override("font_color", Color(0.88, 0.9, 0.95, 0.95))
	name_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	name_lbl.add_theme_constant_override("outline_size", 6)
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(name_lbl)


func randomize_velocity(render_type: String = "rect") -> void:
	# 速率取该类型的固定值（无随机波动）；仅初始方向随机
	target_speed = float(TYPE_SPEED.get(render_type, FALLBACK_SPEED))
	wander_velocity = Vector2.from_angle(randf_range(0.0, TAU)) * target_speed


## 当前逻辑视口尺寸（分辨率可在设置中调节，禁止硬编码）
func _play_size() -> Vector2:
	var size := get_viewport_rect().size
	if size.x <= 1.0 or size.y <= 1.0:
		return FALLBACK_VIEWPORT_SIZE
	return size


## 边界矩形：16px 内缩，防贴边裁切（开发书 §7.4）
func get_play_rect() -> Rect2:
	var size := _play_size()
	return Rect2(
		Vector2(BORDER_MARGIN, BORDER_MARGIN),
		size - Vector2(BORDER_MARGIN, BORDER_MARGIN) * 2.0
	)


## 分辨率切换后调用：把越界物体夹回可视区（保持运动方向）
func clamp_into_view() -> void:
	var rect := get_play_rect()
	position.x = clampf(position.x, rect.position.x + half_size.x, rect.end.x - half_size.x)
	position.y = clampf(position.y, rect.position.y + half_size.y, rect.end.y - half_size.y)


func _physics_process(delta: float) -> void:
	# 1. 自管坐标积分（不依赖物理引擎碰撞/重力）
	position += wander_velocity * delta

	# 2. 边界检测（记录反弹轴与“离开墙面”的正负号）
	var rect := get_play_rect()
	var bounced := false
	var out_x := 0.0
	var out_y := 0.0

	if position.x - half_size.x < rect.position.x:
		position.x = rect.position.x + half_size.x
		wander_velocity.x = absf(wander_velocity.x)
		bounced = true
		out_x = 1.0
	elif position.x + half_size.x > rect.end.x:
		position.x = rect.end.x - half_size.x
		wander_velocity.x = -absf(wander_velocity.x)
		bounced = true
		out_x = -1.0

	if position.y - half_size.y < rect.position.y:
		position.y = rect.position.y + half_size.y
		wander_velocity.y = absf(wander_velocity.y)
		bounced = true
		out_y = 1.0
	elif position.y + half_size.y > rect.end.y:
		position.y = rect.end.y - half_size.y
		wander_velocity.y = -absf(wander_velocity.y)
		bounced = true
		out_y = -1.0

	if bounced:
		_apply_bounce_deflection(out_x, out_y)


## 全局反弹偏转（所有类型共用）：镜面反射后随机偏转 ±35°
## 偏转后强制保留“离开墙面”的分量，防止浅角入射被偏转回墙内造成贴边连弹；
## 末尾归一化回 target_speed —— 全程恒速，无任何衰减
func _apply_bounce_deflection(out_x: float, out_y: float) -> void:
	var v := wander_velocity.rotated(randf_range(-PERTURB_ANGLE, PERTURB_ANGLE))
	if out_x != 0.0 and signf(v.x) != out_x:
		v.x = out_x * absf(v.x)
	if out_y != 0.0 and signf(v.y) != out_y:
		v.y = out_y * absf(v.y)
	wander_velocity = v.normalized() * target_speed

extends Node2D
## 根控制：输入分发（含返回键全局拦截）、游走物体生成与上限管理（开发书 §14/§19.1）
## v1.9：阶段六——设置中心 / 分辨率调节 / 首次教程 / 启动遮罩 / 应用弹珠

# ---- 关键常量 ----
const MAX_BALLS := 120
const ACCEPT_HOLD_SEC := 0.8  # 长按确认键打开属性弹窗的阈值

# ---- 开场操作提示 ----
const HINT_HOLD_SEC := 5.0   # 完整显示时长
const HINT_FADE_SEC := 0.8   # 淡出动画时长
const HINT_ALPHA := 0.7      # 半透明度

const BALL_SCENE := preload("res://scenes/ball/ball.tscn")
const BallScript = preload("res://scripts/ball.gd")
const AppCfg = preload("res://scripts/app_config.gd")
const AppsRepo = preload("res://scripts/apps_repo.gd")

@onready var ball_container: Node2D = $WorldLayer/BallContainer
@onready var board_panel: Control = $UILayer/BoardPanel
@onready var exit_confirm: Control = $ModalLayer/ExitConfirm
@onready var attr_panel: Control = $ModalLayer/AttrPanel
@onready var hint_label: Label = $UILayer/HintLabel
@onready var launch_overlay: Control = $UILayer/LaunchOverlay
@onready var settings_panel: Control = $ModalLayer/SettingsPanel
@onready var resolution_panel: Control = $ModalLayer/ResolutionPanel
@onready var tutorial_panel: Control = $ModalLayer/TutorialPanel
@onready var about_panel: Control = $ModalLayer/AboutPanel
@onready var confirm_dialog: Control = $ModalLayer/ConfirmDialog

var _hint_tween: Tween
var _accept_held := false
var _accept_elapsed := 0.0
var _accept_ball: Node2D = null
var _last_focused_ball: Node2D = null
var _attr_return_ball: Node2D = null
# 桌板内「生成前属性预设」：item_id -> {"size": float, "speed": float}
var _item_overrides: Dictionary = {}
var _attr_from_board := false
var _attr_cell_index := -1
var _tutorial_from_settings := false
# 通用确认弹窗的“本次用途”回调：设置中心打开时写入，弹窗关闭后清空
var _confirm_ok: Callable = Callable()
var _confirm_cancel: Callable = Callable()


func _ready() -> void:
	randomize()
	# 逻辑分辨率必须最先恢复：后续节点按视口尺寸做的自适应才能拿到正确基准
	AppCfg.apply_saved_resolution()
	# 关键：关闭引擎对 GO_BACK_REQUEST 的默认 quit 行为，否则脚本层拦截无效（真机四轮实证）
	get_tree().quit_on_go_back = false
	_register_menu_action()
	# 列表条目点击 → 生成对应游走物体（桌板保持呼出）
	board_panel.item_activated.connect(spawn_item)
	board_panel.item_attr_requested.connect(_on_board_attr_requested)
	# 阶段四：退出按钮 → 确认弹窗 → 确认才真正退出
	board_panel.exit_requested.connect(_on_exit_requested)
	exit_confirm.confirmed.connect(_on_exit_confirmed)
	exit_confirm.canceled.connect(_on_exit_canceled)
	attr_panel.closed.connect(_on_attr_closed)
	# 阶段六：设置中心及其子面板
	board_panel.settings_requested.connect(_open_settings)
	settings_panel.closed.connect(_on_settings_closed)
	settings_panel.clear_balls_requested.connect(_on_clear_balls_requested)
	settings_panel.resolution_requested.connect(_on_resolution_requested)
	settings_panel.tutorial_requested.connect(_on_tutorial_requested)
	settings_panel.tutorial_reset_requested.connect(_on_tutorial_reset_requested)
	settings_panel.about_requested.connect(_on_about_requested)
	resolution_panel.setup(confirm_dialog)
	resolution_panel.closed.connect(_on_resolution_closed)
	about_panel.closed.connect(_on_about_closed)
	tutorial_panel.finished.connect(_on_tutorial_finished)
	confirm_dialog.confirmed.connect(_on_confirm_confirmed)
	confirm_dialog.canceled.connect(_on_confirm_canceled)
	# 启动遮罩结束后再显示操作提示 / 首次教程
	launch_overlay.finished.connect(_on_launch_finished)
	get_viewport().size_changed.connect(_on_viewport_resized)
	hint_label.hide()
	_set_ball_focus_enabled(false)
	_load_apps_deferred()


func _register_menu_action() -> void:
	if not InputMap.has_action("ui_menu"):
		InputMap.add_action("ui_menu")
	var key := InputEventKey.new()
	key.keycode = KEY_MENU
	key.physical_keycode = KEY_MENU
	if not InputMap.action_has_event("ui_menu", key):
		InputMap.action_add_event("ui_menu", key)


## 应用列表可能较慢（上百个包）：等启动遮罩先渲染出首帧，再做同步枚举
func _load_apps_deferred() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	AppsRepo.refresh()
	board_panel.rebuild_current()


## 启动遮罩淡出：显示开场提示；首次启动自动拉起教程
func _on_launch_finished() -> void:
	_setup_hint()
	if not AppCfg.is_tutorial_done():
		tutorial_panel.open()


## 开场提示：显示 5 秒后淡出隐藏（黑幕状态下给玩家操作指引）
func _setup_hint() -> void:
	# 常规字重：不覆盖字体，沿用引擎默认字体（无加粗）；中文字形由系统字体回退渲染
	hint_label.modulate = Color(1, 1, 1, HINT_ALPHA)
	hint_label.show()
	_hint_tween = create_tween()
	_hint_tween.tween_interval(HINT_HOLD_SEC)
	_hint_tween.tween_property(hint_label, "modulate:a", 0.0, HINT_FADE_SEC)
	_hint_tween.tween_callback(hint_label.hide)


## 提示提前收起：玩家在 5 秒内按下退出键（呼出桌板）时立即隐藏
func _hide_hint() -> void:
	if _hint_tween != null and _hint_tween.is_valid():
		_hint_tween.kill()
	hint_label.hide()


func _process(delta: float) -> void:
	if not _accept_held:
		return
	# 焦点移动、桌板/弹窗打开或目标被移除时，取消本次长按
	if not _can_adjust(_accept_ball) or _focused_ball() != _accept_ball:
		_reset_accept_hold()
		return
	_accept_elapsed += delta
	if _accept_elapsed > ACCEPT_HOLD_SEC:
		var ball: Node2D = _accept_ball
		_reset_accept_hold()
		_open_attr_panel(ball)


## 返回键全局拦截（开发书 §14）——Android 真机实证结论：
## 1) BACK 键事件 = Key::BACK(4194376)，不在 ui_cancel 映射内
## 2) 真正导致退出的是 Activity.onBackPressed → GodotLib.back() → WINDOW_EVENT_GO_BACK_REQUEST，
##    未处理时引擎直接 quit；脚本层 set_input_as_handled 拦截键事件无法阻止
## 3) 正确处理点 = NOTIFICATION_WM_GO_BACK_REQUEST 通知；键事件放行（其自身不触发退出）
## 4) 弹窗开启时 BACK 仅关闭最上层弹窗，不切换桌板
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_handle_back()
		get_viewport().set_input_as_handled()


func _input(event: InputEvent) -> void:
	if event.is_echo():
		return
	# 编辑器 Escape / 手柄 B 键 → 关闭最上层弹窗或切换桌板（Android BACK 走通知通道）
	if event.is_action_pressed("ui_cancel"):
		_handle_back()
		get_viewport().set_input_as_handled()
		return

	# 松开确认键只清理长按状态，不拦截弹窗按钮自身的释放事件
	if event.is_action_released("ui_accept"):
		_reset_accept_hold()
	# 任意模态打开时，确认/菜单键交给上层控件处理，避免误触长按弹窗
	if _any_modal_open():
		return

	# 菜单键：仅桌板内可开属性面板（防止幕布场景弹珠意外被焦点框选 + 属性弹窗逃出交互域）
	if event.is_action_pressed("ui_menu"):
		if _open_attr_for_board():
			get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("ui_accept"):
		var ball := _focused_ball()
		if _can_adjust(ball):
			_accept_held = true
			_accept_elapsed = 0.0
			_accept_ball = ball


## 栈式返回：确认弹窗 → 分辨率 → 教程 → 关于 → 设置 → 退出 → 桌板
func _handle_back() -> void:
	_hide_hint()
	_reset_accept_hold()
	if confirm_dialog.is_open():
		confirm_dialog.close()
	elif resolution_panel.is_open():
		resolution_panel.close()
	elif tutorial_panel.is_open():
		tutorial_panel.finish()
	elif about_panel.is_open():
		about_panel.close()
	elif settings_panel.is_open():
		settings_panel.close()
	elif attr_panel.is_open():
		attr_panel.close()
	elif exit_confirm.is_open():
		exit_confirm.close()
	else:
		_toggle_board()


func _any_modal_open() -> bool:
	return (
		attr_panel.is_open()
		or exit_confirm.is_open()
		or confirm_dialog.is_open()
		or resolution_panel.is_open()
		or tutorial_panel.is_open()
		or about_panel.is_open()
		or settings_panel.is_open()
	)


func _toggle_board() -> void:
	_reset_accept_hold()
	if board_panel.state == board_panel.State.SHOWN:
		board_panel.close()
		# 幕布场景：关闭桌板后弹珠也不能被焦点框选（符合用户 2026-11-28 任务 4 要求）
		_set_ball_focus_enabled(false)
	else:
		_set_ball_focus_enabled(false)  # 打开桌板时弹珠同样不能被焦点抢
		board_panel.open()


func _reset_accept_hold() -> void:
	_accept_held = false
	_accept_elapsed = 0.0
	_accept_ball = null


func _can_adjust(ball: Node2D) -> bool:
	return (
		is_instance_valid(ball)
		and ball.get_parent() == ball_container
		and board_panel.state == board_panel.State.HIDDEN
		and not _any_modal_open()
	)


func _focused_ball() -> Node2D:
	var focus_owner := get_viewport().gui_get_focus_owner()
	var node: Node = focus_owner
	while node != null:
		if node.get_parent() == ball_container:
			return node as Node2D
		node = node.get_parent()
	return null


func _open_attr_for_focused() -> bool:
	return _open_attr_panel(_focused_ball())


## 桌板内：菜单键/长按确认 → 对当前选中的列表条目打开「生成前属性预设」
func _on_board_attr_requested(item: Dictionary, anchor: Rect2) -> void:
	var idx: int = board_panel.focused_cell_index()
	_open_attr_for_item(item, anchor, idx)


func _open_attr_for_board() -> bool:
	if board_panel.state != board_panel.State.SHOWN:
		return false
	var idx: int = board_panel.focused_cell_index()
	if idx < 0:
		return false
	var it: Dictionary = board_panel.item_at(idx)
	var anchor: Rect2 = board_panel.cell_global_rect(idx)
	return _open_attr_for_item(it, anchor, idx)


func _open_attr_for_item(item: Dictionary, anchor: Rect2, cell_index: int) -> bool:
	var key := String(item.get("id", item.get("name", "")))
	if key == "":
		return false
	_attr_from_board = true
	_attr_cell_index = cell_index
	board_panel.cancel_attr_hold()
	board_panel._set_focus_enabled(false)
	var render := String(item.get("render", "rect"))
	var def_speed: float = float(BallScript.TYPE_SPEED.get(render, BallScript.FALLBACK_SPEED))
	attr_panel.open_for_item(key, anchor, _item_overrides, 1.0, def_speed)
	return true


func _apply_item_overrides(ball: Node2D, item: Dictionary) -> void:
	var key := String(item.get("id", item.get("name", "")))
	if key == "":
		return
	var ov: Dictionary = _item_overrides.get(key, {})
	if ov.is_empty():
		return
	if ov.has("size"):
		ball.set_size_factor(float(ov["size"]))
	if ov.has("speed"):
		ball.set_speed(float(ov["speed"]))


func _open_attr_panel(ball: Node2D) -> bool:
	if not _can_adjust(ball):
		return false
	_attr_return_ball = ball
	_last_focused_ball = ball
	_reset_accept_hold()
	# 模态期间禁止背景物体再抢焦点；关闭后按保存的引用精确恢复
	_set_ball_focus_enabled(false)
	attr_panel.open(ball)
	return true


func _on_attr_closed() -> void:
	# close() 已会隐藏弹窗，这里再兜底一次，保证直接触发关闭信号时也不会残留遮罩
	attr_panel.hide()
	_reset_accept_hold()
	# 桌板内「生成前属性预设」：桌板保持呼出，焦点精确回到原单元格
	if _attr_from_board:
		_attr_from_board = false
		var idx := _attr_cell_index
		_attr_cell_index = -1
		if board_panel.state == board_panel.State.SHOWN:
			board_panel._set_focus_enabled(true)
			board_panel.focus_cell(idx)
		return
	var ball: Node2D = _attr_return_ball
	_attr_return_ball = null
	_set_ball_focus_enabled(true)
	if board_panel.state == board_panel.State.HIDDEN:
		# 优先使用打开弹窗时保存的引用，不能用“当前焦点”猜测目标
		if is_instance_valid(ball) and ball.get_parent() == ball_container:
			ball.grab_focus()
		else:
			_focus_last_ball()
	elif board_panel.state == board_panel.State.SHOWN:
		# 非标准路径下桌板已重新打开时，焦点归还给桌板而非背景物体
		board_panel.tabs[board_panel.current_tab].grab_focus()


func _on_ball_focus_entered(ball: Node2D) -> void:
	_last_focused_ball = ball


func _focus_last_ball() -> void:
	var ball: Node2D = _last_focused_ball
	if not is_instance_valid(ball) or ball.get_parent() != ball_container:
		ball = null
		if ball_container.get_child_count() > 0:
			ball = ball_container.get_child(ball_container.get_child_count() - 1) as Node2D
	if ball != null:
		ball.grab_focus()


func _set_ball_focus_enabled(enabled: bool) -> void:
	for ball in ball_container.get_children():
		if ball.has_method("set_focus_enabled"):
			ball.set_focus_enabled(enabled)

	# 属性弹窗打开时同时锁死桌板；关闭后按桌板实际显示状态恢复，避免隐藏桌板抢焦点
	var board_enabled: bool = (
		enabled
		and board_panel.state == board_panel.State.SHOWN
		and not _any_modal_open()
	)
	if not board_enabled:
		var focus_owner := get_viewport().gui_get_focus_owner()
		if focus_owner != null and board_panel.is_ancestor_of(focus_owner):
			focus_owner.release_focus()
	board_panel._set_focus_enabled(board_enabled)


## 逻辑分辨率变化：把越界弹珠夹回新视口（桌板/面板各自已监听 size_changed）
func _on_viewport_resized() -> void:
	for ball in ball_container.get_children():
		if ball.has_method("clamp_into_view"):
			ball.clamp_into_view()


func _on_exit_requested() -> void:
	exit_confirm.open()


func _on_exit_confirmed() -> void:
	get_tree().quit()


func _on_exit_canceled() -> void:
	# 弹窗关闭后焦点归还「退出软件」按钮，避免焦点丢失导致方向键失效
	if board_panel.state == board_panel.State.SHOWN:
		board_panel.exit_button.grab_focus()


# ---------- 设置中心 ----------

func _open_settings() -> void:
	_reset_accept_hold()
	board_panel._set_focus_enabled(false)
	settings_panel.open()


func _on_settings_closed() -> void:
	if _any_modal_open():
		return
	if board_panel.state == board_panel.State.SHOWN:
		board_panel._set_focus_enabled(true)
		board_panel.settings_button.grab_focus()


## 子面板关闭后回到设置中心，并把焦点落在对应行
func _reopen_settings(focus_key: String) -> void:
	if board_panel.state != board_panel.State.SHOWN:
		return
	settings_panel.show()
	settings_panel.refresh()
	settings_panel.focus_row(focus_key)


func _on_clear_balls_requested() -> void:
	var n := ball_container.get_child_count()
	if n <= 0:
		settings_panel.focus_row("clear")
		return
	_confirm_ok = _clear_all_balls
	_confirm_cancel = _on_clear_balls_canceled
	confirm_dialog.open(
		"清空所有弹珠？",
		"共 %d 个弹珠将被移除，此操作不可撤销" % n,
		"清空",
		"取消"
	)


func _clear_all_balls() -> void:
	_reset_accept_hold()
	for ball in ball_container.get_children():
		ball_container.remove_child(ball)
		ball.queue_free()
	_last_focused_ball = null
	settings_panel.focus_row("clear")


func _on_clear_balls_canceled() -> void:
	settings_panel.focus_row("clear")


func _on_confirm_confirmed() -> void:
	var cb := _confirm_ok
	_confirm_ok = Callable()
	_confirm_cancel = Callable()
	if cb.is_valid():
		cb.call()


func _on_confirm_canceled() -> void:
	var cb := _confirm_cancel
	_confirm_ok = Callable()
	_confirm_cancel = Callable()
	if cb.is_valid():
		cb.call()


# ---------- 分辨率 ----------

func _on_resolution_requested() -> void:
	settings_panel.hide()
	resolution_panel.open()


func _on_resolution_closed() -> void:
	_reopen_settings("resolution")


# ---------- 教程 ----------

func _on_tutorial_requested() -> void:
	_tutorial_from_settings = true
	settings_panel.hide()
	tutorial_panel.open()


## 重置触发状态：下次启动重新自动弹出（立即生效于持久化文件）
func _on_tutorial_reset_requested() -> void:
	AppCfg.set_tutorial_done(false, true)
	settings_panel.refresh()
	settings_panel.focus_row("tutorial_reset")


func _on_tutorial_finished() -> void:
	if _tutorial_from_settings:
		_tutorial_from_settings = false
		_reopen_settings("tutorial")
		return
	# 首次启动教程：结束后把交互交还给桌面
	_set_ball_focus_enabled(true)
	if board_panel.state == board_panel.State.SHOWN:
		board_panel.tabs[board_panel.current_tab].grab_focus()
	else:
		_focus_last_ball()


# ---------- 关于 / 返回系统桌面 ----------

func _on_about_requested() -> void:
	settings_panel.hide()
	about_panel.open()


func _on_about_closed() -> void:
	_reopen_settings("about")


## 生成游走物体：落在当前逻辑视口中心；超上限淘汰最旧（开发书 §9.1 / §9.3）
## 注意：queue_free 延迟到帧末，须先 remove_child 立即减计数，防同帧连发突破上限
func spawn_item(item: Dictionary) -> void:
	if ball_container.get_child_count() >= MAX_BALLS:
		var oldest := ball_container.get_child(0)
		ball_container.remove_child(oldest)
		oldest.queue_free()

	var ball := BALL_SCENE.instantiate()
	ball.position = get_viewport_rect().size * 0.5
	ball_container.add_child(ball)
	ball.setup(item)
	_apply_item_overrides(ball, item)
	ball.focus_target.focus_entered.connect(_on_ball_focus_entered.bind(ball))
	ball.set_focus_enabled(
		board_panel.state == board_panel.State.HIDDEN and not _any_modal_open()
	)

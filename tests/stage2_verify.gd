extends SceneTree
## 阶段二自动化验证（阶段三数据源适配后）：返回键拦截、桌板动画状态机、Tab 样式/动效、
## 焦点导航（含条目数变化的边界）、滚动跟随
## 运行：godot --headless --path <proj> --script res://tests/stage2_verify.gd

var _main: Node2D
var _board
var _frame := 0
var _phase := 0
var _fail := 0

const AppCfg = preload("res://scripts/app_config.gd")


func _initialize() -> void:
	AppCfg.reset_for_test()
	AppCfg.set_tutorial_done(true, false)
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)
	_board = _main.get_node("UILayer/BoardPanel")
	print("[TEST] main scene instantiated")


func _ok(cond: bool, label: String) -> void:
	if cond:
		print("[TEST] OK   ", label)
	else:
		_fail += 1
		print("[TEST] FAIL ", label)


func _send(action: String) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	Input.parse_input_event(ev)


func _balls() -> int:
	return _main.get_node("WorldLayer/BallContainer").get_child_count()


func _process(_delta: float) -> bool:
	_frame += 1

	match _phase:
		0:  # 初始态断言 + 呼出
			if _frame == 3:
				_ok(_board.state == _board.State.HIDDEN, "init HIDDEN")
				_ok(is_zero_approx(_board.offset_top), "init offset_top=0 (offscreen)")
				_send("ui_cancel")
				_send("ui_cancel")  # 动画期连发：应被 ANIMATING 吞掉
				_phase = 1
				_frame = 0

		1:  # 动画完成后断言
			if _frame == 40:
				_ok(_board.state == _board.State.SHOWN, "state SHOWN after open anim")
				_ok(is_equal_approx(_board.offset_top, -270.0), "offset_top=-270 (shown)")
				var focused := root.gui_get_focus_owner()
				_ok(focused == _board.tabs[_board.current_tab], "focus on current tab")
				# Tab 样式：选中白底 + 放大
				var sel_tab: Button = _board.tabs[0]
				_ok(sel_tab.scale.x > 1.05, "selected tab scaled >1.05 (got %f)" % sel_tab.scale.x)
				var style: StyleBoxFlat = sel_tab.get_theme_stylebox("normal")
				_ok(style != null and style.bg_color.a > 0.9, "selected tab white bg")
				# 对比度：选中纯白底黑字，杜绝白底白字（文字由独立 Label 承载）
				var sel_lbl: Label = sel_tab.get_meta("tab_label")
				_ok(sel_lbl.get_theme_color("font_color") == Color(0, 0, 0, 1), "selected tab label black font")
				var unsel_lbl: Label = _board.tabs[1].get_meta("tab_label")
				_ok(unsel_lbl.get_theme_color("font_color") == Color(1, 1, 1, 1), "unselected tab label white font")
				# SHOWN 态确认键不生成方块（先释放焦点走 _unhandled_input 门控）
				sel_tab.release_focus()
				_send("ui_accept")
				_phase = 2
				_frame = 0

		2:
			if _frame == 3:
				_ok(_balls() == 0, "no spawn while board SHOWN (count=%d)" % _balls())
				# 焦点导航断言（全部 Tab：481 条）
				var tabs: Array = _board.tabs
				var items: Array = _board.get_cells()
				var n := items.size()
				var first_row_last: int = mini(7, n - 1)
				var last: Control = items[n - 1]
				_ok(tabs[0].focus_neighbor_right == tabs[0].get_path_to(tabs[1]), "TabAll.right=TabTV")
				_ok(tabs[2].focus_neighbor_left == tabs[2].get_path_to(tabs[1]), "TabEmoji.left=TabTV")
				_ok(String(tabs[0].focus_neighbor_left) == "", "TabAll.left empty (stay)")
				_ok(tabs[0].focus_neighbor_bottom == tabs[0].get_path_to(items[1]), "TabAll.down=item[1]")
				_ok(items[0].focus_neighbor_top == items[0].get_path_to(tabs[0]), "item[0].up=TabAll")
				_ok(items[7].focus_neighbor_bottom == items[7].get_path_to(items[15]), "item[7].down=item[15]")
				_ok(last.focus_neighbor_bottom == last.get_path_to(_board.exit_button), "last item down=Exit")
				# 边缘死角映射（Bug 3）；阶段六新增「应用」Tab，TabEmoji 右侧改为 TabApp
				_ok(tabs[2].focus_neighbor_right == tabs[2].get_path_to(tabs[3]), "TabEmoji.right=TabApp")
				_ok(tabs[3].focus_neighbor_right == tabs[3].get_path_to(_board.settings_button), "TabApp.right=Settings")
				_ok(items[first_row_last].focus_neighbor_right == items[first_row_last].get_path_to(_board.exit_button), "first-row-last.right=Exit")
				_ok(_board.exit_button.focus_neighbor_left == _board.exit_button.get_path_to(_board.settings_button), "Exit.left=Settings")
				_ok(_board.settings_button.focus_neighbor_right == _board.settings_button.get_path_to(_board.exit_button), "Settings.right=Exit")
				_ok(_board.settings_button.focus_neighbor_left == _board.settings_button.get_path_to(tabs[3]), "Settings.left=TabApp")
				_ok(_board.exit_button.focus_neighbor_top == _board.exit_button.get_path_to(last), "Exit.up=last item")
				# 滚动跟随：焦点到列表末条
				last.grab_focus()
				_phase = 3
				_frame = 0

		3:
			if _frame == 5:
				_ok(_board.content_scroll.scroll_vertical > 0, "scroll followed to bottom (sv=%d)" % _board.content_scroll.scroll_vertical)
				# 切到「电视」Tab：1 条数据，验证焦点映射不越界
				_board.select_tab(1, false)
				_phase = 4
				_frame = 0

		4:
			if _frame == 3:
				var tabs: Array = _board.tabs
				var tv_items: Array = _board.get_cells()
				_ok(tv_items.size() == 1, "TV tab has 1 item (got %d)" % tv_items.size())
				var only: Control = tv_items[0]
				_ok(tabs[1].focus_neighbor_bottom == tabs[1].get_path_to(only), "TabTV.down=only item")
				_ok(only.focus_neighbor_top == only.get_path_to(tabs[1]), "only item up=TabTV")
				_ok(only.focus_neighbor_bottom == only.get_path_to(_board.exit_button), "only item down=Exit")
				_ok(_board.exit_button.focus_neighbor_left == _board.exit_button.get_path_to(_board.settings_button), "Exit.left=Settings (tv tab)")
				_ok(only.focus_neighbor_right == only.get_path_to(_board.exit_button), "only item right=Exit")
				_ok(String(only.focus_neighbor_left) == "", "only item left empty")
				# 收尾：回到「全部」，收起桌板
				_board.select_tab(0, false)
				_send("ui_cancel")
				_phase = 5
				_frame = 0

		5:
			if _frame == 40:
				_ok(_board.state == _board.State.HIDDEN, "state HIDDEN after close anim")
				_ok(is_zero_approx(_board.offset_top), "offset_top back to 0")
				_ok(_board.tabs[0].focus_mode == Control.FOCUS_NONE, "focus disabled when hidden")
				# HIDDEN 态确认键不得再生成（阶段一占位入口已移除）
				_send("ui_accept")
				for i in 3:
					_main.spawn_item({"render": "rect", "size": [64, 64]})
				_phase = 6
				_frame = 0

		6:
			if _frame == 3:
				_ok(_balls() == 3, "ui_accept no spawn when HIDDEN; direct spawn count=%d" % _balls())
				_phase = 7
				_frame = 0

		7:
			if _frame == 60:
				var moved := true
				for b in _main.get_node("WorldLayer/BallContainer").get_children():
					if b.wander_velocity.length() < 60.0:
						moved = false
				_ok(moved and _balls() == 3, "wander unaffected by board interactions")
				print("[TEST] failures=", _fail)
				print("[TEST] ", "PASS" if _fail == 0 else "FAIL")
				return true

	return false

extends RefCounted
## 全局配置：user://settings.cfg（ConfigFile 持久化）
## 引用方式：const AppCfg = preload("res://scripts/app_config.gd")（不依赖 class_name 全局缓存）
## 说明：使用静态类而非 autoload，保证 headless 测试脚本与正式运行行为一致。
## 分辨率调节只改变游戏自身的逻辑渲染尺寸（content_scale_size），不触碰电视系统设置。

const PATH := "user://settings.cfg"
const SECTION := "app"

const RESOLUTIONS := [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080)]
const RESOLUTION_LABELS := ["720p", "900p", "1080p"]
const DEFAULT_RESOLUTION_INDEX := 2
const TUTORIAL_DEFAULT := false

static var _loaded := false
static var resolution_index := DEFAULT_RESOLUTION_INDEX
static var tutorial_done := TUTORIAL_DEFAULT
static var _path_override := ""


## 测试隔离：切换到临时配置文件，避免自动化测试污染真实用户配置
static func set_path_for_test(path: String) -> void:
	_path_override = path
	_loaded = false


static func _path() -> String:
	return _path_override if _path_override != "" else PATH


static func load_config() -> void:
	if _loaded:
		return
	_loaded = true
	var cf := ConfigFile.new()
	if cf.load(_path()) != OK:
		return
	resolution_index = clampi(int(cf.get_value(SECTION, "resolution_index", DEFAULT_RESOLUTION_INDEX)), 0, RESOLUTIONS.size() - 1)
	tutorial_done = bool(cf.get_value(SECTION, "tutorial_done", TUTORIAL_DEFAULT))


static func save_config() -> void:
	var cf := ConfigFile.new()
	cf.set_value(SECTION, "resolution_index", resolution_index)
	cf.set_value(SECTION, "tutorial_done", tutorial_done)
	cf.save(_path())


static func get_resolution_index() -> int:
	load_config()
	return resolution_index


static func resolution_size(idx: int) -> Vector2:
	return Vector2(RESOLUTIONS[clampi(idx, 0, RESOLUTIONS.size() - 1)])


static func resolution_label(idx: int) -> String:
	return String(RESOLUTION_LABELS[clampi(idx, 0, RESOLUTION_LABELS.size() - 1)])


static func set_resolution_index(idx: int, persist: bool = true) -> void:
	load_config()
	resolution_index = clampi(idx, 0, RESOLUTIONS.size() - 1)
	if persist:
		save_config()


## 应用逻辑分辨率（预览与最终生效共用）。只设置引擎的 content_scale_size。
static func apply_resolution(idx: int) -> void:
	load_config()
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return
	tree.root.content_scale_size = Vector2i(resolution_size(idx))


## 启动时恢复上次保存的分辨率
static func apply_saved_resolution() -> void:
	apply_resolution(get_resolution_index())


static func is_tutorial_done() -> bool:
	load_config()
	return tutorial_done


static func set_tutorial_done(done: bool, persist: bool = true) -> void:
	load_config()
	tutorial_done = done
	if persist:
		save_config()


## 测试用：把内存状态清回默认值（不写盘，避免污染真实配置）
static func reset_for_test() -> void:
	_loaded = true
	resolution_index = DEFAULT_RESOLUTION_INDEX
	tutorial_done = TUTORIAL_DEFAULT

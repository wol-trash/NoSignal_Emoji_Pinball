extends RefCounted
## 已安装应用仓库：桥接 Android 原生插件 AppListPlugin
## 无插件时 available=false，UI 显示降级提示，不伪造数据。
##
## 原生插件方法约定（Java 侧）：
##   String getInstalledAppsEnvelope() -> JSON: [{package,label,system}]
##   String getAppIconBase64(package)  -> PNG 的 Base64（失败返回空串）
##   void   openSystemHome()           -> 返回系统桌面（不改默认桌面）

const AppIconCache = preload("res://scripts/app_icon_cache.gd")

const PLUGIN_NAME := "AppListPlugin"
const SELF_PACKAGE := "com.nosignal.emojipinball"
const APP_BALL_SIZE := Vector2(96, 96)

static var _apps: Array = []
static var _loaded := false
static var _error := ""
static var _test_provider: Callable = Callable()


static func plugin() -> Object:
	var hs := Engine.has_singleton(PLUGIN_NAME)
	print("[AppsRepo] has_singleton(%s)=%s" % [PLUGIN_NAME, hs])
	print("[AppsRepo] ALL singletons: %s" % Engine.get_singleton_list())
	if hs:
		var p := Engine.get_singleton(PLUGIN_NAME)
		print("[AppsRepo] get_singleton -> %s" % p)
		return p
	print("[AppsRepo] plugin() returning NULL")
	return null


static func is_available() -> bool:
	return plugin() != null or _test_provider.is_valid()


static func last_error() -> String:
	return _error


## 测试注入：Func() -> Array[{package,label,system}]，以及可选的图标提供者由图标缓存旁路
static func set_test_provider(provider: Callable) -> void:
	_test_provider = provider
	_loaded = false
	_apps.clear()


static func refresh() -> void:
	_loaded = true
	_apps.clear()
	_error = ""
	var raw: Variant = null
	if _test_provider.is_valid():
		raw = _test_provider.call()
	elif plugin() != null:
		raw = plugin().call("getInstalledAppsEnvelope")
	else:
		_error = "未检测到应用扩展"
		return

	if raw is String:
		var parsed: Variant = JSON.parse_string(raw)
		if parsed is Array:
			raw = parsed
		else:
			_error = "应用列表解析失败"
			return
	if not raw is Array:
		_error = "应用列表为空"
		return

	for entry in raw:
		if not entry is Dictionary:
			continue
		var pkg := String(entry.get("package", ""))
		if pkg.is_empty() or pkg == SELF_PACKAGE:
			continue
		if bool(entry.get("system", false)):
			continue
		_apps.append({
			"package": pkg,
			"label": String(entry.get("label", pkg)),
		})
	_apps.sort_custom(func(a, b): return String(a["label"]).naturalnocasecmp_to(String(b["label"])) < 0)
	if _apps.is_empty():
		# 空列表也给出明确降级提示，避免应用页只有空白
		_error = "未发现可添加的应用"


## 转换为桌板条目（render:"app"），与 ItemsDB 条目结构保持一致
static func items() -> Array:
	if not _loaded:
		refresh()
	var out: Array = []
	for app in _apps:
		out.append({
			"id": "app:" + String(app["package"]),
			"name": String(app["label"]),
			"category": "app",
			"render": "app",
			"asset": String(app["package"]),
			"size": [APP_BALL_SIZE.x, APP_BALL_SIZE.y],
		})
	return out


static func count() -> int:
	if not _loaded:
		refresh()
	return _apps.size()


## 取应用图标：优先读本地缓存，缓存缺失再问原生插件
static func icon(package: String) -> Texture2D:
	var cached := AppIconCache.load_cached(package)
	if cached != null:
		return cached

	if not package.is_empty():
		var b64 := ""
		if _test_provider.is_valid():
			b64 = ""
		elif plugin() != null:
			b64 = String(plugin().call("getAppIconBase64", package))
		if not b64.is_empty():
			return AppIconCache.load_or_store(package, Marshalls.base64_to_raw(b64))
	return null


## 返回系统桌面：显式指定 com.mitv.tvhome；不改默认桌面、不禁用任何组件
static func open_system_home() -> bool:
	if plugin() != null:
		plugin().call("openSystemHome")
		return true
	return false

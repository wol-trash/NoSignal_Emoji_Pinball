extends RefCounted
## 应用图标本地缓存：user://app_icons/<package>.png
## 首次从原生插件取 PNG 落盘，之后直接读盘解码，避免每次切 Tab 都走 JNI。

const DIR := "user://app_icons"
const ICON_MAX := 128

# 内存级缓存：分辨率切换会触发桌板重建，避免每次重复读盘 + PNG 解码
static var _memory: Dictionary = {}


static func _path_for(pkg: String) -> String:
	var safe := pkg.replace("/", "_").replace(":", "_").replace("\\", "_")
	return "%s/%s.png" % [DIR, safe]


static func ensure_dir() -> void:
	if not DirAccess.dir_exists_absolute(DIR):
		DirAccess.make_dir_recursive_absolute(DIR)


static func load_cached(pkg: String) -> Texture2D:
	if _memory.has(pkg):
		return _memory[pkg]
	var path := _path_for(pkg)
	if not FileAccess.file_exists(path):
		return null
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		return null
	var tex := _decode(bytes)
	if tex != null:
		_memory[pkg] = tex
	return tex


## 有 PNG 数据则写入缓存并返回纹理；无数据则尝试读旧缓存
static func load_or_store(pkg: String, png_bytes: PackedByteArray) -> Texture2D:
	if png_bytes.is_empty():
		return load_cached(pkg)
	ensure_dir()
	var f := FileAccess.open(_path_for(pkg), FileAccess.WRITE)
	if f != null:
		f.store_buffer(png_bytes)
		f.close()
	var tex := _decode(png_bytes)
	if tex != null:
		_memory[pkg] = tex
	return tex


static func _decode(png_bytes: PackedByteArray) -> Texture2D:
	var img := Image.new()
	if img.load_png_from_buffer(png_bytes) != OK:
		return null
	if img.get_width() > ICON_MAX or img.get_height() > ICON_MAX:
		img.resize(ICON_MAX, ICON_MAX, Image.INTERPOLATE_BILINEAR)
	return ImageTexture.create_from_image(img)

# 「无信号」Android 原生构建说明（阶段六）

本目录承载两项原生能力的**源码与构建步骤**：应用列表桥接插件 `AppListPlugin`，以及「可选桌面」注册。

> 当前开发机（2026-11-21）只有 SDK Platform 34 / Build-Tools 33-34，缺 Platform 36、Build-Tools 36.1.0 与 NDK，
> **未在本机编译 AAR / APK**。以下步骤在具备完整环境的机器上执行即可。
> 插件缺失时游戏会自动降级：应用页显示提示文案，「返回系统桌面」入口隐藏，其余功能不受影响。

---

## 一、AppListPlugin（应用列表 + 图标 + 返回桌面）

### 文件

```
android/plugins/AppListPlugin/
├── AppListPlugin.gdap
├── build.gradle
└── src/main/
    ├── AndroidManifest.xml
    └── java/com/nosignal/applist/AppListPlugin.java
```

### GDScript 侧约定

| 方法 | 返回 | 说明 |
| --- | --- | --- |
| `getInstalledAppsEnvelope()` | `String`（JSON 数组） | `[{"package","label","system"}]`，仅枚举有启动图标的包 |
| `getAppIconBase64(pkg)` | `String` | PNG 的 Base64，最长边压到 128px；失败为空串 |
| `openSystemHome()` | `void` | 优先 `com.mitv.tvhome` 的 HOME 入口，失败退化为通用 HOME intent |

调用方式：

```gdscript
var p = Engine.get_singleton("AppListPlugin")
var raw = p.call("getInstalledAppsEnvelope")
```

### 包可见性（Android 11+）

- 插件 manifest 已声明 `android.permission.QUERY_ALL_PACKAGES` 与 `<queries>`（LAUNCHER / HOME）。
- 只读枚举，不做任何系统写入。
- 部分定制 ROM 会二次收紧可见性；此时列表可能不全，但不会崩溃（原生层异常全部吞掉并返回空数组）。

### 32 / 64 位兼容

插件是**纯 Java（dex）实现，不含 `.so`**，同一份 AAR 可同时用于：
- `armeabi-v7a`（小米电视 5 Pro 的 32 位系统）
- `arm64-v8a`（其他 64 位电视）

因此无需为两种架构分别编译。

### 构建步骤

1. 安装 JDK 17，并配置 `JAVA_HOME`。
2. 安装 Android SDK：Platform 36、Build-Tools 36.1.0、Platform-Tools；`ANDROID_HOME` 指向 SDK 根目录。
3. Godot 编辑器 → `项目 > 安装 Android 构建模板`，生成 `android/build/`。
4. 确认 `android/plugins/AppListPlugin/AppListPlugin.gdap` 存在（本仓库已提供）。
5. 导出预设 `Android TV` → 勾选 `使用 Gradle 构建`；在 `插件` 页勾选 `AppListPlugin`。
6. 架构保持 `armeabi-v7a=true`；如需 64 位设备包，另存一份预设并勾选 `arm64-v8a`。
7. 导出。Godot 会先生成 `AppListPlugin-release.aar`，再打包进 APK。

### 验证

```powershell
# 安装后确认插件已注册
adb shell am start -n com.nosignal.emojipinball/com.godot.game.GodotApp
adb logcat -s godot | Select-String "AppListPlugin"

# 检查 APK 是否包含包可见性声明
aapt dump permissions build\NoSignalEmojiPinball_v0.5.0_arm32.apk
```

---

## 二、桌面相关（仅保留「返回系统桌面」，不自声明为桌面）

本应用**不具备、也不规划桌面功能**，因此已**移除**向系统声明自身为桌面的全部逻辑：

- `export_presets.cfg` 不再设置 `screen/support_home`（默认 false）；
- 启动 Activity 的 intent-filter 不再附带 `android.intent.category.HOME`；
- 已删除兜底注入脚本 `tools/android_patch_home_intent.ps1`。

仅保留**应用内「返回系统桌面」入口**（设置中心 → 返回系统桌面，仅在插件可用时显示）：
实现只发送 HOME intent 拉起系统当前默认桌面，**不会**：
- 声明自身为桌面 / 出现在桌面选择列表；
- 修改默认桌面；
- `pm disable` / `pm uninstall` 任何桌面包；
- 触碰 `com.mitv.tvhome`。

为此插件 manifest 仍保留 `<queries>` 中的 `MAIN/HOME`（用于查询系统桌面应用以解析 `com.mitv.tvhome`），这**不是**自声明。

---

## 三、回滚清屏

如需彻底退回到「非桌面 / 无插件」状态：

1. 导出预设取消勾选 `使用 Gradle 构建` 与 `AppListPlugin`；
2. 确保未设置 `screen/support_home`（已移除，不自声明桌面）；
3. 重新导出并覆盖安装。

游戏侧无需改动：`AppsRepo.plugin()` 返回 `null` 时会自动走降级路径。

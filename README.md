# 无信号 Emoji 弹珠 · NoSignal Emoji Pinball

> 一个给 Android TV 大屏用的**互动解压屏幕保护程序**。纯黑背景 + 无重力游走的 Emoji / 图标 / 应用图标，遥控器一按，生成新的游走体；再一按，桌板拉出来选更多。没有得分、没有失败、没有目标——纯粹让电视屏幕"有事做"。

---

## ✨ 这是什么

- **不是**传统弹球游戏：没有重力、没有挡板、没有得分机制。
- **是**一个"互动屏幕保护程序"（Interactive Screensaver）：让电视大屏在"无信号"或待机场景下，有东西可以看、可以玩、可以用遥控器互动。
-零重力 + 边缘随机扰动，做出"永不停歇、永不规则"的乱跳。

### 核心玩法

| 元素 | 说明 |
| --- | --- |
| 主画面 | 纯黑背景，多个物体（Emoji / 无信号框 / 应用图标）自由游走 |
| 物理 | 零重力（`Gravity = 0`），边界碰撞带 ±15° 随机扰动，**绝不镜面反射** |
| 遥控器 | 确认键 = 生成新物体；返回键 = 呼出/收起桌板；方向键 = 桌板内导航 |
| 桌板 | 屏幕底部 1/4 高度，毛玻璃质感，分类 Tab（全部 / 电视 / Emoji / 应用 / 设置） |
| 退出 | **返回键绝不直接退出**，必须经过"退出软件" → 确认弹窗（默认焦点在"取消"） |
| 上限 | 同屏最多 120 个游走体，超出自动淘汰最旧的 |

### 亮点

- **AppListPlugin**：原生 Android 插件桥接系统已安装应用 + 图标，"应用"也能作为游走物体——你的 TV 桌面就是弹珠池
- **优雅降级**：插件缺失时自动隐藏应用分类，核心玩法不受影响
- **分辨率自适应**：720p / 1080p / 4K 通吃，基准 1920×1080 设计稿 canvas_items 等比缩放
- **Compatibility 渲染器友好**：面向 Android TV 设备（GPU 普遍有限），毛玻璃采用"半透明底 + 细噪声纹理"方案而非真高斯模糊，零性能负担

---

## 📦 技术栈

| 项 | 值 |
| --- | --- |
| 引擎 | Godot 4.7.2 stable |
| 渲染 | GL Compatibility（OpenGL 兼容管线） |
| 物理 | Jolt Physics，2D 默认重力 0 |
| 视口 | 1920×1080 横屏，`canvas_items` 拉伸 |
| 目标设备 | Android TV（支持 armeabi-v7a 或 arm64-v8a 的电视盒子 / 智能电视） |
| 原生插件 | `AppListPlugin`（纯 Java、无 `.so`，32/64 位同用一份 AAR） |
| 包名 | `com.nosignal.emojipinball` |

### 目录结构

```
scenes/      主场景 main.tscn + 游走球 ball.tscn
scripts/     main / ball / board_panel / exit_confirm / apps_repo / app_config / …
android/     AppListPlugin 源码 + 完整构建说明（README_BUILD.md）
addons/      godot_mcp 等编辑器插件
data/        Emoji / 条目数据库
assets/      图标、纹理等资源
build/       导出产物（.gitignore 已忽略，APK 走 GitHub Releases）
```

---

## 🚀 安装到电视

### 方式一：给 AI Agent 的一键提示词

如果你在用支持 MCP / Shell 执行的 AI Agent，直接把下面这段给它：

```
帮我把 APK 装到我的电视。按 adb-tv-install skill 的 6 步走：
1) 先确认 APK 路径（我会告诉你具体路径，或从 build/ 目录找最新的 APK）
2) 重启 adb daemon（kill-server → start-server）
3) connect <电视IP>:5555
4) adb devices 确认设备在线、状态是 device
5) 先 uninstall com.nosignal.emojipinball（清旧版，签名不一样），再 install -r -t
6) am start 启动 + ps 验证进程活着；如果 DEAD 抓 logcat 看崩溃原因

每步都贴出命令和输出，不要跳过。
安全红线：不执行 pm disable-user / pm uninstall 系统包。
```

Agent 会自动完成整个流程，每步给你看原始输出。如果连接失败、签名不匹配、进程被杀等，Agent 会把具体错误贴出来。

### 方式二：人工 ADB 命令

想要手动执行的，按这个顺序来。PowerShell 5 环境，**adb 不在 PATH 里**，要全路径调用。

```powershell
# 0. 定义变量（每次新会话先跑这三行，按你机器实际情况填）
$adb = "<你的adb.exe完整路径>"       # 例：C:\Users\你的用户名\platform-tools\adb.exe
$tv_target = "<电视IP>:5555"          # 例：192.168.1.21:5555
$apk = "<APK的完整路径>"               # 例：C:\Users\<你的用户名>\Downloads\NoSignalEmojiPinball_v0.5.0_gradle_signed.apk

# 1. 重启 adb server（推荐，避免 stale connection）
& $adb kill-server 2>$null; Start-Sleep 1; & $adb start-server

# 2. 连接电视（首次会弹"允许 USB 调试"，记得在电视上点确认）
& $adb connect $tv_target

# 3. 确认设备在线（输出里要有 $tv_target   device 这一行）
& $adb devices -l

# 4. 装包（先卸载旧版，签名不一样会 install 失败；-r 覆盖保留数据，-t 允许 test APK）
& $adb -s $tv_target uninstall com.nosignal.emojipinball 2>&1
& $adb -s $tv_target install -r -t $apk 2>&1

# 5. 启动 + 验证存活
& $adb -s $tv_target shell "am start -n com.nosignal.emojipinball/com.godot.game.GodotApp"
Start-Sleep 12
& $adb -s $tv_target shell "ps -A | grep emojipinball || echo DEAD"

# 如果进程 DEAD，抓 logcat 看崩溃原因
& $adb -s $tv_target logcat -d | Select-String "FATAL|AndroidRuntime|emojipinball" | Select-Object -Last 10
```

### 常见错误速查

| 报错 | 原因 | 解决 |
| --- | --- | --- |
| `cannot connect (10060)` | 电视无线调试没开 | 电视：设置 → 开发者选项 → 打开无线调试 |
| `device is offline` | 电视端授权弹窗没点 | 电视上点"允许 USB 调试" |
| `INSTALL_FAILED_UPDATE_INCOMPATIBLE` | 旧版签名不同 | 必须先 uninstall 再 install |
| `INSTALL_FAILED_NO_MATCHING_ABIS` | APK 是 64 位，电视是 32 位 | 确认 APK 是 arm32 版本 |
| `INSTALL_FAILED_VERIFICATION_FAILURE` | 电视安全校验拦了 | 电视：设置 → 安全 → 允许未知来源（不同品牌路径略有差异） |

---

## 🛠 构建

完整的 AAR / APK 构建步骤、Android 包可见性声明、32/64 位兼容与回滚方法见 [android/README_BUILD.md](android/README_BUILD.md)。

> 注意：AppListPlugin 是**纯 Java 实现**，不含 `.so`，同一份 AAR 可用于 armeabi-v7a 和 arm64-v8a。插件缺失时游戏自动降级——应用分类隐藏，其余功能正常。

---

## 🏷 版本

测试版（prerelease）APK 逐个发布在 GitHub Releases：

`v0.1.0 → v0.2.0 → v0.3.0 → v0.4.0 → v0.4.1 → v0.5.0`

每个 Release 附对应 APK 资产，tag 名与版本号对应（纯 `vX.Y.Z`，不带 -alpha / -beta 后缀，测试版通过 `prerelease=true` 标记）。

---

## 📄 许可证

本项目代码采用 [Apache License 2.0](https://www.apache.org/licenses/LICENSE-2.0) 开源。

### 第三方资源

| 资源 | 来源 | 许可 |
| --- | --- | --- |
| Noto Emoji | [Google Fonts](https://fonts.google.com/noto-emoji) | SIL Open Font License 1.1 |
| Twemoji | [Twitter / X](https://twitter.github.io/twemoji/) | CC-BY 4.0 |

---

---

# NoSignal Emoji Pinball (English)

> An **interactive stress-relief screensaver** for Android TV big screens. Pure black background with zero-gravity drifting emojis, icons, and app icons. Press the remote's confirm button to spawn a new object; press again to pull up the board and browse more. No score, no failure, no objective—just a TV screen that's "doing something."

---

## What Is This?

- **Not** a traditional pinball game: no gravity, no flippers, no scoring mechanics.
- **It is** an "Interactive Screensaver": gives your TV big screen something to watch, play with, and interact with via remote during "No Signal" or standby scenarios.
- Zero gravity + random edge perturbation creates "perpetually chaotic, never repeating" bouncing.

### Core Gameplay

| Element | Description |
| --- | --- |
| Main screen | Pure black background, multiple objects (Emoji / No Signal frames / app icons) drifting freely |
| Physics | Zero gravity (`Gravity = 0`), boundary collisions with ±15° random perturbation, **no mirror reflection ever** |
| Remote | Confirm = spawn new object; Back = toggle board; D-Pad = navigate within board |
| Board | Bottom 1/4 of screen, frosted-glass aesthetic, category tabs (All / TV / Emoji / Apps / Settings) |
| Exit | **Back key never exits directly**, must go through "Exit App" → confirmation dialog (default focus on "Cancel") |
| Limit | Max 120 objects on screen; oldest auto-evicted when exceeded |

### Highlights

- **AppListPlugin**: Native Android plugin that bridges system-installed apps + icons—apps can become drifting objects too. Your TV home screen is the pinball pool.
- **Graceful degradation**: When the plugin is missing, the Apps category auto-hides; core gameplay unaffected.
- **Resolution adaptive**: Works on 720p / 1080p / 4K, scales from 1920×1080 design baseline via `canvas_items` stretch.
- **Compatibility renderer friendly**: For Android TV devices (limited GPU), frosted-glass uses "semi-transparent base + fine noise texture" instead of real Gaussian blur—zero performance cost.

---

## Tech Stack

| Item | Value |
| --- | --- |
| Engine | Godot 4.7.2 stable |
| Rendering | GL Compatibility (OpenGL compatibility pipeline) |
| Physics | Jolt Physics, 2D default gravity 0 |
| Viewport | 1920×1080 landscape, `canvas_items` stretch |
| Target | Android TV (TV boxes / smart TVs supporting armeabi-v7a or arm64-v8a) |
| Native Plugin | `AppListPlugin` (pure Java, no `.so`, single AAR works for 32/64-bit) |
| Package | `com.nosignal.emojipinball` |

### Directory Structure

```
scenes/      Main scene main.tscn + drifting ball ball.tscn
scripts/     main / ball / board_panel / exit_confirm / apps_repo / app_config / …
android/     AppListPlugin source + full build docs (README_BUILD.md)
addons/      godot_mcp and other editor plugins
data/        Emoji / entry database
assets/      Icons, textures and other resources
build/       Export artifacts (ignored by .gitignore; APKs shipped via GitHub Releases)
```

---

## Install to TV

### Option 1: AI Agent One-Click Prompt

If you're using an AI Agent that supports MCP / Shell execution, just give it this:

```
Install this APK to my TV. Follow the 6 steps from the adb-tv-install skill:
1) Confirm the APK path (I'll tell you the exact path, or find the latest in build/)
2) Restart adb daemon (kill-server → start-server)
3) connect <TV_IP>:5555
4) adb devices to confirm device online, status "device"
5) uninstall com.nosignal.emojipinball first (clear old version, different signature), then install -r -t
6) am start to launch + ps to verify process is alive; if DEAD, grab logcat for crash reason

Show command and output for every step, don't skip any.
Safety rule: Do NOT execute pm disable-user / pm uninstall for system packages.
```

The agent will complete the entire flow, showing you raw output at each step. If connection fails, signature mismatch, process killed, etc.—the agent will surface the specific error.

### Option 2: Manual ADB Commands

For manual execution, follow this order. PowerShell 5 environment, **adb is NOT in PATH**, use full paths.

```powershell
# 0. Define variables (run these 3 lines in each new session, fill with your machine's actual values)
$adb = "<full path to your adb.exe>"       # e.g. C:\Users\<YourName>\platform-tools\adb.exe
$tv_target = "<TV_IP>:5555"                 # e.g. 192.168.1.21:5555
$apk = "<full path to the APK>"             # e.g. C:\Users\<YourName>\Downloads\NoSignalEmojiPinball_v0.5.0_gradle_signed.apk

# 1. Restart adb server (recommended, avoids stale connection)
& $adb kill-server 2>$null; Start-Sleep 1; & $adb start-server

# 2. Connect to TV (first time will pop up "Allow USB debugging", tap Confirm on the TV)
& $adb connect $tv_target

# 3. Verify device online (output must show $tv_target   device)
& $adb devices -l

# 4. Install (uninstall old version first—different signature will fail; -r preserves data, -t allows test APK)
& $adb -s $tv_target uninstall com.nosignal.emojipinball 2>&1
& $adb -s $tv_target install -r -t $apk 2>&1

# 5. Launch + verify process alive
& $adb -s $tv_target shell "am start -n com.nosignal.emojipinball/com.godot.game.GodotApp"
Start-Sleep 12
& $adb -s $tv_target shell "ps -A | grep emojipinball || echo DEAD"

# If process DEAD, grab logcat for crash reason
& $adb -s $tv_target logcat -d | Select-String "FATAL|AndroidRuntime|emojipinball" | Select-Object -Last 10
```

### Common Errors Quick Reference

| Error | Cause | Fix |
| --- | --- | --- |
| `cannot connect (10060)` | TV wireless debugging not enabled | TV: Settings → Developer Options → Enable Wireless Debugging |
| `device is offline` | TV authorization popup not confirmed | Tap "Allow USB debugging" on the TV |
| `INSTALL_FAILED_UPDATE_INCOMPATIBLE` | Old version has different signature | Must uninstall before install |
| `INSTALL_FAILED_NO_MATCHING_ABIS` | APK is 64-bit, TV is 32-bit | Confirm APK is arm32 build |
| `INSTALL_FAILED_VERIFICATION_FAILURE` | TV security blocked it | TV: Settings → Security → Allow Unknown Sources (path varies by brand) |

---

## Build

Full AAR / APK build steps, Android package visibility declarations, 32/64-bit compatibility and rollback methods: see [android/README_BUILD.md](android/README_BUILD.md).

> **Note**: AppListPlugin is a **pure Java implementation** with no `.so`—the same AAR works for both armeabi-v7a and arm64-v8a. When the plugin is missing, the app auto-degrades: Apps category hides, everything else works.

---

## Versions

Prerelease APKs are published individually on GitHub Releases:

`v0.1.0 → v0.2.0 → v0.3.0 → v0.4.0 → v0.4.1 → v0.5.0`

Each Release includes the corresponding APK asset. Tag name matches version number (pure `vX.Y.Z`, no -alpha / -beta suffix; prereleases marked via `prerelease=true`).

---

## License

This project's code is open-sourced under [Apache License 2.0](https://www.apache.org/licenses/LICENSE-2.0).

### Third-Party Resources

| Resource | Source | License |
| --- | --- | --- |
| Noto Emoji | [Google Fonts](https://fonts.google.com/noto-emoji) | SIL Open Font License 1.1 |
| Twemoji | [Twitter / X](https://twitter.github.io/twemoji/) | CC-BY 4.0 |

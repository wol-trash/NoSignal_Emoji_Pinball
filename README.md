# NoSignal Emoji Pinball

> An **interactive stress-relief screensaver** for Android TV big screens.

[中文](README_CN.md) · [English](README.md)

---

## ✨ What Is This?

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

## 📦 Tech Stack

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

## 🚀 Install to TV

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

## 🛠 Build

Full AAR / APK build steps, Android package visibility declarations, 32/64-bit compatibility and rollback methods: see [android/README_BUILD.md](android/README_BUILD.md).

> **Note**: AppListPlugin is a **pure Java implementation** with no `.so`—the same AAR works for both armeabi-v7a and arm64-v8a. When the plugin is missing, the app auto-degrades: Apps category hides, everything else works.

---

## 🏷 Versions

Prerelease APKs are published individually on GitHub Releases:

`v0.1.0 → v0.2.0 → v0.3.0 → v0.4.0 → v0.4.1 → v0.5.0`

Each Release includes the corresponding APK asset. Tag name matches version number (pure `vX.Y.Z`, no -alpha / -beta suffix; prereleases marked via `prerelease=true`).

---

## 📄 License

This project's code is open-sourced under [Apache License 2.0](https://www.apache.org/licenses/LICENSE-2.0).

### Third-Party Resources

| Resource | Source | License |
| --- | --- | --- |
| Noto Emoji | [Google Fonts](https://fonts.google.com/noto-emoji) | SIL Open Font License 1.1 |
| Twemoji | [Twitter / X](https://twitter.github.io/twemoji/) | CC-BY 4.0 |

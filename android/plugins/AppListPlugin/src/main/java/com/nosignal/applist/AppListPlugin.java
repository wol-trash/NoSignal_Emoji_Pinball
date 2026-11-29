package com.nosignal.applist;

import android.app.Activity;
import android.content.ActivityNotFoundException;
import android.content.Intent;
import android.content.pm.ApplicationInfo;
import android.content.pm.PackageManager;
import android.content.pm.ResolveInfo;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.drawable.BitmapDrawable;
import android.graphics.drawable.Drawable;
import android.util.Base64;

import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.UsedByGodot;
import org.json.JSONArray;
import org.json.JSONObject;

import java.io.ByteArrayOutputStream;
import java.util.HashSet;
import java.util.List;
import java.util.Set;

/**
 * AppListPlugin —— 「无信号」弹珠游戏的原生桥接层。
 *
 * 设计约束（对应阶段六需求）：
 * 1) 只做 dex 层实现，不含任何 .so：同一份 AAR 在 armeabi-v7a / arm64-v8a 上均可加载；
 * 2) 通过 <queries> + QUERY_ALL_PACKAGES 适配 Android 11+ 的包可见性限制；
 * 3) 只读取已安装应用与图标，不写系统设置；openSystemHome 仅发送 HOME intent，
 *    绝不修改默认桌面、绝不禁用 com.mitv.tvhome。
 *
 * GDScript 调用方式：
 *   var p = Engine.get_singleton("AppListPlugin")
 *   p.call("getInstalledAppsEnvelope")   -> String(JSON Array)
 *   p.call("getAppIconBase64", pkg)      -> String(Base64 PNG，失败为空串)
 *   p.call("openSystemHome")             -> void
 */
public class AppListPlugin extends GodotPlugin {

    private static final String PLUGIN_NAME = "AppListPlugin";
    private static final int ICON_MAX = 128; // 与 GDScript 侧 APP_BALL_SIZE 对齐
    private static final String MI_HOME_PACKAGE = "com.mitv.tvhome";

    public AppListPlugin(Godot godot) {
        super(godot);
    }

    @Override
    public String getName() {
        return PLUGIN_NAME;
    }

    /**
     * 返回设备上「有启动图标」的应用列表。
     * JSON: [{"package":"...","label":"...","system":true|false}, ...]
     * 过滤逻辑（自身/系统应用）放在 GDScript 侧，原生层只如实上报。
     */
    @SuppressWarnings("deprecation")
    @UsedByGodot
    public String getInstalledAppsEnvelope() {
        Activity activity = getActivity();
        if (activity == null) {
            return "[]";
        }
        PackageManager pm = activity.getPackageManager();
        Intent launcher = new Intent(Intent.ACTION_MAIN);
        launcher.addCategory(Intent.CATEGORY_LAUNCHER);

        List<ResolveInfo> resolved;
        try {
            // 使用旧签名以保证 Android 5.0 ~ 14 全兼容；API 33+ 仍可用
            resolved = pm.queryIntentActivities(launcher, 0);
        } catch (Exception e) {
            return "[]";
        }

        JSONArray out = new JSONArray();
        Set<String> seen = new HashSet<>();
        if (resolved == null) {
            return out.toString();
        }
        for (ResolveInfo info : resolved) {
            if (info == null || info.activityInfo == null) {
                continue;
            }
            ApplicationInfo appInfo = info.activityInfo.applicationInfo;
            if (appInfo == null || appInfo.packageName == null) {
                continue;
            }
            String pkg = appInfo.packageName;
            if (pkg.isEmpty() || !seen.add(pkg)) {
                continue;
            }
            try {
                JSONObject item = new JSONObject();
                item.put("package", pkg);
                CharSequence label = info.loadLabel(pm);
                item.put("label", label != null ? label.toString() : pkg);
                item.put("system", (appInfo.flags & ApplicationInfo.FLAG_SYSTEM) != 0);
                out.put(item);
            } catch (Exception ignored) {
                // 单个应用解析失败不影响整体列表
            }
        }
        return out.toString();
    }

    /**
     * 返回应用图标的 PNG Base64（最长边压到 128px，降低跨进程传输与缓存开销）。
     * 失败返回空串，GDScript 侧回退为首字母卡片。
     */
    @UsedByGodot
    public String getAppIconBase64(String packageName) {
        Activity activity = getActivity();
        if (activity == null || packageName == null || packageName.isEmpty()) {
            return "";
        }
        try {
            PackageManager pm = activity.getPackageManager();
            Drawable drawable = pm.getApplicationIcon(packageName);
            Bitmap bitmap = toBitmap(drawable, ICON_MAX);
            if (bitmap == null) {
                return "";
            }
            ByteArrayOutputStream bos = new ByteArrayOutputStream();
            bitmap.compress(Bitmap.CompressFormat.PNG, 100, bos);
            return Base64.encodeToString(bos.toByteArray(), Base64.NO_WRAP);
        } catch (Exception e) {
            return "";
        }
    }

    private static Bitmap toBitmap(Drawable drawable, int maxSize) {
        if (drawable == null) {
            return null;
        }
        if (drawable instanceof BitmapDrawable) {
            Bitmap raw = ((BitmapDrawable) drawable).getBitmap();
            if (raw != null) {
                return scaleDown(raw, maxSize);
            }
        }
        int w = Math.max(1, drawable.getIntrinsicWidth());
        int h = Math.max(1, drawable.getIntrinsicHeight());
        Bitmap bitmap = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888);
        Canvas canvas = new Canvas(bitmap);
        drawable.setBounds(0, 0, w, h);
        drawable.draw(canvas);
        return scaleDown(bitmap, maxSize);
    }

    private static Bitmap scaleDown(Bitmap src, int maxSize) {
        int w = src.getWidth();
        int h = src.getHeight();
        int longSide = Math.max(w, h);
        if (longSide <= maxSize || longSide <= 0) {
            return src;
        }
        float ratio = (float) maxSize / (float) longSide;
        int nw = Math.max(1, Math.round(w * ratio));
        int nh = Math.max(1, Math.round(h * ratio));
        return Bitmap.createScaledBitmap(src, nw, nh, true);
    }

    /**
     * 回到系统桌面。优先启动小米原生桌面包（只指定包名解析 HOME，不改默认桌面），
     * 失败时退化为通用 HOME intent（由系统按当前默认桌面处理）。
     */
    @UsedByGodot
    public void openSystemHome() {
        Activity activity = getActivity();
        if (activity == null) {
            return;
        }
        Intent home = new Intent(Intent.ACTION_MAIN);
        home.addCategory(Intent.CATEGORY_HOME);
        home.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        home.setPackage(MI_HOME_PACKAGE);
        try {
            activity.startActivity(home);
            return;
        } catch (ActivityNotFoundException ignored) {
            // 非小米设备或该包不存在时继续走通用方案
        }
        Intent generic = new Intent(Intent.ACTION_MAIN);
        generic.addCategory(Intent.CATEGORY_HOME);
        generic.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        try {
            activity.startActivity(generic);
        } catch (ActivityNotFoundException ignored) {
            // 无任何 HOME 实现时不崩溃
        }
    }
}

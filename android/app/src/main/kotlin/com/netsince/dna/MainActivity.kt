package com.netsince.dna

import android.content.ComponentName
import android.content.pm.PackageManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    companion object {
        private const val CHANNEL = "com.netsince.dna/app_icon"
        private const val PUBLIC_STORAGE_CHANNEL = "com.netsince.dna/public_storage"
        private val ALIASES = listOf(
            "MainActivityDefault",
            "MainActivityAlt",
            "MainActivityGongzouchao",
            "MainActivityRenr",
            "MainActivityYurugongzou",
            "MainActivityZouchao",
            "MainActivityZouhuan",
            "MainActivityZoushen",
        )
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method != "setIcon") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val name = call.argument<String>("name")
                if (name == null || !ALIASES.contains(name)) {
                    result.error("INVALID_ALIAS", "Unknown alias: $name", null)
                    return@setMethodCallHandler
                }
                try {
                    val pm = packageManager
                    val packageName = applicationContext.packageName
                    // 先启用目标 alias，再禁用其余，避免桌面入口短暂消失导致“应用未安装”。
                    pm.setComponentEnabledSetting(
                        ComponentName(packageName, "$packageName.$name"),
                        PackageManager.COMPONENT_ENABLED_STATE_ENABLED,
                        PackageManager.DONT_KILL_APP,
                    )
                    for (alias in ALIASES) {
                        if (alias == name) continue
                        pm.setComponentEnabledSetting(
                            ComponentName(packageName, "$packageName.$alias"),
                            PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                            PackageManager.DONT_KILL_APP,
                        )
                    }
                    result.success(null)
                } catch (e: Exception) {
                    result.error("SET_ICON_FAILED", e.message, null)
                }
            }

        // 每日自动备份要落在用户找得到的地方：写进公共下载目录（Download/DNA/）。
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, PUBLIC_STORAGE_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "publishDownload" -> {
                        val path = call.argument<String>("path")
                        val name = call.argument<String>("name")
                        if (path == null || name == null) {
                            result.error("BAD_ARGS", "path/name required", null)
                            return@setMethodCallHandler
                        }
                        try {
                            result.success(PublicDownloads.publish(applicationContext, path, name))
                        } catch (e: Exception) {
                            result.error("PUBLISH_FAILED", e.message, null)
                        }
                    }
                    "pruneDownloads" -> {
                        val prefix = call.argument<String>("prefix") ?: ""
                        val keep = call.argument<Int>("keep") ?: 5
                        try {
                            PublicDownloads.prune(applicationContext, prefix, keep)
                            result.success(null)
                        } catch (e: Exception) {
                            result.error("PRUNE_FAILED", e.message, null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }
}

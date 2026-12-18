package com.netsince.dna

import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Bundle
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    companion object {
        private const val CHANNEL = "com.netsince.dna/app_icon"
        private const val SPEECH_CHANNEL = "com.netsince.dna/speech"
        private const val SPEECH_PERMISSION_REQUEST = 7001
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

    private var speechChannel: MethodChannel? = null
    private var recognizer: SpeechRecognizer? = null
    private var speechListening: Boolean = false
    private var pendingPermissionStart: Boolean = false
    private var lastSpeechText: String = ""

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

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.netsince.dna/updater")
            .setMethodCallHandler { call, result ->
                if (call.method != "installApk") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val path = call.argument<String>("path")
                if (path.isNullOrEmpty()) {
                    result.error("INVALID_PATH", "empty path", null)
                    return@setMethodCallHandler
                }
                try {
                    val file = java.io.File(path)
                    if (!file.exists()) {
                        result.error("NOT_FOUND", "file not found", null)
                        return@setMethodCallHandler
                    }
                    val uri = androidx.core.content.FileProvider.getUriForFile(
                        this,
                        "$packageName.fileprovider",
                        file,
                    )
                    val intent = Intent(Intent.ACTION_VIEW).apply {
                        setDataAndType(uri, "application/vnd.android.package-archive")
                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    }
                    startActivity(intent)
                    result.success(true)
                } catch (e: Exception) {
                    result.error("INSTALL_FAILED", e.message, null)
                }
            }

        speechChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SPEECH_CHANNEL)
        speechChannel?.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "start" -> {
                        if (!SpeechRecognizer.isRecognitionAvailable(this)) {
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        if (checkSelfPermission(android.Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
                            pendingPermissionStart = true
                            requestPermissions(arrayOf(android.Manifest.permission.RECORD_AUDIO), SPEECH_PERMISSION_REQUEST)
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        beginListening()
                        result.success(true)
                    }
                    "stop" -> {
                        try {
                            recognizer?.stopListening()
                        } catch (_: Exception) {}
                        result.success(null)
                    }
                    "cancel" -> {
                        try {
                            recognizer?.cancel()
                        } catch (_: Exception) {}
                        speechListening = false
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("SPEECH_FAILED", e.message, null)
            }
        }
    }

    private fun emitSpeech(method: String, value: Any?) {
        try {
            speechChannel?.invokeMethod(method, value)
        } catch (_: Exception) {}
    }

    private fun beginListening() {
        if (recognizer == null) {
            recognizer = SpeechRecognizer.createSpeechRecognizer(this).also { it.setRecognitionListener(speechListener) }
        }
        lastSpeechText = ""
        val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
            putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
            putExtra(RecognizerIntent.EXTRA_LANGUAGE, "zh-CN")
            putExtra(RecognizerIntent.EXTRA_LANGUAGE_PREFERENCE, "zh-CN")
            putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
            putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 1)
        }
        speechListening = true
        try {
            recognizer?.startListening(intent)
        } catch (e: Exception) {
            speechListening = false
            emitSpeech("error", "failed:${e.message}")
        }
    }

    private val speechListener = object : RecognitionListener {
        override fun onReadyForSpeech(params: Bundle?) {}
        override fun onBeginningOfSpeech() {}
        override fun onRmsChanged(rmsdB: Float) {}
        override fun onBufferReceived(buffer: ByteArray?) {}
        override fun onEndOfSpeech() {}
        override fun onEvent(eventType: Int, params: Bundle?) {}

        override fun onPartialResults(partialResults: Bundle?) {
            val text = partialResults?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull() ?: return
            if (text.isNotEmpty() && text != lastSpeechText) {
                lastSpeechText = text
                emitSpeech("partial", text)
            }
        }

        override fun onResults(results: Bundle?) {
            speechListening = false
            val text = results?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull() ?: lastSpeechText
            if (text.isNotEmpty()) {
                lastSpeechText = text
            }
            emitSpeech("final", text)
        }

        override fun onError(error: Int) {
            speechListening = false
            emitSpeech("error", error.toString())
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == SPEECH_PERMISSION_REQUEST) {
            val granted = grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
            if (pendingPermissionStart && granted) {
                pendingPermissionStart = false
                beginListening()
                emitSpeech("partial", "")
            } else {
                pendingPermissionStart = false
                emitSpeech("error", "permission_denied")
            }
        }
    }

    override fun onDestroy() {
        try {
            recognizer?.destroy()
        } catch (_: Exception) {}
        recognizer = null
        super.onDestroy()
    }
}

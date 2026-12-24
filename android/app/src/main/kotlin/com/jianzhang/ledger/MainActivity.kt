package com.jianzhang.ledger

import android.app.Activity
import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val io = Executors.newSingleThreadExecutor()
    private var pending: MethodChannel.Result? = null
    private var payload: ByteArray? = null
    private val maxBackup = 20 * 1024 * 1024
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.jianzhang.ledger/storage")
            .setMethodCallHandler { call, result ->
                if (call.method != "databaseKey") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val allowCreate = call.arguments == true
                io.execute {
                    try {
                        val key = DatabaseKey.load(applicationContext, allowCreate)
                        runOnUiThread {
                            try { result.success(key) } finally { key.fill(0) }
                        }
                    } catch (_: Exception) {
                        runOnUiThread { result.error("key_unavailable", "本机密钥不可用", null) }
                    }
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.jianzhang.ledger/files").setMethodCallHandler { call, response ->
            if (pending != null) { response.error("busy", "已有文件操作正在执行", null); return@setMethodCallHandler }
            try {
                when (call.method) {
                    "save" -> {
                        val name = call.argument<String>("name") ?: error("文件名缺失")
                        val mime = call.argument<String>("mime") ?: "application/octet-stream"
                        val bytes = call.argument<ByteArray>("bytes") ?: error("文件内容缺失")
                        require(bytes.size <= maxBackup) { "导出文件超过 20MB" }
                        pending = response; payload = bytes
                        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE); type = mime
                            putExtra(Intent.EXTRA_TITLE, name)
                        }
                        startActivityForResult(intent, 501)
                    }
                    "open" -> {
                        pending = response
                        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "*/*"
                        }
                        startActivityForResult(intent, 502)
                    }
                    else -> response.notImplemented()
                }
            } catch (e: Exception) {
                pending = null; payload = null
                response.error("file_error", e.message ?: "文件操作失败", null)
            }
        }
    }
    @Deprecated("Android Storage Access Framework callback")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != 501 && requestCode != 502) return
        val response = pending ?: return
        val bytes = payload
        pending = null; payload = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            response.success(if (requestCode == 501) false else null)
            return
        }
        io.execute {
            try {
                if (requestCode == 501) {
                    contentResolver.openOutputStream(uri, "wt")?.use { it.write(bytes ?: error("内容缺失")) } ?: error("无法写入文件")
                    runOnUiThread { response.success(true) }
                } else {
                    val loaded = contentResolver.openInputStream(uri)?.use { input ->
                        val output = ByteArrayOutputStream(); val buffer = ByteArray(8192)
                        while (true) { val n = input.read(buffer); if (n < 0) break
                            require(output.size() + n <= maxBackup) { "备份超过 20MB" }; output.write(buffer, 0, n) }
                        output.toByteArray()
                    } ?: error("无法读取文件")
                    runOnUiThread { response.success(loaded) }
                }
            } catch (e: Exception) {
                runOnUiThread { response.error("file_error", e.message ?: "文件操作失败", null) }
            }
        }
    }
    override fun onDestroy() {
        io.shutdown()
        super.onDestroy()
    }
}

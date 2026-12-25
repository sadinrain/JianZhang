package com.jianzhang.ledger

import android.app.Activity
import android.content.Intent
import android.app.NotificationManager
import android.content.ComponentName
import android.provider.Settings
import android.net.Uri
import android.os.Build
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
    private lateinit var smart: MethodChannel
    private var reading = false
    private var review: String? = null
    private var notice: String? = null
    private val refresh: () -> Unit = {
        runOnUiThread { if (!isDestroyed) smart.invokeMethod("changed",null) }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        handlePayment(intent)
    }

    @Suppress("DEPRECATION")
    private fun handlePayment(incoming: Intent) {
        if (incoming.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return
        when (incoming.action) {
            Suggestions.REVIEW -> {
                review=incoming.getStringExtra("draft")
                refresh()
            }
            Intent.ACTION_SEND -> {
                if (incoming.type?.startsWith("image/") != true) return
                val uri=runCatching { incoming.getParcelableExtra<Uri>(Intent.EXTRA_STREAM) }.getOrNull()
                recognize(uri)
            }
            else -> return
        }
        setIntent(Intent(this,MainActivity::class.java))
    }

    private fun recognize(uri: Uri?) {
        if (reading) {
            notice="正在识别上一张截图，请稍后重新分享"
            refresh()
            return
        }
        reading=true
        refresh()
        io.execute {
            val parsed=runCatching { ScreenshotReader.read(applicationContext,requireNotNull(uri)) }
            Suggestions.worker.execute {
                val result=runCatching {
                    parsed.getOrThrow()?.let { Suggestions.add(applicationContext,it,"截图",System.currentTimeMillis()) }
                }
                runOnUiThread {
                    reading=false
                    review=result.getOrNull()
                    if (review==null) notice=if(result.isFailure) "无法读取图片或保存草稿，请检查图片和待确认列表" else "未识别到金额，请分享清晰的支付截图或手动记账"
                    if(!isDestroyed) refresh()
                }
            }
        }
    }

    private fun configureSuggestions(engine: FlutterEngine) {
        smart=MethodChannel(engine.dartExecutor.binaryMessenger,"com.jianzhang.ledger/smart")
        Suggestions.changed=refresh
        smart.setMethodCallHandler { call, result ->
            val prefs=Suggestions.prefs(this)
            val manager=getSystemService(NotificationManager::class.java)
            try {
                when(call.method) {
                    "state","remove" -> {
                        val id=call.arguments as? String
                        Suggestions.worker.execute {
                            try {
                                if(call.method=="remove") Suggestions.remove(this,requireNotNull(id))
                                val pendingRows=Suggestions.read(this)
                                val rows=pendingRows.toString()
                                runOnUiThread {
                                    val open=review?.takeIf { id -> (0 until pendingRows.length()).any { pendingRows.getJSONObject(it).getString("id")==id } }
                                    result.success(mapOf("rows" to rows,"review" to open,"notice" to notice,
                                        "reading" to reading,"listen" to prefs.getBoolean("listen",false),
                                        "failed" to prefs.getBoolean("failed",false),
                                        "sources" to Suggestions.sources,
                                        "allowed" to Suggestions.sources.keys.filter { prefs.getBoolean(it,false) },
                                        "access" to if(Build.VERSION.SDK_INT>=27)
                                            manager.isNotificationListenerAccessGranted(ComponentName(this,PaymentListener::class.java))
                                        else Settings.Secure.getString(contentResolver,"enabled_notification_listeners")
                                            ?.split(':')?.any { ComponentName.unflattenFromString(it)?.packageName==packageName } == true,
                                        "alerts" to (manager.areNotificationsEnabled() && manager.getNotificationChannel("payment_reminders")?.importance != NotificationManager.IMPORTANCE_NONE)))
                                    if(open!=null) review=null
                                    notice=null
                                }
                            } catch (_: Exception) {
                                runOnUiThread { result.error("queue","待确认记录不可用，原数据已保留",null) }
                            }
                        }
                    }
                    "toggle" -> {
                        val key=requireNotNull(call.argument<String>("key"))
                        require(key=="listen" || key in Suggestions.sources || key=="failed")
                        prefs.edit().putBoolean(key,call.argument<Boolean>("value")==true).apply()
                        result.success(null)
                    }
                    "access" -> {
                        startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
                        result.success(null)
                    }
                    "alerts" -> {
                        if(Build.VERSION.SDK_INT>=33 && !manager.areNotificationsEnabled() && !prefs.getBoolean("asked",false)) {
                            prefs.edit().putBoolean("asked",true).apply()
                            requestPermissions(arrayOf(android.Manifest.permission.POST_NOTIFICATIONS),504)
                        } else {
                            startActivity(Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE,packageName))
                        }
                        result.success(null)
                    }
                    "image" -> {
                        startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE); type="image/*"
                        },503)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (_: Exception) { result.error("action","请在系统设置中检查权限",null) }
        }
        handlePayment(intent)
    }
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        configureSuggestions(flutterEngine)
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
        if (requestCode==503) {
            if (resultCode==Activity.RESULT_OK) recognize(data?.data)
            return
        }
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
        if (Suggestions.changed === refresh) Suggestions.changed=null
        io.shutdown()
        super.onDestroy()
    }
}

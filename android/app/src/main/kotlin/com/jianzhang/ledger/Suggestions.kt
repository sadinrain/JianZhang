package com.jianzhang.ledger

import android.app.*
import android.content.*
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import android.util.Base64
import org.json.JSONArray
import org.json.JSONObject
import java.security.KeyStore
import java.time.Instant
import java.time.ZoneId
import java.util.UUID
import java.util.concurrent.Executors
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

internal object Suggestions {
    const val REVIEW = "com.jianzhang.ledger.REVIEW"
    val sources = mapOf(
        "com.tencent.mm" to "微信", "com.eg.android.AlipayGphone" to "支付宝",
        "com.unionpay" to "云闪付", "cmb.pb" to "招商银行",
        "com.chinamworld.main" to "建设银行", "com.icbc" to "工商银行"
    )
    private const val alias = "com.jianzhang.ledger.suggestions.v1"
    private const val channel = "payment_reminders"
    val worker = Executors.newSingleThreadExecutor()
    @Volatile var changed: (() -> Unit)? = null

    fun prefs(c: Context) = c.getSharedPreferences("suggestions", Context.MODE_PRIVATE)
    fun enabled(c: Context, pkg: String) = sources.containsKey(pkg) &&
        prefs(c).getBoolean("listen",false) && prefs(c).getBoolean(pkg,false)

    private fun key(create: Boolean): SecretKey {
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        val existing = store.getKey(alias, null) as SecretKey?
        if (existing != null) return existing
        check(create)
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES,"AndroidKeyStore").run {
            init(KeyGenParameterSpec.Builder(alias, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256).build())
            generateKey()
        }
    }

    // All queue IO runs on worker, including read-modify-write across service and activity.
    fun read(c: Context): JSONArray {
        val encoded = prefs(c).getString("queue",null) ?: return JSONArray()
        val data = Base64.decode(encoded,Base64.NO_WRAP)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE,key(false),GCMParameterSpec(128,data,0,12))
        return JSONArray(String(cipher.doFinal(data,12,data.size-12),Charsets.UTF_8))
    }

    private fun write(c: Context, rows: JSONArray) {
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE,key(!prefs(c).contains("queue")))
        check(cipher.iv.size == 12)
        val data = cipher.iv + cipher.doFinal(rows.toString().toByteArray())
        check(prefs(c).edit().putString("queue",Base64.encodeToString(data,Base64.NO_WRAP)).commit())
        changed?.invoke()
    }

    fun add(c: Context, p: PaymentText, source: String, time: Long): String {
        val rows = read(c)
        for (i in 0 until rows.length()) {
            val old = rows.getJSONObject(i)
            if (old.getString("source")==source && old.getLong("time")==time &&
                old.getLong("cents")==p.cents && old.getString("shop")==p.shop) return old.getString("id")
        }
        check(rows.length()<500)
        val id = "draft-" + UUID.randomUUID().toString()
        rows.put(JSONObject().put("id",id).put("time",time).put("source",source)
            .put("cents",p.cents).put("shop",p.shop).put("method",p.method)
            .put("date",p.date).put("type",p.type))
        write(c,rows)
        if (source!="截图") runCatching { remind(c,id) }
        return id
    }

    fun remove(c: Context,id: String) {
        val rows=read(c)
        for(i in 0 until rows.length()) {
            if(rows.getJSONObject(i).getString("id")==id) {
                rows.remove(i)
                write(c,rows)
                break
            }
        }
        c.getSystemService(NotificationManager::class.java).cancel(id,1)
    }

    private fun remind(c: Context,id: String) {
        val manager=c.getSystemService(NotificationManager::class.java)
        if (!manager.areNotificationsEnabled()) return
        manager.createNotificationChannel(NotificationChannel(channel,"待确认账单",NotificationManager.IMPORTANCE_DEFAULT))
        val open = Intent(c,MainActivity::class.java).setAction(REVIEW)
            .putExtra("draft",id)
            .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        val action=PendingIntent.getActivity(c,id.hashCode(),open,PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        manager.notify(id,1,Notification.Builder(c,channel)
            .setSmallIcon(R.drawable.ic_receipt)
            .setContentTitle("有一笔消费待核对").setContentText("点此核对，确认后才会入账")
            .setContentIntent(action).setAutoCancel(true)
            .setVisibility(Notification.VISIBILITY_PRIVATE).build())
    }
}

class PaymentListener : NotificationListenerService() {
    override fun onNotificationPosted(sbn: StatusBarNotification) {
        val pkg=sbn.packageName
        if (!Suggestions.enabled(this,pkg)) return
        val n=sbn.notification
        if (n.flags and Notification.FLAG_GROUP_SUMMARY != 0) return
        val title=n.extras.getCharSequence(Notification.EXTRA_TITLE)?.toString().orEmpty()
        // Skip unrelated WeChat titles before reading the notification body.
        if (pkg=="com.tencent.mm" && !title.contains("微信支付") && !title.contains("微信收款助手")) return
        val body=n.extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.takeIf { it.isNotBlank() }
            ?: n.extras.getCharSequence(Notification.EXTRA_TEXT) ?: ""
        val text=title.take(100)+"\n"+body.take(1200)
        val time=sbn.postTime
        val app=applicationContext
        Suggestions.worker.execute {
            runCatching {
                if (!Suggestions.enabled(app,pkg)) return@runCatching
                val date=Instant.ofEpochMilli(time).atZone(ZoneId.systemDefault()).toLocalDate()
                val payment=PaymentText.parse(text,date,false) ?: return@runCatching
                Suggestions.add(app,payment,Suggestions.sources.getValue(pkg),time)
            }.onFailure {
                // No notification content or exception details in logs.
                Suggestions.prefs(app).edit().putBoolean("failed",true).apply()
                Suggestions.changed?.invoke()
            }
        }
    }
}

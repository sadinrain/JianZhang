package com.jianzhang.ledger

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.AtomicFile
import java.io.File
import java.security.KeyStore
import java.security.SecureRandom
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/** A device-bound wrapping key protects the random SQLite passphrase. */
internal object DatabaseKey {
    private const val alias = "com.jianzhang.ledger.database.v1"
    private const val transformation = "AES/GCM/NoPadding"

    @Synchronized
    fun load(context: Context, allowCreate: Boolean): ByteArray {
        val file = AtomicFile(File(context.noBackupFilesDir, "ledger.key.v1"))
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        val existing = store.getKey(alias, null) as SecretKey?
        val saved = try {
            file.readFully()
        } catch (e: java.io.FileNotFoundException) {
            if (!allowCreate || file.baseFile.exists()) throw e
            null
        }
        if (saved != null) return unwrap(checkNotNull(existing), saved)
        val wrapping = existing ?: KeyGenerator.getInstance(
            KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore"
        ).run {
            init(KeyGenParameterSpec.Builder(alias,
                KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setKeySize(256)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .build())
            generateKey()
        }
        val cipher = Cipher.getInstance(transformation)
        cipher.init(Cipher.ENCRYPT_MODE, wrapping)
        check(cipher.iv.size == 12)
        val secret = ByteArray(32).also { SecureRandom().nextBytes(it) }
        try {
            val envelope = cipher.iv + cipher.doFinal(secret)
            val out = file.startWrite()
            try {
                out.write(envelope)
                out.fd.sync()
                file.finishWrite(out)
            } catch (e: Exception) {
                file.failWrite(out)
                throw e
            }
            // Never migrate using a key that cannot be read back.
            return unwrap(wrapping, file.readFully()).also {
                check(it.contentEquals(secret))
            }
        } finally {
            secret.fill(0)
        }
    }

    private fun unwrap(wrapping: SecretKey, envelope: ByteArray): ByteArray {
        check(envelope.size == 12 + 32 + 16)
        val cipher = Cipher.getInstance(transformation)
        cipher.init(Cipher.DECRYPT_MODE, wrapping, GCMParameterSpec(128, envelope, 0, 12))
        return cipher.doFinal(envelope, 12, envelope.size - 12)
    }
}

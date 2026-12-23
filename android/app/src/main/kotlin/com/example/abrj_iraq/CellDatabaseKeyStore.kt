package com.example.abrj_iraq

import android.content.Context
import android.os.Build
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import java.nio.charset.StandardCharsets
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * Stores the user's OpenCelliD API token encrypted with a non-exportable
 * AES key held by Android Keystore. The token is never written to Flutter
 * settings or logged.
 */
internal object CellDatabaseKeyStore {
    private const val PREFS = "cell_database_key_store"
    private const val KEY_ALIAS = "com.example.abrj_iraq.cell_database_key"
    private const val IV_KEY = "iv"
    private const val DATA_KEY = "ciphertext"

    fun read(context: Context): String? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return null
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val encodedIv = prefs.getString(IV_KEY, null) ?: return null
        val encodedData = prefs.getString(DATA_KEY, null) ?: return null

        return try {
            val key = loadKey() ?: return null
            val iv = Base64.decode(encodedIv, Base64.NO_WRAP)
            val encrypted = Base64.decode(encodedData, Base64.NO_WRAP)
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(128, iv))
            String(cipher.doFinal(encrypted), StandardCharsets.UTF_8)
        } catch (_: Exception) {
            prefs.edit().clear().apply()
            null
        }
    }

    fun write(context: Context, value: String) {
        require(value.length <= 256) { "API key is too long" }
        require(Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            "Encrypted key storage requires Android 6.0 or newer"
        }

        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        if (value.isBlank()) {
            prefs.edit().clear().apply()
            val store = KeyStore.getInstance("AndroidKeyStore")
            store.load(null)
            if (store.containsAlias(KEY_ALIAS)) store.deleteEntry(KEY_ALIAS)
            return
        }

        val key = loadKey() ?: createKey()
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, key)
        val encrypted = cipher.doFinal(value.trim().toByteArray(StandardCharsets.UTF_8))

        prefs.edit()
            .putString(IV_KEY, Base64.encodeToString(cipher.iv, Base64.NO_WRAP))
            .putString(DATA_KEY, Base64.encodeToString(encrypted, Base64.NO_WRAP))
            .apply()
    }

    private fun loadKey(): SecretKey? {
        val store = KeyStore.getInstance("AndroidKeyStore")
        store.load(null)
        return store.getKey(KEY_ALIAS, null) as? SecretKey
    }

    private fun createKey(): SecretKey {
        val generator = KeyGenerator.getInstance(
            KeyProperties.KEY_ALGORITHM_AES,
            "AndroidKeyStore"
        )
        generator.init(
            KeyGenParameterSpec.Builder(
                KEY_ALIAS,
                KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT
            )
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .setRandomizedEncryptionRequired(true)
                .build()
        )
        return generator.generateKey()
    }
}

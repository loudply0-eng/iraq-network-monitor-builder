package com.example.abrj_iraq

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.util.Base64
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import androidx.work.Worker
import androidx.work.WorkerParameters
import org.bouncycastle.crypto.params.Ed25519PublicKeyParameters
import org.bouncycastle.crypto.signers.Ed25519Signer
import org.json.JSONArray
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URI
import java.net.URL
import java.nio.charset.StandardCharsets
import java.util.Locale

/**
 * Periodically checks the existing signed OTA manifest. This worker never
 * downloads or installs an APK; it only announces a verified newer release.
 */
class UpdateNotificationWorker(
    context: Context,
    params: WorkerParameters
) : Worker(context, params) {

    override fun doWork(): Result {
        return try {
            checkForUpdate()
            Result.success()
        } catch (_: IOException) {
            Result.retry()
        } catch (_: Exception) {
            // Invalid or untrusted metadata must not generate a user notification.
            Result.success()
        }
    }

    private fun checkForUpdate() {
        val publicKeyBase64 = BuildConfig.MONITOR_UPDATE_PUBLIC_KEY_BASE64.trim()
        if (publicKeyBase64.isEmpty()) return

        val manifestUri = URI(MANIFEST_URL)
        val manifestBytes = fetch(manifestUri, MAX_MANIFEST_BYTES)
        val signatureUri = URI(MANIFEST_URL + ".sig")
        val signatureText = String(fetch(signatureUri, MAX_SIGNATURE_BYTES), StandardCharsets.UTF_8).trim()
        val metadata = verifyAndDecode(manifestBytes, signatureText, publicKeyBase64) ?: return

        if (metadata.optString("application_id") != applicationContext.packageName ||
            metadata.optString("platform") != "android") {
            return
        }

        val latestVersion = metadata.optString("latest_version").trim()
        val latestParts = parseVersion(latestVersion) ?: return
        val packageInfo = getInstalledPackageInfo()
        val installedBuild = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            packageInfo.longVersionCode
        } else {
            @Suppress("DEPRECATION")
            packageInfo.versionCode.toLong()
        }
        val currentVersion = (packageInfo.versionName ?: "") + "+" + installedBuild
        val currentParts = parseVersion(currentVersion) ?: return
        if (compareVersions(latestParts, currentParts) <= 0) return

        if (!isValidDownloadUrl(metadata.optString("download_url"))) return
        val checksum = (metadata.optString("sha256").ifBlank {
            metadata.optString("sha256_checksum")
        }).trim().lowercase(Locale.ROOT)
        if (!SHA256_PATTERN.matches(checksum)) return

        val notificationManager = NotificationManagerCompat.from(applicationContext)
        if (!notificationManager.areNotificationsEnabled()) return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            ContextCompat.checkSelfPermission(
                applicationContext,
                Manifest.permission.POST_NOTIFICATIONS
            ) != PackageManager.PERMISSION_GRANTED
        ) {
            return
        }

        val preferences = applicationContext.getSharedPreferences(
            "update_notification_state",
            Context.MODE_PRIVATE
        )
        if (preferences.getString("last_notified_version", null) == latestVersion) return

        showUpdateNotification(metadata, latestVersion)
        preferences.edit().putString("last_notified_version", latestVersion).apply()
    }

    @Suppress("DEPRECATION")
    private fun getInstalledPackageInfo() =
        applicationContext.packageManager.getPackageInfo(applicationContext.packageName, 0)

    private fun verifyAndDecode(
        manifestBytes: ByteArray,
        signatureBase64: String,
        publicKeyBase64: String
    ): JSONObject? {
        val publicKeyBytes = try {
            Base64.decode(publicKeyBase64, Base64.DEFAULT)
        } catch (_: IllegalArgumentException) {
            return null
        }
        val signatureBytes = try {
            Base64.decode(signatureBase64, Base64.DEFAULT)
        } catch (_: IllegalArgumentException) {
            return null
        }
        if (publicKeyBytes.size != 32 || signatureBytes.size != 64) return null

        val verifier = Ed25519Signer()
        verifier.init(false, Ed25519PublicKeyParameters(publicKeyBytes, 0))
        verifier.update(manifestBytes, 0, manifestBytes.size)
        if (!verifier.verifySignature(signatureBytes)) return null

        return try {
            JSONObject(String(manifestBytes, StandardCharsets.UTF_8))
        } catch (_: Exception) {
            null
        }
    }

    private fun fetch(uri: URI, maxBytes: Int): ByteArray {
        if (uri.scheme != "https" ||
            uri.host?.lowercase(Locale.ROOT) != TRUSTED_HOST ||
            (uri.port != -1 && uri.port != 443) ||
            uri.rawUserInfo != null ||
            uri.rawQuery != null ||
            uri.rawFragment != null
        ) {
            throw IOException("Untrusted update endpoint")
        }

        val connection = URL(uri.toString()).openConnection() as HttpURLConnection
        connection.instanceFollowRedirects = false
        connection.requestMethod = "GET"
        connection.connectTimeout = NETWORK_TIMEOUT_MS
        connection.readTimeout = NETWORK_TIMEOUT_MS
        connection.setRequestProperty("Cache-Control", "no-cache")
        connection.setRequestProperty("Pragma", "no-cache")
        connection.setRequestProperty("Accept-Encoding", "identity")

        try {
            if (connection.responseCode != HttpURLConnection.HTTP_OK) {
                throw IOException("Update server returned HTTP " + connection.responseCode)
            }
            if (connection.url.toURI() != uri) throw IOException("Unexpected update redirect")
            val declaredLength = connection.contentLengthLong
            if (declaredLength > maxBytes) throw IOException("Update response exceeds size limit")

            connection.inputStream.use { input ->
                val output = ByteArrayOutputStream()
                val buffer = ByteArray(8192)
                while (true) {
                    val count = input.read(buffer)
                    if (count < 0) break
                    if (output.size() + count > maxBytes) {
                        throw IOException("Update response exceeds size limit")
                    }
                    output.write(buffer, 0, count)
                }
                return output.toByteArray()
            }
        } finally {
            connection.disconnect()
        }
    }

    private fun isValidDownloadUrl(value: String): Boolean {
        return try {
            val uri = URI(value)
            val pathParts = uri.path.split("/").filter { it.isNotEmpty() }
            uri.scheme == "https" &&
                uri.host?.lowercase(Locale.ROOT) == TRUSTED_HOST &&
                (uri.port == -1 || uri.port == 443) &&
                uri.rawUserInfo == null &&
                uri.rawQuery == null &&
                uri.rawFragment == null &&
                pathParts.size == 3 &&
                pathParts[0] == "updates" &&
                pathParts[1] == "iraq-network-monitor" &&
                pathParts[2].startsWith("iraq-network-monitor-") &&
                pathParts[2].endsWith(".apk")
        } catch (_: Exception) {
            false
        }
    }

    private fun parseVersion(value: String): List<Long>? {
        val match = VERSION_PATTERN.matchEntire(value) ?: return null
        val parts = mutableListOf<Long>()
        for (index in 1..4) {
            parts.add(match.groupValues[index].toLongOrNull() ?: return null)
        }
        return parts
    }

    private fun compareVersions(left: List<Long>, right: List<Long>): Int {
        for (index in 0 until 4) {
            val comparison = left[index].compareTo(right[index])
            if (comparison != 0) return comparison
        }
        return 0
    }

    private fun showUpdateNotification(metadata: JSONObject, version: String) {
        val notificationManager = applicationContext.getSystemService(
            Context.NOTIFICATION_SERVICE
        ) as NotificationManager

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "تحديثات التطبيق",
                NotificationManager.IMPORTANCE_DEFAULT
            ).apply {
                description = "إشعارات عند توفر إصدار جديد من مراقب شبكات العراق"
            }
            notificationManager.createNotificationChannel(channel)
        }

        val title = metadata.optString("release_title").trim()
            .takeIf { it.isNotEmpty() }
            ?.take(120)
            ?: "تحديث جديد لبرنامج مراقب شبكات العراق"

        val notes = readReleaseNotes(metadata.opt("release_notes"))
        val body = buildString {
            append("الإصدار ")
            append(version)
            append(" متوفر الآن. افتح التطبيق لتنزيل التحديث وتثبيته.")
            if (notes.isNotBlank()) {
                append("\n")
                append(notes.take(500))
            }
        }

        val launchIntent = applicationContext.packageManager
            .getLaunchIntentForPackage(applicationContext.packageName)
            ?: Intent(applicationContext, MainActivity::class.java)
        launchIntent.addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)

        val pendingFlags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        val pendingIntent = PendingIntent.getActivity(
            applicationContext,
            NOTIFICATION_ID,
            launchIntent,
            pendingFlags
        )

        val notification = NotificationCompat.Builder(applicationContext, CHANNEL_ID)
            .setSmallIcon(android.R.drawable.stat_notify_more)
            .setContentTitle(title)
            .setContentText("الإصدار " + version + " متوفر الآن")
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setContentIntent(pendingIntent)
            .setPriority(NotificationCompat.PRIORITY_DEFAULT)
            .setAutoCancel(true)
            .build()

        NotificationManagerCompat.from(applicationContext).notify(NOTIFICATION_ID, notification)
    }

    private fun readReleaseNotes(value: Any?): String {
        return when (value) {
            is JSONArray -> {
                val notes = mutableListOf<String>()
                for (index in 0 until minOf(value.length(), 3)) {
                    val note = value.optString(index).trim()
                    if (note.isNotEmpty()) notes.add("• " + note)
                }
                notes.joinToString("\n")
            }
            is String -> value.trim()
            else -> ""
        }
    }

    companion object {
        private const val TRUSTED_HOST = "mahmoudaljuorany.store"
        private const val MANIFEST_URL =
            "https://mahmoudaljuorany.store/updates/iraq-network-monitor/version.json"
        private const val CHANNEL_ID = "app_updates"
        private const val NOTIFICATION_ID = 7402
        private const val NETWORK_TIMEOUT_MS = 15_000
        private const val MAX_MANIFEST_BYTES = 64 * 1024
        private const val MAX_SIGNATURE_BYTES = 256
        private val VERSION_PATTERN = Regex("^(\\d+)\\.(\\d+)\\.(\\d+)\\+(\\d+)$")
        private val SHA256_PATTERN = Regex("^[a-f0-9]{64}$")
    }
}

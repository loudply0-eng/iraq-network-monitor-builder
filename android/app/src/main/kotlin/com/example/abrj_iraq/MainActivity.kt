package com.example.abrj_iraq

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.net.Uri
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.Network
import android.net.wifi.WifiInfo
import android.os.Build
import android.provider.Settings
import android.net.wifi.WifiManager
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.telephony.CellInfo
import android.telephony.CellInfoLte
import android.telephony.CellInfoNr
import android.telephony.PhoneStateListener
import android.telephony.SubscriptionManager
import android.telephony.TelephonyDisplayInfo
import android.telephony.TelephonyManager
import androidx.annotation.NonNull
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.MessageDigest

class MainActivity : FlutterActivity() {
    @Suppress("DEPRECATION")
    private fun signingCertificateSha256(info: android.content.pm.PackageInfo): List<String> {
        val signatures = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            info.signingInfo?.apkContentsSigners
        } else {
            info.signatures
        }
        return signatures?.map { signature ->
            MessageDigest.getInstance("SHA-256")
                .digest(signature.toByteArray())
                .joinToString("") { byte -> "%02x".format(byte.toInt() and 0xff) }
        }?.sorted().orEmpty()
    }
    // OTA installer compatibility fix: validate package/version and grant content URI access.
    private val CHANNEL = "com.abrjiraq/tower"
    private val displayInfoBySubscription = mutableMapOf<Int, Int>()
    private val displayInfoListeners = mutableMapOf<Int, PhoneStateListener>()
    private val displayInfoManagers = mutableMapOf<Int, TelephonyManager>()
    private val wifiScanHandler = Handler(Looper.getMainLooper())
    private val pendingWifiScanTimeouts = mutableMapOf<BroadcastReceiver, Runnable>()
    private val pendingWifiScanResults = mutableMapOf<BroadcastReceiver, MethodChannel.Result>()
    private val wifiScanTimeoutMs = 10_000L
    private val ordinaryCellScope = OrdinaryCellProvenance.ScopeWindow()
    private val freshCellHandler = Handler(Looper.getMainLooper())
    private var cancelPendingFreshCell: (() -> Unit)? = null

    private fun unregisterWifiScanReceiver(receiver: BroadcastReceiver) {
        pendingWifiScanTimeouts.remove(receiver)?.let { timeout ->
            wifiScanHandler.removeCallbacks(timeout)
        }
        pendingWifiScanResults.remove(receiver)
        try {
            applicationContext.unregisterReceiver(receiver)
        } catch (_: IllegalArgumentException) {
            // Receiver may already have been unregistered after a scan callback.
        }
    }

    private fun connectedWifiNetwork(connectivityManager: ConnectivityManager): Network? {
        val activeNetwork = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            connectivityManager.activeNetwork
        } else {
            null
        }
        if (
            activeNetwork != null &&
            connectivityManager.getNetworkCapabilities(activeNetwork)
                ?.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) == true
        ) {
            return activeNetwork
        }

        // Include an underlying Wi-Fi network when a VPN is the active default network.
        @Suppress("DEPRECATION")
        val availableNetworks = connectivityManager.allNetworks
        return availableNetworks.firstOrNull { network ->
            connectivityManager.getNetworkCapabilities(network)
                ?.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) == true
        }
    }

    @Suppress("DEPRECATION")
    private fun legacyWifiConnectionInfo(wifiManager: WifiManager): WifiInfo? {
        return wifiManager.connectionInfo
    }

    private fun connectedWifiInfo(): Map<String, Any?> {
        val connectivityManager =
            getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        val wifiManager =
            applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager

        val wifiNetwork = connectedWifiNetwork(connectivityManager)
        val capabilities = wifiNetwork?.let {
            connectivityManager.getNetworkCapabilities(it)
        }
        if (
            capabilities == null ||
            !capabilities.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)
        ) {
            return mapOf(
                "connected" to false,
                "timestampMs" to System.currentTimeMillis()
            )
        }

        // Read WifiInfo through WifiManager so Android 12+ NetworkCapabilities
        // location redaction does not silently hide SSID/RSSI when permission is granted.
        val wifiInfo = legacyWifiConnectionInfo(wifiManager)
        val linkProperties = wifiNetwork?.let {
            connectivityManager.getLinkProperties(it)
        }
        val gatewayAddress = linkProperties?.routes
            ?.firstOrNull { route -> route.isDefaultRoute }
            ?.gateway
            ?.hostAddress
            ?.takeIf { it.isNotBlank() && it != "0.0.0.0" && it != "::" }

        val ssid = wifiInfo?.ssid
            ?.takeUnless { it.isNullOrBlank() || it == WifiManager.UNKNOWN_SSID || it == "<unknown ssid>" }
            ?.removeSurrounding("\"")
        val frequency = wifiInfo?.frequency?.takeIf { it > 0 }
        // Keep only valid RSSI values; Android's -127 sentinel is outside this range.
        val rssi = wifiInfo?.rssi?.takeIf { it in -126..0 }
        val linkSpeed = wifiInfo?.linkSpeed?.takeIf { it > 0 }
        val txLinkSpeed = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            wifiInfo?.txLinkSpeedMbps?.takeIf { it > 0 }
        } else {
            null
        }
        val rxLinkSpeed = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            wifiInfo?.rxLinkSpeedMbps?.takeIf { it > 0 }
        } else {
            null
        }

        return mapOf(
            "connected" to true,
            "ssid" to ssid,
            "band" to frequency?.let(::wifiBand),
            "frequencyMhz" to frequency,
            "channel" to frequency?.let(::wifiChannel),
            "rssiDbm" to rssi,
            "linkSpeedMbps" to linkSpeed,
            "txLinkSpeedMbps" to txLinkSpeed,
            "rxLinkSpeedMbps" to rxLinkSpeed,
            "wifiStandardCode" to if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                wifiInfo?.wifiStandard ?: 0
            } else {
                0
            },
            "gatewayAddress" to gatewayAddress,
            "timestampMs" to System.currentTimeMillis()
        )
    }

    private fun wifiScanNetworkData(wifiManager: WifiManager): List<Map<String, Any?>> {
        return wifiManager.scanResults.orEmpty()
            .map { scan ->
                mapOf(
                    "ssid" to scan.SSID.orEmpty().ifBlank { "Hidden network" },
                    "frequencyMhz" to scan.frequency,
                    "channel" to wifiChannel(scan.frequency),
                    "band" to wifiBand(scan.frequency),
                    "channelWidthMhz" to wifiChannelWidthMhz(scan),
                    "centerFrequenciesMhz" to wifiChannelCentersMhz(scan),
                    "channelWidthLabel" to wifiChannelWidthLabel(scan),
                    "wifiStandardCode" to wifiStandardCode(scan),
                    "levelDbm" to scan.level,
                    "capabilities" to scan.capabilities.orEmpty()
                )
            }
            .sortedByDescending { (it["levelDbm"] as? Int) ?: -127 }
    }

    private fun completeWifiScan(
        wifiManager: WifiManager,
        scanRequested: Boolean,
        scanCompleted: Boolean,
        scanResultsUpdated: Boolean?,
        result: MethodChannel.Result
    ) {
        try {
            result.success(
                mapOf(
                    "wifiEnabled" to wifiManager.isWifiEnabled,
                    "scanRequested" to scanRequested,
                    "scanCompleted" to scanCompleted,
                    "scanResultsUpdated" to scanResultsUpdated,
                    "scanTimestampMs" to System.currentTimeMillis(),
                    "networks" to wifiScanNetworkData(wifiManager)
                )
            )
        } catch (e: SecurityException) {
            result.error(
                "WIFI_PERMISSION_DENIED",
                "Location permission is required for Wi-Fi scan results",
                null
            )
        } catch (e: Exception) {
            result.error("WIFI_SCAN_ERROR", e.message, null)
        }
    }

    override fun onDestroy() {
        cancelPendingFreshCell?.invoke()
        val pendingScans = pendingWifiScanResults.toMap()
        pendingScans.forEach { (receiver, pendingResult) ->
            unregisterWifiScanReceiver(receiver)
            try {
                pendingResult.error(
                    "WIFI_SCAN_CANCELLED",
                    "Wi-Fi scan was cancelled because the Activity was destroyed",
                    null
                )
            } catch (_: Exception) {
                // The Flutter engine may already be detached during Activity teardown.
            }
        }
        super.onDestroy()
    }

    private fun startDisplayInfoListeners() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return
        try {
            val baseManager =
                getSystemService(Context.TELEPHONY_SERVICE) as TelephonyManager
            val subscriptionManager =
                getSystemService(Context.TELEPHONY_SUBSCRIPTION_SERVICE) as SubscriptionManager
            val activeIds = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP_MR1) {
                subscriptionManager.activeSubscriptionInfoList.orEmpty()
                    .map { it.subscriptionId }
                    .distinct()
            } else {
                emptyList()
            }
            val defaultId = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                SubscriptionManager.getDefaultDataSubscriptionId()
            } else {
                SubscriptionManager.INVALID_SUBSCRIPTION_ID
            }
            val ids = (activeIds.ifEmpty { listOf(defaultId) }).distinct()

            for (subscriptionId in ids) {
                if (displayInfoListeners.containsKey(subscriptionId)) continue
                val perSimManager = if (
                    Build.VERSION.SDK_INT >= Build.VERSION_CODES.N &&
                    subscriptionId != SubscriptionManager.INVALID_SUBSCRIPTION_ID
                ) {
                    baseManager.createForSubscriptionId(subscriptionId)
                } else {
                    baseManager
                }
                val listener = object : PhoneStateListener() {
                    override fun onDisplayInfoChanged(info: TelephonyDisplayInfo) {
                        displayInfoBySubscription[subscriptionId] = info.overrideNetworkType
                    }
                }
                perSimManager.listen(listener, PhoneStateListener.LISTEN_DISPLAY_INFO_CHANGED)
                displayInfoListeners[subscriptionId] = listener
                displayInfoManagers[subscriptionId] = perSimManager
            }
        } catch (_: SecurityException) {
            // Phone permission may not have been granted yet.
        } catch (_: Exception) {
            // Display overrides are optional; basic cell measurements still work.
        }
    }

    private fun stopDisplayInfoListeners() {
        for ((subscriptionId, listener) in displayInfoListeners) {
            try {
                displayInfoManagers[subscriptionId]?.listen(
                    listener,
                    PhoneStateListener.LISTEN_NONE
                )
            } catch (_: Exception) {
                // Ignore listener teardown failures.
            }
        }
        displayInfoListeners.clear()
        displayInfoManagers.clear()
    }

    override fun onResume() {
        super.onResume()
        startDisplayInfoListeners()
    }

    override fun onPause() {
        stopDisplayInfoListeners()
        super.onPause()
    }

    private fun wifiBand(frequencyMhz: Int): String {
        return when (frequencyMhz) {
            in 2400..2500 -> "2.4 GHz"
            in 4900..5895 -> "5 GHz"
            in 5925..7125 -> "6 GHz"
            else -> "Unknown"
        }
    }

    private fun wifiChannel(frequencyMhz: Int): Int? {
        return when {
            frequencyMhz == 2484 -> 14
            frequencyMhz in 2412..2472 -> (frequencyMhz - 2407) / 5
            frequencyMhz in 5000..5895 -> (frequencyMhz - 5000) / 5
            frequencyMhz in 5955..7115 -> (frequencyMhz - 5950) / 5
            else -> null
        }
    }

    private fun wifiStandardCode(scan: android.net.wifi.ScanResult): Int {
        // ScanResult.getWifiStandard() is available from Android 11 (API 30).
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            scan.wifiStandard
        } else {
            0 // WIFI_STANDARD_UNKNOWN on older Android versions.
        }
    }

    private fun wifiChannelWidthMhz(scan: android.net.wifi.ScanResult): Int {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return 20
        return when (scan.channelWidth) {
            android.net.wifi.ScanResult.CHANNEL_WIDTH_40MHZ -> 40
            android.net.wifi.ScanResult.CHANNEL_WIDTH_80MHZ -> 80
            android.net.wifi.ScanResult.CHANNEL_WIDTH_160MHZ -> 160
            android.net.wifi.ScanResult.CHANNEL_WIDTH_320MHZ -> 320
            // 80+80 MHz has two separate 80 MHz segments, not one contiguous 160 MHz block.
            android.net.wifi.ScanResult.CHANNEL_WIDTH_80MHZ_PLUS_MHZ -> 80
            else -> 20
        }
    }

    private fun wifiChannelWidthLabel(scan: android.net.wifi.ScanResult): String {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return "20 MHz"
        return when (scan.channelWidth) {
            android.net.wifi.ScanResult.CHANNEL_WIDTH_40MHZ -> "40 MHz"
            android.net.wifi.ScanResult.CHANNEL_WIDTH_80MHZ -> "80 MHz"
            android.net.wifi.ScanResult.CHANNEL_WIDTH_160MHZ -> "160 MHz"
            android.net.wifi.ScanResult.CHANNEL_WIDTH_320MHZ -> "320 MHz"
            android.net.wifi.ScanResult.CHANNEL_WIDTH_80MHZ_PLUS_MHZ -> "80+80 MHz"
            else -> "20 MHz"
        }
    }

    private fun wifiChannelCentersMhz(scan: android.net.wifi.ScanResult): List<Int> {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M ||
            scan.channelWidth == android.net.wifi.ScanResult.CHANNEL_WIDTH_20MHZ
        ) {
            return listOf(scan.frequency)
        }

        val centers = if (
            scan.channelWidth == android.net.wifi.ScanResult.CHANNEL_WIDTH_80MHZ_PLUS_MHZ
        ) {
            listOf(scan.centerFreq0, scan.centerFreq1)
        } else {
            listOf(scan.centerFreq0)
        }.filter { it > 0 }

        return centers.ifEmpty { listOf(scan.frequency) }
    }

    private fun networkTypeLabel(
        telephonyManager: TelephonyManager,
        subscriptionId: Int = SubscriptionManager.INVALID_SUBSCRIPTION_ID,
        allowDisplayOverride: Boolean = true
    ): String {
        val type = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            telephonyManager.dataNetworkType
        } else {
            telephonyManager.networkType
        }
        if (allowDisplayOverride && type == TelephonyManager.NETWORK_TYPE_LTE && Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val overrideType = displayInfoBySubscription[subscriptionId]
            when (overrideType) {
                TelephonyDisplayInfo.OVERRIDE_NETWORK_TYPE_NR_NSA -> return "5G NSA"
                TelephonyDisplayInfo.OVERRIDE_NETWORK_TYPE_LTE_CA,
                TelephonyDisplayInfo.OVERRIDE_NETWORK_TYPE_LTE_ADVANCED_PRO -> return "4G+"
                TelephonyDisplayInfo.OVERRIDE_NETWORK_TYPE_NR_NSA_MMWAVE -> return "5G NSA mmWave"
                else -> Unit
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
                overrideType == TelephonyDisplayInfo.OVERRIDE_NETWORK_TYPE_NR_ADVANCED
            ) {
                return "5G Advanced"
            }
        }
        return when (type) {
            TelephonyManager.NETWORK_TYPE_LTE -> "4G LTE"
            TelephonyManager.NETWORK_TYPE_NR -> "5G NR"
            TelephonyManager.NETWORK_TYPE_HSPAP,
            TelephonyManager.NETWORK_TYPE_HSPA,
            TelephonyManager.NETWORK_TYPE_HSUPA,
            TelephonyManager.NETWORK_TYPE_HSDPA,
            TelephonyManager.NETWORK_TYPE_UMTS,
            TelephonyManager.NETWORK_TYPE_TD_SCDMA -> "3G"
            TelephonyManager.NETWORK_TYPE_EDGE,
            TelephonyManager.NETWORK_TYPE_GPRS,
            TelephonyManager.NETWORK_TYPE_GSM -> "2G"
            else -> "غير معروف"
        }
    }

    private fun bandLabel(bands: IntArray?): String? {
        val validBands = bands?.filter { it > 0 }?.distinct().orEmpty()
        return if (validBands.isEmpty()) null else validBands.joinToString(" + ") { "B$it" }
    }

    @Suppress("DEPRECATION")
    private fun cellSnapshot(
        telephonyManager: TelephonyManager,
        subscriptionId: Int = SubscriptionManager.INVALID_SUBSCRIPTION_ID,
        cells: List<CellInfo> = telephonyManager.allCellInfo.orEmpty()
    ): Map<String, Any?> {

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val registeredNr = cells.filterIsInstance<CellInfoNr>()
                .firstOrNull { it.isRegistered }
            if (registeredNr != null) {
                val identity = registeredNr.cellIdentity as android.telephony.CellIdentityNr
                val signal = registeredNr.cellSignalStrength as android.telephony.CellSignalStrengthNr
                val rawSinr = signal.ssSinr
                return mapOf(
                    "cellAvailable" to true,
                    "sampleTimestampNanos" to registeredNr.timeStamp,
                    "subscriptionId" to subscriptionId,
                    "radioTech" to "5G NR",
                    "mcc" to identity.mccString?.toIntOrNull()?.takeIf { it in 0..999 },
                    "mnc" to identity.mncString?.toIntOrNull()?.takeIf { it in 0..999 },
                    "cellId" to identity.nci.takeIf { it != Long.MAX_VALUE && it >= 0L },
                    "pci" to identity.pci.takeIf { it in 0..1007 },
                    "tac" to identity.tac.takeIf { it != Int.MAX_VALUE && it >= 0 },
                    "arfcn" to identity.nrarfcn.takeIf { it != Int.MAX_VALUE && it >= 0 },
                    "band" to if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) bandLabel(identity.bands) else null,
                    "rssi" to null,
                    "rsrp" to signal.ssRsrp.takeIf { it in -156..-31 },
                    "rsrq" to signal.ssRsrq.takeIf { it in -43..20 },
                    "sinr" to rawSinr.takeIf { it != Int.MAX_VALUE && it in -23..40 }?.toDouble(),
                    "enbId" to null,
                    "carrier" to telephonyManager.networkOperatorName,
                    "networkType" to networkTypeLabel(telephonyManager, subscriptionId)
                )
            }
        }

        val registeredLte = cells.filterIsInstance<CellInfoLte>()
            .firstOrNull { it.isRegistered }
        if (registeredLte != null) {
            val identity = registeredLte.cellIdentity
            val signal = registeredLte.cellSignalStrength
            val ci = identity.ci.takeIf { it != Int.MAX_VALUE && it in 0..268435455 }
            // Android's CellSignalStrengthLte.getRssnr() is already expressed in dB.
            // Do not divide by 10: the documented LTE range is -20..+30 dB.
            val rawRssnr = signal.rssnr
            val sinrDb = rawRssnr.takeIf { it != Int.MAX_VALUE && it in -20..30 }?.toDouble()
            val rssi = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                signal.rssi.takeIf { it != Int.MAX_VALUE && it in -113..-51 }
            } else {
                null
            }
            val bands = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                bandLabel(identity.bands)
            } else {
                null
            }

            return mapOf(
                "cellAvailable" to true,
                "sampleTimestampNanos" to registeredLte.timeStamp,
                "subscriptionId" to subscriptionId,
                "radioTech" to "4G LTE",
                "mcc" to identity.mcc.takeIf { it != Int.MAX_VALUE && it in 0..999 },
                "mnc" to identity.mnc.takeIf { it != Int.MAX_VALUE && it in 0..999 },
                "earfcn" to if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                    identity.earfcn.takeIf { it != Int.MAX_VALUE && it >= 0 }
                } else {
                    null
                },
                "cellId" to ci,
                "enbId" to ci?.let { it shr 8 },
                "pci" to identity.pci.takeIf { it in 0..503 },
                "tac" to identity.tac.takeIf { it != Int.MAX_VALUE && it >= 0 },
                "band" to bands,
                "rssi" to rssi,
                "rsrp" to signal.rsrp.takeIf { it in -160..-20 },
                "rsrq" to signal.rsrq.takeIf { it in -50..0 },
                "sinr" to sinrDb,
                "carrier" to telephonyManager.networkOperatorName,
                "networkType" to networkTypeLabel(telephonyManager, subscriptionId)
            )
        }

        return mapOf(
            "cellAvailable" to false,
            "carrier" to telephonyManager.networkOperatorName,
            "networkType" to networkTypeLabel(telephonyManager, subscriptionId)
        )
    }

    private fun activeDataSubscriptionId(): Int = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
        SubscriptionManager.getActiveDataSubscriptionId()
    } else {
        SubscriptionManager.getDefaultDataSubscriptionId()
    }

    private fun hasLookupCellPermission(): Boolean =
        checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED &&
            checkSelfPermission(Manifest.permission.READ_PHONE_STATE) == PackageManager.PERMISSION_GRANTED

    private fun legacyActiveSubscriptionIds(): List<Int>? = try {
        (getSystemService(Context.TELEPHONY_SUBSCRIPTION_SERVICE) as SubscriptionManager)
            .activeSubscriptionInfoList?.map { it.subscriptionId }
    } catch (_: Exception) {
        null // An unavailable subscription list cannot establish provenance.
    }

    /** Explicit lookup only; the ordinary signal monitor keeps its existing cached-reading behavior. */
    private fun requestFreshLookupCell(result: MethodChannel.Result) {
        if (cancelPendingFreshCell != null) {
            result.error("FRESH_CELL_UNAVAILABLE", "A cell refresh is already in progress.", null)
            return
        }
        if (!hasLookupCellPermission()) {
            result.error("PERMISSION_DENIED", "Precise location and phone permission are required.", null)
            return
        }
        val subscriptionId = activeDataSubscriptionId()
        if (subscriptionId < 0) {
            result.error("FRESH_CELL_UNAVAILABLE", "No active data subscription could be confirmed.", null)
            return
        }
        val legacyLookup = Build.VERSION.SDK_INT < Build.VERSION_CODES.Q
        // Android 10 has requestCellInfoUpdate but not the active-data ID API.
        // A default ID alone cannot prove the data SIM on a multi-SIM device.
        val requiresUniqueDataSim = OrdinaryCellProvenance.requiresUniqueDefaultDataSim(Build.VERSION.SDK_INT)
        if (requiresUniqueDataSim && !LegacyLookupProvenance.hasSingleActiveSubscription(
                subscriptionId, legacyActiveSubscriptionIds())) {
            result.error("FRESH_CELL_UNAVAILABLE",
                "This Android version cannot confirm a serving cell across multiple or unknown subscriptions.", null)
            return
        }
        val base = getSystemService(Context.TELEPHONY_SERVICE) as TelephonyManager
        val manager = base.createForSubscriptionId(subscriptionId)
        val request = FreshCellRequest(SystemClock.elapsedRealtimeNanos(), subscriptionId)
        lateinit var timeout: Runnable
        fun finish(outcome: FreshCellRequest.Outcome?, snapshot: Map<String, Any?>? = null) {
            if (outcome == null) return // timeout/cancellation/late callback already completed
            freshCellHandler.removeCallbacks(timeout)
            cancelPendingFreshCell = null
            try {
                if (outcome == FreshCellRequest.Outcome.ACCEPTED && snapshot != null) {
                    result.success(snapshot + ("freshnessVerified" to true))
                } else {
                    result.error("FRESH_CELL_UNAVAILABLE",
                        "The modem did not confirm a current serving-cell sample.", null)
                }
            } catch (_: Exception) {
                // Flutter may be detached during teardown.
            }
        }
        timeout = Runnable { finish(request.fail(FreshCellRequest.Outcome.TIMEOUT)) }
        cancelPendingFreshCell = { finish(request.fail(FreshCellRequest.Outcome.UNAVAILABLE)) }
        freshCellHandler.postDelayed(timeout, 8_000L)

        fun accept(cells: List<CellInfo>) {
            if (request.isCompleted) return
            try {
                if (!hasLookupCellPermission()) {
                    finish(request.fail(FreshCellRequest.Outcome.UNAVAILABLE))
                    return
                }
                // Android 7–9 allCellInfo is all-radio, even on a scoped manager.
                // Reject unknown/changed subscription scope and multiple registered
                // cells rather than assigning the first cell to the data SIM.
                if (requiresUniqueDataSim && !LegacyLookupProvenance.hasSingleActiveSubscription(
                        subscriptionId, legacyActiveSubscriptionIds())) {
                    finish(request.fail(FreshCellRequest.Outcome.UNAVAILABLE))
                    return
                }
                if (legacyLookup && !LegacyLookupProvenance.isUnambiguous(
                        subscriptionId, legacyActiveSubscriptionIds(),
                        cells.count { it.isRegistered },
                        cells.count { it is CellInfoLte && it.isRegistered })) {
                    finish(request.fail(FreshCellRequest.Outcome.UNAVAILABLE))
                    return
                }
                // Use this callback's list directly, never call cached allCellInfo here.
                val snapshot = cellSnapshot(manager, subscriptionId, cells)
                val sample = if (snapshot["cellAvailable"] == true)
                    (snapshot["sampleTimestampNanos"] as? Number)?.toLong() else null
                finish(request.complete(sample, SystemClock.elapsedRealtimeNanos(),
                    activeDataSubscriptionId()), snapshot)
            } catch (_: Exception) {
                finish(request.fail(FreshCellRequest.Outcome.UNAVAILABLE))
            }
        }

        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                manager.requestCellInfoUpdate(mainExecutor, object : TelephonyManager.CellInfoCallback() {
                    override fun onCellInfo(cellInfo: MutableList<CellInfo>) {
                        accept(cellInfo)
                    }
                    override fun onError(errorCode: Int, detail: Throwable?) {
                        finish(request.fail(FreshCellRequest.Outcome.UNAVAILABLE))
                    }
                })
            } else {
                // API24–28 allCellInfo is all-radio, not scoped. Only accept a
                // uniquely registered LTE cell with single-subscription provenance
                // and a timestamp newer than this explicit request.
                Thread {
                    try {
                        val cells = manager.allCellInfo.orEmpty()
                        freshCellHandler.post { accept(cells) }
                    } catch (_: Exception) {
                        freshCellHandler.post { finish(request.fail(FreshCellRequest.Outcome.UNAVAILABLE)) }
                    }
                }.start()
            }
        } catch (_: Exception) {
            finish(request.fail(FreshCellRequest.Outcome.UNAVAILABLE))
        }
    }

    override fun configureFlutterEngine(@NonNull flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        UpdateNotificationScheduler.schedule(applicationContext)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CHANNEL
        ).setMethodCallHandler { call, result ->

            when (call.method) {
                "getCellDatabaseApiKey" -> {
                    try {
                        result.success(CellDatabaseKeyStore.read(applicationContext))
                    } catch (e: Exception) {
                        result.error("CELL_KEY_READ_FAILED", e.message, null)
                    }
                }

                "setCellDatabaseApiKey" -> {
                    try {
                        val apiKey = call.argument<String>("apiKey").orEmpty().trim()
                        CellDatabaseKeyStore.write(applicationContext, apiKey)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("CELL_KEY_SAVE_FAILED", e.message, null)
                    }
                }

                "openCellDatabaseRegistration" -> {
                    try {
                        startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("https://opencellid.org/")))
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("CELL_DATABASE_OPEN_FAILED", e.message, null)
                    }
                }

                "showNetworkNotification" -> {
                    try {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
                            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
                                PackageManager.PERMISSION_GRANTED
                        ) {
                            result.success("permission_required")
                            return@setMethodCallHandler
                        }

                        val title = call.argument<String>("title")
                            ?.take(100) ?: "Network monitor"
                        val body = call.argument<String>("body")
                            ?.take(1000) ?: "Network status changed"
                        val notificationId = call.argument<Int>("id") ?: 7301

                        val manager =
                            getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            val channel = NotificationChannel(
                                "network_alerts",
                                "Network alerts",
                                NotificationManager.IMPORTANCE_DEFAULT
                            )
                            manager.createNotificationChannel(channel)
                        }

                        val openIntent = Intent(this, MainActivity::class.java).apply {
                            flags = Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
                        }
                        val pendingFlags = PendingIntent.FLAG_UPDATE_CURRENT or
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                                PendingIntent.FLAG_IMMUTABLE
                            } else {
                                0
                            }
                        val pendingIntent = PendingIntent.getActivity(
                            this,
                            7301,
                            openIntent,
                            pendingFlags
                        )

                        val notification = NotificationCompat.Builder(this, "network_alerts")
                            .setSmallIcon(android.R.drawable.stat_notify_more)
                            .setContentTitle(title)
                            .setContentText(body)
                            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
                            .setContentIntent(pendingIntent)
                            .setPriority(NotificationCompat.PRIORITY_DEFAULT)
                            .setAutoCancel(true)
                            .build()

                        NotificationManagerCompat.from(this).notify(notificationId, notification)
                        result.success("shown")
                    } catch (e: SecurityException) {
                        result.success("permission_required")
                    } catch (e: Exception) {
                        result.error("NOTIFICATION_ERROR", e.message, null)
                    }
                }

                "getConnectedWifiInfo" -> {
                    try {
                        result.success(connectedWifiInfo())
                    } catch (e: SecurityException) {
                        result.error(
                            "WIFI_CONNECTION_PERMISSION_DENIED",
                            "Android did not allow access to connected Wi-Fi details",
                            null
                        )
                    } catch (e: Exception) {
                        result.error("WIFI_CONNECTION_ERROR", e.message, null)
                    }
                }

                "scanWifiNetworks" -> {
                    var pendingReceiver: BroadcastReceiver? = null
                    try {
                        val appContext = applicationContext
                        val wifiManager =
                            appContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
                        if (!wifiManager.isWifiEnabled) {
                            result.success(
                                mapOf(
                                    "wifiEnabled" to false,
                                    "scanRequested" to false,
                                    "scanCompleted" to false,
                                    "scanResultsUpdated" to false,
                                    "scanTimestampMs" to System.currentTimeMillis(),
                                    "networks" to emptyList<Map<String, Any?>>()
                                )
                            )
                            return@setMethodCallHandler
                        }

                        var scanRequested = false
                        val receiver = object : BroadcastReceiver() {
                            override fun onReceive(context: Context?, intent: Intent?) {
                                if (intent?.action != WifiManager.SCAN_RESULTS_AVAILABLE_ACTION) {
                                    return
                                }
                                unregisterWifiScanReceiver(this)
                                val updated = intent.getBooleanExtra(
                                    WifiManager.EXTRA_RESULTS_UPDATED,
                                    false
                                )
                                completeWifiScan(
                                    wifiManager = wifiManager,
                                    scanRequested = scanRequested,
                                    scanCompleted = true,
                                    scanResultsUpdated = updated,
                                    result = result
                                )
                            }
                        }
                        pendingReceiver = receiver
                        pendingWifiScanResults[receiver] = result
                        val filter = IntentFilter(WifiManager.SCAN_RESULTS_AVAILABLE_ACTION)
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                            appContext.registerReceiver(
                                receiver,
                                filter,
                                Context.RECEIVER_NOT_EXPORTED
                            )
                        } else {
                            @Suppress("DEPRECATION")
                            appContext.registerReceiver(receiver, filter)
                        }

                        val timeout = Runnable {
                            unregisterWifiScanReceiver(receiver)
                            completeWifiScan(
                                wifiManager = wifiManager,
                                scanRequested = scanRequested,
                                scanCompleted = false,
                                scanResultsUpdated = null,
                                result = result
                            )
                        }
                        pendingWifiScanTimeouts[receiver] = timeout
                        wifiScanHandler.postDelayed(timeout, wifiScanTimeoutMs)

                        scanRequested = wifiManager.startScan()
                        if (!scanRequested) {
                            unregisterWifiScanReceiver(receiver)
                            completeWifiScan(
                                wifiManager = wifiManager,
                                scanRequested = false,
                                scanCompleted = false,
                                scanResultsUpdated = false,
                                result = result
                            )
                        }
                    } catch (e: SecurityException) {
                        pendingReceiver?.let(::unregisterWifiScanReceiver)
                        result.error(
                            "WIFI_PERMISSION_DENIED",
                            "Wi-Fi scan permission is required",
                            null
                        )
                    } catch (e: Exception) {
                        pendingReceiver?.let(::unregisterWifiScanReceiver)
                        result.error("WIFI_SCAN_ERROR", e.message, null)
                    }
                }

                "getFreshLookupCellData" -> {
                    try {
                        requestFreshLookupCell(result)
                    } catch (_: Exception) {
                        result.error("FRESH_CELL_UNAVAILABLE", "Current serving cell could not be confirmed.", null)
                    }
                }

                "getCellData" -> {
                    try {
                        startDisplayInfoListeners()
                        val telephonyManager =
                            getSystemService(Context.TELEPHONY_SERVICE) as TelephonyManager
                        // allCellInfo is not a subscription-specific callback.
                        val dataId = activeDataSubscriptionId()
                        val ids = legacyActiveSubscriptionIds()
                        ordinaryCellScope.observe(dataId, ids, SystemClock.elapsedRealtimeNanos())
                        val cells = telephonyManager.allCellInfo.orEmpty()
                        val sameDataId = activeDataSubscriptionId()
                        val sameIds = legacyActiveSubscriptionIds()
                        ordinaryCellScope.observe(sameDataId, sameIds, SystemClock.elapsedRealtimeNanos())
                        val scopeKnown = ids == sameIds && OrdinaryCellProvenance.uniqueScope(
                            dataId, sameDataId, sameIds, cells.count { it.isRegistered })
                        val manager = if (scopeKnown) telephonyManager.createForSubscriptionId(dataId)
                            else telephonyManager
                        val snapshot = cellSnapshot(manager,
                            if (scopeKnown) dataId else SubscriptionManager.INVALID_SUBSCRIPTION_ID, cells)
                        val sampleNanos = (snapshot["sampleTimestampNanos"] as? Number)?.toLong()
                        val ageMillis = OrdinaryCellProvenance.sampleAgeMillis(sampleNanos, SystemClock.elapsedRealtimeNanos())
                        val candidateAttributed = scopeKnown && ageMillis != null && ordinaryCellScope.includes(dataId, sampleNanos)
                        // The current data network can be known even without a valid
                        // LTE/NR sample. Never attribute an all-radio sample using it.
                        var statusVerified = false
                        var dataCarrier: String? = null
                        var dataNetwork: String? = null
                        if (OrdinaryCellProvenance.networkStatusScope(Build.VERSION.SDK_INT, dataId, sameDataId, sameIds)) {
                            try {
                                val statusManager = telephonyManager.createForSubscriptionId(dataId)
                                val carrier = statusManager.networkOperatorName
                                // Report actual data RAT, not a stale display override.
                                val network = networkTypeLabel(statusManager, dataId, allowDisplayOverride = false)
                                if (OrdinaryCellProvenance.networkStatusScope(Build.VERSION.SDK_INT,
                                        dataId, activeDataSubscriptionId(), legacyActiveSubscriptionIds())) {
                                    statusVerified = true
                                    dataCarrier = carrier
                                    dataNetwork = network
                                }
                            } catch (_: Exception) {
                                // Status metadata is optional; preserve the cell observation.
                            }
                        }
                        val finalId = activeDataSubscriptionId()
                        val finalIds = legacyActiveSubscriptionIds()
                        ordinaryCellScope.observe(finalId, finalIds, SystemClock.elapsedRealtimeNanos())
                        statusVerified = statusVerified && OrdinaryCellProvenance.networkStatusScope(
                            Build.VERSION.SDK_INT, dataId, finalId, finalIds)
                        val attributed = candidateAttributed && finalId == sameDataId && finalIds == sameIds &&
                            ordinaryCellScope.includes(dataId, sampleNanos)
                        // Only expose registered LTE/NR measurements when the cached modem
                        // sample is attributable to the verified active data subscription.
                        // Preserve the NR-first primary snapshot used by tower lookup.
                        val registeredReadings: List<Map<String, Any?>> =
                            if (attributed) cells.filter { cell ->
                                cell.isRegistered && (cell is CellInfoLte ||
                                    (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q && cell is CellInfoNr))
                            }.mapNotNull { cell ->
                                cellSnapshot(telephonyManager, dataId, listOf(cell))
                                    .takeIf { it["cellAvailable"] == true }
                            } else emptyList()
                        result.success(snapshot + mapOf(
                            "registeredReadings" to registeredReadings,
                            "dataNetworkStatusVerified" to statusVerified,
                            "dataCarrier" to if (statusVerified) dataCarrier else null,
                            "dataNetworkType" to if (statusVerified) dataNetwork else null,
                            "activeDataSubscriptionId" to if (!OrdinaryCellProvenance.requiresUniqueDefaultDataSim(Build.VERSION.SDK_INT) ||
                                LegacyLookupProvenance.hasSingleActiveSubscription(finalId, finalIds)) finalId
                                else SubscriptionManager.INVALID_SUBSCRIPTION_ID,
                            "subscriptionId" to if (attributed) dataId else SubscriptionManager.INVALID_SUBSCRIPTION_ID,
                            "dataSubscriptionVerified" to attributed,
                            "sampleAgeMillis" to ageMillis,
                            "carrier" to if (attributed) snapshot["carrier"] else null,
                            "networkType" to if (attributed) snapshot["networkType"] else null
                        ))
                    } catch (e: SecurityException) {
                        result.error("PERMISSION_DENIED", "Phone permission is required", null)
                    } catch (e: Exception) {
                        result.error("ERROR", e.message, null)
                    }
                }

                "getNeighborCells" -> {
                    try {
                        val telephonyManager =
                            getSystemService(Context.TELEPHONY_SERVICE) as TelephonyManager
                        val cellInfoList = telephonyManager.allCellInfo.orEmpty()

                        val lteCells = cellInfoList
                            .filterIsInstance<CellInfoLte>()
                            .map { cellInfo ->
                                val identity = cellInfo.cellIdentity
                                val signal = cellInfo.cellSignalStrength
                                // Android returns LTE RSSNR directly in dB (range -20..+30).
                                val rawRssnr = signal.rssnr
                                val sinrDb: Double? =
                                    rawRssnr.takeIf { it != Int.MAX_VALUE && it in -20..30 }?.toDouble()

                                mapOf(
                                    "registered" to cellInfo.isRegistered,
                                    "pci" to identity.pci.takeIf { it in 0..503 },
                                    "earfcn" to if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                                        identity.earfcn.takeIf { it != Int.MAX_VALUE && it >= 0 }
                                    } else {
                                        null
                                    },
                                    "cellId" to identity.ci.takeIf { it != Int.MAX_VALUE && it >= 0 },
                                    "tac" to identity.tac.takeIf { it != Int.MAX_VALUE && it >= 0 },
                                    "rsrp" to signal.rsrp.takeIf { it in -160..-20 },
                                    "rsrq" to signal.rsrq.takeIf { it in -50..0 },
                                    "rssi" to if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                                        signal.rssi.takeIf { it != Int.MAX_VALUE && it in -113..-51 }
                                    } else {
                                        null
                                    },
                                    "band" to if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                                        bandLabel(identity.bands)
                                    } else {
                                        null
                                    },
                                    "enbId" to identity.ci.takeIf { it != Int.MAX_VALUE && it in 0..268435455 }?.shr(8),
                                    "sinr" to sinrDb
                                )
                            }
                            .sortedByDescending { it["registered"] == true }

                        val nrCells = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                            cellInfoList.filterIsInstance<CellInfoNr>().map { cellInfo ->
                                val identity = cellInfo.cellIdentity as android.telephony.CellIdentityNr
                                val signal = cellInfo.cellSignalStrength as android.telephony.CellSignalStrengthNr
                                val rawSinr = signal.ssSinr
                                mapOf(
                                    "radioTech" to "5G NR",
                                    "registered" to cellInfo.isRegistered,
                                    "pci" to identity.pci.takeIf { it in 0..1007 },
                                    "arfcn" to identity.nrarfcn.takeIf { it != Int.MAX_VALUE && it >= 0 },
                                    "cellId" to identity.nci.takeIf { it != Long.MAX_VALUE },
                                    "tac" to identity.tac.takeIf { it != Int.MAX_VALUE && it >= 0 },
                                    "rsrp" to signal.ssRsrp.takeIf { it in -156..-31 },
                                    "rsrq" to signal.ssRsrq.takeIf { it in -43..20 },
                                    "rssi" to null,
                                    "band" to if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) bandLabel(identity.bands) else null,
                                    "enbId" to null,
                                    "sinr" to rawSinr.takeIf { it != Int.MAX_VALUE && it in -23..40 }?.toDouble()
                                )
                            }
                        } else {
                            emptyList()
                        }
                        result.success(lteCells + nrCells)
                    } catch (e: SecurityException) {
                        result.error("PERMISSION_DENIED", "Location/phone permission is required", null)
                    } catch (e: Exception) {
                        result.error("NEIGHBOR_CELLS_ERROR", e.message, null)
                    }
                }

                "getSimCards" -> {
                    try {
                        val baseManager =
                            getSystemService(Context.TELEPHONY_SERVICE) as TelephonyManager
                        val subscriptionManager =
                            getSystemService(Context.TELEPHONY_SUBSCRIPTION_SERVICE) as SubscriptionManager
                        val activeSubscriptions = if (
                            Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP_MR1
                        ) {
                            subscriptionManager.activeSubscriptionInfoList.orEmpty()
                        } else {
                            emptyList()
                        }

                        // Ordinary all-radio measurements cannot be attributed
                        // to individual SIMs merely by creating a scoped manager.
                        val dataId = activeDataSubscriptionId()
                        val ids = activeSubscriptions.map { it.subscriptionId }
                        ordinaryCellScope.observe(dataId, ids, SystemClock.elapsedRealtimeNanos())
                        val ordinaryCells = baseManager.allCellInfo.orEmpty()
                        val afterId = activeDataSubscriptionId()
                        val afterIds = legacyActiveSubscriptionIds()
                        ordinaryCellScope.observe(afterId, afterIds, SystemClock.elapsedRealtimeNanos())
                        val unique = ids == afterIds && OrdinaryCellProvenance.uniqueScope(
                            dataId, afterId, afterIds,
                            ordinaryCells.count { it.isRegistered })
                        val cards = activeSubscriptions.map { subscription ->
                            val perSimManager = baseManager.createForSubscriptionId(subscription.subscriptionId)
                            val card = mutableMapOf<String, Any?>(
                                "slot" to (subscription.simSlotIndex + 1),
                                "displayName" to subscription.displayName?.toString(),
                                "carrier" to perSimManager.networkOperatorName,
                                "dataSubscriptionVerified" to false
                            )
                            if (unique && subscription.subscriptionId == dataId) {
                                val snapshot = cellSnapshot(perSimManager, dataId, ordinaryCells)
                                val sample = (snapshot["sampleTimestampNanos"] as? Number)?.toLong()
                                val age = OrdinaryCellProvenance.sampleAgeMillis(sample, SystemClock.elapsedRealtimeNanos())
                                if (age != null && ordinaryCellScope.includes(dataId, sample))
                                    card.putAll(snapshot + mapOf("dataSubscriptionVerified" to true, "sampleAgeMillis" to age))
                            }
                            card
                        }

                        result.success(cards.sortedBy { (it["slot"] as? Int) ?: 99 })
                    } catch (e: SecurityException) {
                        result.error("PERMISSION_DENIED", "Phone permission is required to read SIM information", null)
                    } catch (e: Exception) {
                        result.error("SIM_INFO_ERROR", e.message, null)
                    }
                }

                "shareCsv" -> {
                    try {
                        val content = call.argument<String>("content")
                        if (content.isNullOrBlank()) {
                            result.error("EMPTY_EXPORT", "CSV content is empty", null)
                            return@setMethodCallHandler
                        }
                        if (content.length > 5_000_000) {
                            result.error("EXPORT_TOO_LARGE", "CSV export exceeds the supported size", null)
                            return@setMethodCallHandler
                        }
                        if (content.contains('\u0000')) {
                            result.error("INVALID_EXPORT", "CSV contains invalid null characters", null)
                            return@setMethodCallHandler
                        }

                        val exportDirectory = File(cacheDir, "exports")
                        if (!exportDirectory.exists() && !exportDirectory.mkdirs()) {
                            result.error("EXPORT_STORAGE", "Could not create export directory", null)
                            return@setMethodCallHandler
                        }
                        val exportFile = File(exportDirectory, "iraq-network-monitor.csv")
                        // UTF-8 BOM helps spreadsheet apps open Arabic text correctly.
                        exportFile.writeText("\uFEFF$content", Charsets.UTF_8)

                        val exportUri = FileProvider.getUriForFile(
                            this,
                            "$packageName.ota_update_provider",
                            exportFile
                        )
                        val sendIntent = Intent(Intent.ACTION_SEND).apply {
                            type = "text/csv"
                            putExtra(Intent.EXTRA_STREAM, exportUri)
                            putExtra(Intent.EXTRA_SUBJECT, "IRAQ NETWORK MONITOR - CSV")
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            clipData = android.content.ClipData.newRawUri("CSV export", exportUri)
                        }
                        startActivity(Intent.createChooser(sendIntent, "Export network measurements as CSV"))
                        result.success("share_opened")
                    } catch (e: Exception) {
                        result.error("CSV_EXPORT_ERROR", e.message, null)
                    }
                }

                "shareKml" -> {
                    try {
                        val content = call.argument<String>("content")
                        if (content.isNullOrBlank()) {
                            result.error("EMPTY_EXPORT", "KML content is empty", null)
                            return@setMethodCallHandler
                        }
                        if (!content.trimStart().startsWith("<?xml") ||
                            !content.contains("<kml")
                        ) {
                            result.error("INVALID_EXPORT", "KML document is invalid", null)
                            return@setMethodCallHandler
                        }

                        val exportDirectory = File(cacheDir, "exports")
                        if (!exportDirectory.exists() && !exportDirectory.mkdirs()) {
                            result.error("EXPORT_STORAGE", "Could not create export directory", null)
                            return@setMethodCallHandler
                        }
                        val exportFile = File(exportDirectory, "iraq-network-monitor.kml")
                        exportFile.writeText(content, Charsets.UTF_8)

                        val exportUri = FileProvider.getUriForFile(
                            this,
                            "$packageName.ota_update_provider",
                            exportFile
                        )
                        val sendIntent = Intent(Intent.ACTION_SEND).apply {
                            type = "application/vnd.google-earth.kml+xml"
                            putExtra(Intent.EXTRA_STREAM, exportUri)
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            clipData = android.content.ClipData.newRawUri("KML export", exportUri)
                        }
                        startActivity(Intent.createChooser(sendIntent, "Export network measurements"))
                        result.success("share_opened")
                    } catch (e: Exception) {
                        result.error("EXPORT_ERROR", e.message, null)
                    }
                }

                "installUpdateApk" -> {
                    try {
                        val path = call.argument<String>("path")

                        if (path.isNullOrBlank()) {
                            result.error("INVALID_PATH", "APK path is empty", null)
                            return@setMethodCallHandler
                        }

                        val privateFilesDirectory = filesDir.canonicalFile
                        val apkFile = File(path).canonicalFile

                        // path_provider stores application-support files inside
                        // this app's private files directory (never external storage).
                        if (!apkFile.isFile ||
                            !apkFile.path.startsWith(
                                privateFilesDirectory.path + File.separator
                            )
                        ) {
                            result.error(
                                "INVALID_APK",
                                "APK file is missing or outside updates directory",
                                null
                            )
                            return@setMethodCallHandler
                        }

                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                            !packageManager.canRequestPackageInstalls()
                        ) {
                            val settingsIntent = Intent(
                                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                Uri.parse("package:$packageName")
                            )

                            startActivity(settingsIntent)
                            result.success("permission_required")
                            return@setMethodCallHandler
                        }

                        // Verify APK package identity and signing certificate before Android's installer.
                        @Suppress("DEPRECATION")
                        val signingFlags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                            PackageManager.GET_SIGNING_CERTIFICATES
                        } else {
                            PackageManager.GET_SIGNATURES
                        }
                        val archiveInfo = packageManager.getPackageArchiveInfo(
                            apkFile.absolutePath,
                            PackageManager.GET_META_DATA or signingFlags
                        )
                        if (archiveInfo == null) {
                            result.error("INVALID_APK", "Android could not read the downloaded APK", null)
                            return@setMethodCallHandler
                        }
                        if (archiveInfo.packageName != packageName) {
                            result.error(
                                "PACKAGE_MISMATCH",
                                "Downloaded APK package does not match this app",
                                null
                            )
                            return@setMethodCallHandler
                        }

                        val installedInfo = packageManager.getPackageInfo(packageName, signingFlags)
                        val apkSignatures = signingCertificateSha256(archiveInfo)
                        val installedSignatures = signingCertificateSha256(installedInfo)
                        val approvedReleaseSignatures = listOf("f29ff0e87eabbe89ce0664727652e870eddca3acbfbfe9fab18505e0340b62b8")
                        if (apkSignatures != approvedReleaseSignatures ||
                            installedSignatures != approvedReleaseSignatures
                        ) {
                            result.error(
                                "SIGNATURE_MISMATCH",
                                "Downloaded APK is not signed by the installed app's certificate",
                                null
                            )
                            return@setMethodCallHandler
                        }
                        val installedVersionCode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                            installedInfo.longVersionCode
                        } else {
                            @Suppress("DEPRECATION")
                            installedInfo.versionCode.toLong()
                        }
                        val apkVersionCode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                            archiveInfo.longVersionCode
                        } else {
                            @Suppress("DEPRECATION")
                            archiveInfo.versionCode.toLong()
                        }
                        if (apkVersionCode <= installedVersionCode) {
                            result.error(
                                "VERSION_NOT_NEWER",
                                "Downloaded APK is not newer than the installed version",
                                null
                            )
                            return@setMethodCallHandler
                        }

                        val apkUri = FileProvider.getUriForFile(
                            this,
                            "$packageName.ota_update_provider",
                            apkFile
                        )

                        // ACTION_VIEW + content URI is more compatible with OEM installers.
                        val installIntent = Intent(Intent.ACTION_VIEW).apply {
                            setDataAndType(
                                apkUri,
                                "application/vnd.android.package-archive"
                            )
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            clipData = android.content.ClipData.newRawUri("APK update", apkUri)
                        }

                        val installers = packageManager.queryIntentActivities(
                            installIntent,
                            PackageManager.MATCH_DEFAULT_ONLY
                        )
                        if (installers.isEmpty()) {
                            result.error("NO_INSTALLER", "No Android package installer is available", null)
                            return@setMethodCallHandler
                        }

                        for (resolveInfo in installers) {
                            try {
                                grantUriPermission(
                                    resolveInfo.activityInfo.packageName,
                                    apkUri,
                                    Intent.FLAG_GRANT_READ_URI_PERMISSION
                                )
                            } catch (_: Exception) {
                                // Normal intent grant remains active.
                            }
                        }

                        startActivity(installIntent)
                        result.success("installer_opened")
                    } catch (e: Exception) {
                        result.error("INSTALL_ERROR", e.message, null)
                    }
                }

                else -> result.notImplemented()
            }
        }
    }
}

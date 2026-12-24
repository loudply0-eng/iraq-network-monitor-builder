package com.example.abrj_iraq

/**
 * Android 7–9 allCellInfo covers all radios, not the requested subscription.
 * Without per-subscription provenance, permit only one active subscription
 * matching the requested ID and exactly one registered LTE observation.
 */
internal object LegacyLookupProvenance {
    fun hasSingleActiveSubscription(requestedId: Int, activeIds: List<Int>?): Boolean =
        requestedId >= 0 && activeIds?.size == 1 && activeIds[0] == requestedId

    fun isUnambiguous(
        requestedId: Int,
        activeIds: List<Int>?,
        registeredCount: Int,
        registeredLteCount: Int
    ): Boolean = hasSingleActiveSubscription(requestedId, activeIds) &&
        registeredCount == 1 && registeredLteCount == 1
}

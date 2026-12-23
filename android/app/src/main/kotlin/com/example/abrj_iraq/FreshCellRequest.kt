package com.example.abrj_iraq

/**
 * A manual tower lookup may use only a modem sample taken after its request.
 * No wall clock or callback arrival time can substitute for the sample time.
 * All times are elapsedRealtimeNanos; all transitions are on the main thread.
 */
internal class FreshCellRequest(
    private val startedNanos: Long,
    private val subscriptionId: Int,
    private val timeoutNanos: Long = 8_000_000_000L
) {
    private var completed = false
    val isCompleted: Boolean get() = completed

    enum class Outcome { ACCEPTED, STALE, SUBSCRIPTION_CHANGED, TIMEOUT, UNAVAILABLE }

    fun complete(sampleNanos: Long?, nowNanos: Long, activeSubscriptionId: Int): Outcome? {
        if (completed) return null
        completed = true
        if (subscriptionId < 0 || activeSubscriptionId != subscriptionId) {
            return Outcome.SUBSCRIPTION_CHANGED
        }
        if (startedNanos < 0 || nowNanos < startedNanos ||
            nowNanos - startedNanos >= timeoutNanos) return Outcome.TIMEOUT
        if (sampleNanos == null || sampleNanos <= 0L) return Outcome.UNAVAILABLE
        if (sampleNanos < startedNanos || sampleNanos > nowNanos) return Outcome.STALE
        return Outcome.ACCEPTED
    }

    fun fail(outcome: Outcome): Outcome? {
        if (completed) return null
        completed = true
        require(outcome != Outcome.ACCEPTED)
        return outcome
    }
}

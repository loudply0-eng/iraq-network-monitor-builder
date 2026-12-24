package com.example.abrj_iraq

/** The cached all-radio list is attributed only for a unique active data SIM and registered cell. */
internal object OrdinaryCellProvenance {
    /** The cached sample must postdate a directly observed unique active SIM.
     * Until a new modem sample arrives, a prior SIM's cache is not attributable. */
    class ScopeWindow {
        private var stableId: Int? = null
        private var sinceNanos: Long = Long.MAX_VALUE
        fun observe(dataId: Int, activeIds: List<Int>?, now: Long) {
            val uniqueId = dataId.takeIf { it >= 0 && activeIds?.size == 1 && activeIds[0] == it }
            if (uniqueId != stableId || now < sinceNanos) {
                stableId = uniqueId
                sinceNanos = now
            }
        }
        fun includes(dataId: Int, sampleNanos: Long?): Boolean =
            stableId == dataId && sampleNanos != null && sampleNanos > sinceNanos
    }

    fun requiresUniqueDefaultDataSim(sdkInt: Int): Boolean = sdkInt < 30

    // Network registration metadata is scoped independently of a CellInfo sample.
    fun networkStatusScope(sdkInt: Int, requested: Int, current: Int, activeIds: List<Int>?): Boolean =
        requested >= 0 && current == requested &&
            if (requiresUniqueDefaultDataSim(sdkInt))
                activeIds?.size == 1 && activeIds[0] == requested
            else activeIds == null || requested in activeIds

    fun uniqueScope(requested: Int, current: Int, activeIds: List<Int>?, registered: Int): Boolean =
        requested >= 0 && requested == current &&
            activeIds?.size == 1 && activeIds[0] == requested && registered == 1

    fun sampleAgeMillis(sample: Long?, now: Long): Long? {
        if (sample == null || sample <= 0L || now < sample || now - sample > 30_000_000_000L) return null
        return (now - sample) / 1_000_000L
    }
}

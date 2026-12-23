package com.example.abrj_iraq

fun main() {
    var tests = 0
    fun checkCase(expected: FreshCellRequest.Outcome?, actual: FreshCellRequest.Outcome?) {
        check(expected == actual) { "Expected $expected, got $actual" }
        tests++
    }
    val s = 10_000_000_000L
    val now = s + 1_000_000_000L
    fun r() = FreshCellRequest(s, 7)
    val A = FreshCellRequest.Outcome.ACCEPTED
    val S = FreshCellRequest.Outcome.STALE
    val U = FreshCellRequest.Outcome.UNAVAILABLE
    val T = FreshCellRequest.Outcome.TIMEOUT
    val C = FreshCellRequest.Outcome.SUBSCRIPTION_CHANGED
    checkCase(A, r().complete(s + 1L, now, 7))
    checkCase(A, r().complete(s, now, 7))
    checkCase(A, r().complete(now, now, 7))
    checkCase(S, r().complete(s - 1L, now, 7))
    checkCase(S, r().complete(now + 1L, now, 7))
    checkCase(U, r().complete(0L, now, 7))
    checkCase(U, r().complete(-1L, now, 7))
    checkCase(U, r().complete(null, now, 7))
    checkCase(C, r().complete(s + 1L, now, 8))
    checkCase(C, r().complete(s + 1L, now, -1))
    checkCase(C, FreshCellRequest(s, -1).complete(s + 1L, now, -1))
    checkCase(T, r().complete(now, s + 8_000_000_000L, 7))
    checkCase(T, r().complete(now, s - 1L, 7))
    checkCase(T, FreshCellRequest(-1, 7).complete(now, now, 7))
    checkCase(A, r().complete(now, s + 7_999_999_999L, 7))
    val timed = r()
    checkCase(T, timed.fail(T))
    check(timed.isCompleted)
    checkCase(null, timed.complete(now, now, 7))
    checkCase(null, timed.fail(U))
    val errored = r()
    checkCase(U, errored.fail(U))
    checkCase(null, errored.complete(now, now, 7))
    val accepted = r()
    checkCase(A, accepted.complete(now, now, 7))
    checkCase(null, accepted.complete(now, now, 7))
    checkCase(null, accepted.fail(T))
    println("Native exact FreshCellRequest: $tests actual Kotlin host cases PASS")
    var legacyTests = 0
    fun legacy(expected: Boolean, ids: List<Int>?, registered: Int, lte: Int, requested: Int = 7) {
        check(LegacyLookupProvenance.isUnambiguous(requested, ids, registered, lte) == expected)
        legacyTests++
    }
    legacy(true, listOf(7), 1, 1)
    legacy(false, listOf(7, 8), 1, 1)
    legacy(false, listOf(7, 8), 2, 2)
    legacy(false, listOf(8), 1, 1)
    legacy(false, null, 1, 1)
    legacy(false, emptyList(), 1, 1)
    legacy(false, listOf(7), 2, 2)
    legacy(false, listOf(7), 2, 1)
    legacy(false, listOf(7), 0, 0)
    legacy(false, listOf(7), 1, 0)
    legacy(false, listOf(7), 1, 2)
    legacy(false, listOf(-1), 1, 1, -1)
    legacy(false, listOf(7, 7), 1, 1)
    check(LegacyLookupProvenance.hasSingleActiveSubscription(7, listOf(7)))
    check(!LegacyLookupProvenance.hasSingleActiveSubscription(7, listOf(7, 8)))
    println("Native exact LegacyLookupProvenance: ${legacyTests + 2} host cases PASS")

}

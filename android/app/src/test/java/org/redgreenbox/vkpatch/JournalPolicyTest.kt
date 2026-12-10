package org.redgreenbox.vkpatch
import org.junit.Assert.*
import org.junit.Test

class JournalPolicyTest {
    @Test fun journalStaysOpenUntilActualCompletionThenClosesImmediately() {
        val start = 1_000L
        assertFalse(JournalPolicy.shouldAutoShow(null,null,null))
        assertTrue(JournalPolicy.shouldAutoShow(start,null,null))
        // Completion can occur after any duration, including the same clock tick.
        assertFalse(JournalPolicy.shouldAutoShow(start,start,null))
        assertFalse(JournalPolicy.shouldAutoShow(start,301_000L,null))
        assertTrue(JournalPolicy.shouldAutoShow(400_000L,null,null))
    }
    @Test fun manualCloseAppliesOnlyToCurrentOperation() {
        val start = 1_000L
        assertFalse(JournalPolicy.shouldAutoShow(start,null,start))
        assertFalse(JournalPolicy.shouldAutoShow(start,6_000L,start))
        assertTrue(JournalPolicy.shouldAutoShow(20_000L,null,start))
        assertFalse(JournalPolicy.shouldAutoShow(null,null,start))
    }
    @Test fun linesAndLevelsMatchDesktopSemantics() {
        assertEquals(listOf("one", "two", "", "three"), JournalPolicy.lines("one\r\ntwo\n\nthree\r"))
        assertTrue(JournalPolicy.lines("").isEmpty())
        assertEquals(JournalLevel.ERROR, JournalPolicy.classify("E: Smali error"))
        assertEquals(JournalLevel.WARNING, JournalPolicy.classify("  Не найдено правило"))
        assertEquals(JournalLevel.INFO, JournalPolicy.classify("DEX 1/2"))
        assertEquals(JournalLevel.STAGE, JournalPolicy.classify("Warning", JournalLevel.STAGE))
    }
    @Test fun manualReviewAndFiltersSuspendFollowing() {
        assertTrue(JournalPolicy.follows(true,true,false,JournalFilter.ALL,""))
        assertFalse(JournalPolicy.follows(true,true,true,JournalFilter.ALL,""))
        assertFalse(JournalPolicy.follows(false,true,false,JournalFilter.ALL,""))
        assertFalse(JournalPolicy.follows(true,true,false,JournalFilter.ISSUES,""))
        assertFalse(JournalPolicy.follows(true,true,false,JournalFilter.ALL,"dex"))
        assertFalse(JournalPolicy.follows(true,false,false,JournalFilter.ALL,""))
    }
    @Test fun tailRevealDoesNotInterruptManualReviewOrCompletion() {
        assertFalse(JournalPolicy.shouldRevealTail(false, false, 150))
        assertTrue(JournalPolicy.shouldRevealTail(false, true, 150))
        assertTrue(JournalPolicy.shouldRevealTail(true, false, 150))
        assertFalse(JournalPolicy.shouldRevealTail(true, true, 0))
    }
    @Test fun filterIncludesOnlyMatchingLevelsAndText() {
        val e = JournalEntry(10,"00:00:00","DEX failed",JournalLevel.ERROR)
        assertTrue(JournalPolicy.matches(e,JournalFilter.ISSUES," dex "))
        assertFalse(JournalPolicy.matches(e,JournalFilter.STAGES,"dex"))
        assertFalse(JournalPolicy.matches(e,JournalFilter.ALL,"other"))
    }
}

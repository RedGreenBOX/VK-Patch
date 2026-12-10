package org.redgreenbox.vkpatch
import org.junit.Assert.*
import org.junit.Test

class JournalPolicyTest {
    @Test fun journalStaysOpenForEntireOperationThenWaitsTenSeconds() {
        val start = 1_000L
        val end = 301_000L
        assertTrue(JournalPolicy.shouldAutoShow(start,null,null,start))
        assertTrue(JournalPolicy.shouldAutoShow(start,null,null,end))
        assertNull(JournalPolicy.autoCloseRemaining(null,end))
        assertTrue(JournalPolicy.shouldAutoShow(start,end,null,end))
        assertEquals(10_000L,JournalPolicy.autoCloseRemaining(end,end))
        assertTrue(JournalPolicy.shouldAutoShow(start,end,null,end+9_999))
        assertEquals(1L,JournalPolicy.autoCloseRemaining(end,end+9_999))
        assertFalse(JournalPolicy.shouldAutoShow(start,end,null,end+10_000))
        assertEquals(0L,JournalPolicy.autoCloseRemaining(end,end+20_000))
    }
    @Test fun manualCloseAppliesOnlyToCurrentOperation() {
        val start = 1_000L
        assertFalse(JournalPolicy.shouldAutoShow(start,null,start,5_000))
        assertFalse(JournalPolicy.shouldAutoShow(start,6_000,start,6_100))
        assertTrue(JournalPolicy.shouldAutoShow(20_000,null,start,20_001))
        assertFalse(JournalPolicy.shouldAutoShow(null,null,start,20_001))
        assertEquals(10_000L,JournalPolicy.autoCloseRemaining(20_000,19_999))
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

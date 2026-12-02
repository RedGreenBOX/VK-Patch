package org.redgreenbox.vkpatch

import org.junit.Assert.*
import org.junit.Test

class GisOptionsTest {
    private val full = GisOptions(arm64 = true,native = setOf("zvukFlags","adStories"),
        isolation = true,cleanup = true,blockStartup = true,pruning = true,groupPruning = true,membersOnly = true)

    @Test fun disablingArm64ClearsDependentChoices() {
        assertEquals(GisOptions(),full.copy(arm64 = false).normalized(true,true,true))
    }
    @Test fun removingMusicClearsSdkOptions() {
        val result = full.copy(native = setOf("adStories")).normalized(true,true,true)
        assertEquals(setOf("adStories"),result.native)
        assertFalse(result.isolation)
        assertFalse(result.cleanup)
        assertFalse(result.blockStartup)
        assertFalse(result.groupPruning)
        assertFalse(result.membersOnly)
    }
    @Test fun dynamicModeDisablesFixedBuildPruning() {
        val result = full.copy(dynamic = true).normalized(false,true,true)
        assertTrue(result.dynamic)
        assertFalse(result.blockStartup)
        assertFalse(result.pruning)
        val invalidated = result.normalized(false,false,false)
        assertFalse(invalidated.dynamic)
        assertTrue(invalidated.native.isEmpty())
    }
    @Test fun removingCleanupDisablesStartupAndPruning() {
        val result = full.copy(cleanup = false).normalized(true,true,true)
        assertTrue(result.isolation)
        assertFalse(result.blockStartup)
        assertFalse(result.groupPruning)
        assertFalse(result.membersOnly)
    }
}

package org.redgreenbox.vkpatch

import org.junit.Assert.*
import org.junit.Test

class ModificationPolicyTest {
    @Test fun strictRejectionCanRetryVerifiedSubset() {
        assertTrue(ModificationPolicy.canRetryCompatible(false,false,false,7,0))
    }
    @Test fun unsafeOrCompletedResultsDoNotOfferRetry() {
        assertFalse(ModificationPolicy.canRetryCompatible(false,false,false,0,0))
        assertFalse(ModificationPolicy.canRetryCompatible(false,false,false,7,1))
        assertFalse(ModificationPolicy.canRetryCompatible(false,false,false,7,-1))
        assertFalse(ModificationPolicy.canRetryCompatible(true,false,false,7,0))
        assertFalse(ModificationPolicy.canRetryCompatible(false,true,false,7,0))
        assertFalse(ModificationPolicy.canRetryCompatible(false,false,true,7,0))
    }
}

package org.redgreenbox.vkpatch

internal object ModificationPolicy {
    // A strict rejection contains the same verified subset as an analysis.
    // Never retry from a partially written/published result or incomplete scan.
    fun canRetryCompatible(hasAppliedPatches: Boolean,
                           canApply: Boolean, canPublish: Boolean,
                           compatibleCount: Int, skippedFiles: Int): Boolean =
        !hasAppliedPatches && !canApply && !canPublish &&
            compatibleCount > 0 && skippedFiles == 0
}

package org.redgreenbox.vkpatch

import com.android.tools.smali.dexlib2.ReferenceType
import com.android.tools.smali.dexlib2.dexbacked.DexBackedDexFile
import com.android.tools.smali.dexlib2.iface.ClassDef
import com.android.tools.smali.dexlib2.iface.instruction.ReferenceInstruction
import com.android.tools.smali.dexlib2.iface.reference.FieldReference
import com.android.tools.smali.dexlib2.iface.reference.MethodReference

/** Conservative binary candidate filter. Never decides whether to patch. */
internal data class AndroidDexSelection(
    val owners: Set<String>,
    val flags: Set<String> = emptySet(),
    val references: Set<String> = emptySet(),
    val fullDEX: Set<String> = emptySet()
) {
    init {
        require(owners.size <= 4096 && flags.size <= 4096 && references.size <= 128)
        val ownerPattern = Regex("L[A-Za-z0-9_/$-]+;")
        require((owners + references).all { it.length in 3..1024 && ownerPattern.matches(it) })
        require(flags.all { it.length in 1..256 && it.none { c -> c.isWhitespace() || c.code < 32 } })
    }

    /** Exact DEX table negatives are conclusive for this candidate filter.
     * Do not consult string literals, probabilities, or GPU hash matches.
     * Any exception is handled by the caller's full partition fallback.
     */
    fun forPartition(file: DexBackedDexFile): AndroidDexSelection {
        if (flags.isEmpty() && references.isEmpty()) return this
        val presentReferences = if (references.isEmpty()) emptySet() else
            file.typeSection.filterTo(HashSet()) { it in references }
        val presentFlags = if (flags.isEmpty()) emptySet() else
            file.stringSection.filterTo(HashSet()) { it in flags }
        if (presentReferences == references && presentFlags == flags) return this
        return AndroidDexSelection(owners, presentFlags, presentReferences, fullDEX)
    }

    fun includes(cls: ClassDef): Boolean {
        if (cls.type in owners) return true
        if (flags.isEmpty() && references.isEmpty()) return false
        for (method in cls.methods) {
            // Intentionally also include non-VK owners with these names;
            // the authoritative Smali engine narrows them later.
            if (method.name in flags && method.returnType == "Z" && method.parameterTypes.isEmpty()) return true
            if (references.isEmpty()) continue
            val body = method.implementation ?: continue
            for (instruction in body.instructions) {
                val ref = instruction as? ReferenceInstruction ?: continue
                // Strings/types/prototypes cannot contain a defining class
                // for a field or method access. Avoid creating their objects.
                if (ref.referenceType != ReferenceType.FIELD && ref.referenceType != ReferenceType.METHOD) continue
                val owner = when (val reference = ref.reference) {
                    is FieldReference -> reference.definingClass
                    is MethodReference -> reference.definingClass
                    else -> null
                }
                if (owner in references) return true
            }
        }
        return false
    }
}

package org.redgreenbox.vkpatch

/** CPU count, requested worker limit and Java heap budget are distinct. */
internal object AndroidWorkerPolicy {
    private const val MIB = 1024L * 1024L
    private const val GIB = 1024L * MIB
    const val MAX_WORKERS = 12

    // Match the Swift core's physical-memory ceiling.
    fun scanLimit(processors: Int, memory: Long): Int =
        minOf(processors.coerceAtLeast(1), when {
            memory <= 8 * GIB -> 4
            memory <= 16 * GIB -> 8
            else -> MAX_WORKERS
        })

    fun requestedLimit(requested: Int, processors: Int, memory: Long): Int {
        val max = scanLimit(processors, memory)
        return if (requested == 0) max else requested.coerceIn(1, max)
    }

    // Use real ART headroom, not the requested largeHeap memory class.
    // No swap, forced GC, system property changes or arbitrary native allocations.
    fun dexReadLimit(heapMax: Long, heapUsed: Long): Long {
        val maximum = heapMax.coerceAtLeast(0)
        val headroom = maximum - heapUsed.coerceIn(0, maximum)
        val reserve = maxOf(32 * MIB, maximum / 8)
        return minOf(128 * MIB, maximum / 4, (headroom - reserve).coerceAtLeast(0))
    }
    fun operationLimit(requested: Int, available: Long, lowMemory: Boolean): Int {
        val cap = requested.coerceIn(1, MAX_WORKERS)
        if (lowMemory) return 1
        val budget = (available.coerceAtLeast(0) - 256 * MIB).coerceAtLeast(0)
        return minOf(cap.toLong(), (budget / (128 * MIB)).coerceAtLeast(1)).toInt()
    }

    // Choose only after DexPool has interned the classes: its actual live
    // allocations are already reflected in heapUsed. Reserve room for
    // buffer growth/copy, remaining writer state and result verification.
    fun dexMemoryWriteLimit(heapMax: Long, heapUsed: Long, dexBytes: Long, maxDex: Long): Long {
        if (dexBytes !in 1..maxDex || maxDex <= 0) return 0
        val headroom = (heapMax - heapUsed.coerceIn(0,heapMax.coerceAtLeast(0))).coerceAtLeast(0)
        val reserve = maxOf(64*MIB,heapMax/8)
        val budget = (headroom-reserve).coerceAtLeast(0)/3
        val limit = minOf(budget,maxDex,64*MIB)
        return if (limit >= dexBytes + maxOf(MIB,dexBytes/4)) limit else 0
    }

    // Inflate and CRC are native, mostly independent entry by entry. Bound
    // extra central-directory copies, buffers and CPU/thermal contention.
    fun archiveWorkers(requested: Int, processors: Int, heapMax: Long, heapUsed: Long,
                       expanded: Long, entries: Int): Int {
        if (expanded < 16*MIB || entries < 2) return 1
        val headroom = (heapMax - heapUsed.coerceIn(0,heapMax.coerceAtLeast(0))).coerceAtLeast(0)
        val budget = (headroom - maxOf(64*MIB,heapMax/4)).coerceAtLeast(0)
        val perWorker = 8*MIB + entries.coerceAtLeast(0).toLong()*512
        return minOf(requested.coerceAtLeast(1).toLong(),processors.coerceAtLeast(1).toLong(),
            4L,entries.toLong(),budget/perWorker).coerceAtLeast(1).toInt()
    }

    /** Two independent partitions only when both estimates fit.
     * Reserve for pool/writer objects, parser state, and buffer growth.
     * These estimates are conservative, not a guarantee of peak heap use.
     */
    fun canParallelRebuild(cpuBudget: Int, heapMax: Long, heapUsed: Long, first: Long, second: Long): Boolean {
        if (cpuBudget < 4 || heapMax < 512*MIB || first !in 1..16*MIB || second !in 1..16*MIB) return false
        val headroom = (heapMax - heapUsed.coerceIn(0,heapMax.coerceAtLeast(0))).coerceAtLeast(0)
        val reserve = maxOf(128*MIB,heapMax/4)
        val required = maxOf(128*MIB,first*24) + maxOf(128*MIB,second*24)
        return headroom-reserve >= required
    }

    // Bound concurrent class workers by heap headroom.
    // These are estimates, not an assurance against allocation failure.
    fun dexLimit(requested: Int, processors: Int, heapMax: Long, heapUsed: Long, dexBytes: Long): Int {
        val cpu = minOf(requested.coerceIn(1, MAX_WORKERS), processors.coerceAtLeast(1))
        val headroom = (heapMax - heapUsed.coerceIn(0, heapMax.coerceAtLeast(0))).coerceAtLeast(0)
        val reserve = maxOf(64 * MIB, heapMax / 4)
        val budget = (headroom - reserve).coerceAtLeast(0)
        val perWorker = maxOf(32 * MIB, dexBytes.coerceIn(0, 128 * MIB) / 2)
        return minOf(cpu.toLong(), budget / perWorker).coerceAtLeast(1).toInt()
    }
    fun dexLimit(requested: Int, dexBytes: Long): Int {
        val runtime = Runtime.getRuntime()
        return dexLimit(requested, runtime.availableProcessors(), runtime.maxMemory(),
            runtime.totalMemory() - runtime.freeMemory(), dexBytes)
    }
}

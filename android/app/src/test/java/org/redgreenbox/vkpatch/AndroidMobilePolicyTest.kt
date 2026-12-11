package org.redgreenbox.vkpatch

import java.nio.file.Files
import org.junit.Assert.*
import org.junit.Test

class AndroidMobilePolicyTest {
    private val gib = 1024L * 1024L * 1024L
    private val mib = 1024L * 1024L

    @Test fun scanUsesAvailableCpuAndRam() {
        assertEquals(8, AndroidWorkerPolicy.requestedLimit(0,8,12*gib))
        assertEquals(4, AndroidWorkerPolicy.requestedLimit(8,8,6*gib))
        assertEquals(6, AndroidWorkerPolicy.requestedLimit(6,8,12*gib))
        assertEquals(2, AndroidWorkerPolicy.requestedLimit(8,2,12*gib))
        assertEquals(12, AndroidWorkerPolicy.scanLimit(32,32*gib))
        assertEquals(1, AndroidWorkerPolicy.scanLimit(0,0))
    }
    @Test fun dexUsesMoreThanTwoWhenHeapPermits() {
        assertEquals(8, AndroidWorkerPolicy.dexLimit(8,8,1024*mib,128*mib,16*mib))
        assertEquals(1, AndroidWorkerPolicy.dexLimit(8,8,256*mib,180*mib,64*mib))
        assertEquals(2, AndroidWorkerPolicy.dexLimit(8,2,1024*mib,128*mib,16*mib))
        assertEquals(1, AndroidWorkerPolicy.dexLimit(1,8,1024*mib,128*mib,16*mib))
    }
    @Test fun memoryPolicyUsesActualHeapAndSystemHeadroom() {
        assertEquals(128*mib, AndroidWorkerPolicy.dexReadLimit(1024*mib,128*mib))
        assertEquals(64*mib, AndroidWorkerPolicy.dexReadLimit(256*mib,128*mib))
        assertEquals(16*mib, AndroidWorkerPolicy.dexReadLimit(256*mib,208*mib))
        assertEquals(0L, AndroidWorkerPolicy.dexReadLimit(256*mib,250*mib))
        assertEquals(0L, AndroidWorkerPolicy.dexReadLimit(-1,0))
        assertEquals(8, AndroidWorkerPolicy.operationLimit(8,2048*mib,false))
        assertEquals(2, AndroidWorkerPolicy.operationLimit(8,512*mib,false))
        assertEquals(1, AndroidWorkerPolicy.operationLimit(8,2048*mib,true))
        assertEquals(1, AndroidWorkerPolicy.operationLimit(8,0,false))
    }
    @Test fun parallelRebuildNeedsRoomForBothDexPartitions() {
        assertTrue(AndroidWorkerPolicy.canParallelRebuild(8,768*mib,128*mib,5*mib,5*mib))
        assertFalse(AndroidWorkerPolicy.canParallelRebuild(8,768*mib,128*mib,12*mib,12*mib))
        assertFalse(AndroidWorkerPolicy.canParallelRebuild(2,2048*mib,128*mib,5*mib,5*mib))
        assertFalse(AndroidWorkerPolicy.canParallelRebuild(8,768*mib,600*mib,5*mib,5*mib))
        assertFalse(AndroidWorkerPolicy.canParallelRebuild(8,2048*mib,128*mib,32*mib,5*mib))
        assertTrue(AndroidWorkerPolicy.canParallelRebuild(8,2048*mib,128*mib,12*mib,12*mib))
    }
    @Test fun memoryDexWriterRespectsLiveHeapAndGrowthReserve() {
        assertEquals(64*mib,AndroidWorkerPolicy.dexMemoryWriteLimit(768*mib,200*mib,12*mib,128*mib))
        assertEquals(0L,AndroidWorkerPolicy.dexMemoryWriteLimit(768*mib,660*mib,12*mib,128*mib))
        assertEquals(0L,AndroidWorkerPolicy.dexMemoryWriteLimit(256*mib,190*mib,12*mib,64*mib))
        assertEquals(0L,AndroidWorkerPolicy.dexMemoryWriteLimit(768*mib,200*mib,96*mib,128*mib))
    }
    @Test fun archiveVerificationWorkersRespectHeapAndCpu() {
        assertEquals(4,AndroidWorkerPolicy.archiveWorkers(8,8,768*mib,128*mib,336*mib,15103))
        assertEquals(2,AndroidWorkerPolicy.archiveWorkers(8,2,768*mib,128*mib,336*mib,15103))
        assertEquals(1,AndroidWorkerPolicy.archiveWorkers(1,8,768*mib,128*mib,336*mib,15103))
        assertEquals(1,AndroidWorkerPolicy.archiveWorkers(8,8,256*mib,230*mib,336*mib,15103))
        assertEquals(1,AndroidWorkerPolicy.archiveWorkers(8,8,768*mib,128*mib,4*mib,100))
    }
    @Test fun hostedFixtureContainsRealDexAndManifest() {
        val root = Files.createTempDirectory("host-fixture").toFile()
        try {
            val apk = AndroidComponentChecks.hostedFixture(root)
            assertEquals(2, AndroidArchiveTools.verify(apk))
            val decoded = java.io.File(root,"decoded")
            val framework = java.io.File(root,"framework").apply { mkdir() }
            AndroidDexTools().decode(apk, decoded, framework, 1, analysisOnly = true)
            assertTrue(java.io.File(decoded,"smali/Probe.smali").readText().contains("->getInstalledPackages(I)"))
        } finally { root.deleteRecursively() }
    }
    @Test fun functionalRuntimeAndAlignmentProbes() {
        assertTrue(AndroidComponentChecks.checkJavaRuntime().contains("SHA-256 verified"))
        val root = Files.createTempDirectory("mobile-probes").toFile()
        try {
            assertTrue(AndroidComponentChecks.checkZipalign(root).contains("16 КиБ"))
            assertTrue(AndroidComponentChecks.checkDex(root).contains("DEX"))
            assertTrue(AndroidComponentChecks.checkArchive(root).contains("APKS"))
            assertTrue(AndroidComponentChecks.checkKeys(root).contains("PKCS12"))
            assertTrue(AndroidComponentChecks.checkSigner(root).contains("apksig"))
            assertTrue(root.listFiles()!!.isEmpty())
        } finally { root.deleteRecursively() }
    }
}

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

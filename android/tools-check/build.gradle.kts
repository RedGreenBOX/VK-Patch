plugins {
    id("org.jetbrains.kotlin.jvm") version "2.2.21"
}

kotlin {
    jvmToolchain(17)
    sourceSets {
        main {
            kotlin.srcDir("../app/src/main/java")
            kotlin.include(
                "**/AndroidArchiveTools.kt",
                "**/AndroidZipAlign.kt",
                "**/AndroidDexTools.kt",
                "**/AndroidDexSelection.kt",
                "**/AndroidDEXInPlace.kt",
                "**/ModificationPolicy.kt",
                "**/AndroidApkSigner.kt",
                "**/AndroidSigningKeys.kt",
                "**/AndroidWorkerPolicy.kt",
                "**/AndroidComponentChecks.kt",
                "**/JournalPolicy.kt"
            )
        }
        test {
            kotlin.srcDir("../app/src/test/java")
            kotlin.include(
                "**/AndroidArchiveToolsTest.kt",
                "**/AndroidZipAlignTest.kt",
                "**/AndroidDexToolsTest.kt",
                "**/ModificationPolicyTest.kt",
                "**/AndroidApkSignerTest.kt",
                "**/AndroidSigningKeysTest.kt",
                "**/AndroidMobilePolicyTest.kt",
                "**/JournalPolicyTest.kt"
            )
        }
    }
}

dependencies {
    implementation(libs.smali)
    implementation(libs.baksmali)
    implementation(libs.dexlib2)
    implementation(libs.apksig)
    implementation(libs.bcpkix)
    testImplementation(libs.junit)
}

tasks.test {
    useJUnit()
    testLogging { events("passed", "failed", "skipped"); exceptionFormat = org.gradle.api.tasks.testing.logging.TestExceptionFormat.FULL }
}

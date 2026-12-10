plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
}
val buildNumber = providers.gradleProperty("vkpatchBuild").orElse("1").map { value ->
    requireNotNull(value.toIntOrNull()).also { require(it in 1..2100000000) }
}
android {
    namespace = "org.redgreenbox.vkpatch"
    compileSdk = 36
    defaultConfig {
        applicationId = "org.redgreenbox.vkpatch"
        minSdk = 28
        targetSdk = 36
        versionCode = buildNumber.get()
        versionName = "0.1-dev"
        ndk { abiFilters += "arm64-v8a" }
    }
    buildFeatures { compose = true }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    packaging {
        jniLibs { useLegacyPackaging = true }
        resources.excludes += setOf("META-INF/DEPENDENCIES", "META-INF/LICENSE", "META-INF/LICENSE.txt", "META-INF/NOTICE", "META-INF/NOTICE.txt")
    }
}
kotlin { jvmToolchain(17) }
dependencies {
    testImplementation(libs.junit)
    implementation(libs.apksig)
    implementation(libs.bcpkix)
    // In-process DEX tools; no desktop JDK, CLI entry point or AAPT2.
    implementation(libs.smali)
    implementation(libs.baksmali)
    implementation(libs.dexlib2)
    implementation(platform("androidx.compose:compose-bom:2025.10.00"))
    implementation("androidx.activity:activity-compose:1.10.1")
    implementation("androidx.core:core:1.17.0")
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.foundation:foundation")
    implementation("androidx.compose.animation:animation")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.compose.material:material-icons-core")
    implementation("androidx.lifecycle:lifecycle-viewmodel-ktx:2.9.4")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.10.2")
}
val verifyNativeCore by tasks.registering {
    doLast {
        val root = file("src/main/jniLibs/arm64-v8a")
        listOf("libVKPatchCoreABI.so", "libvkpatch_jni.so").forEach {
            check(root.resolve(it).isFile) { "Missing $it; run scripts/build-android-native.sh first" }
        }
    }
}
tasks.named("preBuild").configure { dependsOn(verifyNativeCore) }

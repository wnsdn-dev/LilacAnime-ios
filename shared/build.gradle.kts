plugins { kotlin("multiplatform"); kotlin("plugin.serialization") }
kotlin {
    jvm()
    iosArm64()
    iosSimulatorArm64 {
        // The app ships release-optimized Kotlin, whose devirtualization alone threw in assSpeech on a device (0.4.20):
        // the tests also run built that way (iosSimulatorArm64ReleaseTest).
        val release = org.jetbrains.kotlin.gradle.plugin.mpp.NativeBuildType.RELEASE
        binaries.test(listOf(release))
        testRuns.create("release") { setExecutionSourceFrom(binaries.getTest(release)) }
    }
    iosX64()
    targets.withType<org.jetbrains.kotlin.gradle.plugin.mpp.KotlinNativeTarget>().configureEach {
        binaries.framework { baseName = "LilacShared"; isStatic = true }
    }
    jvmToolchain(17)
    sourceSets {
        commonMain.dependencies {
            implementation("com.fleeksoft.ksoup:ksoup:0.2.5")
            implementation("org.jetbrains.kotlinx:kotlinx-coroutines-core:1.10.2")
            implementation("org.jetbrains.kotlinx:kotlinx-serialization-json:1.8.1")
            implementation("io.ktor:ktor-client-core:3.1.3")
        }
        commonTest.dependencies {
            implementation(kotlin("test"))
            implementation("io.ktor:ktor-client-mock:3.1.3")
            implementation("org.jetbrains.kotlinx:kotlinx-coroutines-test:1.10.2")
        }
        jvmMain.dependencies { implementation("io.ktor:ktor-client-okhttp:3.1.3") }
        iosMain.dependencies { implementation("io.ktor:ktor-client-darwin:3.1.3") }
    }
}

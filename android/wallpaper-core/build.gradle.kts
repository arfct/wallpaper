plugins {
    alias(libs.plugins.kotlin.jvm)
}

// Pure Kotlin: the colors, washes and motion, with no Android in them, so all of it runs under plain JUnit.
kotlin {
    jvmToolchain(21)
}

dependencies {
    testImplementation(libs.kotlinx.serialization.json)
    testImplementation(libs.junit.jupiter)
    testRuntimeOnly(libs.junit.platform.launcher)
}

tasks.withType<Test> {
    useJUnitPlatform()
}

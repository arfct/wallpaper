// AGP 9 has built-in Kotlin; the kotlin-android plugin must not be applied.
plugins {
    alias(libs.plugins.android.library)
    alias(libs.plugins.kotlin.compose)
}

android {
    namespace = "com.artifact.wallpaper"
    compileSdk = 37
    // The host's resources are merged with these.
    resourcePrefix = "wallpaper_"

    defaultConfig {
        minSdk = 30
    }

    buildFeatures {
        compose = true
    }
}

kotlin {
    jvmToolchain(21)
}

dependencies {
    api(project(":wallpaper-core"))

    implementation(platform(libs.androidx.compose.bom))
    implementation(libs.androidx.activity.compose)
    implementation(libs.androidx.compose.ui)
    implementation(libs.androidx.compose.foundation)
    implementation(libs.androidx.compose.material3)
}

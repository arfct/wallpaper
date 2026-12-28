import java.util.Properties

plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.compose)
}

// The Play upload key (docs/releasing.md). Without it a release build is unsigned.
val keystoreProperties = rootProject.file("keystore/keystore.properties")
    .takeIf { it.exists() }
    ?.let { file -> Properties().apply { file.inputStream().use(::load) } }

// Every store shows the Apple apps' version.
val marketingVersion = rootDir.parentFile.resolve("apple/Wallpaper/project.yml").readText()
    .let { Regex("""MARKETING_VERSION: "([0-9.]+)"""").find(it)?.groupValues?.get(1) }
    ?: error("MARKETING_VERSION not found in apple/Wallpaper/project.yml")

android {
    namespace = "com.artifact.wallpaper.app"
    compileSdk = 37

    defaultConfig {
        applicationId = "com.artifact.wallpaper"
        minSdk = 30
        targetSdk = 37
        // scripts/release.sh passes main's commit count.
        versionCode = providers.gradleProperty("versionCode").orNull?.toInt() ?: 1
        versionName = marketingVersion
    }

    signingConfigs {
        if (keystoreProperties != null) {
            create("release") {
                storeFile = rootProject.file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release { signingConfig = signingConfigs.findByName("release") }
    }

    buildFeatures {
        compose = true
        buildConfig = true
    }
}

dependencies {
    implementation(project(":wallpaperkit"))
    implementation(platform(libs.androidx.compose.bom))
    implementation(libs.androidx.activity.compose)
    implementation(libs.androidx.compose.ui)
    implementation(libs.androidx.compose.material3)
}

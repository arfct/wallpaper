pluginManagement {
    repositories {
        google()
        gradlePluginPortal()
        mavenCentral()
    }
}

dependencyResolutionManagement {
    repositories {
        google()
        mavenCentral()
    }
}

rootProject.name = "wallpaper-android"

// The two modules another app embeds, as they are (README.md, Embedding).
include(":wallpaper-core")
include(":wallpaperkit")
// The About screen, which any app can have (README.md, About).
include(":aboutkit")
// The standalone app.
include(":app")

// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SharedWallpaper",
    platforms: [.macOS("26.0"), .iOS("26.0")],
    products: [.library(name: "SharedWallpaper", targets: ["SharedWallpaper"])],
    targets: [
        .target(name: "SharedWallpaper"),
        .testTarget(name: "SharedWallpaperTests", dependencies: ["SharedWallpaper"]),
    ]
)

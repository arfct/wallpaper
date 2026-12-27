// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "WallpaperKit",
    platforms: [.macOS("26.0"), .iOS("26.0")],
    products: [.library(name: "WallpaperKit", targets: ["WallpaperKit"])],
    targets: [
        .target(name: "WallpaperKit", resources: [.copy("Palettes"), .copy("Textures")]),
        .testTarget(name: "WallpaperKitTests", dependencies: ["WallpaperKit"]),
    ]
)

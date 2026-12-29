// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "AboutKit",
    platforms: [.iOS("26.0")],
    products: [.library(name: "AboutKit", targets: ["AboutKit"])],
    targets: [.target(name: "AboutKit")]
)

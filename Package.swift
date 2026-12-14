// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "ScanAgent",
    defaultLocalization: "de",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "ScanAgent",
            path: "Sources/ScanAgent"
        )
    ]
)

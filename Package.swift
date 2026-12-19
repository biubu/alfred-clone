// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "AlfredClone",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "AlfredClone",
            path: "Sources/AlfredClone"
        )
    ]
)

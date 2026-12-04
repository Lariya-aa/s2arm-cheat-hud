// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "S2ArmCheatHUD",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "S2ArmCheatHUD", targets: ["S2ArmCheatHUD"])
    ],
    targets: [
        .executableTarget(
            name: "S2ArmCheatHUD",
            path: "Sources/S2ArmCheatHUD",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("GameController"),
                .linkedFramework("Carbon")
            ]
        ),
        .testTarget(name: "S2ArmCheatHUDTests", dependencies: ["S2ArmCheatHUD"])
    ],
    swiftLanguageVersions: [.v5]
)

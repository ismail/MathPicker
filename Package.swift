// swift-tools-version: 6.4

import PackageDescription

let package = Package(
    name: "MathPicker",
    platforms: [
        .macOS(.v27)
    ],
    products: [
        .library(
            name: "MathPickerCore",
            targets: ["MathPickerCore"]
        ),
        .executable(
            name: "MathPicker",
            targets: ["MathPicker"]
        )
    ],
    targets: [
        .target(
            name: "MathPickerCore"
        ),
        .executableTarget(
            name: "MathPicker",
            dependencies: ["MathPickerCore"]
        ),
        .testTarget(
            name: "MathPickerCoreTests",
            dependencies: ["MathPickerCore"]
        )
    ]
)

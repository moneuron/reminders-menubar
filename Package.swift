// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "RemindersMenuBar",
    defaultLocalization: "en",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "RemindersCore", targets: ["RemindersCore"]),
        .executable(name: "RemindersMenuBar", targets: ["RemindersApp"]),
    ],
    targets: [
        .target(
            name: "RemindersCore",
            path: "Sources/RemindersCore"
        ),
        .executableTarget(
            name: "RemindersApp",
            dependencies: ["RemindersCore"],
            path: "Sources/RemindersApp",
            resources: [
                .copy("Resources/Icons"),
            ],
            swiftSettings: [.unsafeFlags(["-Osize"], .when(configuration: .release))]
        ),
        .testTarget(
            name: "RemindersCoreTests",
            dependencies: ["RemindersCore"],
            path: "Tests/RemindersCoreTests"
        ),
    ]
)

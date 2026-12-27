// swift-tools-version: 6.0
import PackageDescription

// Async functions stay on the caller's executor unless marked @concurrent.
let strict: [SwiftSetting] = [
    .swiftLanguageMode(.v6),
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
]

// Third-party code needs explicit approval. scripts/lint.sh enforces this.
let package = Package(
    name: "Modules",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "AppModules", targets: ["Capture", "Core", "FileSecurity", "Localization", "Markup", "Observability", "PeerTrust", "Search", "ServiceBridge", "Shelves", "Storage"]),
        // The parser service must never contain the code that opens the archive.
        .library(name: "ServiceModules", targets: ["Core", "Observability", "Parsers", "PeerTrust", "ServiceBridge"]),
    ],
    targets: [
        .target(name: "Core", swiftSettings: strict),
        .target(name: "Observability", dependencies: ["Core"], swiftSettings: strict),
        .target(name: "Localization", dependencies: ["Core"], swiftSettings: strict),
        .target(name: "PeerTrust", swiftSettings: strict),
        // Not called "Security": that name belongs to Apple's framework.
        .target(name: "FileSecurity", dependencies: ["Core"], swiftSettings: strict),
        .target(name: "ServiceBridge", dependencies: ["Core", "Observability"], swiftSettings: strict),
        .target(name: "Capture", dependencies: ["Core", "FileSecurity", "Observability"], swiftSettings: strict),
        // Only the service links this: it touches data that others made.
        .target(name: "Parsers", dependencies: ["Core"], swiftSettings: strict),
        .target(name: "Storage", dependencies: ["Core", "FileSecurity", "Observability"], swiftSettings: strict),
        .target(name: "Search", dependencies: ["Core", "FileSecurity"], swiftSettings: strict),
        .testTarget(name: "SearchTests", dependencies: ["Core", "Search"], swiftSettings: strict),
        .target(name: "Markup", dependencies: ["Core", "Storage"], swiftSettings: strict),
        .testTarget(name: "MarkupTests", dependencies: ["Core", "Markup"], swiftSettings: strict),
        .target(name: "Shelves", dependencies: ["Core", "Storage"], swiftSettings: strict),
        .testTarget(name: "ShelvesTests", dependencies: ["Core", "FileSecurity", "Shelves", "Storage"], swiftSettings: strict),
        .testTarget(name: "StorageTests", dependencies: ["Core", "FileSecurity", "Observability", "Storage"], swiftSettings: strict),
        .testTarget(name: "CaptureTests", dependencies: ["Capture", "Core", "FileSecurity", "Observability"], swiftSettings: strict),
        .testTarget(name: "ParsersTests", dependencies: ["Core", "Parsers"], swiftSettings: strict),
        .testTarget(name: "ObservabilityTests", dependencies: ["Core", "Observability"], swiftSettings: strict),
        .testTarget(name: "LocalizationTests", dependencies: ["Core", "Localization"], swiftSettings: strict),
        .testTarget(name: "FileSecurityTests", dependencies: ["Core", "FileSecurity", "PeerTrust"], swiftSettings: strict),
        .testTarget(name: "ServiceBridgeTests", dependencies: ["Core", "Observability", "ServiceBridge"], swiftSettings: strict),
    ]
)

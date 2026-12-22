// swift-tools-version: 5.9
// The line above selects the Swift Package Manager manifest format.

// Import the module that describes packages.
import PackageDescription

// Describe the whole project to Swift Package Manager.
let package = Package(
    name: "AppCrate", // The package's name.
    platforms: [.macOS(.v13)], // The oldest macOS release the app supports.
    targets: [ // Every module in the project.
        .target(name: "AppCrateCore"), // Packaging logic with no user interface.
        .executableTarget(name: "AppCrate", dependencies: ["AppCrateCore"]), // The SwiftUI app.
        .testTarget(name: "AppCrateCoreTests", dependencies: ["AppCrateCore"]), // Tests for the logic.
    ]
)

// AppCrateCoreTests.swift: checks the packaging logic, including real packages.

import XCTest // Apple's test framework.
@testable import AppCrateCore // The code under test, including its internal parts.

/// Tests for everything in AppCrateCore.
final class AppCrateCoreTests: XCTestCase {
    private var folder: URL! // A temporary folder for each test.

    /// Creates the temporary folder before each test.
    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("AppCrateTests-\(UUID().uuidString)") // Pick a unique name.
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) // Create it.
    }

    /// Deletes the temporary folder after each test.
    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: folder) // Remove everything the test made.
    }

    /// Makes a tiny signed app to package.
    private func makeApp(_ name: String, id: String, version: String = "1.2", minimum: String = "13.0") async throws -> AppBundle {
        let url = folder.appendingPathComponent("\(name).app") // The app's location.
        let programs = url.appendingPathComponent("Contents/MacOS") // The folder for its program.
        try FileManager.default.createDirectory(at: programs, withIntermediateDirectories: true) // Create the bundle's folders.
        try FileManager.default.copyItem(atPath: "/usr/bin/true", toPath: programs.appendingPathComponent("tool").path) // Borrow a harmless program.
        let info = ["CFBundleIdentifier": id, "CFBundleName": name, "CFBundleExecutable": "tool", // Describe the app.
                    "CFBundlePackageType": "APPL", "CFBundleShortVersionString": version, "LSMinimumSystemVersion": minimum] // Set its versions.
        let data = try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0) // Encode the description.
        try data.write(to: url.appendingPathComponent("Contents/Info.plist")) // Save the description.
        try await CommandRunner.run("/usr/bin/codesign", ["--force", "--sign", "-", url.path]) // Sign without a certificate.
        return try AppBundle(contentsOf: url) // Read it back.
    }

    /// Checks that an app's details are read correctly.
    func testReadsAppDetails() async throws {
        let app = try await makeApp("Hello", id: "com.example.hello") // Make an app.
        XCTAssertEqual(app.name, "Hello") // The name is right.
        XCTAssertEqual(app.bundleID, "com.example.hello") // The identifier is right.
        XCTAssertEqual(app.version, "1.2") // The version is right.
        XCTAssertEqual(app.signing, .adHoc) // The signature is recognised.
        XCTAssertTrue(app.runsOnIntel) // The borrowed program contains Intel code.
        XCTAssertGreaterThan(app.size, 0) // The size was measured.
    }

    /// Checks that folders and macOS's own apps are refused.
    func testRefusesUnsuitableItems() {
        XCTAssertThrowsError(try AppBundle(contentsOf: folder)) // A plain folder isn't an app.
        let system = URL(fileURLWithPath: "/System/Applications/Calculator.app") // An app built into macOS.
        XCTAssertThrowsError(try AppBundle(contentsOf: system)) { // It must be refused too.
            XCTAssertEqual($0 as? AppBundleError, .systemApp("Calculator")) // The reason is specific.
        }
    }

    /// Checks the messages for incorrect settings.
    func testValidatesSettings() async throws {
        let app = try await makeApp("Hello", id: "com.example.hello") // Make an app.
        var settings = PackageSettings() // Start with valid settings.
        XCTAssertNil(settings.problem(with: [app])) // Valid settings pass.
        XCTAssertNotNil(settings.problem(with: [])) // An empty package fails.
        XCTAssertNotNil(settings.problem(with: [app, app])) // Repeated file names fail.
        settings.identifier = "not an identifier" // Break the identifier.
        XCTAssertNotNil(settings.problem(with: [app])) // It fails.
        settings = PackageSettings() // Start again.
        settings.version = "one" // Break the version.
        XCTAssertNotNil(settings.problem(with: [app])) // It fails.
        settings = PackageSettings() // Start again.
        settings.installLocation = "/Applications/../etc" // Try to climb out of the folder.
        XCTAssertNotNil(settings.problem(with: [app])) // It fails.
    }

    /// Checks XML escaping and version comparison.
    func testDistributionDetails() async throws {
        let old = try await makeApp("Old", id: "com.example.old", minimum: "10.9") // An app for older systems.
        let new = try await makeApp("New", id: "com.example.new", minimum: "10.15") // An app for newer systems.
        XCTAssertEqual(Distribution.newestRequirement(in: [old, new]), "10.15") // Versions compare as numbers.
        XCTAssertEqual(Distribution.escape("<A & \"B\">"), "&lt;A &amp; &quot;B&quot;&gt;") // Special characters are safe.
        XCTAssertEqual(Distribution.hosts(for: [old]), "arm64,x86_64") // Both processors are allowed.
    }

    /// Checks that only installer certificates are offered.
    func testParsesIdentities() {
        let text = "1) ABC \"Developer ID Application: A (T)\"\n2) DEF \"Developer ID Installer: A (T)\"\n2 valid" // Typical output.
        XCTAssertEqual(PackageBuilder.parseIdentities(text), ["Developer ID Installer: A (T)"]) // One name is kept.
    }

    /// Builds a real package, unpacks it and checks what is inside.
    func testBuildsWorkingPackage() async throws {
        let apps = [try await makeApp("One & Only", id: "com.example.one"), // A name that needs escaping.
                    try await makeApp("Two", id: "com.example.two")] // A second app.
        let output = folder.appendingPathComponent("Result.pkg") // Where the package goes.
        try Data("old".utf8).write(to: output) // Put an old file there to test replacement.
        try await PackageBuilder.build(apps: apps, settings: PackageSettings(), output: output) // Build the package.

        let expanded = folder.appendingPathComponent("Expanded") // Where to unpack it.
        try await CommandRunner.run("/usr/sbin/pkgutil", ["--expand-full", output.path, expanded.path]) // Unpack it.
        for (index, app) in apps.enumerated() { // Check each app.
            let part = expanded.appendingPathComponent("component\(index).pkg") // The app's component.
            let copy = part.appendingPathComponent("Payload/\(app.fileName)") // The packaged app.
            try await CommandRunner.run("/usr/bin/codesign", ["--verify", "--deep", "--strict", copy.path]) // Its signature survived.
            let info = try String(contentsOf: part.appendingPathComponent("PackageInfo"), encoding: .utf8) // Read its description.
            XCTAssertTrue(info.contains("install-location=\"/Applications\"")) // It goes to the right folder.
            XCTAssertFalse(info.contains("<relocate>\n        <bundle")) // It can't be redirected elsewhere.
        }
        let check = try await CommandRunner.run("/usr/sbin/installer", ["-pkginfo", "-pkg", output.path]) // Ask Installer to read it.
        XCTAssertTrue(check.contains("My Apps")) // Installer sees the title.
    }

    /// Checks that a failed command reports its tool.
    func testReportsFailedCommands() async {
        do { // Expect this to throw.
            try await CommandRunner.run("/usr/bin/false", []) // This tool always fails.
            XCTFail("The command should have failed.") // Reaching here is a mistake.
        } catch { // The expected path.
            XCTAssertEqual((error as? CommandError)?.tool, "false") // The tool is named.
        }
    }
}

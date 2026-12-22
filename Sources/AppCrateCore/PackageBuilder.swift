// PackageBuilder.swift: turns a list of apps into one installer package.

import Foundation // Files and property lists.

/// Creates .pkg files with the pkgbuild and productbuild tools that come with macOS.
public enum PackageBuilder {
    /// Receives a completed fraction from 0 to 1 and a description of the current step.
    public typealias Progress = @Sendable (Double, String) -> Void

    /// Builds a package containing the apps and saves it at the output location.
    public static func build(
        apps: [AppBundle], // The apps to include.
        settings: PackageSettings, // The user's choices.
        output: URL, // Where to save the finished package.
        progress: Progress = { _, _ in } // Called as each step begins.
    ) async throws {
        if let problem = settings.problem(with: apps) { // Check the input first.
            throw CommandError(tool: "AppCrate", output: problem) // Refuse input that can't work.
        }
        let files = FileManager.default // The shared file manager.
        let work = files.temporaryDirectory.appendingPathComponent("AppCrate-\(UUID().uuidString)") // A private work folder.
        try files.createDirectory(at: work, withIntermediateDirectories: true) // Create the work folder.
        defer { try? files.removeItem(at: work) } // Always clean up, even after an error.

        let steps = Double(apps.count + 1) // One step per app and one to combine them.
        var components: [Distribution.Component] = [] // The packages made so far.
        for (index, app) in apps.enumerated() { // Package each app in turn.
            progress(Double(index) / steps, "Packing \(app.name)…") // Announce the step.
            components.append(try await makeComponent(app, index: index, settings: settings, work: work)) // Make its component.
        }

        progress(Double(apps.count) / steps, "Creating the installer…") // Announce the last step.
        let script = work.appendingPathComponent("distribution.xml") // Where the installer description goes.
        try Distribution.xml(for: components, settings: settings).write(to: script, atomically: true, encoding: .utf8) // Write it.
        let finished = work.appendingPathComponent("finished.pkg") // Build here before touching the output.
        var arguments = ["--distribution", script.path, "--package-path", work.path] // Describe the inputs.
        if let identity = settings.signingIdentity { arguments += ["--sign", identity] } // Sign if a certificate was chosen.
        try await CommandRunner.run("/usr/bin/productbuild", arguments + [finished.path]) // Combine everything.

        if files.fileExists(atPath: output.path) { // The save panel already confirmed replacement.
            _ = try files.replaceItemAt(output, withItemAt: finished) // Swap the old package for the new one.
        } else { // Nothing is there yet.
            try files.moveItem(at: finished, to: output) // Put the package in place.
        }
        progress(1, "Done") // Announce completion.
    }

    /// Makes the component package for a single app.
    private static func makeComponent(
        _ app: AppBundle, // The app to package.
        index: Int, // Its position, used to keep names unique.
        settings: PackageSettings, // The user's choices.
        work: URL // The private work folder.
    ) async throws -> Distribution.Component { // Return a description of the component.
        let files = FileManager.default // The shared file manager.
        let root = work.appendingPathComponent("root\(index)") // A folder holding only this app.
        try files.createDirectory(at: root, withIntermediateDirectories: true) // Create that folder.
        let copy = root.appendingPathComponent(app.fileName) // Where the copy goes.
        try await CommandRunner.run("/usr/bin/ditto", ["--clone", app.url.path, copy.path]) // Copy the app with its metadata.

        let rules: [[String: Any]] = [[ // Tell Installer how to treat this app.
            "RootRelativeBundlePath": app.fileName, // The app the rules apply to.
            "BundleIsRelocatable": false, // Always use the chosen folder, not wherever an old copy was moved.
            "BundleIsVersionChecked": !settings.replacesNewer, // Protect newer versions unless told otherwise.
            "BundleHasStrictIdentifier": true, // Only treat the same identifier as the same app.
            "BundleOverwriteAction": "upgrade", // Replace an existing copy completely.
        ]]
        let plist = work.appendingPathComponent("rules\(index).plist") // Where the rules go.
        try PropertyListSerialization.data(fromPropertyList: rules, format: .xml, options: 0).write(to: plist) // Save them.

        let packageID = "\(settings.identifier).app\(index).\(app.bundleID)" // A unique component identifier.
        let fileName = "component\(index).pkg" // A unique component file name.
        try await CommandRunner.run("/usr/bin/pkgbuild", [ // Ask macOS to make the component.
            "--root", root.path, // Package this folder's contents.
            "--component-plist", plist.path, // Apply the rules above.
            "--identifier", packageID, // Set the identifier.
            "--version", app.version, // Use the app's version.
            "--install-location", settings.installLocation, // Set the destination folder.
            work.appendingPathComponent(fileName).path, // Save the component here.
        ])
        try files.removeItem(at: root) // Free the copy's disk space early.
        return Distribution.Component(app: app, packageID: packageID, fileName: fileName) // Describe the result.
    }

    /// Lists the installer-signing certificates in the user's keychain.
    public static func installerIdentities() async -> [String] {
        let text = (try? await CommandRunner.run("/usr/bin/security", ["find-identity", "-v"])) ?? "" // Ask the keychain.
        return parseIdentities(text) // Pick out the useful names.
    }

    /// Extracts installer certificate names from the security tool's output.
    static func parseIdentities(_ text: String) -> [String] {
        let names = text.split(separator: "\n").compactMap { line -> String? in // Look at each line.
            let parts = line.split(separator: "\"") // The name is between quotation marks.
            guard parts.count > 1, parts[1].contains("Installer") else { return nil } // Keep installer certificates only.
            return String(parts[1]) // Return the name.
        }
        return Array(Set(names)).sorted() // Remove repeats and sort.
    }
}

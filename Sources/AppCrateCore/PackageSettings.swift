// PackageSettings.swift: the choices a user makes about the package.

import Foundation // Strings and Codable.

/// Everything about the package except the apps inside it.
public struct PackageSettings: Codable, Equatable, Sendable {
    public var title = "My Apps" // The title shown by Installer.
    public var identifier = "com.example.myapps" // The unique identifier for the package.
    public var version = "1.0" // The package's own version.
    public var installLocation = "/Applications" // The folder the apps are installed into.
    public var allowsChoosing = true // Whether people may skip individual apps.
    public var replacesNewer = false // Whether an older app may replace a newer one.
    public var signingIdentity: String? // The installer certificate to sign with, if any.

    /// Creates settings with sensible starting values.
    public init() {}

    /// Returns the first problem that would stop a build, or nil when everything is fine.
    public func problem(with apps: [AppBundle]) -> String? {
        if apps.isEmpty { return "Add at least one app." } // A package needs contents.
        if title.trimmingCharacters(in: .whitespaces).isEmpty { return "Enter a package name." } // A title is required.
        if !matches(identifier, #"^[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$"#) { // Require reverse-domain style.
            return "Use an identifier like com.example.myapps." // Show the expected form.
        }
        if !matches(version, #"^[0-9]+(\.[0-9]+)*$"#) { // Require digits separated by dots.
            return "Use a version like 1.0 or 2.3.1." // Show the expected form.
        }
        let parts = installLocation.split(separator: "/") // Break the folder path into names.
        if !installLocation.hasPrefix("/") || parts.isEmpty || parts.contains("..") { // Require a real absolute folder.
            return "Use a full install path like /Applications." // Show the expected form.
        }
        var seen = Set<String>() // File names met so far.
        for app in apps where !seen.insert(app.fileName.lowercased()).inserted { // Find a repeated file name.
            return "Two apps are both named \(app.fileName). Remove one." // They would overwrite each other.
        }
        return nil // Nothing is wrong.
    }

    /// Tests a string against a regular expression.
    private func matches(_ text: String, _ pattern: String) -> Bool {
        text.range(of: pattern, options: .regularExpression) != nil // A range means the pattern matched.
    }
}

// Distribution.swift: writes the XML that tells Installer how to present the package.

import Foundation // String helpers.

/// Generates the "distribution" file used by Apple's productbuild tool.
public enum Distribution {
    /// One app together with the component package made from it.
    public struct Component: Sendable {
        public let app: AppBundle // The app inside the component.
        public let packageID: String // The component's identifier.
        public let fileName: String // The component's file name.

        /// Creates a component description.
        public init(app: AppBundle, packageID: String, fileName: String) {
            self.app = app // Store the app.
            self.packageID = packageID // Store the identifier.
            self.fileName = fileName // Store the file name.
        }
    }

    /// Builds the complete XML document.
    public static func xml(for components: [Component], settings: PackageSettings) -> String {
        let customize = settings.allowsChoosing && components.count > 1 ? "allow" : "never" // Offer choices only if useful.
        var lines = [ // Collect the document line by line.
            #"<?xml version="1.0" encoding="utf-8"?>"#, // Declare an XML file.
            #"<installer-gui-script minSpecVersion="2">"#, // Open the installer description.
            "<title>\(escape(settings.title))</title>", // Set the window title.
            #"<product id="\#(escape(settings.identifier))" version="\#(escape(settings.version))"/>"#, // Identify the product.
            #"<options customize="\#(customize)" require-scripts="false" hostArchitectures="\#(hosts(for: components.map(\.app)))"/>"#, // Set the behaviour.
            #"<domains enable_anywhere="false" enable_currentUserHome="false" enable_localSystem="true"/>"#, // Install for all users.
        ]
        if let minimum = newestRequirement(in: components.map(\.app)) { // Find the strictest system requirement.
            lines.append(#"<volume-check><allowed-os-versions><os-version min="\#(escape(minimum))"/></allowed-os-versions></volume-check>"#) // Enforce it.
        }
        lines.append("<choices-outline>") // Begin the list of choices.
        for index in components.indices { // Visit every app.
            lines.append(#"<line choice="app\#(index)"/>"#) // Give the app a row.
        }
        lines.append("</choices-outline>") // Finish the list of choices.
        for (index, component) in components.enumerated() { // Visit every app again.
            let title = escape(component.app.name) // Make the name safe for XML.
            let detail = escape("Version \(component.app.version)") // Describe the app.
            lines.append(#"<choice id="app\#(index)" title="\#(title)" description="\#(detail)">"#) // Define the row.
            lines.append(#"<pkg-ref id="\#(escape(component.packageID))"/>"#) // Connect it to its component.
            lines.append("</choice>") // Finish the row.
            lines.append(#"<pkg-ref id="\#(escape(component.packageID))" version="\#(escape(component.app.version))">\#(escape(component.fileName))</pkg-ref>"#) // Locate the component.
        }
        lines.append("</installer-gui-script>") // Close the document.
        return lines.joined(separator: "\n") // Join the lines into one string.
    }

    /// Lists the processors the package may be installed on.
    static func hosts(for apps: [AppBundle]) -> String {
        let needsAppleSilicon = apps.contains { $0.runsOnAppleSilicon && !$0.runsOnIntel } // Find apps Intel can't run.
        return needsAppleSilicon ? "arm64" : "arm64,x86_64" // Naming arm64 also avoids a needless Rosetta prompt.
    }

    /// Finds the newest "minimum macOS" value among the apps.
    static func newestRequirement(in apps: [AppBundle]) -> String? {
        apps.compactMap(\.minimumOS).max { $0.compare($1, options: .numeric) == .orderedAscending } // Compare 10.9 and 10.15 correctly.
    }

    /// Replaces characters that have a special meaning in XML.
    static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;") // Ampersands must go first.
            .replacingOccurrences(of: "<", with: "&lt;") // Opening brackets.
            .replacingOccurrences(of: ">", with: "&gt;") // Closing brackets.
            .replacingOccurrences(of: "\"", with: "&quot;") // Quotation marks.
    }
}

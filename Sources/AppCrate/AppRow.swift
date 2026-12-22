// AppRow.swift: one app in the list.

import AppCrateCore // The AppBundle type.
import AppKit // App icons.
import SwiftUI // The interface framework.

/// Shows an app's icon, details and anything worth knowing before packaging it.
struct AppRow: View {
    let app: AppBundle // The app to show.
    let remove: () -> Void // Called when the remove button is pressed.

    /// The row's layout.
    var body: some View {
        HStack(spacing: 12) { // Arrange the parts from left to right.
            Image(nsImage: NSWorkspace.shared.icon(forFile: app.url.path)) // Use the app's own icon.
                .resizable() // Allow it to change size.
                .frame(width: 40, height: 40) // Set the size.
                .accessibilityHidden(true) // The name already says what it is.
            VStack(alignment: .leading, spacing: 2) { // Stack the text.
                Text(app.name).font(.headline) // The app's name.
                Text("\(app.version) · \(app.architectureLabel) · \(app.size.formatted(.byteCount(style: .file)))") // The key facts.
                    .font(.subheadline) // Slightly smaller text.
                    .foregroundStyle(.secondary) // Less prominent text.
                if let note { // Only when there is something to say.
                    Label(note, systemImage: "exclamationmark.triangle") // Show the note with a symbol.
                        .font(.caption) // Small text.
                        .foregroundStyle(.orange) // Draw attention to it.
                }
            }
            Spacer() // Push the button to the right.
            Button(action: remove) { // The remove button.
                Image(systemName: "xmark.circle.fill") // A familiar symbol.
                    .foregroundStyle(.secondary) // Keep it quiet.
            }
            .buttonStyle(.plain) // No border.
            .help("Remove from package") // The tooltip.
            .accessibilityLabel("Remove \(app.name)") // Describe it to VoiceOver.
        }
        .padding(.vertical, 6) // Give the row some room.
        .help("\(app.bundleID)\n\(app.url.path)") // Show technical details on hover.
    }

    /// A caution about the app, if one applies.
    private var note: String? {
        if app.isFromAppStore { return "From the App Store. It may not open on other Macs." } // Receipts are tied to an account.
        switch app.signing { // Look at the signature.
        case .unsigned: return "Not signed. macOS may refuse to open it." // Unsigned code is often blocked.
        case .adHoc: return "No developer signature. macOS may warn about it." // Ad-hoc code isn't trusted.
        case .team, .other: return nil // A certificate was used, so there is nothing to add.
        }
    }
}

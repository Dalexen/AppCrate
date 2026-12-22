// ContentView.swift: the main window.

import AppCrateCore // The settings type.
import SwiftUI // The interface framework.

/// The app list on the left and the package settings on the right.
struct ContentView: View {
    @ObservedObject var model: CrateModel // The shared state.
    @State private var isTargeted = false // Whether something is being dragged over the window.

    /// The window's layout.
    var body: some View {
        HStack(spacing: 0) { // Put the two halves side by side.
            crate // The app list.
                .frame(maxWidth: .infinity, maxHeight: .infinity) // Use all the remaining space.
            Divider() // Separate the halves.
            SettingsForm(model: model) // The package settings.
                .frame(width: 310) // Keep a steady width.
                .disabled(model.isBuilding) // Lock settings during a build.
        }
        .toolbar { // Add controls to the title bar.
            Button { model.chooseApps() } label: { Label("Add Apps", systemImage: "plus") } // Open the app chooser.
                .help("Add apps") // The tooltip.
                .disabled(model.isBuilding) // Not during a build.
        }
        .dropDestination(for: URL.self) { urls, _ in // Accept files dropped anywhere in the window.
            model.add(urls) // Add them.
            return !model.isBuilding // Report whether the drop was used.
        } isTargeted: { isTargeted = $0 } // Track the drag for the highlight.
        .alert("Something needs attention", isPresented: hasError) { // Show problems in an alert.
            Button("OK") {} // Dismiss it.
        } message: { // The alert's text.
            Text(model.errorMessage ?? "") // Explain the problem.
        }
    }

    /// Connects the optional error text to the alert.
    private var hasError: Binding<Bool> {
        Binding(get: { model.errorMessage != nil }, // Show the alert when there is text.
                set: { if !$0 { model.errorMessage = nil } }) // Clear the text when it closes.
    }

    /// The app list, or an invitation to add apps.
    private var crate: some View {
        Group { // Treat either view as one.
            if model.apps.isEmpty { // Nothing has been added.
                emptyState // Show the invitation.
            } else { // There are apps to show.
                List(model.apps) { app in // Make a row for each one.
                    AppRow(app: app) { model.remove(app) } // Connect the remove button.
                        .disabled(model.isBuilding) // Lock rows during a build.
                }
                .scrollContentBackground(.hidden) // Let the window's background show through.
                .safeAreaInset(edge: .bottom) { actionBar } // Float the bar over the list's end.
            }
        }
        .overlay { // Draw on top while dragging.
            if isTargeted { // Only during a drag.
                RoundedRectangle(cornerRadius: 16, style: .continuous) // Follow the window's shape.
                    .strokeBorder(Color.accentColor, lineWidth: 3) // Outline the drop area.
                    .background(Color.accentColor.opacity(0.08)) // Tint the drop area.
                    .padding(8) // Keep it off the edges.
                    .allowsHitTesting(false) // Let the drop pass through.
            }
        }
    }

    /// The view shown before any app is added.
    private var emptyState: some View {
        VStack(spacing: 14) { // Stack the parts.
            Image(systemName: "shippingbox") // A box to fill.
                .font(.system(size: 54, weight: .light)) // Make it large and light.
                .foregroundStyle(.tint) // Use the accent colour.
                .accessibilityHidden(true) // The text says it all.
            Text("Drag apps here").font(.title2.weight(.semibold)) // The main instruction.
            Text("AppCrate packs them into one installer.").foregroundStyle(.secondary) // What happens next.
            Button("Choose Apps…") { model.chooseApps() } // The alternative to dragging.
                .secondaryButton() // Use glass where available.
                .controlSize(.large) // Make it easy to press.
        }
        .padding(36) // Give the panel some room.
        .floatingPanel(cornerRadius: 28) // Put it on glass.
        .frame(maxWidth: .infinity, maxHeight: .infinity) // Centre it.
    }

    /// The floating bar with the status and the main button.
    private var actionBar: some View {
        HStack(spacing: 12) { // Arrange the parts from left to right.
            switch model.phase { // Match the current activity.
            case .building(let fraction, let step): // A package is being made.
                VStack(alignment: .leading, spacing: 4) { // Stack the text and bar.
                    Text(step).lineLimit(1) // Name the current step.
                    ProgressView(value: fraction) // Show how far along it is.
                }
                Button("Cancel") { model.cancelBuild() }.secondaryButton() // Allow stopping.
            case .finished(let url): // A package was saved.
                Label("Saved \(url.lastPathComponent)", systemImage: "checkmark.circle.fill") // Confirm it.
                    .lineLimit(1) // Keep it on one line.
                Spacer() // Push the buttons to the right.
                Button("Show in Finder") { model.reveal(url) }.secondaryButton() // Find the file.
                createButton // Allow another build.
            case .idle: // Nothing is happening.
                Text(model.problem ?? summary) // Say what is missing, or what is ready.
                    .foregroundStyle(model.problem == nil ? .primary : .secondary) // Dim the text when not ready.
                    .lineLimit(2) // Allow a longer message.
                Spacer() // Push the button to the right.
                createButton // Start a build.
            }
        }
        .controlSize(.large) // Make the buttons easy to press.
        .padding(14) // Give the bar some room.
        .floatingPanel() // Put it on glass.
        .padding(14) // Keep it off the edges.
    }

    /// The button that starts a build.
    private var createButton: some View {
        Button("Create Package…") { model.build() } // Ask where to save, then build.
            .primaryButton() // Use tinted glass where available.
            .disabled(model.problem != nil || model.isReading) // Only when ready.
    }

    /// A one-line description of the list.
    private var summary: String {
        let size = model.apps.reduce(0) { $0 + $1.size }.formatted(.byteCount(style: .file)) // Add up the sizes.
        return "\(model.apps.count) \(model.apps.count == 1 ? "app" : "apps"), \(size)" // Combine count and size.
    }
}

/// The form for describing the package.
struct SettingsForm: View {
    @ObservedObject var model: CrateModel // The shared state.

    /// The form's layout.
    var body: some View {
        Form { // Use the standard settings layout.
            Section("Package") { // Details that identify the package.
                TextField("Name", text: $model.settings.title) // The installer's title.
                TextField("Identifier", text: $model.settings.identifier) // The unique identifier.
                TextField("Version", text: $model.settings.version) // The package version.
            }
            Section("Installation") { // What happens on the other Mac.
                TextField("Install in", text: $model.settings.installLocation) // The destination folder.
                Toggle("Let people choose apps", isOn: $model.settings.allowsChoosing) // Allow skipping apps.
                Toggle("Replace newer versions", isOn: $model.settings.replacesNewer) // Allow downgrades.
            }
            Section { // Signing options.
                Picker("Sign with", selection: $model.settings.signingIdentity) { // Choose a certificate.
                    Text("Don’t sign").tag(String?.none) // The default.
                    ForEach(model.identities, id: \.self) { Text($0).tag(Optional($0)) } // One entry per certificate.
                }
            } header: { // The section's title.
                Text("Signing") // Name the section.
            } footer: { // Advice below the picker.
                Text(model.identities.isEmpty // Choose the advice.
                     ? "No installer certificate was found. Other Macs will warn before opening an unsigned package." // Explain the effect.
                     : "Notarize the signed package before sharing it widely.") // Mention the next step.
                    .font(.caption) // Small text.
                    .foregroundStyle(.secondary) // Less prominent text.
                    .multilineTextAlignment(.leading) // Start every line at the left.
                    .frame(maxWidth: .infinity, alignment: .leading) // Line up with the section title.
            }
        }
        .formStyle(.grouped) // Group the sections in boxes.
        .scrollContentBackground(.hidden) // Let the window's background show through.
    }
}

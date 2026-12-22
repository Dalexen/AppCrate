// CrateModel.swift: holds the app list and settings, and carries out the user's actions.

import AppCrateCore // Packaging logic.
import AppKit // Open and save panels.
import SwiftUI // Observable objects.
import UniformTypeIdentifiers // File types for the panels.

/// The single source of truth for the window.
@MainActor // The interface reads this, so it stays on the main thread.
final class CrateModel: ObservableObject { // Views update when it changes.
    /// What the app is doing at the moment.
    enum Phase: Equatable {
        case idle // Waiting for the user.
        case building(Double, String) // Making a package: fraction and current step.
        case finished(URL) // The package was saved here.
    }

    static let shared = CrateModel() // Shared by the window, menus and app delegate.

    @Published private(set) var apps: [AppBundle] = [] { didSet { save() } } // The apps in the crate.
    @Published var settings = PackageSettings() { didSet { save() } } // The package settings.
    @Published private(set) var phase = Phase.idle // The current activity.
    @Published private(set) var isReading = false // Whether dropped apps are being read.
    @Published private(set) var identities: [String] = [] // Available signing certificates.
    @Published var errorMessage: String? // Text for the alert, if one is needed.

    private var buildTask: Task<Void, Never>? // The build in progress, kept so it can be cancelled.
    private var isRestoring = true // Blocks saving until the previous session has been read back.
    private let defaults = UserDefaults.standard // Where the list is remembered between launches.

    /// The reason a package can't be built yet, if there is one.
    var problem: String? { settings.problem(with: apps) }

    /// Whether a package is being made.
    var isBuilding: Bool {
        if case .building = phase { return true } // Match the building state.
        return false // Any other state means no build.
    }

    /// Restores the previous session.
    private init() {
        if let data = defaults.data(forKey: "settings"), // Look for saved settings.
           let saved = try? JSONDecoder().decode(PackageSettings.self, from: data) { // Decode them.
            settings = saved // Use them.
        }
        let paths = defaults.stringArray(forKey: "apps") ?? [] // Look for saved apps.
        let present = paths.filter { FileManager.default.fileExists(atPath: $0) } // Skip apps that were deleted.
        if present.isEmpty { isRestoring = false } // With nothing to restore, saving can start now.
        add(present.map { URL(fileURLWithPath: $0) }) // Read the rest again.
        Task { // Look up certificates without delaying launch.
            identities = await PackageBuilder.installerIdentities() // Store what was found.
            if let chosen = settings.signingIdentity, !identities.contains(chosen) { // Check the saved choice.
                settings.signingIdentity = nil // Forget a certificate that is gone.
            }
        }
    }

    /// Remembers the apps and settings.
    private func save() {
        guard !isRestoring else { return } // Don't overwrite the saved list before it is loaded.
        defaults.set(apps.map(\.url.path), forKey: "apps") // Save where each app is.
        defaults.set(try? JSONEncoder().encode(settings), forKey: "settings") // Save the settings.
    }

    /// Adds apps from disk, ignoring ones already in the list.
    func add(_ urls: [URL]) {
        guard !urls.isEmpty, !isBuilding else { return } // Ignore empty drops and drops during a build.
        isReading = true // Show that work is happening.
        Task { // Read in the background so the window stays responsive.
            let results = await Task.detached { // Leave the main thread.
                urls.map { url in Result { try AppBundle(contentsOf: url) } } // Read each app or record why not.
            }.value // Wait for the results.
            isRestoring = false // The saved list has been read, so saving is safe.
            var problems: [String] = [] // Messages for refused items.
            for result in results { // Go through the results in order.
                switch result { // Handle success and failure.
                case .success(let app): // The app was read.
                    if !apps.contains(where: { $0.id == app.id }) { apps.append(app) } // Add it once.
                case .failure(let error): // The item was refused.
                    problems.append(error.localizedDescription) // Remember why.
                }
            }
            if !results.isEmpty { phase = .idle } // The previous result is now out of date.
            if !problems.isEmpty { errorMessage = problems.joined(separator: "\n") } // Explain any refusals.
            isReading = false // Reading is over.
            save() // Keep any setting that changed while reading.
        }
    }

    /// Removes one app from the list, leaving the app itself alone.
    func remove(_ app: AppBundle) {
        apps.removeAll { $0.id == app.id } // Drop the matching row.
        phase = .idle // The previous result is now out of date.
    }

    /// Empties the list.
    func removeAll() {
        apps = [] // Drop every row.
        phase = .idle // The previous result is now out of date.
    }

    /// Shows a panel for choosing apps.
    func chooseApps() {
        let panel = NSOpenPanel() // The standard open panel.
        panel.allowedContentTypes = [.applicationBundle] // Only apps can be chosen.
        panel.allowsMultipleSelection = true // Several can be chosen at once.
        panel.directoryURL = URL(fileURLWithPath: "/Applications") // Start where apps usually are.
        panel.prompt = "Add" // Name the button after its action.
        if panel.runModal() == .OK { add(panel.urls) } // Add the chosen apps.
    }

    /// Asks where to save the package, then builds it.
    func build() {
        guard problem == nil, !isBuilding else { return } // Only start when everything is ready.
        let panel = NSSavePanel() // The standard save panel.
        panel.allowedContentTypes = [UTType(filenameExtension: "pkg") ?? .data] // Save as a package.
        panel.nameFieldStringValue = "\(settings.title.replacingOccurrences(of: "/", with: "-")).pkg" // Suggest a name.
        panel.prompt = "Create" // Name the button after its action.
        guard panel.runModal() == .OK, let output = panel.url else { return } // Stop if the user cancels.
        let apps = apps, settings = settings // Copy the values so later edits can't affect the build.
        phase = .building(0, "Starting…") // Show progress straight away.
        buildTask = Task { // Build without blocking the window.
            do { // The build may fail.
                try await PackageBuilder.build(apps: apps, settings: settings, output: output) { fraction, step in // Follow each step.
                    Task { @MainActor [weak self] in // Return to the main thread.
                        if self?.isBuilding == true { self?.phase = .building(fraction, step) } // Update the bar.
                    }
                }
                phase = .finished(output) // Offer the finished package.
            } catch is CancellationError { // The user pressed Cancel.
                phase = .idle // Go back without an error.
            } catch { // Something went wrong.
                phase = .idle // Go back to waiting.
                errorMessage = error.localizedDescription // Explain the failure.
            }
        }
    }

    /// Stops the build in progress.
    func cancelBuild() {
        buildTask?.cancel() // This also stops the running tool.
    }

    /// Selects the finished package in Finder.
    func reveal(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url]) // Open its folder with it selected.
    }
}

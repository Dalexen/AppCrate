// AppCrateApp.swift: the program's starting point, window and menus.

import AppKit // The application delegate.
import SwiftUI // The interface framework.

/// Receives apps dropped on the Dock icon or opened with AppCrate.
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Adds the opened apps to the list.
    func application(_ application: NSApplication, open urls: [URL]) {
        Task { @MainActor in CrateModel.shared.add(urls) } // Pass them to the model.
    }

    /// Quits when the only window is closed.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true // There is nothing to do without a window.
    }
}

/// The application.
@main // Marks where the program starts.
struct AppCrateApp: App { // Describe the app to SwiftUI.
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate // Install the delegate above.
    @ObservedObject private var model = CrateModel.shared // Keep the menus up to date.

    /// The window and its menus.
    var body: some Scene {
        Window("AppCrate", id: "main") { // Use one window only.
            ContentView(model: model) // Fill it with the main view.
                .frame(minWidth: 780, minHeight: 520) // Keep it large enough to use.
        }
        .defaultSize(width: 920, height: 620) // The size on first launch.
        .commands { // Adjust the menu bar.
            CommandGroup(replacing: .newItem) { // Replace "New", which doesn't apply here.
                Button("Add Apps…") { model.chooseApps() } // Open the app chooser.
                    .keyboardShortcut("o") // Use Command-O.
                    .disabled(model.isBuilding) // Not during a build.
                Button("Create Package…") { model.build() } // Start a build.
                    .keyboardShortcut("b") // Use Command-B.
                    .disabled(model.problem != nil || model.isBuilding) // Only when ready.
                Divider() // Separate the destructive command.
                Button("Remove All Apps") { model.removeAll() } // Empty the list.
                    .disabled(model.apps.isEmpty || model.isBuilding) // Only when there is something to remove.
            }
        }
    }
}

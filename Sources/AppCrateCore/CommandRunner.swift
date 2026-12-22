// CommandRunner.swift: runs Apple's command-line tools without blocking the app.

import Foundation // Process and Pipe.

/// A command that finished with an error.
public struct CommandError: LocalizedError {
    public let tool: String // The tool that failed.
    public let output: String // Everything the tool printed.

    /// The sentence shown to the user.
    public var errorDescription: String? {
        "\(tool) failed. \(output.trimmingCharacters(in: .whitespacesAndNewlines))" // Include the tool's explanation.
    }
}

/// Starts command-line tools and collects their output.
public enum CommandRunner {
    /// Runs a tool and returns what it printed, or throws if it fails or is cancelled.
    @discardableResult // Callers may ignore the output.
    public static func run(_ path: String, _ arguments: [String]) async throws -> String { // Return the output.
        try Task.checkCancellation() // Don't start work that was already cancelled.
        let process = Process() // The tool to run.
        let pipe = Pipe() // Carries the tool's output back.
        process.executableURL = URL(fileURLWithPath: path) // Choose the tool.
        process.arguments = arguments // Pass arguments directly, so no shell can misread them.
        process.standardOutput = pipe // Capture normal output.
        process.standardError = pipe // Capture error output too.
        let result: (status: Int32, output: String) = try await withTaskCancellationHandler { // Watch for cancellation.
            try await withCheckedThrowingContinuation { continuation in // Bridge the blocking calls to async code.
                DispatchQueue.global(qos: .userInitiated).async { // Wait on a background thread.
                    do { try process.run() } catch { // Start the tool.
                        continuation.resume(throwing: error) // Report a tool that wouldn't start.
                        return // Nothing more to wait for.
                    }
                    let data = pipe.fileHandleForReading.readDataToEndOfFile() // Read until the tool closes its output.
                    process.waitUntilExit() // Wait for the exit status.
                    continuation.resume(returning: (process.terminationStatus, String(decoding: data, as: UTF8.self))) // Hand back the result.
                }
            }
        } onCancel: { // This runs as soon as the user cancels.
            if process.isRunning { process.terminate() } // Stop the tool.
        }
        try Task.checkCancellation() // Report a cancellation instead of a tool failure.
        guard result.status == 0 else { // Zero means success.
            throw CommandError(tool: URL(fileURLWithPath: path).lastPathComponent, output: result.output) // Explain the failure.
        }
        return result.output // Return the captured text.
    }
}

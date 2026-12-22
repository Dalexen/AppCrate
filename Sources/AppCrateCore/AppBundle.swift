// AppBundle.swift: reads the facts AppCrate needs from a .app bundle.

import Foundation // Files, bundles and property lists.
import Security // Code-signing information.

/// How an app is code signed. This is what the signature claims; it is not a security verdict.
public enum SigningState: Equatable, Sendable {
    case unsigned // The bundle has no signature.
    case adHoc // The bundle is signed without a certificate.
    case team(String) // The bundle is signed by the developer team with this identifier.
    case other // The bundle is signed by a certificate that has no team identifier.
}

/// Why a dropped item was refused.
public enum AppBundleError: LocalizedError, Equatable {
    case notAnApp(String) // The item is not a readable .app bundle.
    case systemApp(String) // The item is part of macOS itself.

    /// The sentence shown to the user.
    public var errorDescription: String? {
        switch self { // Choose the text for each case.
        case .notAnApp(let name): // The item could not be read as an app.
            return "“\(name)” isn’t a complete Mac app." // Name the item that failed.
        case .systemApp(let name): // The item lives on the sealed system volume.
            return "“\(name)” is part of macOS and can’t be repackaged." // Explain the refusal.
        }
    }
}

/// One Mac app that will go into the package.
public struct AppBundle: Identifiable, Equatable, Sendable {
    public let url: URL // Where the app is on disk.
    public let name: String // The name shown in lists.
    public let bundleID: String // The app's unique identifier.
    public let version: String // The app's marketing version.
    public let minimumOS: String? // The oldest macOS release the app says it supports.
    public let runsOnAppleSilicon: Bool // Whether it contains arm64 code.
    public let runsOnIntel: Bool // Whether it contains x86_64 code.
    public let signing: SigningState // How the app is signed.
    public let isFromAppStore: Bool // Whether it carries a Mac App Store receipt.
    public let size: Int64 // Bytes used on disk.

    public var id: String { url.path } // One row per location on disk.
    public var fileName: String { url.lastPathComponent } // The name including ".app".

    /// A short description of the processors the app supports.
    public var architectureLabel: String {
        switch (runsOnAppleSilicon, runsOnIntel) { // Look at both processor types together.
        case (true, true): return "Universal" // Native on every Mac.
        case (true, false): return "Apple silicon" // Native on M-series Macs only.
        case (false, true): return "Intel" // Native on Intel Macs only.
        case (false, false): return "Script" // The executable is not compiled code.
        }
    }

    /// Reads an app from disk, or throws if the item can't be packaged.
    public init(contentsOf location: URL) throws {
        let url = location.resolvingSymlinksInPath().standardizedFileURL // Follow aliases to the real bundle.
        let fallback = url.deletingPathExtension().lastPathComponent // The file name without ".app".
        guard url.pathExtension.lowercased() == "app", // The item must be named like an app.
              let bundle = Bundle(url: url), // The item must open as a bundle.
              let bundleID = bundle.bundleIdentifier, !bundleID.isEmpty, // The bundle must have an identifier.
              let executable = bundle.executableURL, // The bundle must name its program.
              FileManager.default.fileExists(atPath: executable.path) // That program must exist.
        else { throw AppBundleError.notAnApp(url.lastPathComponent) } // Otherwise refuse the item.
        guard !url.path.hasPrefix("/System/") else { // Apps in /System belong to macOS.
            throw AppBundleError.systemApp(fallback) // Refuse to copy them.
        }
        let info = bundle.infoDictionary ?? [:] // The app's Info.plist values.
        let build = info["CFBundleVersion"] as? String // The internal build number.
        let marketing = info["CFBundleShortVersionString"] as? String // The public version number.
        let archs = bundle.executableArchitectures?.map(\.intValue) ?? [] // Processors the program supports.
        let receipt = url.appendingPathComponent("Contents/_MASReceipt/receipt") // Where App Store receipts live.

        self.url = url // Remember the location.
        self.name = info["CFBundleDisplayName"] as? String ?? info["CFBundleName"] as? String ?? fallback // Pick the best name.
        self.bundleID = bundleID // Remember the identifier.
        self.version = marketing ?? build ?? "1.0" // Prefer the public version.
        self.minimumOS = info["LSMinimumSystemVersion"] as? String // Remember the system requirement.
        self.runsOnAppleSilicon = archs.contains(NSBundleExecutableArchitectureARM64) // Check for arm64.
        self.runsOnIntel = archs.contains(NSBundleExecutableArchitectureX86_64) // Check for x86_64.
        self.signing = Self.readSigning(of: url) // Read the signature.
        self.isFromAppStore = FileManager.default.fileExists(atPath: receipt.path) // Look for a receipt.
        self.size = Self.measure(url) // Add up the size.
    }

    /// Reads the signature's details without running a full integrity check.
    private static func readSigning(of url: URL) -> SigningState {
        var code: SecStaticCode? // Receives a handle to the app's code.
        guard SecStaticCodeCreateWithPath(url as CFURL, [], &code) == errSecSuccess, let code else { // Open the code.
            return .unsigned // Code that can't be opened has no usable signature.
        }
        var details: CFDictionary? // Receives the signature's details.
        let flags = SecCSFlags(rawValue: kSecCSSigningInformation) // Ask for certificate information too.
        guard SecCodeCopySigningInformation(code, flags, &details) == errSecSuccess, // Read the details.
              let info = details as? [String: Any], // Convert them to a Swift dictionary.
              info[kSecCodeInfoIdentifier as String] != nil // Unsigned code has no identifier here.
        else { return .unsigned } // Report a missing signature.
        if let team = info[kSecCodeInfoTeamIdentifier as String] as? String { // Look for a developer team.
            return .team(team) // Report the team.
        }
        let raw = (info[kSecCodeInfoFlags as String] as? NSNumber)?.uint32Value ?? 0 // Read the signature flags.
        let isAdHoc = raw & SecCodeSignatureFlags.adhoc.rawValue != 0 // Test the ad-hoc flag.
        return isAdHoc ? .adHoc : .other // Report which kind it is.
    }

    /// Adds up the disk space used by every file inside a folder.
    private static func measure(_ url: URL) -> Int64 {
        let keys: Set<URLResourceKey> = [.totalFileAllocatedSizeKey] // The only value needed per file.
        let files = FileManager.default.enumerator(at: url, includingPropertiesForKeys: Array(keys)) // Walk the folder.
        var total: Int64 = 0 // Start from nothing.
        while let file = files?.nextObject() as? URL { // Visit each file in turn.
            total += Int64((try? file.resourceValues(forKeys: keys))?.totalFileAllocatedSize ?? 0) // Add its size.
        }
        return total // Return the sum.
    }
}

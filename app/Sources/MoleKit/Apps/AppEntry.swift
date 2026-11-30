import Foundation

/// One row of `mo uninstall --list` (JSON when stdout is not a terminal).
public struct AppEntry: Sendable, Equatable, Identifiable, Decodable {
    public let name: String
    public let bundleID: String
    /// `App` or `Homebrew`.
    public let source: String
    /// The exact name `mo uninstall` accepts; pass it verbatim.
    public let uninstallName: String
    public let path: String
    /// Display only: `219.5MB`, `70KB` or `--`.
    public let size: String

    public var id: String { path }
    public var isHomebrew: Bool { source == "Homebrew" }

    public init(name: String, bundleID: String, source: String, uninstallName: String, path: String, size: String) {
        self.name = name
        self.bundleID = bundleID
        self.source = source
        self.uninstallName = uninstallName
        self.path = path
        self.size = size
    }

    private enum CodingKeys: String, CodingKey {
        case name, source, path, size
        case bundleID = "bundle_id"
        case uninstallName = "uninstall_name"
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        bundleID = try c.decodeIfPresent(String.self, forKey: .bundleID) ?? ""
        source = try c.decodeIfPresent(String.self, forKey: .source) ?? ""
        uninstallName = try c.decodeIfPresent(String.self, forKey: .uninstallName) ?? ""
        path = try c.decodeIfPresent(String.self, forKey: .path) ?? ""
        size = try c.decodeIfPresent(String.self, forKey: .size) ?? "--"
    }
}

public enum AppInventory {
    /// Keeps mo's order and drops rows mo gave no uninstall name.
    public static func decode(_ data: Data) throws -> [AppEntry] {
        try JSONDecoder().decode([AppEntry].self, from: data).filter { !$0.uninstallName.isEmpty }
    }
}

/// Which personal data mo preselects in its own review screen.
public enum DataChoice: String, Sendable, CaseIterable {
    /// mo's default: the app's own bundle-id data.
    case own
    /// `--with-data`: every personal row except mo's holdbacks.
    case all
}

/// Arguments for `mo uninstall`, one array element per name.
public struct UninstallRequest: Sendable, Equatable {
    public let names: [String]
    public let data: DataChoice
    public let dryRun: Bool

    /// mo has no `--` separator: anything starting with `-` is parsed as an option,
    /// so an app named `--with-data` would silently change the data selection.
    public static func isPassable(_ name: String) -> Bool {
        !name.isEmpty && !name.hasPrefix("-")
    }

    public init?(names: [String], data: DataChoice, dryRun: Bool) {
        guard !names.isEmpty, names.allSatisfy(Self.isPassable) else { return nil }
        self.names = names
        self.data = data
        self.dryRun = dryRun
    }

    public var arguments: [String] {
        ["uninstall"] + (dryRun ? ["--dry-run"] : []) + (data == .all ? ["--with-data"] : []) + names
    }
}

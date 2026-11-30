import Foundation

/// `mo history --json`. Every field is optional on the wire: a missing key reads
/// as zero or an empty string so one odd row never hides the whole timeline.
public struct HistoryReport: Sendable, Equatable, Decodable {
    public var sessions: [Session]
    public var deletions: [Deletion]

    public init(sessions: [Session], deletions: [Deletion]) {
        self.sessions = sessions
        self.deletions = deletions
    }

    public static func decode(_ data: Data) throws -> HistoryReport {
        try JSONDecoder().decode(HistoryReport.self, from: data)
    }

    private enum CodingKeys: String, CodingKey { case sessions, deletions }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let rawSessions = try c.decodeIfPresent([Session.Wire].self, forKey: .sessions) ?? []
        let rawDeletions = try c.decodeIfPresent([Deletion.Wire].self, forKey: .deletions) ?? []
        sessions = rawSessions.enumerated().map { Session($0.element, index: $0.offset) }
        deletions = rawDeletions.enumerated().map { Deletion($0.element, index: $0.offset) }
    }

    public struct Actions: Sendable, Equatable, Decodable {
        public var removed = 0, trashed = 0, skipped = 0, failed = 0, rebuilt = 0, other = 0

        public init() {}

        private enum CodingKeys: String, CodingKey { case removed, trashed, skipped, failed, rebuilt, other }

        public init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            removed = try c.decodeIfPresent(Int.self, forKey: .removed) ?? 0
            trashed = try c.decodeIfPresent(Int.self, forKey: .trashed) ?? 0
            skipped = try c.decodeIfPresent(Int.self, forKey: .skipped) ?? 0
            failed = try c.decodeIfPresent(Int.self, forKey: .failed) ?? 0
            rebuilt = try c.decodeIfPresent(Int.self, forKey: .rebuilt) ?? 0
            other = try c.decodeIfPresent(Int.self, forKey: .other) ?? 0
        }

        public var total: Int { removed + trashed + skipped + failed + rebuilt + other }
    }

    public struct Session: Sendable, Equatable, Identifiable {
        public let id: String
        public let command: String
        /// `YYYY-MM-DD HH:MM:SS`.
        public let startedAt: String
        /// Empty when the run never wrote its end marker.
        public let endedAt: String
        public let items: Int
        public let size: String
        public let operationCount: Int
        public let failedTasks: Int
        public let actions: Actions

        public var isDryRun: Bool { command.hasSuffix("-dry-run") }
        public var baseCommand: String {
            isDryRun ? String(command.dropLast("-dry-run".count)) : command
        }

        public var glyph: StatusGlyphKind {
            if actions.failed > 0 || failedTasks > 0 { return .failure }
            if endedAt.isEmpty { return .attention }
            return .done
        }

        init(_ wire: Wire, index: Int) {
            command = wire.command ?? ""
            startedAt = wire.started_at ?? ""
            endedAt = wire.ended_at ?? ""
            items = wire.items ?? 0
            size = wire.size ?? "0B"
            operationCount = wire.operation_count ?? 0
            failedTasks = wire.failed_tasks ?? 0
            actions = wire.actions ?? Actions()
            id = "\(startedAt)|\(command)|\(index)"
        }

        struct Wire: Decodable {
            var command: String?
            var started_at: String?
            var ended_at: String?
            var items: Int?
            var size: String?
            var operation_count: Int?
            var failed_tasks: Int?
            var actions: Actions?
        }
    }

    public struct Deletion: Sendable, Equatable, Identifiable {
        public let id: String
        /// ISO 8601 with offset.
        public let timestamp: String
        /// `trash` or `permanent`.
        public let mode: String
        /// `ok`, `dry-run`, or a failure word.
        public let status: String
        public let path: String
        public let sizeKB: Int

        init(_ wire: Wire, index: Int) {
            timestamp = wire.timestamp ?? ""
            mode = wire.mode ?? ""
            status = wire.status ?? ""
            path = wire.path ?? ""
            sizeKB = wire.size_kb ?? 0
            id = "\(timestamp)|\(path)|\(index)"
        }

        struct Wire: Decodable {
            var timestamp: String?
            var mode: String?
            var status: String?
            var path: String?
            var size_kb: Int?
        }
    }
}

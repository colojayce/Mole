import Foundation
import Observation

/// A read-only `mo` result fetched on the data channel and kept between visits.
/// Overlapping refreshes share one child process; a failed refresh keeps the
/// last good value and reports the error beside it.
@MainActor
@Observable
public final class DataResource<Value: Sendable> {
    public private(set) var value: Value?
    public private(set) var error: String?
    public private(set) var loadedAt: Date?
    public var isLoading: Bool { inFlight != nil }

    @ObservationIgnored private let load: @Sendable () async throws -> Value
    private var inFlight: Task<Void, Never>?

    public init(load: @escaping @Sendable () async throws -> Value) {
        self.load = load
    }

    public func refresh() async {
        if let inFlight { return await inFlight.value }
        let task = Task { [load] in
            do {
                let fresh = try await load()
                self.value = fresh
                self.error = nil
                self.loadedAt = Date()
            } catch is CancellationError {
                // Shutdown: keep whatever we had.
            } catch {
                self.error = String(describing: error)
            }
            self.inFlight = nil
        }
        inFlight = task
        await task.value
    }

    public func refreshIfStale(maxAge: Duration) async {
        let seconds = Double(maxAge.components.seconds)
        if value == nil || loadedAt.map({ Date().timeIntervalSince($0) > seconds }) ?? true {
            await refresh()
        }
    }

    /// Runs `mo <arguments>` once and decodes stdout off the main actor.
    public static func command(
        runner: DataRunner,
        executable: URL,
        arguments: [String],
        environment: [String: String],
        decode: @escaping @Sendable (Data) throws -> Value
    ) -> DataResource<Value> {
        DataResource {
            let data = try await runner.run(executable, arguments, environment: environment)
            return try decode(data)
        }
    }
}

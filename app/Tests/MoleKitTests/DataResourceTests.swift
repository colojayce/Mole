import Foundation
import Testing
@testable import MoleKit

private actor Probe {
    private(set) var calls = 0
    private(set) var failing = false
    func next() -> Int { calls += 1; return calls }
    func fail() { failing = true }
}

@MainActor
@Suite struct DataResourceTests {
    @Test func coalescesOverlappingRefreshesAndKeepsValueOnFailure() async {
        let probe = Probe()
        let resource = DataResource<Int> {
            let n = await probe.next()
            try await Task.sleep(for: .milliseconds(50))
            if await probe.failing { throw CommandFailure(command: "mo x", exitCode: 1, stderr: "boom") }
            return n
        }
        async let a: Void = resource.refresh()
        async let b: Void = resource.refresh()
        _ = await (a, b)
        #expect(await probe.calls == 1)
        #expect(resource.value == 1)

        await probe.fail()
        await resource.refresh()
        #expect(resource.value == 1)
        #expect(resource.error?.contains("boom") == true)
        #expect(!resource.isLoading)
    }
}

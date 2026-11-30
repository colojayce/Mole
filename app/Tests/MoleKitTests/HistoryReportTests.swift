import Foundation
import Testing
@testable import MoleKit

@Suite struct HistoryReportTests {
    @Test func decodesSessionsDeletionsAndMissingKeys() throws {
        let report = try HistoryReport.decode(Fixture.data("history.json"))
        #expect(report.sessions.map(\.command) == ["clean", "uninstall-dry-run"])
        #expect(report.sessions[0].actions.trashed == 2 && report.sessions[0].glyph == .done)
        let dry = report.sessions[1]
        #expect(dry.isDryRun && dry.baseCommand == "uninstall")
        #expect(dry.operationCount == 0 && dry.actions.removed == 0 && dry.glyph == .failure)
        #expect(report.deletions.first?.sizeKB == 2048)
        #expect(try HistoryReport.decode(Data("{}".utf8)) == HistoryReport(sessions: [], deletions: []))
    }
}

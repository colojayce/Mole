import Foundation
import Testing
@testable import MoleKit

@Suite struct AppEntryTests {
    @Test func decodesListAndDropsNamelessRows() throws {
        let apps = try AppInventory.decode(Fixture.data("apps-list.json"))
        #expect(apps.map(\.uninstallName) == ["Motrix", "腾讯会议", "visual-studio-code"])
        #expect(apps[2].isHomebrew && apps[2].bundleID == "com.microsoft.VSCode")
        #expect(apps[0].id == "/Applications/Motrix.app")
    }

    @Test func buildsArgumentsAndRefusesFlagLikeNames() throws {
        let request = try #require(UninstallRequest(names: ["腾讯会议", "Bob's App"], data: .all, dryRun: true))
        #expect(request.arguments == ["uninstall", "--dry-run", "--with-data", "腾讯会议", "Bob's App"])
        #expect(UninstallRequest(names: ["Motrix"], data: .own, dryRun: false)?.arguments == ["uninstall", "Motrix"])
        #expect(UninstallRequest(names: [], data: .own, dryRun: true) == nil)
        #expect(UninstallRequest(names: ["Motrix", "--with-data"], data: .own, dryRun: true) == nil)
        #expect(UninstallRequest(names: [""], data: .own, dryRun: true) == nil)
    }
}

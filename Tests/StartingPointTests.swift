import Foundation
import Testing
@testable import Sno

@MainActor @Suite struct StartingPointTests {
    @Test func aCourseWithoutAPlanOpensThePath() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let store = try StudyStore(folder: folder)
        #expect(store.startingPoint("a", exam: nil) == .path)
        #expect(store.startingPoint("a", exam: .now.addingTimeInterval(86_400)) == .path)
    }
}

import Foundation
import Testing
@testable import Sno

@MainActor @Suite struct CourseStoreTests {
    @Test func coursesSurviveAReloadWithTheSameKeys() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: "Courses.store")

        let first = try CourseStore.at(url)
        let key = try #require(first.add(name: "Mekanik", code: "1TE000"))
        let keys = first.courses().map(\.id)

        let second = try CourseStore.at(url)
        #expect(second.courses().map(\.id) == keys)
        #expect(second.courses().contains { $0.id == key && $0.name == "Mekanik" })
    }

    @Test func deletedDemoCoursesStayDeletedUntilRestored() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: "Courses.store")

        let first = try CourseStore.at(url)
        first.courses().forEach { first.delete($0.id) }
        #expect(try CourseStore.at(url).courses().isEmpty)
    }

    @Test func restoringKeepsOwnCoursesAndCreatesNoDuplicates() throws {
        let store = CourseStore.inMemory()
        let demoCount = store.courses().count
        let own = try #require(store.add(name: "Egen kurs", code: ""))
        store.delete("demo:1TE661")
        store.restoreDemoCourses()
        store.restoreDemoCourses()
        #expect(store.courses().count == demoCount + 1)
        #expect(Set(store.courses().map(\.id)).count == demoCount + 1)
        #expect(store.courses().contains { $0.id == own })
    }

    @Test func blankNamesAreRejected() {
        let store = CourseStore.inMemory()
        #expect(store.add(name: "   ", code: "x") == nil)
    }
}

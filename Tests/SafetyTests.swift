import Foundation
import Testing
@testable import Sno

@Suite struct FocusTimeTests {
    @Test func onlyWorkIsCounted() {
        let plan = FocusMethod.pomodoro.plan(own: .standardOwn)
        #expect(plan.worked(upTo: 600) == 600)
        #expect(plan.worked(upTo: 1700) == 1500)
        #expect(plan.worked(upTo: 1800 + 100) == 1600)
        // A whole cycle: four passes, three short breaks and the long one.
        #expect(plan.worked(upTo: 4 * 1500 + 3 * 300 + 900 + 50) == 6050)
    }

    @MainActor @Test func timeGoesToTheCourseAndIsNotCountedTwice() {
        let state = AppState()
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        state.focusCourse = "c"
        state.toggleFocus(now: start)
        state.logFocus(now: start.addingTimeInterval(100))
        state.toggleFocus(now: start.addingTimeInterval(300))
        state.resetFocus(now: start.addingTimeInterval(900))
        #expect(state.focusEntries.time(for: "c", now: start).total == 300)
    }
}

@MainActor @Suite struct FocusMethodChangeTests {
    @Test func aBreakIsNotCountedWhenTheMethodChanges() {
        let state = AppState()
        state.focusCourse = "c"
        state.toggleFocus(now: .now.addingTimeInterval(-1700))
        state.focusMethod = .block
        state.resetFocus()
        #expect(state.focusEntries.time(for: "c").total == 1500)
    }
}

@Suite struct ReminderTests {
    @Test func aTaskAboutTheExamDoesNotRingTwice() {
        let now = Swedish.calendar.date(from: DateComponents(year: 2027, month: 1, day: 4, hour: 9))!
        let day = now.addingTimeInterval(7 * 86_400)
        let plan = Reminders.plan([OverviewItem(id: "1", kind: .task, title: "Tenta Energiteknik", detail: "", date: day),
                                   OverviewItem(id: "2", kind: .exam, title: "Tentamen", detail: "Energiteknik", date: day)],
                                  now: now)
        #expect(plan.map(\.title) == ["Tenta i morgon"])
    }

    @Test func oneForTheDaysTasksAndOneForEachExam() {
        let now = Swedish.calendar.date(from: DateComponents(year: 2027, month: 1, day: 4, hour: 9))!
        func item(_ kind: OverviewItem.Kind, _ title: String, days: Double) -> OverviewItem {
            OverviewItem(id: title, kind: kind, title: title, detail: "Kurs", date: now.addingTimeInterval(days * 86_400))
        }
        let plan = Reminders.plan([item(.task, "a", days: 2), item(.task, "b", days: 2), item(.exam, "Tentamen", days: 7),
                                   item(.task, "today", days: 0), item(.event, "lektion", days: 3)], now: now)
        #expect(plan.count == 2)
        #expect(plan.allSatisfy { Swedish.calendar.component(.hour, from: $0.date) == 18 && $0.date > now })
    }
}

@Suite struct EarlyReminderTests {
    @Test func handInsAndExamsRingDaysAheadToo() {
        let now = Swedish.calendar.date(from: DateComponents(year: 2027, month: 1, day: 4, hour: 9))!
        func item(_ kind: OverviewItem.Kind, _ title: String, days: Double) -> OverviewItem {
            OverviewItem(id: title, kind: kind, title: title, detail: "Kurs", date: now.addingTimeInterval(days * 86_400))
        }
        let items = [item(.task, "liten", days: 6), item(.assignment, "Labb", days: 6), item(.exam, "Tentamen", days: 8),
                     item(.assignment, "nära", days: 2)]
        #expect(Reminders.plan(items, now: now).count == 3)
        let early = Reminders.plan(items, now: now, lead: 3).filter { $0.id.hasPrefix("early") }
        // What is closer than that has no earlier one.
        #expect(early.map { Swedish.calendar.component(.day, from: $0.date) } == [7, 9])
        #expect(early[0].title.contains("Labb") && !early[0].title.contains("liten"))
        #expect(Set(Reminders.plan(items, now: now, lead: 3).map(\.id)).count == 5)
    }
}

@Suite struct BackupTests {
    private let files = FileManager.default

    @Test func whatIsSavedComesBack() throws {
        let base = URL.temporaryDirectory.appending(path: "SnoBackupTest-\(UUID().uuidString)")
        defer { try? files.removeItem(at: base) }
        let folder = base.appending(path: "data")
        try files.createDirectory(at: folder.appending(path: "Study/Files"), withIntermediateDirectories: true)
        let database = folder.appending(path: "Courses.store")
        files.createFile(atPath: database.path, contents: nil)
        #expect(Backup.run("CREATE TABLE t(v)", on: database) != nil)
        #expect(Backup.run("INSERT INTO t VALUES ('before')", on: database) != nil)
        try Data("[]".utf8).write(to: folder.appending(path: "tasks.json"))
        try Data("pdf".utf8).write(to: folder.appending(path: "Study/Files/a.pdf"))
        let name = "sno.test.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.set("kept", forKey: "theme")
        defaults.set(true, forKey: "mailConnected")
        defaults.set(1.2, forKey: "zoomLevel")
        defaults.set("viking", forKey: SnowVoice.key)
        defaults.set(AIProvider.antigravity.rawValue, forKey: AIProvider.key)

        let zip = base.appending(path: "copy.zip")
        let backup = Backup(folder: folder)
        try backup.write(to: zip, defaults: defaults)
        #expect(Backup.run("UPDATE t SET v = 'after'", on: database) != nil)
        try files.removeItem(at: folder.appending(path: "Study/Files/a.pdf"))
        defaults.set("changed", forKey: "theme")
        defaults.set(false, forKey: "mailConnected")
        defaults.set(0.8, forKey: "zoomLevel")
        defaults.removeObject(forKey: SnowVoice.key)
        defaults.set(AIProvider.claude.rawValue, forKey: AIProvider.key)
        defaults.set(true, forKey: "calendarToClaude")

        try backup.prepareRestore(from: zip)
        backup.applyPendingRestore(defaults: defaults)
        #expect(Backup.run("SELECT v FROM t", on: database) == "before")
        #expect(files.fileExists(atPath: folder.appending(path: "Study/Files/a.pdf").path))
        #expect(defaults.string(forKey: "theme") == "kept")
        #expect(defaults.double(forKey: "zoomLevel") == 1.2 && defaults.string(forKey: SnowVoice.key) == "viking")
        // A yes to Claude does not follow along to Gemini.
        #expect(defaults.string(forKey: AIProvider.key) == "antigravity" && defaults.object(forKey: "calendarToClaude") == nil)
        // Connections are never part of a backup.
        #expect(defaults.bool(forKey: "mailConnected") == false)
    }

    /// With the stores the app really uses, still open while they are copied.
    @MainActor @Test func openStoresAreCopiedWithTheirLatestChanges() throws {
        let base = URL.temporaryDirectory.appending(path: "SnoBackupTest-\(UUID().uuidString)")
        defer { try? files.removeItem(at: base) }
        let folder = base.appending(path: "data"), other = base.appending(path: "other")
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        let courses = try CourseStore.at(folder.appending(path: "Courses.store"))
        let study = try StudyStore(folder: folder.appending(path: "Study"))
        let key = try #require(courses.add(name: "Mekanik", code: "1TE000"))
        study.update(key) { $0.examDate = Date(timeIntervalSince1970: 1_800_000_000) }
        let name = "sno.test.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }

        let zip = base.appending(path: "copy.zip")
        try Backup(folder: folder).write(to: zip, defaults: defaults)
        let target = Backup(folder: other)
        try target.prepareRestore(from: zip)
        target.applyPendingRestore(defaults: defaults)
        #expect(try CourseStore.at(other.appending(path: "Courses.store")).courses().map(\.name) == courses.courses().map(\.name))
        #expect(courses.courses().contains { $0.name == "Mekanik" })
        let restored = try StudyStore(folder: other.appending(path: "Study"))
        #expect(restored.study(key).examDate == Date(timeIntervalSince1970: 1_800_000_000))
    }

    @Test func anotherFileIsRefused() throws {
        let base = URL.temporaryDirectory.appending(path: "SnoBackupTest-\(UUID().uuidString)")
        defer { try? files.removeItem(at: base) }
        try files.createDirectory(at: base, withIntermediateDirectories: true)
        let zip = base.appending(path: "x.zip")
        try Data("nonsense".utf8).write(to: zip)
        #expect(throws: Backup.Problem.invalid) { try Backup(folder: base.appending(path: "data")).prepareRestore(from: zip) }
    }
}

@MainActor @Suite struct PermissionNoticeTests {
    @Test func shownOnceAfterAnUpdateWhenSomethingIsConnected() async {
        let name = "sno.test.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        let state = AppState(defaults: defaults)
        state.noteVersion("1")
        #expect(!state.awaitingPermissions)
        state.mailConnected = true
        state.noteVersion("1")
        #expect(!state.awaitingPermissions)
        state.noteVersion("2")
        #expect(state.awaitingPermissions)
        // Still waiting at the next start, if the app was quit without OK.
        state.noteVersion("2")
        #expect(state.awaitingPermissions)
        await state.continueAfterUpdate(current: "2")
        state.noteVersion("2")
        #expect(!state.awaitingPermissions)
    }
}

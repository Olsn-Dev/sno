import SwiftUI

/// Focused work, added up for each day and course.
struct FocusEntry: Codable, Equatable, Sendable {
    var day: Date
    var course: String?
    var seconds: Int
}

extension [FocusEntry] {
    mutating func add(seconds: Int, course: String?, at date: Date) {
        let day = Swedish.calendar.startOfDay(for: date)
        if let index = firstIndex(where: { $0.day == day && $0.course == course }) {
            self[index].seconds += seconds
        } else {
            append(FocusEntry(day: day, course: course, seconds: seconds))
        }
    }

    /// The time of each of the days, over all courses, in seconds.
    func perDay(_ days: [Date]) -> [Int] {
        days.map { day in
            filter { Swedish.calendar.isDate($0.day, inSameDayAs: day) }.reduce(0) { $0 + $1.seconds }
        }
    }

    /// All time and this week's, in seconds.
    func time(for course: String, now: Date = .now) -> (total: Int, week: Int) {
        let own = filter { $0.course == course }
        let monday = Swedish.week(of: now)[0]
        return (own.reduce(0) { $0 + $1.seconds }, own.filter { $0.day >= monday }.reduce(0) { $0 + $1.seconds })
    }
}

struct FocusFile: Sendable {
    let url: URL

    static var standard: FocusFile { FocusFile(url: AppIdentity.folder.appending(path: "focus.json")) }

    func load() -> [FocusEntry] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        if let entries = try? JSONDecoder().decode([FocusEntry].self, from: data) { return entries }
        // Kept aside, never written over.
        try? FileManager.default.moveItem(at: url, to: url.deletingPathExtension().appendingPathExtension("broken-\(UUID().uuidString).json"))
        return []
    }

    func save(_ entries: [FocusEntry]) {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(entries).write(to: url, options: .atomic)
    }
}

/// The time put into a course, shown where the course is studied.
struct FocusTimeLine: View {
    @Environment(AppState.self) private var state
    let course: String

    var body: some View {
        let time = state.focusEntries.time(for: course)
        if time.total >= 60 {
            Label("Pluggtid: \(Self.text(time.total)), varav \(Self.text(time.week)) den här veckan", systemImage: "timer")
                .font(.app(12)).foregroundStyle(Paint.muted)
        }
    }

    static func text(_ seconds: Int) -> String {
        let minutes = seconds / 60
        return minutes < 60 ? "\(minutes) min" : "\(minutes / 60) h \(minutes % 60) min"
    }
}

import SwiftUI

/// What makes studying a bit of a game: today's levels, stars, days in a row and a rank.
/// Everything is worked out from what is saved, and a level is only ticked off by passing its test.

/// One of the levels the plan puts on today.
struct TodayLevel: Identifiable, Equatable {
    var id: String { topic }
    let number: Int
    let topic: String
    /// Its test was passed today.
    let cleared: Bool
    /// It was cleared an earlier day, so today it is gone through again.
    let isRepeat: Bool
}

enum Rank: Int, CaseIterable {
    case flake, ball, snowman, igloo, summit

    /// Days where the goal was met, to reach the rank.
    var days: Int { [0, 3, 10, 25, 50][rawValue] }

    var name: String {
        switch self {
        case .flake: String(localized: "Snöflinga")
        case .ball: String(localized: "Snöboll")
        case .snowman: String(localized: "Snögubbe")
        case .igloo: String(localized: "Iglo")
        case .summit: String(localized: "Fjälltopp")
        }
    }

    var next: Rank? { Rank(rawValue: rawValue + 1) }

    static func of(_ days: Int) -> Rank { allCases.last { $0.days <= days } ?? .flake }
}

enum Stars {
    /// One for passing, two for nine tenths, three for everything right. Nil is a level passed before scores were kept.
    static func of(_ score: Double?) -> Int {
        guard let score else { return 1 }
        return score > 0.999 ? 3 : score > 0.899 ? 2 : 1
    }
}

extension StudyStore {
    /// The record that keeps the rank's days, so that removing a course does not lower the rank.
    static let gameKey = "snø:game"

    func todayLevels(_ today: TodayStudy, exam: Date?, now: Date = .now) -> [TodayLevel] {
        let order = levels(for: today.courseKey, exam: exam, now: now)
        let study = study(today.courseKey)
        return today.topics.compactMap { topic in
            guard let index = order.firstIndex(where: { $0.lowercased() == topic.lowercased() }) else { return nil }
            let passed = study.passed[topic.lowercased()]
            let cleared = passed.map { Swedish.calendar.isDate($0, inSameDayAs: now) } ?? false
            return TodayLevel(number: index + 1, topic: order[index], cleared: cleared, isRepeat: passed != nil && !cleared)
        }
        .sorted { $0.number < $1.number }
    }

    /// The first level on the path that is not cleared, other than the one just done.
    func nextLevel(_ courseKey: String, exam: Date?, after topic: String? = nil, now: Date = .now) -> String? {
        levels(for: courseKey, exam: exam, now: now).first { $0 != topic && !isPassed(courseKey, $0) }
    }

    /// Ticks the day off once every level planned for it is cleared.
    func meetGoalIfCleared(_ courseKey: String, exam: Date?, now: Date = .now) {
        guard let today = today(courseKey, exam: exam, now: now), !today.isRehearsal else { return }
        let levels = todayLevels(today, exam: exam, now: now)
        guard !levels.isEmpty, levels.allSatisfy(\.cleared) else { return }
        setDone(courseKey, now, true, topics: today.topics)
        meetGoal(courseKey, now: now)
    }

    func meetGoal(_ courseKey: String, now: Date = .now) {
        let day = Swedish.calendar.startOfDay(for: now)
        for key in [courseKey, Self.gameKey] where !study(key).goals.contains(day) {
            update(key) { $0.goals.append(day) }
        }
    }

    /// The days that count towards the rank: the same as for the streak, those with a cleared level or a
    /// rehearsal, over all courses.
    var goalDays: Int {
        Set(studies.values.flatMap { $0.goals + $0.levelDays + $0.passed.values }
            .map { Swedish.calendar.startOfDay(for: $0) }).count
    }

    /// How it goes in the topics that have been practised enough to say, as an average. Nil before that.
    func confidence(in courseKeys: [String]) -> Double? {
        let known = courseKeys.flatMap { key in
            let events = study(key).events
            return Set(events.map { $0.topic.lowercased() }).compactMap { Mastery.of($0, in: events) }
        }
        return known.isEmpty ? nil : known.reduce(0, +) / Double(known.count)
    }

    /// Study days in a row, over the courses given. One cleared level is enough for a day. Only planned days
    /// can break it, so a rest day breaks nothing, and today breaks nothing while there is still time.
    func streak(_ courseKeys: [String], now: Date = .now) -> Int {
        let calendar = Swedish.calendar
        let today = calendar.startOfDay(for: now)
        var planned: [Date: Bool] = [:]
        for key in courseKeys {
            let study = study(key)
            let cleared = (study.levelDays + study.passed.values).map { calendar.startOfDay(for: $0) }
            let met = Set(study.goals + cleared)
            for day in study.days where day.date <= today && (day.movedTo == nil || day.auto == true) && !day.topics.isEmpty {
                // Ended with "Klar för idag" and nothing cleared: a day off. Before 1.0.5 such a day was not
                // marked, and is known by what the button left behind.
                if day.ended == true || day.dropped == true && day.movedTo != nil
                    && study.plan.fixed[day.date]?.isEmpty == true && !met.contains(day.date) { continue }
                planned[day.date] = (planned[day.date] ?? false) || met.contains(day.date)
            }
            for day in met { planned[day] = true }
        }
        var count = 0
        // One missed day each week is let through, so that a single bad day does not end the streak.
        var spared: Set<Date> = []
        for date in planned.keys.sorted(by: >) {
            if planned[date] == true {
                count += 1
            } else if date != today {
                guard let week = calendar.dateInterval(of: .weekOfYear, for: date)?.start,
                      spared.insert(week).inserted else { break }
            }
        }
        return count
    }
}

struct StarRow: View {
    let stars: Int
    var of = 3
    var size: CGFloat = 10

    var body: some View {
        HStack(spacing: 2) {
            ForEach(1...of, id: \.self) { number in
                Image(systemName: number <= stars ? "star.fill" : "star")
                    .font(.system(size: size))
                    .foregroundStyle(number <= stars ? Paint.accent : Paint.muted)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Stjärnor: \(stars) av \(of)"))
    }
}

/// Snow over a cleared level. Nothing moves when motion is turned down.
struct Celebration: View {
    @Environment(\.motionDisabled) private var motionDisabled
    @Environment(\.theme) private var theme
    @State private var started = Date.now
    @State private var over = false

    private static let length = 3.5

    var body: some View {
        if !motionDisabled && !over {
            TimelineView(.animation) { context in
                let time = context.date.timeIntervalSince(started)
                Canvas { canvas, size in
                    for index in 0..<110 {
                        let a = Double((index * 37) % 101) / 101, b = Double((index * 61) % 97) / 97
                        let radius = 2 + b * 3.5
                        let y = -20 - a * size.height * 0.6 + time * (170 + b * 190)
                        let x = Double((index * 53) % 109) / 109 * size.width + sin(time * 2 + a * 7) * 14
                        canvas.fill(Path(ellipseIn: CGRect(x: x, y: y, width: radius * 2, height: radius * 2)),
                                    with: .color(theme.accentInk.opacity((0.35 + b * 0.5) * max(0, 1 - time / Self.length))))
                    }
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .task {
                try? await Task.sleep(for: .seconds(Self.length))
                over = true
            }
        }
    }
}

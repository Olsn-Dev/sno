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

    var goalDays: Int { study(Self.gameKey).goals.count }

    /// Study days in a row, over the courses given. Only planned days count, so a rest day breaks nothing,
    /// and today breaks nothing while there is still time.
    func streak(_ courseKeys: [String], now: Date = .now) -> Int {
        let calendar = Swedish.calendar
        let today = calendar.startOfDay(for: now)
        var planned: [Date: Bool] = [:]
        for key in courseKeys {
            let study = study(key)
            let met = Set(study.goals)
            for day in study.days where day.date <= today && day.movedTo == nil && !day.topics.isEmpty {
                planned[day.date] = (planned[day.date] ?? true) && met.contains(day.date)
            }
            for day in met where planned[day] == nil { planned[day] = true }
        }
        var count = 0
        for date in planned.keys.sorted(by: >) {
            if planned[date] == true { count += 1 } else if date != today { break }
        }
        return count
    }
}

/// The rank and the days in a row, on the dashboard. It opens to show what is left to the next rank.
struct RankButton: View {
    @Environment(AppState.self) private var state
    @Environment(StudyStore.self) private var store: StudyStore?
    @State private var shown = false

    var body: some View {
        if let store, !state.courses.isEmpty {
            let days = store.goalDays
            let streak = store.streak(state.courses.map(\.id))
            let rank = Rank.of(days)
            Button { shown = true } label: {
                HStack(spacing: 7) {
                    Image(systemName: "snowflake")
                    Text(verbatim: rank.name)
                    if streak > 0 {
                        Image(systemName: "flame.fill").foregroundStyle(Paint.warning)
                        Text(streak, format: .number)
                    }
                }
                .font(.app(13, .medium))
                .padding(.horizontal, 18)
                .frame(height: 38)
                .foregroundStyle(Paint.ink)
                .background(Paint.surface.opacity(0.85), in: Capsule())
                .overlay(Capsule().strokeBorder(Paint.line))
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .popover(isPresented: $shown, arrowEdge: .bottom) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Rang: \(rank.name)").font(.app(15, .semibold))
                    if let next = rank.next {
                        ProgressView(value: Double(days - rank.days), total: Double(next.days - rank.days))
                        Text("Dagar kvar till \(next.name): \(next.days - days)").font(.app(12))
                    } else {
                        Text("Du har nått den högsta rangen.").font(.app(12))
                    }
                    Text("Svit: \(streak) pluggdagar i rad").font(.app(12))
                    Text("En dag räknas när du har klarat alla dagens nivåer. Vilodagar bryter inte sviten.")
                        .font(.app(11)).foregroundStyle(Paint.muted).fixedSize(horizontal: false, vertical: true)
                }
                .padding(16)
                .frame(width: 260, alignment: .leading)
                .foregroundStyle(Paint.ink)
                .background(Paint.panel)
            }
        }
    }
}

struct StarRow: View {
    let stars: Int
    var size: CGFloat = 10

    var body: some View {
        HStack(spacing: 2) {
            ForEach(1...3, id: \.self) { number in
                Image(systemName: number <= stars ? "star.fill" : "star")
                    .font(.system(size: size))
                    .foregroundStyle(number <= stars ? Paint.accent : Paint.muted)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Stjärnor: \(stars) av 3"))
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

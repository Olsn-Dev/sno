import SwiftUI

/// Where one course stands, counted from the levels cleared and the plan.
struct CourseStanding: Equatable, Identifiable {
    let id: String
    let name: String
    let cleared: Int
    let levels: Int
    /// The average of the best result of each cleared level, out of five. Nil before the first.
    let stars: Double?
    /// Nil without an exam ahead.
    let daysLeft: Int?
    let missed: Int
}

extension StudyStore {
    func standing(_ key: String, name: String, exam: Date?, now: Date = .now) -> CourseStanding {
        let calendar = Swedish.calendar
        let today = calendar.startOfDay(for: now)
        let study = study(key)
        let levels = levels(for: key, exam: exam, now: now)
        let passed = levels.filter { isPassed(key, $0) }
        let best = passed.compactMap { study.best[$0.lowercased()] }
        let days = exam.flatMap { calendar.dateComponents([.day], from: today, to: calendar.startOfDay(for: $0)).day }
        return CourseStanding(id: key, name: name, cleared: passed.count, levels: levels.count,
                              stars: best.isEmpty ? nil : best.reduce(0, +) / Double(best.count) * 5,
                              daysLeft: days.flatMap { $0 >= 0 ? $0 : nil }, missed: missedDays(key, now: now).count)
    }
}

/// How it is going in every course, on the dashboard.
struct CourseStandingCard: View {
    @Environment(AppState.self) private var state
    @Environment(StudyStore.self) private var store: StudyStore?

    private var standings: [CourseStanding] {
        guard let store else { return [] }
        return state.courses.map {
            store.standing($0.id, name: $0.name, exam: state.examDate(for: $0.id, chosen: store.study($0.id).examDate))
        }
    }

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                Text("Så går det").font(.app(19, .medium))
                // As much about each course as there is room for, and scrolling only when even that is not enough.
                ViewThatFits(in: .vertical) {
                    rows(compact: false, spacing: 14)
                    rows(compact: true, spacing: 8)
                    ScrollView { rows(compact: true, spacing: 8) }
                }
                .frame(maxHeight: .infinity, alignment: .top)
            }
        }
    }

    private func rows(compact: Bool, spacing: CGFloat) -> some View {
        VStack(spacing: spacing) {
            ForEach(standings) { row($0, compact: compact) }
        }
    }

    private func row(_ course: CourseStanding, compact: Bool) -> some View {
        Button {
            state.selectedCourse = course.id
            state.page = .courses
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(verbatim: course.name).font(.app(13, .semibold)).lineLimit(1)
                    Spacer(minLength: 4)
                    if compact, course.levels > 0 {
                        Text(verbatim: "\(course.cleared)/\(course.levels)").font(.app(11)).foregroundStyle(Paint.muted)
                    }
                    if let stars = course.stars {
                        Label(stars.formatted(.number.precision(.fractionLength(1))), systemImage: "star.fill")
                            .font(.app(11, .semibold)).foregroundStyle(Paint.accentInk)
                    }
                }
                if course.levels == 0 {
                    Text("Inga nivåer än").font(.app(11)).foregroundStyle(Paint.muted)
                } else {
                    GeometryReader { space in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Paint.ink.opacity(0.12))
                            Capsule().fill(Paint.accent)
                                .frame(width: space.size.width * Double(course.cleared) / Double(course.levels))
                        }
                    }
                    .frame(height: compact ? 4 : 6)
                    if !compact {
                        HStack(spacing: 6) {
                            Text("\(course.cleared) av \(course.levels) nivåer")
                            Spacer(minLength: 4)
                            status(course)
                        }
                        .font(.app(11)).foregroundStyle(Paint.muted)
                    }
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private func status(_ course: CourseStanding) -> some View {
        if let days = course.daysLeft {
            if course.missed > 0 {
                Text("Missade pass: \(course.missed)").foregroundStyle(Paint.warning)
            }
            if days == 0 { Text("Tenta i dag") } else { Text("Tenta om \(days) d") }
        }
    }
}

import SwiftUI

/// Today's levels, first on the dashboard: how far the day has come, about how long is left, and the next one.
struct TodayBar: View {
    @Environment(AppState.self) private var state
    let store: StudyStore
    let levels: [(course: PlanTalk.Course, level: TodayLevel)]

    var body: some View {
        let left = levels.filter { !$0.level.cleared }
        let minutes = left.reduce(0) { sum, item in
            let latest = store.study(item.course.key).levelMinutes.suffix(3)
            return sum + (latest.isEmpty ? StudyPlan.minutesPerSession : latest.reduce(0, +) / latest.count)
        }
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                if let next = left.first {
                    Text("\(levels.count - left.count) av \(levels.count) nivåer i dag").font(.app(22, .light))
                    Text("Ungefär \(FocusTimeLine.text(minutes * 60)) kvar. Nästa: \(next.level.topic) (\(next.course.name))")
                        .font(.app(12)).foregroundStyle(Paint.muted).lineLimit(1)
                } else {
                    Text("Dagens nivåer är klara.").font(.app(22, .light))
                    Text("Bra jobbat. Vill du göra en till finns den på kursens stig.")
                        .font(.app(12)).foregroundStyle(Paint.muted)
                }
                ProgressView(value: Double(levels.count - left.count), total: Double(max(1, levels.count)))
                    .tint(Paint.accent)
            }
            if let next = left.first {
                PillButton(title: "Nästa nivå", icon: "play.fill", style: .dark) {
                    state.beginGuidedLevel(next.level.topic, course: next.course.key, store: store)
                }
            }
        }
        .padding(16)
        .frost()
    }
}

/// What the student should know about the plan: a break, an exam too close for everything, or a failed save.
struct PlanNotices: View {
    let store: StudyStore
    let courses: [PlanTalk.Course]

    private struct Short: Identifiable {
        var id: String { course.key }
        let course: PlanTalk.Course
        let exam: Date
        let left: Int
        let needed: Int
    }

    private var short: Short? {
        for course in courses {
            guard let exam = course.exam, exam > .now else { continue }
            let left = store.leftOut(course.key, exam: exam)
            guard left > (store.study(course.key).acceptedShortfall ?? 0) else { continue }
            let days = store.plan(for: course.key, exam: exam).count { !$0.isRest && !$0.isRehearsal }
            let open = store.topicNames(for: course.key).count { !store.isPassed(course.key, $0) }
            let needed = min(PlanTalk.most, (open + max(1, days) - 1) / max(1, days))
            return Short(course: course, exam: exam, left: left, needed: needed)
        }
        return nil
    }

    var body: some View {
        if store.saveFailed {
            notice("exclamationmark.triangle", Text("Det senaste gick inte att spara. Kontrollera att disken inte är full.")) {}
        }
        if store.welcomeBack {
            notice("hand.wave", Text("Välkommen tillbaka. Planen börjar lugnt om från i dag, inget läggs på hög.")) {
                PillButton(title: "Okej") { store.welcomeBack = false }
            }
        }
        if let short {
            notice("calendar.badge.exclamationmark",
                   Text("\(short.course.name): \(short.left) nivåer hinns inte före tentan. Det viktigaste kommer först.")) {
                if short.needed > store.levelsPerDay(short.course.key, exam: short.exam) {
                    PillButton(title: "Höj till \(short.needed) om dagen", style: .dark) {
                        store.changePlan(short.course.key, to: store.study(short.course.key).plan, levels: short.needed)
                        // The student asked for it, so the cap over all courses makes room.
                        let others = courses.filter { $0.key != short.course.key }
                            .reduce(0) { $0 + store.study($1.key).levelsPerDay }
                        store.dayCap = max(store.dayCap, others + short.needed)
                    }
                }
                PillButton(title: "Ta det viktigaste") {
                    store.update(short.course.key) { $0.acceptedShortfall = short.left }
                }
            }
        }
    }

    private func notice(_ icon: String, _ text: Text, @ViewBuilder buttons: () -> some View) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon).foregroundStyle(Paint.warning)
            text.font(.app(12)).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            buttons()
        }
        .padding(12)
        .frost()
    }
}

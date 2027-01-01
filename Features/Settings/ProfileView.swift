import SwiftUI

/// What the student has done so far, and the choice of Snø.
struct ProfileView: View {
    @Environment(AppState.self) private var state
    @Environment(StudyStore.self) private var store

    private var standings: [CourseStanding] {
        state.plannedCourses(store).map { store.standing($0.key, name: $0.name, exam: $0.exam) }
    }

    var body: some View {
        let standings = standings
        VStack(alignment: .leading, spacing: 18) {
            PageHeader(title: Text("Profil"), subtitle: Text("Det du har gjort hittills")) { EmptyView() }
            RankBanner(name: state.userName, days: store.goalDays).entrance(0)
            HStack(spacing: 18) {
                stat("flame", store.streak(state.courses.map(\.id)).formatted(), "Pluggdagar i rad")
                stat("checkmark.seal", standings.reduce(0) { $0 + $1.cleared }.formatted(), "Klarade nivåer")
                stat("timer", FocusTimeLine.text(state.studyWeek()), "Pluggtid i veckan")
                stat("brain", store.confidence(in: state.courses.map(\.id)).map { $0.formatted(.percent.precision(.fractionLength(0)).locale(Swedish.locale)) } ?? "–",
                     "Säkerhet i ämnena")
                    .help("Hur det har gått på kort, övningar och prov i alla ämnen, där det senaste räknas mest")
            }
            .fixedSize(horizontal: false, vertical: true)
            .entrance(1)
            StudentMemoryCard(store: store).entrance(2)
            HStack(alignment: .top, spacing: 18) {
                StudyTimeWeekCard()
                Card {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Din Snø").font(.app(20, .medium))
                        HStack(spacing: 10) {
                            ForEach(MascotStyle.allCases) { styleButton($0) }
                        }
                        if let locked = MascotStyle.allCases.first(where: { !$0.isOpen(days: store.goalDays) }), let rank = locked.unlock {
                            Text("\(locked.name) låses upp vid \(rank.name), \(rank.days) dagar")
                                .font(.app(11)).foregroundStyle(Paint.muted)
                        }
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .entrance(2)
            if !standings.isEmpty {
                Card {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Dina kurser").font(.app(20, .medium))
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: 3), spacing: 14) {
                            ForEach(standings) { courseButton($0) }
                        }
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .entrance(3)
            }
        }
    }

    private func stat(_ icon: String, _ value: String, _ title: LocalizedStringKey) -> some View {
        Card(padding: 18) {
            HStack(spacing: 14) {
                Image(systemName: icon).font(.icon(18, .medium))
                    .foregroundStyle(Paint.accentOnStrong)
                    .frame(width: 46, height: 46)
                    .background(Paint.strong, in: RoundedRectangle(cornerRadius: 15))
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: value).font(.app(26, .light)).lineLimit(1).minimumScaleFactor(0.7)
                    Text(title).font(.app(12)).foregroundStyle(Paint.muted)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func courseButton(_ course: CourseStanding) -> some View {
        Button {
            state.selectedCourse = course.id
            state.page = .courses
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                Text(verbatim: course.name).font(.app(14, .semibold)).lineLimit(1)
                ProgressView(value: Double(course.cleared), total: Double(max(1, course.levels))).tint(Paint.accent)
                Text("\(course.cleared) av \(course.levels) nivåer · \(FocusTimeLine.text(state.focusEntries.time(for: course.id).total))")
                    .font(.app(11)).foregroundStyle(Paint.muted)
            }
            .padding(14)
            .background(Paint.inset, in: RoundedRectangle(cornerRadius: 18))
            .contentShape(RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain)
    }

    private func styleButton(_ style: MascotStyle) -> some View {
        let selected = state.mascotStyle == style
        let open = style.isOpen(days: store.goalDays)
        return Button { state.mascotStyle = style } label: {
            VStack(spacing: 4) {
                Mascot(pose: .waving, size: 80)
                    .environment(\.mascotStyle, style)
                    .opacity(open ? 1 : 0.3)
                    .overlay {
                        if !open { Image(systemName: "lock.fill").font(.icon(22)) }
                    }
                Text(verbatim: style.name).font(.app(12, .medium))
            }
            .padding(10)
            .frame(maxWidth: .infinity, minHeight: 150)
            .background(selected ? Paint.inset : .clear, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(selected ? Paint.accentInk : .line, lineWidth: selected ? 2 : 1))
            .contentShape(RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain)
        .disabled(!open)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// The rank under its own sky, with the road through all of them.
private struct RankBanner: View {
    let name: String
    let days: Int

    var body: some View {
        let rank = Rank.of(days)
        HStack(spacing: 30) {
            HStack(spacing: 20) {
                figure(rank, size: 112, padding: 20).overlay(Circle().strokeBorder(rank.tint, lineWidth: 5))
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: name).font(.app(32, .light)).lineLimit(1)
                    Text(verbatim: rank.name).font(.app(18, .semibold))
                    Group {
                        if let next = rank.next {
                            Text("Dagar kvar till \(next.name): \(next.days - days)")
                        } else {
                            Text("Du har nått den högsta rangen.")
                        }
                    }
                    .font(.app(13)).opacity(0.85)
                }
            }
            Spacer(minLength: 0)
            HStack(alignment: .top, spacing: 26) {
                ForEach(Rank.allCases, id: \.self) { step in
                    let reached = step.rawValue <= rank.rawValue
                    VStack(spacing: 6) {
                        figure(step, size: 62, padding: 11, reached: reached)
                            .overlay { if step == rank { Circle().strokeBorder(step.tint, lineWidth: 3) } }
                        Text(verbatim: step.name).font(.app(12, step == rank ? .semibold : .regular))
                        Text("\(step.days) dagar").font(.app(11)).opacity(0.75)
                    }
                    .fixedSize()
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .padding(28)
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.35), radius: 3)
        .background { RankSky(rank: rank) }
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(.white.opacity(0.18)))
    }

    private func figure(_ rank: Rank, size: CGFloat, padding: CGFloat, reached: Bool = true) -> some View {
        ZStack {
            Circle().fill(reached ? Color(white: 0.96) : .white.opacity(0.16))
            RankFigure(rank: rank).padding(padding).opacity(reached ? 1 : 0.45)
        }
        .frame(width: size, height: size)
    }
}

/// The week's study time, a bar for each day.
private struct StudyTimeWeekCard: View {
    @Environment(AppState.self) private var state

    var body: some View {
        let week = Swedish.week(of: .now)
        let seconds = state.focusEntries.perDay(week)
        let most = max(1, seconds.max() ?? 1)
        Card {
            VStack(alignment: .leading, spacing: 14) {
                Text("Pluggtid den här veckan").font(.app(20, .medium))
                HStack(alignment: .bottom, spacing: 0) {
                    ForEach(week.indices, id: \.self) { index in
                        let isToday = Swedish.calendar.isDateInToday(week[index])
                        VStack(spacing: 8) {
                            Text(verbatim: seconds[index] >= 60 ? FocusTimeLine.text(seconds[index]) : " ")
                                .font(.app(10)).foregroundStyle(Paint.muted).lineLimit(1).minimumScaleFactor(0.8)
                            // A day without study shows its empty track.
                            PillBar(fraction: Double(seconds[index]) / Double(most),
                                    fill: seconds[index] < 60 ? .clear : isToday ? .accent : .strong)
                            Text(verbatim: Swedish.string(week[index], .dateTime.weekday(.abbreviated)).capitalized)
                                .font(.app(11, isToday ? .bold : .regular)).foregroundStyle(Paint.muted)
                        }
                        .frame(maxWidth: .infinity)
                        .accessibilityElement(children: .combine)
                    }
                }
                .frame(height: 190)
            }
        }
    }
}

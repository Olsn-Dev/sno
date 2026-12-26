import SwiftUI

struct DashboardView: View {
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(alignment: .bottom, spacing: 14) {
                Button { state.overlay = .clade } label: {
                    Mascot(pose: .greeting(hour: Swedish.calendar.component(.hour, from: .now)), size: 92)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(Text("Fråga Snø"))
                .accessibilityLabel(Text("Fråga Snø"))
                PageHeader(title: Text("Hej, \(state.userName)"),
                           subtitle: Text("Deadlines i veckan: \(state.deadlinesThisWeek). Vi tar en i taget.")) {
                    PillButton(title: "Fråga Snø", icon: "bubble.left.and.text.bubble.right") { state.overlay = .clade }
                    PillButton(title: "Ny uppgift", icon: "plus", style: .dark) { state.overlay = .newTask }
                }
            }
            KPIRow().entrance(0)
            HStack(alignment: .top, spacing: 18) {
                Grid(horizontalSpacing: 18, verticalSpacing: 18) {
                    GridRow {
                        CourseProgressCard().entrance(1)
                        StudyLoadCard().entrance(2)
                        FocusTimerCard().entrance(3)
                    }
                    .frame(height: 330)
                    GridRow {
                        AccordionCard().entrance(4)
                        MiniWeekCard().entrance(5).gridCellColumns(2)
                    }
                    .frame(height: 340)
                }
                VStack(spacing: 14) {
                    StatusSplitCard().frame(height: 128)
                    TodayTasksCard()
                }
                .padding(16)
                .frame(width: 370, height: 688)
                .frost()
                .entrance(6)
            }
        }
    }
}

private struct KPIRow: View {
    @Environment(AppState.self) private var state

    var body: some View {
        let assignments = state.courses.flatMap(\.assignments)
        let total = Double(max(1, assignments.count))
        let share = { (status: Assignment.Status) in Double(assignments.filter { $0.status == status }.count) / total }
        let done = Double(state.tasks.filter(\.done).count) / Double(max(1, state.tasks.count))
        HStack(alignment: .bottom, spacing: 12) {
            pill("Att göra", share(.notStarted), width: 150) { Rectangle().fill(Paint.strong) }.foregroundStyle(Paint.onStrong)
            pill("Inlämnat", share(.submitted), width: 140) { Rectangle().fill(Paint.accent) }.foregroundStyle(Paint.onAccent)
            pill("Klara uppgifter", done, width: nil) { Hatch() }
            pill("Betygsatt", share(.graded), width: 130) { Color.clear }
            Spacer(minLength: 16)
            number(Text(state.deadlinesThisWeek, format: .number), "Deadlines i veckan", "flag")
            number(Text(state.openTaskCount, format: .number), "Öppna uppgifter", "checklist")
            number(Text("\(state.classHours(on: .now).formatted(.number.precision(.fractionLength(0...1)))) h"), "Lektioner i dag", "clock")
        }
    }

    private func pill(_ title: LocalizedStringKey, _ value: Double, width: CGFloat?,
                      @ViewBuilder fill: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.app(12, .medium)).foregroundStyle(Paint.ink)
            Text(value, format: .percent.precision(.fractionLength(0)))
                .font(.app(13, .medium))
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .background(fill())
                .clipShape(Capsule())
                .overlay(Capsule().strokeBorder(Paint.ink.opacity(0.18)))
        }
        .frame(width: width)
        .frame(maxWidth: width == nil ? .infinity : nil)
    }

    private func number(_ value: Text, _ label: LocalizedStringKey, _ icon: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: icon).font(.system(size: 12))
                    .frame(width: 28, height: 28)
                    .background(Paint.surface.opacity(0.8), in: Circle())
                    .overlay(Circle().strokeBorder(Paint.line))
                value.font(.app(48, .light)).fixedSize()
            }
            Text(label).font(.app(12)).foregroundStyle(Paint.muted).padding(.leading, 6)
        }
    }
}

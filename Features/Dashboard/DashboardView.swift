import SwiftUI

struct DashboardView: View {
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            PageHeader(title: Text("Hej, \(state.userName)")) {
                PillButton(title: "Ny uppgift", icon: "plus", style: .dark) { state.overlay = .newTask }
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
    @Environment(\.accent) private var accent

    var body: some View {
        let assignments = state.courses.flatMap(\.assignments)
        let total = Double(max(1, assignments.count))
        let share = { (status: Assignment.Status) in Double(assignments.filter { $0.status == status }.count) / total }
        let done = Double(state.tasks.filter(\.done).count) / Double(max(1, state.tasks.count))
        HStack(alignment: .bottom, spacing: 12) {
            pill("Att göra", share(.notStarted), width: 150) { Color.ink }.foregroundStyle(.white)
            pill("Inlämnat", share(.submitted), width: 140) { accent }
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
            Text(title).font(.app(12, .medium)).foregroundStyle(Color.ink)
            Text(value, format: .percent.precision(.fractionLength(0)))
                .font(.app(13, .medium))
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .background(fill())
                .clipShape(Capsule())
                .overlay(Capsule().strokeBorder(Color.ink.opacity(0.18)))
        }
        .frame(width: width)
        .frame(maxWidth: width == nil ? .infinity : nil)
    }

    private func number(_ value: Text, _ label: LocalizedStringKey, _ icon: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: icon).font(.system(size: 12))
                    .frame(width: 28, height: 28)
                    .background(.white.opacity(0.45), in: Circle())
                value.font(.app(48, .light)).fixedSize()
            }
            Text(label).font(.app(12)).foregroundStyle(Color.muted).padding(.leading, 6)
        }
    }
}

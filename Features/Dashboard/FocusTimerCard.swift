import SwiftUI

struct FocusTimerCard: View {
    @Environment(AppState.self) private var state
    @State private var settingUp = false

    var body: some View {
        Card {
            VStack(spacing: 8) {
                HStack {
                    Text("Fokustimer").font(.app(19, .medium)).lineLimit(1).fixedSize()
                    Spacer()
                    PillMenu {
                        ForEach(FocusMethod.allCases, id: \.self) { method in
                            Button(method.name) {
                                state.focusMethod = method
                                state.resetFocus()
                                settingUp = method == .own
                            }
                        }
                    } label: {
                        Text(verbatim: state.focusMethod.shortName)
                    }
                }
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    let phase = state.focusPlan.phase(at: state.focus.elapsed(at: context.date))
                    let left = Int(phase.left.rounded(.up))
                    ZStack {
                        TickRing(progress: 1 - phase.left / phase.length)
                        VStack(spacing: 0) {
                            Mascot(pose: !state.focus.isRunning ? .calm : phase.isWork ? .determined : .sleeping, size: 54)
                            Text(verbatim: String(format: "%02d:%02d", left / 60, left % 60))
                                .font(.app(34, .medium)).monospacedDigit()
                            Group {
                                if !phase.isWork {
                                    Text("Paus")
                                } else if state.focusPlan.rounds > 1 {
                                    Text("Pass \(phase.round) av \(state.focusPlan.rounds)")
                                } else {
                                    Text("Snø vaktar")
                                }
                            }
                            .font(.app(11)).foregroundStyle(Paint.muted)
                        }
                    }
                }
                HStack {
                    CircleButton(icon: state.focus.isRunning ? "pause" : "play",
                                 label: state.focus.isRunning ? "Pausa" : "Starta", size: 40) { state.toggleFocus() }
                    CircleButton(icon: "arrow.counterclockwise", label: "Nollställ", size: 40) { state.resetFocus() }
                    Spacer()
                    PillMenu {
                        Button("Ingen kurs") { state.focusCourse = nil }
                        ForEach(state.courses) { course in
                            Button(course.name) { state.focusCourse = course.id }
                        }
                    } label: {
                        let name = state.courses.first { $0.id == state.focusCourse }?.name ?? String(localized: "Ingen kurs")
                        Text(verbatim: name.count > 12 ? name.prefix(11) + "…" : name)
                    }
                    if state.focusMethod == .own {
                        CircleButton(icon: "slider.horizontal.3", label: "Ställ in tiderna", size: 40) { settingUp = true }
                            .popover(isPresented: $settingUp) { OwnTimes().inOwnWindow() }
                    }
                }
            }
        }
    }
}

private struct OwnTimes: View {
    @Environment(AppState.self) private var state

    var body: some View {
        @Bindable var state = state
        VStack(alignment: .leading, spacing: 8) {
            Stepper("Arbete: \(state.focusOwn.work) min", value: $state.focusOwn.work, in: 5...180, step: 5)
            Stepper("Paus: \(state.focusOwn.shortBreak) min", value: $state.focusOwn.shortBreak, in: 1...60)
            Stepper("Lång paus: \(state.focusOwn.longBreak) min", value: $state.focusOwn.longBreak, in: 5...90, step: 5)
            Stepper("Pass före lång paus: \(state.focusOwn.rounds)", value: $state.focusOwn.rounds, in: 1...8)
        }
        .font(.icon(12))
        .padding(14)
        .onChange(of: state.focusOwn) { state.resetFocus() }
    }
}

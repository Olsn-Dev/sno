import SwiftUI

/// How much of the AI's limit is used, small enough not to be in the way. Click it for the details.
struct UsageChip: View {
    let store: StudyStore
    /// Read again when an answer has arrived.
    var answered = 0
    @Environment(AppState.self) private var state
    @State private var shown = false

    var body: some View {
        let usage = store.usageProvider == state.aiProvider ? store.usage : nil
        let limit = usage?.session ?? usage?.week
        // The HStack stays when there is nothing to show, so that the reading is still started.
        HStack {
            if let limit {
                Button { shown = true } label: {
                    HStack(spacing: 5) {
                        Circle()
                            .trim(from: 0, to: Double(min(limit.percent, 100)) / 100)
                            .stroke(tint(limit), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                            .background(Circle().stroke(Paint.ink.opacity(0.15), lineWidth: 2.5))
                            .frame(width: 11, height: 11)
                        Text(Double(limit.percent) / 100, format: .percent.precision(.fractionLength(0)))
                            .font(.app(11, .medium)).monospacedDigit()
                    }
                    .foregroundStyle(limit.percent >= 80 ? Paint.warning : Paint.muted)
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(Paint.inset, in: Capsule())
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .help("Så mycket av din gräns hos \(state.aiProvider.name) är använd")
                .accessibilityLabel(Text("Använt av gränsen: \(limit.percent) %"))
                .popover(isPresented: $shown, arrowEdge: .top) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Användning").font(.app(14, .semibold))
                        row("5-timmarsfönstret", usage?.session)
                        row("Veckan", usage?.week)
                    }
                    .padding(14)
                    .frame(width: 250, alignment: .leading)
                    .inOwnWindow()
                    .foregroundStyle(Paint.ink)
                    .background(Paint.panel)
                }
            }
        }
        .task(id: "\(state.aiProvider.rawValue) \(answered)") { await store.readUsage(state.aiProvider) }
    }

    private func tint(_ limit: ClaudeUsage.Limit) -> Paint { limit.percent >= 80 ? .warning : .accentInk }

    @ViewBuilder private func row(_ title: LocalizedStringKey, _ limit: ClaudeUsage.Limit?) -> some View {
        if let limit {
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(title).font(.app(12, .medium))
                    Spacer()
                    Text(Double(limit.percent) / 100, format: .percent.precision(.fractionLength(0))).font(.app(12, .bold))
                }
                ProgressView(value: Double(min(limit.percent, 100)), total: 100).tint(tint(limit))
                if let resets = limit.resets {
                    Text("Nollställs \(Swedish.string(resets, .dateTime.day().month(.abbreviated).hour().minute()))")
                        .font(.app(11)).foregroundStyle(Paint.muted)
                }
            }
        }
    }
}

extension StudyStore {
    /// Reading the report uses none of the limit, but it starts a program, so not more than once a minute.
    func readUsage(_ provider: AIProvider, now: Date = .now) async {
        if usageProvider == provider, let read = usageRead, now.timeIntervalSince(read) < 60 { return }
        usageRead = now
        usageProvider = provider
        let read = switch provider {
        case .claude: try? await ClaudeCLI.locate().usage()
        case .antigravity: try? await AntigravityCLI.locate().usage()
        }
        if let read, usageProvider == provider { usage = read }
    }
}

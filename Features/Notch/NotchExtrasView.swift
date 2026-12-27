import SwiftUI

/// Writing a task, a card to repeat, a dropped file, a question about the screen and the music.
extension NotchView {
    private var muted: Color { .white.opacity(0.65) }

    private func title(_ pose: MascotPose, _ title: String, _ detail: String) -> some View {
        HStack(spacing: 10) {
            snow(pose, 40)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: title).font(.app(14, .semibold)).lineLimit(1)
                Text(verbatim: detail).font(.app(11)).foregroundStyle(muted).lineLimit(1)
            }
            Spacer(minLength: 0)
            Button { model.close() } label: { Image(systemName: "xmark").font(.system(size: 10, weight: .bold)) }
                .buttonStyle(NotchButton())
                .accessibilityLabel("Stäng")
        }
    }

    private func field(_ prompt: LocalizedStringKey, text: Binding<String>, submit: @escaping () -> Void) -> some View {
        NotchField(prompt: prompt, text: text, submit: submit, cancel: model.close)
    }

    // MARK: A task

    var typing: some View {
        @Bindable var model = model
        let read = model.typed
        return VStack(alignment: .leading, spacing: 8) {
            title(.reading, String(localized: "Skriv in uppgift"), String(localized: "Skriv som du säger det, med dag om du vill."))
            field("CAD inlämning torsdag", text: $model.draft, submit: model.saveTyped)
            HStack(spacing: 8) {
                if let read {
                    Image(systemName: "calendar").foregroundStyle(accent)
                    Text(verbatim: read.title).font(.app(11, .medium)).lineLimit(1)
                    // The date is what has to be checked, so it is never cut off.
                    Text(verbatim: when(read)).font(.app(11, .medium)).foregroundStyle(read.dated ? .white : accent)
                        .lineLimit(1).fixedSize()
                    Text(verbatim: state.courses.first { $0.id == read.course }?.name ?? "")
                        .font(.app(11)).foregroundStyle(muted).lineLimit(1)
                }
                Spacer(minLength: 0)
                Button("Spara", action: model.saveTyped).buttonStyle(NotchButton(filled: true)).disabled(read == nil)
            }
            if let list = tickTickList {
                Text("Läggs även i TickTick-listan \(list).").font(.app(11)).foregroundStyle(accent).lineLimit(1)
            }
        }
    }

    private func when(_ task: TaskText) -> String {
        let day = Swedish.string(task.due, .dateTime.weekday(.abbreviated).day().month(.abbreviated))
        let full = task.allDay ? day : "\(day) \(Swedish.time(task.due))"
        return task.dated ? full : String(localized: "I dag, ingen dag skriven")
    }

    // MARK: A card

    var card: some View {
        let shown = model.card
        return VStack(alignment: .leading, spacing: 8) {
            title(model.cardGraded ? .cheering : .reading, String(localized: "Snabbfråga"),
                  shown.map { "\($0.courseName) · \($0.card.topic)" } ?? "")
            if let shown {
                if model.cardGraded {
                    Text("Sparat. Kortet kommer tillbaka när det är dags.").font(.app(12, .medium))
                    Spacer(minLength: 0)
                    HStack {
                        Spacer()
                        Button("Stäng") { model.close() }.buttonStyle(NotchButton())
                        Button("En till") { model.nextCard() }.buttonStyle(NotchButton(filled: true))
                    }
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 8) {
                            AnswerText(text: shown.card.front, size: 14)
                            if model.cardShown {
                                Divider()
                                AnswerText(text: shown.card.back, size: 13)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    HStack(spacing: 6) {
                        Spacer()
                        if model.cardShown {
                            Button("Kunde inte") { model.grade(.again) }.buttonStyle(NotchButton())
                            Button("Svårt") { model.grade(.hard) }.buttonStyle(NotchButton())
                            Button("Kunde") { model.grade(.good) }.buttonStyle(NotchButton(filled: true))
                        } else {
                            Button("Visa svaret") { model.revealCard() }.buttonStyle(NotchButton(filled: true))
                        }
                    }
                }
            }
        }
        .padding(.bottom, 12)
    }

    // MARK: A dropped file

    var drop: some View {
        VStack(alignment: .leading, spacing: 10) {
            if model.files.isEmpty {
                title(.surprised, String(localized: "Släpp filen här"), String(localized: "Sedan väljer du kursen."))
                RoundedRectangle(cornerRadius: 12).strokeBorder(accent, style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                    .overlay { Image(systemName: "arrow.down.doc").font(.system(size: 20)).foregroundStyle(accent) }
                    .padding(.bottom, 12)
            } else {
                title(.surprised, String(localized: "Vilken kurs hör den till?"),
                      model.files.count == 1 ? model.files[0].lastPathComponent : String(localized: "\(model.files.count) filer"))
                ScrollView {
                    VStack(spacing: 6) {
                        ForEach(state.courses) { course in
                            Button { model.addFiles(to: course) } label: {
                                Text(verbatim: course.name).font(.app(12, .medium)).lineLimit(1)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.horizontal, 12).frame(height: 30)
                                    .background(Self.card, in: RoundedRectangle(cornerRadius: 10))
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.bottom, 12)
            }
        }
    }

    // MARK: A question about the screen

    var question: some View {
        @Bindable var ask = model.ask
        let preferred = ClaudeModel(rawValue: state.defaults.string(forKey: "cladeModel") ?? "") ?? .sonnet
        let send = { ask.send(model: ClaudeModel.forTask(.chat, preferred: preferred)) }
        return VStack(alignment: .leading, spacing: 8) {
            title(ask.busy ? .thinking : .reading, String(localized: "Vi tar den tillsammans"),
                  String(localized: "Snø leder dig, men säger inte svaret."))
            if !ask.started {
                if let data = ask.picture, let image = NSImage(data: data) {
                    Image(nsImage: image).resizable().scaledToFit()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                        .accessibilityLabel("Det du markerade")
                }
                if let problem = ask.problem {
                    Text(verbatim: problem).font(.app(11)).foregroundStyle(Paint.warning).lineLimit(3)
                }
                HStack(spacing: 6) {
                    Text("Bilden skickas till \(state.aiProvider.name).")
                        .font(.app(11)).foregroundStyle(muted)
                    Spacer()
                    Button("Avbryt") { model.close() }.buttonStyle(NotchButton())
                    Button("Skicka", action: send).buttonStyle(NotchButton(filled: true))
                }
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(Array(ask.turns.enumerated()), id: \.offset) { index, turn in
                                if index > 0 {
                                    Text(verbatim: turn.question).font(.app(11)).foregroundStyle(accent)
                                }
                                AnswerText(text: turn.answer, size: 13).id(index)
                            }
                            if ask.busy {
                                HStack(spacing: 8) {
                                    ProgressView().controlSize(.small)
                                    Text("Snø tänker …").font(.app(12))
                                }
                                .id(-1)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .onChange(of: ask.turns.count) { proxy.scrollTo(ask.turns.count - 1, anchor: .top) }
                }
                if let problem = ask.problem {
                    Text(verbatim: problem).font(.app(11)).foregroundStyle(Paint.warning).lineLimit(2)
                }
                HStack(spacing: 6) {
                    field("Skriv ditt svar …", text: $ask.draft, submit: send)
                    Button("Skicka", action: send).buttonStyle(NotchButton(filled: true))
                        .disabled(ask.busy || ask.draft.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .padding(.bottom, 12)
    }

    // MARK: Music

    var musicRow: some View {
        let music = model.music
        return HStack(spacing: 10) {
            bars(music.playing).frame(width: 18, height: 14)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: music.track?.title ?? "").font(.app(11, .semibold)).lineLimit(1)
                Text(verbatim: music.refused ? String(localized: "Tillåt Snø under Integritet och säkerhet, Automation.")
                     : [music.track?.artist, music.track?.player.name].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.app(10)).foregroundStyle(muted).lineLimit(1)
            }
            Spacer(minLength: 0)
            control("backward.fill", "Föregående") { music.send(.previous) }
            control(music.playing ? "pause.fill" : "play.fill", music.playing ? "Pausa" : "Spela") { music.send(.playPause) }
            control("forward.fill", "Nästa") { music.send(.next) }
        }
        .padding(.horizontal, 12)
        .frame(height: 38)
        .background(Self.card, in: RoundedRectangle(cornerRadius: 12))
    }

    private func control(_ icon: String, _ label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 12)).frame(width: 26, height: 26).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    /// Four bars that move while something plays, and stand still with less motion.
    func bars(_ playing: Bool) -> some View {
        TimelineView(.animation(minimumInterval: 1 / 12, paused: !playing || still)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(0..<4, id: \.self) { index in
                    let height = playing && !still ? 0.35 + 0.65 * abs(sin(time * (3.1 + Double(index) * 0.9) + Double(index))) : [0.5, 0.9, 0.65, 0.4][index]
                    Capsule().fill(accent).frame(width: 2.5, height: 13 * height)
                }
            }
        }
        .accessibilityHidden(true)
    }

    var musicEars: some View {
        HStack {
            snow(.waving, 26)
            Spacer()
            bars(true)
        }
        .padding(.horizontal, 12)
        .frame(maxHeight: .infinity)
    }
}

/// A text field that takes the keyboard when it appears, and gives it up with Escape.
private struct NotchField: View {
    let prompt: LocalizedStringKey
    @Binding var text: String
    let submit: () -> Void
    let cancel: () -> Void
    @FocusState private var focused: Bool

    var body: some View {
        TextField(prompt, text: $text)
            .textFieldStyle(.plain)
            .font(.app(12))
            .padding(.horizontal, 12)
            .frame(height: 30)
            .background(Color(white: 0.14), in: Capsule())
            .environment(\.colorScheme, .dark)
            .focused($focused)
            .onSubmit(submit)
            .onExitCommand(perform: cancel)
            .task {
                // The window has to have become the one that takes the keyboard.
                try? await Task.sleep(for: .milliseconds(150))
                focused = true
            }
    }
}

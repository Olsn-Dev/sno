import SwiftUI

/// Snø's black shape at the top of the screen. It is black in every theme, as the notch is.
struct NotchView: View {
    let geometry: NotchGeometry
    let model: NotchModel
    @Environment(AppState.self) var state
    @Environment(StudyStore.self) var study: StudyStore?
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion

    @Environment(\.colorScheme) private var colorScheme

    /// The background is black in every theme, and what stands out on it takes the theme's colour.
    private var theme: Theme { state.theme.theme(systemIsDark: colorScheme == .dark) }
    /// For icons and lines. The red of the cabin is too deep to read on black.
    var accent: Color { theme.kind == .stugan ? theme.accentOnStrong : theme.accent }
    static let card = Color(white: 0.1)

    var still: Bool { state.reducedMotion || systemReduceMotion }

    static func size(_ mode: NotchMode, geometry: NotchGeometry, rows: Int, ears: Bool, music: Bool = false,
                     started: Bool = false, chat: NotchChat.Step = .choose) -> CGSize {
        let top = geometry.top
        return switch mode {
        case .closed: ears ? geometry.earsFrame.size : geometry.notch.size
        case .menu: CGSize(width: 540, height: top + 300 + (music ? 48 : 0))
        case .typing: CGSize(width: 460, height: top + 170)
        case .card: CGSize(width: 500, height: top + 280)
        case .drop: CGSize(width: 440, height: top + 76 + CGFloat(max(2, min(rows, 4))) * 36)
        case .ask: CGSize(width: 520, height: top + (started ? 360 : 260))
        case .chat:
            switch chat {
            case .choose: CGSize(width: 460, height: top + 156)
            case .preview: CGSize(width: 520, height: top + 320)
            case .talk: CGSize(width: 520, height: top + 380)
            }
        case .reading, .message: CGSize(width: 440, height: top + 104)
        case .peek: CGSize(width: 460, height: top + 120)
        case .tasks, .courses: CGSize(width: 460, height: top + 136 + CGFloat(min(rows, 4)) * 36)
        }
    }

    /// The list that saved tasks are also sent to.
    var tickTickList: String? {
        state.tickTickConnected ? state.tickTickLists.first { $0.id == state.tickTickList }?.name : nil
    }

    /// The largest the shape gets, with room for the spring to pass it a little.
    static func canvas(_ geometry: NotchGeometry) -> CGSize {
        CGSize(width: 640, height: geometry.top + 400)
    }

    var body: some View {
        let size = model.size(geometry)
        let closed = model.mode == .closed
        // It pours out with a little give, and goes back quicker without any.
        // With less motion the shape is simply there, and only the content fades.
        let flow: Animation? = still ? nil
            : closed ? .spring(response: 0.36, dampingFraction: 0.95) : .spring(response: 0.48, dampingFraction: 0.76)
        // At rest the shape hides behind the notch, a point inside it. Without a notch it is not there.
        let resting = closed && !model.ears
        let shape = NotchShape(width: size.width - (resting ? 2 : 0), height: size.height - (resting ? 1 : 0),
                               flare: resting ? 0 : closed ? 6 : 14, radius: closed ? 11 : 28)
        ZStack(alignment: .top) {
            shape.fill(.black)
            ZStack(alignment: .top) {
                content
                    // Each content keeps its own size, so that nothing reflows while the shape moves.
                    .frame(width: size.width, height: size.height, alignment: .top)
                    .id(model.mode.key)
                    .transition(still ? .opacity.animation(.easeInOut(duration: 0.15)) : .asymmetric(
                        insertion: .modifier(active: Melt(amount: 1), identity: Melt(amount: 0))
                            .animation(.smooth(duration: 0.34).delay(0.09)),
                        removal: .modifier(active: Melt(amount: 1), identity: Melt(amount: 0))
                            .animation(.easeOut(duration: 0.12))))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .mask(alignment: .top) { shape }
        }
        // Gone once it has flowed back, so that no black box is left in screenshots or shared screens.
        .animation(resting ? .linear(duration: 0.1).delay(0.45) : nil) { $0.opacity(resting ? 0 : 1) }
        .animation(flow, value: model.mode)
        .animation(flow, value: size)
        .environment(\.theme, theme)
        .dropDestination(for: URL.self) { urls, _ in
            guard model.mode == .drop, model.files.isEmpty else { return false }
            model.dropped(urls)
            return true
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .foregroundStyle(.white)
        .ignoresSafeArea()
    }

    @ViewBuilder private var content: some View {
        switch model.mode {
        case .closed:
            // The timer has the ears when both run.
            if state.focus.isRunning { timerEars } else if model.music.playing { musicEars }
        case .typing:
            typing.padding(.top, geometry.top + 8).padding(.horizontal, 16)
        case .card:
            card.padding(.top, geometry.top + 8).padding(.horizontal, 16)
        case .drop:
            drop.padding(.top, geometry.top + 8).padding(.horizontal, 16)
        case .ask:
            question.padding(.top, geometry.top + 8).padding(.horizontal, 16).environment(\.colorScheme, .dark)
        case .chat:
            chatting.padding(.top, geometry.top + 8).padding(.horizontal, 16).environment(\.colorScheme, .dark)
        case .menu:
            menu.padding(.top, geometry.top + 8).padding(.horizontal, 16)
        case .reading:
            said(.reading, String(localized: "Jag läser bilden …"))
        case .message(let text, let pose):
            said(pose, text)
        case .peek(let nudge):
            bubble(nudge)
        case .tasks:
            taskList.padding(.top, geometry.top + 8).padding(.horizontal, 16)
        case .courses:
            courseList.padding(.top, geometry.top + 8).padding(.horizontal, 16)
        }
    }

    func snow(_ pose: MascotPose, _ size: CGFloat) -> some View {
        Image(state.mascotStyle.image(pose))
            .resizable().renderingMode(.template).scaledToFit()
            .frame(width: size, height: size)
            .foregroundStyle(.white)
            .accessibilityHidden(true)
    }

    private var timerEars: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let phase = state.focusPlan.phase(at: state.focus.elapsed(at: context.date))
            let seconds = Int(phase.left.rounded(.up))
            HStack {
                snow(phase.isWork ? .determined : .calm, 26)
                Spacer()
                Text(verbatim: String(format: "%d:%02d", seconds / 60, seconds % 60))
                    .font(.app(12, .semibold)).monospacedDigit().foregroundStyle(accent)
            }
            .padding(.horizontal, 12)
            .frame(maxHeight: .infinity)
        }
    }

    private var menu: some View {
        var path = study.flatMap { state.notchPath(study: $0) }
        #if DEBUG
        // `-notchSample YES` shows a path part of the way up, for screenshots.
        if UserDefaults.standard.bool(forKey: "notchSample") { path = .sample }
        #endif
        let streak = study?.streak(state.courses.map(\.id)) ?? 0
        return VStack(spacing: 10) {
            HStack(spacing: 12) {
                snow(.calm, 52)
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: headline(path)).font(.app(14, .semibold)).lineLimit(1)
                    Text(verbatim: detail(path)).font(.app(11)).foregroundStyle(.white.opacity(0.65)).lineLimit(1)
                }
                Spacer(minLength: 0)
                if streak > 0 {
                    Label { if streak == 1 { Text("1 dag") } else { Text("\(streak) dagar") } } icon: { Image(systemName: "flame.fill") }
                        .font(.app(12, .semibold)).foregroundStyle(accent)
                }
                quietMenu
                Button { model.close() } label: { Image(systemName: "xmark").font(.system(size: 10, weight: .bold)) }
                    .buttonStyle(NotchButton())
                    .accessibilityLabel("Stäng")
            }
            pathCard(path)
            HStack(spacing: 8) {
                tile("Skanna uppgift", "doc.viewfinder") { model.scan(.tasks) }
                tile("Lägg till kurs", "plus") { model.scan(.courses) }
                tile("Fråga om skärmen", "rectangle.dashed") { model.scan(.question) }
                tile("Fråga Snø", "bubble.left") { openMain { state.overlay = .clade } }
            }
            HStack(spacing: 8) {
                tile("Skriv in uppgift", "square.and.pencil") { model.mode = .typing }
                tile("Snabbfråga", "rectangle.on.rectangle.angled") { model.nextCard() }
                tile("Till chatten", "paperclip") { model.openChat() }
                tile(state.focus.isRunning ? "Pausa fokus" : "Starta fokus", state.focus.isRunning ? "pause.fill" : "play.fill") {
                    state.toggleFocus()
                }
            }
            if model.music.track != nil { musicRow }
        }
    }

    private var quietMenu: some View {
        Menu {
            Button("Tyst i en timme") { model.nudger?.quiet(forTheDay: false) }
            Button("Tyst resten av dagen") { model.nudger?.quiet(forTheDay: true) }
            if model.nudger?.isQuiet == true {
                Button("Slå på påminnelser igen") { model.nudger?.speakAgain() }
            }
        } label: {
            Image(systemName: model.nudger?.isQuiet == true ? "moon.fill" : "moon")
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .environment(\.colorScheme, .dark)
        .accessibilityLabel("Tyst en stund")
    }

    private func bubble(_ nudge: Nudge) -> some View {
        let pose: MascotPose = switch nudge.kind {
        case .lecture: .walking
        case .deadline: .surprised
        case .exam: .determined
        case .paused: .reading
        case .study: .waving
        case .focus: .calm
        case .cheer: .cheering
        }
        return HStack(spacing: 14) {
            snow(pose, 66)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: nudge.title).font(.app(14, .semibold)).lineLimit(1)
                Text(verbatim: nudge.detail).font(.app(11)).foregroundStyle(.white.opacity(0.65)).lineLimit(1)
                HStack(spacing: 6) {
                    if nudge.tellsOnly {
                        Button(nudge.kind == .cheer ? "Tack!" : "Okej") { model.close() }.buttonStyle(NotchButton(filled: true))
                    } else {
                        Button(nudge.action == .tasks ? "Visa" : "Kör") { model.nudger?.go(nudge) }
                            .buttonStyle(NotchButton(filled: true))
                        Button("Om en timme") { model.nudger?.later(nudge) }.buttonStyle(NotchButton())
                        // A deadline is not turned down with the studying.
                        Button(nudge.kind == .deadline ? "Stäng" : "Inte i dag") {
                            if nudge.kind == .deadline { model.close() } else { model.nudger?.notToday() }
                        }
                        .buttonStyle(NotchButton())
                    }
                }
                .padding(.top, 7)
            }
            Spacer(minLength: 0)
        }
        .padding(.top, geometry.top + 14)
        .padding(.horizontal, 18)
    }

    private func headline(_ path: NotchPath?) -> String {
        guard let path else { return String(localized: "Hej! Vad gör vi?") }
        guard let days = path.daysToExam else { return path.name }
        return days == 0 ? String(localized: "Tentan i \(path.name) är i dag")
            : days == 1 ? String(localized: "Tentan i \(path.name) är i morgon")
            : String(localized: "Tentan i \(path.name) om \(days) dagar")
    }

    private func detail(_ path: NotchPath?) -> String {
        guard let path else { return String(localized: "Lägg till en kurs för att börja.") }
        if !path.isPlanned { return String(localized: "Ingen studiebana ännu.") }
        return path.left == 0 ? String(localized: "Alla nivåer är klarade.")
            : path.left == 1 ? String(localized: "1 nivå kvar till toppen")
            : String(localized: "\(path.left) nivåer kvar till toppen")
    }

    private func pathCard(_ path: NotchPath?) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(verbatim: path.map { String(localized: "Vinterbanan · \($0.name)") } ?? String(localized: "Vinterbanan"))
                    .font(.app(12, .semibold)).lineLimit(1)
                Spacer()
                if let path, let study {
                    Button {
                        openMain { state.openNotchPath(path, store: study) }
                    } label: {
                        if let next = path.levelToContinue { Text("Fortsätt nivå \(next.number)") } else { Text("Öppna kursen") }
                    }
                    .buttonStyle(NotchButton(filled: true))
                }
            }
            HStack(spacing: 0) {
                ForEach(path?.shown ?? []) { level in
                    let next = level.number == path?.next?.number
                    ZStack {
                        Circle().fill(level.passed ? accent : Color(white: 0.17))
                        if next { Circle().strokeBorder(.white, lineWidth: 2) }
                        if level.passed {
                            Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(theme.kind == .stugan ? .black : theme.onAccent)
                        } else {
                            Text(level.number, format: .number).font(.app(11, .semibold))
                        }
                    }
                    .frame(width: 26, height: 26)
                    .help(level.topic)
                    .accessibilityLabel(level.passed ? Text("\(level.topic), klarad") : Text(verbatim: level.topic))
                    Capsule().fill(level.passed ? accent : Color(white: 0.2)).frame(height: 3).padding(.horizontal, 4)
                }
                if path?.shown.isEmpty == false {
                    Image(systemName: "flag.checkered").font(.system(size: 12))
                        .frame(width: 26, height: 26).background(Color(white: 0.17), in: Circle())
                } else {
                    Text("Gör en plan för kursen, så visas banan här.")
                        .font(.app(11)).foregroundStyle(.white.opacity(0.65))
                }
            }
            .frame(height: 26)
        }
        .padding(12)
        .background(Self.card, in: RoundedRectangle(cornerRadius: 14))
    }

    func tile(_ title: LocalizedStringKey, _ icon: String, height: CGFloat = 56, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 17, weight: .medium)).foregroundStyle(accent).frame(height: 20)
                Text(title).font(.app(11, .medium)).lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background(Self.card, in: RoundedRectangle(cornerRadius: 12))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func said(_ pose: MascotPose, _ text: String) -> some View {
        HStack(spacing: 12) {
            snow(pose, 52)
            Text(verbatim: text).font(.app(12, .medium)).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button("Stäng") { model.close() }.buttonStyle(NotchButton())
        }
        .padding(.top, geometry.top + 16)
        .padding(.horizontal, 16)
    }

    private var taskList: some View {
        @Bindable var model = model
        return found(title: model.tasks.count == 1 ? String(localized: "Jag hittade 1 uppgift")
                        : String(localized: "Jag hittade \(model.tasks.count) uppgifter"), save: model.saveTasks,
                     canSave: model.tasks.contains(where: \.picked)) {
            ForEach($model.tasks) { $task in
                check($task.wrappedValue.picked, $task.wrappedValue.title,
                      Swedish.string(task.due, .dateTime.weekday(.abbreviated).day().month(.abbreviated))
                      + (task.allDay ? "" : " \(Swedish.time(task.due))")) {
                    $task.wrappedValue.picked.toggle()
                }
            }
        } extra: {
            if !state.courses.isEmpty {
                Menu {
                    Button("Ingen") { model.course = nil }
                    ForEach(state.courses) { course in Button(course.name) { model.course = course.id } }
                } label: {
                    Text(verbatim: state.courses.first { $0.id == model.course }?.name ?? String(localized: "Ingen kurs"))
                        .font(.app(11, .medium))
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .environment(\.colorScheme, .dark)
            }
        }
    }

    private var courseList: some View {
        found(title: model.courses.count == 1 ? String(localized: "Jag hittade 1 kurs")
                  : String(localized: "Jag hittade \(model.courses.count) kurser"), save: model.saveCourses,
              canSave: !model.picked.isEmpty) {
            ForEach(model.courses) { course in
                check(model.picked.contains(course.id), course.name, course.code) {
                    model.picked.formSymmetricDifference([course.id])
                }
            }
        } extra: { EmptyView() }
    }

    private func found(title: String, save: @escaping () -> Void, canSave: Bool,
                       @ViewBuilder rows: () -> some View, @ViewBuilder extra: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                snow(.cheering, 40)
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: title).font(.app(14, .semibold))
                    Text("Bocka i dem som ska sparas").font(.app(11)).foregroundStyle(.white.opacity(0.65))
                }
            }
            ScrollView {
                VStack(spacing: 6) { rows() }
            }
            if model.mode == .tasks, let list = tickTickList {
                Text("Läggs även i TickTick-listan \(list).").font(.app(11)).foregroundStyle(accent).lineLimit(1)
            }
            HStack {
                extra()
                Spacer()
                Button("Avbryt") { model.close() }.buttonStyle(NotchButton())
                Button("Spara", action: save).buttonStyle(NotchButton(filled: true)).disabled(!canSave)
            }
            .padding(.bottom, 10)
        }
    }

    private func check(_ on: Bool, _ title: String, _ detail: String, toggle: @escaping () -> Void) -> some View {
        Button(action: toggle) {
            HStack(spacing: 10) {
                Image(systemName: on ? "checkmark.circle.fill" : "circle").foregroundStyle(accent)
                Text(verbatim: title).font(.app(12, .medium)).lineLimit(1)
                Spacer(minLength: 0)
                Text(verbatim: detail).font(.app(11)).foregroundStyle(.white.opacity(0.65))
            }
            .padding(.horizontal, 12)
            .frame(height: 30)
            .background(Self.card, in: RoundedRectangle(cornerRadius: 10))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func openMain(_ then: () -> Void) {
        then()
        model.close()
        model.openMain()
    }
}

/// Content comes into focus as it slides down out of the notch.
private struct Melt: ViewModifier {
    let amount: Double

    func body(content: Content) -> some View {
        content
            .opacity(1 - amount)
            .blur(radius: 8 * amount)
            .scaleEffect(1 - 0.08 * amount, anchor: .top)
            .offset(y: -10 * amount)
    }
}

struct NotchButton: ButtonStyle {
    var filled = false
    @Environment(\.isEnabled) private var enabled
    @Environment(\.theme) private var theme

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.app(11, .semibold))
            .padding(.horizontal, 12).frame(height: 26)
            .foregroundStyle(filled ? theme.onAccent : .white)
            .background(filled ? theme.accent : Color(white: 0.17), in: Capsule())
            .opacity(!enabled ? 0.4 : configuration.isPressed ? 0.7 : 1)
            .contentShape(Capsule())
    }
}

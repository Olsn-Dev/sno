import SwiftUI

/// The symbol and colour that tell where something comes from.
struct Emblem: Codable, Equatable, Sendable {
    var symbol: String
    var color: String

    /// The symbols in the asset catalog, in the order they are offered.
    static let symbols = ["pi", "flask", "dna", "atom", "telescope", "crystal",
                          "code", "robot", "gears", "blueprint", "stethoscope", "paw",
                          "sprout", "wheat", "fish", "column", "globe", "fossil",
                          "torch", "book", "languages", "chart", "scales", "government",
                          "brain", "rocket", "megaphone", "clapper", "theatre", "music",
                          "palette", "camera", "pen", "chef", "trophy", "statistics"]

    static let ownKey = "sno"
    static let tickTickKey = "ticktick"

    var tint: CalendarColor { CalendarColor(rawValue: color) ?? .snow }

    /// Words in a course name, and the symbol they point to. The first match wins.
    private static let words: [(String, [String])] = [
        ("statistics", ["statistik", "sannolik", "statistic", "probab"]),
        ("robot", ["regler", "robot", "automation", "styrteknik"]),
        ("gears", ["hållfast", "mekanik", "maskin", "konstruktion", "material", "tillverk", "mechanic", "strength", "solid", "manufact"]),
        ("atom", ["fysik", "termo", "kvant", "energi", "physics", "thermo", "quantum", "energy"]),
        ("code", ["program", "data", "kod", "mjukvar", "software", "comput"]),
        ("flask", ["kemi", "chemi"]),
        ("dna", ["biolog", "genetik"]),
        ("blueprint", ["arkitekt", "bygg", "ritteknik", "cad", "architect", "drawing"]),
        ("rocket", ["produktutveck", "innovation", "projekt", "entreprenör"]),
        ("pi", ["matemat", "analys", "algebra", "kalkyl", "geometri", "math", "calculus"]),
        ("chart", ["ekonomi", "management", "marknad", "ledarskap", "econom", "market", "leadership"]),
        ("scales", ["juridik", "rätt", "law"]),
        ("sprout", ["miljö", "hållbar", "ekologi", "environment", "sustainab", "ecolog"]),
        ("stethoscope", ["medicin", "vård", "anatomi", "medicine", "nursing", "anatomy"]),
        ("brain", ["psykolog", "kognit", "psycholog", "cognit"]),
        ("languages", ["engelska", "svenska", "språk", "kommunikation", "english", "swedish", "language", "communication"]),
        ("column", ["historia", "arkeolog", "history", "archaeolog"]),
    ]

    /// The same for the same name every time, so that nothing has to be saved until the student chooses.
    static func automatic(for name: String) -> Emblem {
        let name = name.lowercased()
        let sum = name.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) % 100_003 }
        let symbol = words.first { $0.1.contains(where: name.contains) }?.0 ?? symbols[sum % symbols.count]
        let colors: [CalendarColor] = [.ice, .aurora, .lingon, .sun, .heather, .midnight]
        return Emblem(symbol: symbol, color: colors[sum % colors.count].rawValue)
    }
}

extension AppState {
    func badge(key: String, name: String = "") -> Emblem {
        if let chosen = badges[key] { return chosen }
        return switch key {
        case Emblem.ownKey: Emblem(symbol: "book", color: CalendarColor.ice.rawValue)
        case Emblem.tickTickKey: Emblem(symbol: "trophy", color: CalendarColor.aurora.rawValue)
        default: .automatic(for: name)
        }
    }

    func badge(for course: Course) -> Emblem { badge(key: course.id, name: course.name) }

    /// A task's course, chosen or named like its TickTick list, and otherwise where it lives.
    func badge(for task: TaskItem) -> Emblem {
        let course = courses.first { $0.id == task.course }
            ?? courses.first { course in task.tag?.localizedCaseInsensitiveContains(course.name) == true }
        if let course { return badge(for: course) }
        return badge(key: task.remote == nil ? Emblem.ownKey : Emblem.tickTickKey)
    }
}

struct EmblemView: View {
    let badge: Emblem
    var size: CGFloat = 38
    @Environment(\.theme) private var theme

    var body: some View {
        Image("symbol-\(badge.symbol)")
            .resizable().scaledToFit()
            .foregroundStyle(badge.tint.text(in: theme))
            .padding(size * 0.17)
            .frame(width: size, height: size)
            .background(CalendarColor.Fill(color: badge.tint), in: Circle())
            .overlay(Circle().strokeBorder(Paint.line, lineWidth: 1.5))
            .accessibilityHidden(true)
    }
}

/// A badge that can be clicked to choose another symbol or colour.
struct EmblemButton: View {
    let key: String
    var name = ""
    var size: CGFloat = 38
    @Environment(AppState.self) private var state
    @State private var shown = false

    var body: some View {
        let badge = state.badge(key: key, name: name)
        Button { shown = true } label: { EmblemView(badge: badge, size: size) }
            .buttonStyle(.plain)
            .help("Byt symbol och färg")
            .accessibilityLabel("Byt symbol och färg")
            .popover(isPresented: $shown) {
                VStack(spacing: 12) {
                    HStack(spacing: 8) {
                        ForEach(CalendarColor.allCases, id: \.self) { color in
                            Button { state.badges[key] = Emblem(symbol: badge.symbol, color: color.rawValue) } label: {
                                Circle().fill(CalendarColor.Fill(color: color)).frame(width: 24, height: 24)
                                    .overlay(Circle().strokeBorder(color == badge.tint ? Paint.ink : .line,
                                                                   lineWidth: color == badge.tint ? 3 : 1))
                            }
                            .buttonStyle(.plain)
                            .help(color.name)
                            .accessibilityLabel(Text(verbatim: color.name))
                        }
                    }
                    Divider()
                    LazyVGrid(columns: Array(repeating: GridItem(.fixed(44), spacing: 8), count: 6), spacing: 8) {
                        ForEach(Emblem.symbols, id: \.self) { symbol in
                            Button { state.badges[key] = Emblem(symbol: symbol, color: badge.color) } label: {
                                EmblemView(badge: Emblem(symbol: symbol, color: badge.color), size: 44)
                                    .opacity(symbol == badge.symbol ? 1 : 0.75)
                                    .overlay(Circle().strokeBorder(Paint.ink, lineWidth: symbol == badge.symbol ? 3 : 0))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(Text(verbatim: symbol))
                        }
                    }
                }
                .padding(14)
            }
    }
}

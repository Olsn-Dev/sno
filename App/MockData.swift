import Foundation

/// Placeholder content for milestone 1. Each block is replaced by a real integration later.
enum MockData {
    /// A date `days` from today at the given time.
    static func at(_ days: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        let calendar = Swedish.calendar
        let day = calendar.date(byAdding: .day, value: days, to: calendar.startOfDay(for: .now))!
        return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day)!
    }

    /// Day counted from this week's Monday: 0 = Monday, 7 = next Monday.
    static func weekday(_ index: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        let day = Swedish.calendar.date(byAdding: .day, value: index, to: Swedish.week(of: .now)[0])!
        return Swedish.calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day)!
    }

    static let courses: [Course] = [
        Course(id: "demo:1TE661", name: "Hållfasthetslära", code: "1TE661", progress: 0.72, assignments: [
            Assignment(title: "Inlämning 3: balkböjning", due: at(0, 23, 59)),
            Assignment(title: "Inlämning 2: vridning", due: at(-9, 23, 59), status: .graded, grade: "G"),
        ], announcements: ["Extra räknestuga före tentan", "Formelbladet är uppdaterat"], grade: "4"),
        Course(id: "demo:1FA527", name: "Termodynamik", code: "1FA527", progress: 0.55, assignments: [
            Assignment(title: "Laborationsrapport värmepump", due: at(3, 17)),
            Assignment(title: "Quiz 4", due: at(-2, 23, 59), status: .submitted),
        ], announcements: ["Lab-grupperna är publicerade"], grade: "–"),
        Course(id: "demo:1RT490", name: "Reglerteknik", code: "1RT490", progress: 0.38, assignments: [
            Assignment(title: "Simuleringsuppgift PID", due: at(5, 23, 59)),
            Assignment(title: "Förberedelse lab 2", due: at(12, 8)),
        ], announcements: ["Föreläsning 9 flyttad till Ångström 101121"], grade: "–"),
        Course(id: "demo:1TE019", name: "Produktutveckling", code: "1TE019", progress: 0.86, assignments: [
            Assignment(title: "Konceptrapport", due: at(-1, 17), status: .submitted),
            Assignment(title: "Slutpresentation", due: at(9, 13)),
        ], announcements: ["Schema för slutpresentationer"], grade: "G"),
        Course(id: "demo:1MA016", name: "Flervariabelanalys", code: "1MA016", progress: 0.95, assignments: [
            Assignment(title: "Duggan, omtillfälle", due: at(1, 10), status: .graded, grade: "4"),
        ], announcements: ["Tentaresultat publicerade"], grade: "4"),
    ]

    static func tasks() -> [TaskItem] {
        [
            TaskItem(title: "Skicka in labbrapport till handledaren", due: at(-1, 14), tag: "Termodynamik", important: true),
            TaskItem(title: "Räkna tentauppgifter kapitel 7", due: at(0, 13), tag: "Hållfasthet"),
            TaskItem(title: "Läs föreläsningsanteckningar PID", due: at(0, 14, 45), tag: "Reglerteknik"),
            TaskItem(title: "Boka grupprum i Ångström", due: at(0, 16, 30), tag: "Projekt"),
            TaskItem(title: "Uppdatera Gantt-schemat", due: at(0, 9), tag: "Produktutv.", done: true, completedAt: .now),
            TaskItem(title: "Tvätta", due: at(0, 8), done: true, completedAt: .now),
            TaskItem(title: "Förbered presentationsbilder", due: at(1, 9, 30), tag: "Produktutv.", important: true),
            TaskItem(title: "Ansök om sommarjobb", due: at(1, 11)),
            TaskItem(title: "Handla mat", due: at(1, 15)),
            TaskItem(title: "Anmäl omtenta", due: at(3, 10), tag: "Studium"),
            TaskItem(title: "Lämna tillbaka böcker", due: at(4, 12), tag: "Carolina"),
        ]
    }

    static func events() -> [EventItem] {
        func event(_ title: String, _ location: String, _ day: Int, _ start: (Int, Int), _ end: (Int, Int),
                   _ source: EventSource = .timeEdit) -> EventItem {
            EventItem(title: title, location: location, start: weekday(day, start.0, start.1),
                      end: weekday(day, end.0, end.1), source: source)
        }
        return [
            event("Föreläsning Hållfasthet", "Ångström 101121", 0, (8, 15), (10, 0)),
            event("Lektion Reglerteknik", "Ångström 80127", 1, (10, 15), (12, 0)),
            event("Tandläkare", "Centrum", 1, (15, 0), (16, 0), .appleCalendar),
            event("Labb Termodynamik", "Ångström 4101", 2, (13, 15), (17, 0)),
            event("Projektmöte", "Grupprum 3", 2, (9, 0), (10, 0), .appleCalendar),
            event("Räkneövning", "Ångström 2001", 3, (10, 15), (12, 0)),
            event("Inlämning: quiz 4", "Studium", 3, (15, 0), (16, 0), .canvas),
            event("Seminarium Produktutv.", "Ångström 90101", 4, (9, 15), (11, 0)),
            event("Träning", "Campus1477", 4, (17, 0), (18, 30), .appleCalendar),
            event("Övningstenta", "Bergsbrunnagatan 15", 5, (10, 0), (12, 0)),
            event("Inlämning 3: balkböjning", "Studium", 5, (16, 0), (17, 0), .canvas),
            event("Föreläsning Termodynamik", "Ångström 101121", 7, (10, 15), (12, 0)),
            event("Lunch med projektgruppen", "Rullan", 7, (12, 0), (13, 0), .appleCalendar),
            event("Lektion Reglerteknik", "Ångström 80127", 8, (8, 15), (10, 0)),
            event("Inlämning: värmepumpsrapport", "Studium", 8, (16, 0), (17, 0), .canvas),
        ]
    }

    static func mails() -> [MailThread] {
        [
            MailThread(sender: "Karin Berg", subject: "Re: Labbrapport värmepump", messages: ["Hej! Rapporten ser bra ut. Två små kommentarer på felanalysen i avsnitt 4. Kan du lämna en ny version på måndag?"], date: at(0, 9, 12), unread: true, starred: true, school: true),
            MailThread(sender: "Erik Lund", subject: "Grupprum på måndag?", messages: ["Jag kan boka rum 3 kl. 13 om det passar dig."], date: at(0, 8, 18), unread: true, starred: true, school: true),
            MailThread(sender: "Studentkåren", subject: "Julöppet i kårhuset", messages: ["Välkommen på glögg och pepparkakor."], date: at(0, 7, 11), unread: true),
            MailThread(sender: "Maja Holm", subject: "Anteckningar från i fredags", messages: ["Här kommer mina anteckningar från föreläsningen."], date: at(0, 6, 32), unread: true, school: true),
            MailThread(sender: "Studieadministrationen", subject: "Tentaanmälan stänger snart", messages: ["Glöm inte att anmäla dig till januaritentorna."], date: at(-1, 16), school: true),
            MailThread(sender: "Oskar Ek", subject: "Skidresan", messages: ["Är du med i vecka 8?"], date: at(-2, 12)),
            MailThread(sender: "Biblioteket", subject: "Dina lån går ut", messages: ["Två böcker ska lämnas tillbaka på onsdag."], date: at(-3, 10), school: true),
        ]
    }

    static func services() -> [Service] {
        [
            Service(name: "Canvas (Studium)", subtitle: "Kurser, uppgifter och betyg", effect: "Hämtar deadlines och anslag", icon: "graduationcap", lastSynced: at(0, 7), health: 0.98),
            Service(name: "TimeEdit", subtitle: "Schema via ICS-länk", effect: "Lägger lektioner i kalendern", icon: "calendar.badge.clock", lastSynced: at(0, 6, 20), health: 0.91),
            Service(name: "Apple Kalender", subtitle: "Privata händelser", effect: "Läser och skapar händelser", icon: "calendar", lastSynced: at(0, 8, 20), health: 1),
            Service(name: "Gmail", subtitle: "E-post", effect: "Visar och skickar mejl", icon: "envelope", lastSynced: at(-1, 21), health: 0.87),
            Service(name: "TickTick", subtitle: "Att göra-listor", effect: "Synkar uppgifter åt båda håll", icon: "checklist", enabled: false, lastSynced: at(-6, 12), health: 0.4),
        ]
    }
}

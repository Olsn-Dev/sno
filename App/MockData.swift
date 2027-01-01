import Foundation

/// Placeholder content for milestone 1. Each block is replaced by a real integration later.
enum MockData {
    /// The demo content in the app's language.
    private static func t(_ swedish: String, _ english: String) -> String {
        AppLanguage.current == .english ? english : swedish
    }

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
        Course(id: "demo:1TE661", name: t("Hållfasthetslära", "Solid Mechanics"), code: "1TE661", progress: 0.72, assignments: [
            Assignment(title: t("Inlämning 3: balkböjning", "Assignment 3: beam bending"), due: at(0, 23, 59)),
            Assignment(title: t("Inlämning 2: vridning", "Assignment 2: torsion"), due: at(-9, 23, 59), status: .graded, grade: "G"),
        ], announcements: [t("Extra räknestuga före tentan", "Extra problem session before the exam"), t("Formelbladet är uppdaterat", "The formula sheet is updated")], grade: "4"),
        Course(id: "demo:1FA527", name: t("Termodynamik", "Thermodynamics"), code: "1FA527", progress: 0.55, assignments: [
            Assignment(title: t("Laborationsrapport värmepump", "Lab report: heat pump"), due: at(3, 17)),
            Assignment(title: "Quiz 4", due: at(-2, 23, 59), status: .submitted),
        ], announcements: [t("Lab-grupperna är publicerade", "The lab groups are published")], grade: "–"),
        Course(id: "demo:1RT490", name: t("Reglerteknik", "Control Engineering"), code: "1RT490", progress: 0.38, assignments: [
            Assignment(title: t("Simuleringsuppgift PID", "PID simulation task"), due: at(5, 23, 59)),
            Assignment(title: t("Förberedelse lab 2", "Preparation for lab 2"), due: at(12, 8)),
        ], announcements: [t("Föreläsning 9 flyttad till Ångström 101121", "Lecture 9 moved to Ångström 101121")], grade: "–"),
        Course(id: "demo:1TE019", name: t("Produktutveckling", "Product Development"), code: "1TE019", progress: 0.86, assignments: [
            Assignment(title: t("Konceptrapport", "Concept report"), due: at(-1, 17), status: .submitted),
            Assignment(title: t("Slutpresentation", "Final presentation"), due: at(9, 13)),
        ], announcements: [t("Schema för slutpresentationer", "Schedule for the final presentations")], grade: "G"),
        Course(id: "demo:1MA016", name: t("Flervariabelanalys", "Multivariable Calculus"), code: "1MA016", progress: 0.95, assignments: [
            Assignment(title: t("Duggan, omtillfälle", "Quiz, second sitting"), due: at(1, 10), status: .graded, grade: "4"),
        ], announcements: [t("Tentaresultat publicerade", "Exam results published")], grade: "4"),
    ]

    static func tasks() -> [TaskItem] {
        [
            TaskItem(title: t("Skicka in labbrapport till handledaren", "Send the lab report to the supervisor"), due: at(-1, 14), tag: t("Termodynamik", "Thermodynamics"), important: true),
            TaskItem(title: t("Räkna tentauppgifter kapitel 7", "Solve exam problems, chapter 7"), due: at(0, 13), tag: t("Hållfasthet", "Mechanics")),
            TaskItem(title: t("Läs föreläsningsanteckningar PID", "Read the lecture notes on PID"), due: at(0, 14, 45), tag: t("Reglerteknik", "Control Engineering")),
            TaskItem(title: t("Boka grupprum i Ångström", "Book a group room"), due: at(0, 16, 30), tag: t("Projekt", "Project")),
            TaskItem(title: t("Uppdatera Gantt-schemat", "Update the Gantt chart"), due: at(0, 9), tag: t("Produktutv.", "Product dev."), done: true, completedAt: .now),
            TaskItem(title: t("Tvätta", "Do the laundry"), due: at(0, 8), done: true, completedAt: .now),
            TaskItem(title: t("Förbered presentationsbilder", "Prepare the slides"), due: at(1, 9, 30), tag: t("Produktutv.", "Product dev."), important: true),
            TaskItem(title: t("Ansök om sommarjobb", "Apply for summer jobs"), due: at(1, 11)),
            TaskItem(title: t("Handla mat", "Buy groceries"), due: at(1, 15)),
            TaskItem(title: t("Anmäl omtenta", "Register for the resit"), due: at(3, 10), tag: t("Studium", "Course site")),
            TaskItem(title: t("Lämna tillbaka böcker", "Return library books"), due: at(4, 12), tag: "Carolina"),
        ]
    }

    static func events() -> [EventItem] {
        func event(_ title: String, _ location: String, _ day: Int, _ start: (Int, Int), _ end: (Int, Int),
                   _ source: EventSource = .timeEdit) -> EventItem {
            EventItem(title: title, location: location, start: weekday(day, start.0, start.1),
                      end: weekday(day, end.0, end.1), source: source)
        }
        return [
            event(t("Föreläsning Hållfasthet", "Lecture: Solid Mechanics"), "Ångström 101121", 0, (8, 15), (10, 0)),
            event(t("Lektion Reglerteknik", "Class: Control Engineering"), "Ångström 80127", 1, (10, 15), (12, 0)),
            event(t("Tandläkare", "Dentist"), t("Centrum", "Town centre"), 1, (15, 0), (16, 0), .appleCalendar),
            event(t("Labb Termodynamik", "Lab: Thermodynamics"), "Ångström 4101", 2, (13, 15), (17, 0)),
            event(t("Projektmöte", "Project meeting"), t("Grupprum 3", "Group room 3"), 2, (9, 0), (10, 0), .appleCalendar),
            event(t("Räkneövning", "Exercise class"), "Ångström 2001", 3, (10, 15), (12, 0)),
            event(t("Inlämning: quiz 4", "Hand-in: quiz 4"), t("Studium", "Course site"), 3, (15, 0), (16, 0), .campus),
            event(t("Seminarium Produktutv.", "Seminar: Product dev."), "Ångström 90101", 4, (9, 15), (11, 0)),
            event(t("Träning", "Workout"), "Campus1477", 4, (17, 0), (18, 30), .appleCalendar),
            event(t("Övningstenta", "Mock exam"), "Bergsbrunnagatan 15", 5, (10, 0), (12, 0)),
            event(t("Inlämning 3: balkböjning", "Assignment 3: beam bending"), t("Studium", "Course site"), 5, (16, 0), (17, 0), .campus),
            event(t("Föreläsning Termodynamik", "Lecture: Thermodynamics"), "Ångström 101121", 7, (10, 15), (12, 0)),
            event(t("Lunch med projektgruppen", "Lunch with the project group"), "Rullan", 7, (12, 0), (13, 0), .appleCalendar),
            event(t("Lektion Reglerteknik", "Class: Control Engineering"), "Ångström 80127", 8, (8, 15), (10, 0)),
            event(t("Inlämning: värmepumpsrapport", "Hand-in: heat pump report"), t("Studium", "Course site"), 8, (16, 0), (17, 0), .campus),
        ]
    }

    static func mails() -> [MailThread] {
        [
            MailThread(sender: "Karin Berg", subject: t("Re: Labbrapport värmepump", "Re: Heat pump lab report"), messages: [t("Hej! Rapporten ser bra ut. Två små kommentarer på felanalysen i avsnitt 4. Kan du lämna en ny version på måndag?", "Hi! The report looks good. Two small comments on the error analysis in section 4. Can you hand in a new version on Monday?")], date: at(0, 9, 12), unread: true, starred: true, school: true),
            MailThread(sender: "Erik Lund", subject: t("Grupprum på måndag?", "Group room on Monday?"), messages: [t("Jag kan boka rum 3 kl. 13 om det passar dig.", "I can book room 3 at 13:00 if that suits you.")], date: at(0, 8, 18), unread: true, starred: true, school: true),
            MailThread(sender: t("Studentkåren", "Student union"), subject: t("Julöppet i kårhuset", "Holiday open house"), messages: [t("Välkommen på glögg och pepparkakor.", "Join us for mulled wine and gingerbread.")], date: at(0, 7, 11), unread: true),
            MailThread(sender: "Maja Holm", subject: t("Anteckningar från i fredags", "Notes from last Friday"), messages: [t("Här kommer mina anteckningar från föreläsningen.", "Here are my notes from the lecture.")], date: at(0, 6, 32), unread: true, school: true),
            MailThread(sender: t("Studieadministrationen", "Student office"), subject: t("Tentaanmälan stänger snart", "Exam registration closes soon"), messages: [t("Glöm inte att anmäla dig till januaritentorna.", "Remember to register for the January exams.")], date: at(-1, 16), school: true),
            MailThread(sender: "Oskar Ek", subject: t("Skidresan", "The ski trip"), messages: [t("Är du med i vecka 8?", "Are you in for week 8?")], date: at(-2, 12)),
            MailThread(sender: t("Biblioteket", "Library"), subject: t("Dina lån går ut", "Your loans are due"), messages: [t("Två böcker ska lämnas tillbaka på onsdag.", "Two books are to be returned on Wednesday.")], date: at(-3, 10), school: true),
        ]
    }
}

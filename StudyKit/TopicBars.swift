import SwiftUI

/// A labelled bar: how often something has come up, or how well it goes.
struct LabelledBar: View {
    let label: LocalizedStringKey
    /// Nil when there is too little to say anything.
    let value: Double?
    let detail: Text
    var color = Paint.accent

    var body: some View {
        HStack(spacing: 10) {
            Text(label).font(.app(11)).foregroundStyle(Paint.muted).frame(width: 90, alignment: .leading)
            GeometryReader { space in
                ZStack(alignment: .leading) {
                    Capsule().fill(Paint.ink.opacity(0.1))
                    if let value, value > 0 {
                        Capsule().fill(color).frame(width: max(10, space.size.width * min(1, value)))
                    }
                }
            }
            .frame(height: 10)
            detail.font(.app(11, .medium)).frame(width: 110, alignment: .trailing)
        }
        .accessibilityElement(children: .combine)
    }
}

/// One topic of a course: how often the old exams ask about it, and how it goes for the student.
struct TopicBars: View {
    let name: String
    /// Nil when no exam has been analysed.
    let onExams: (count: Int, of: Int)?
    let mastery: Double?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: name).font(.app(12, .medium))
            if let onExams {
                LabelledBar(label: "På tentorna", value: Double(onExams.count) / Double(max(1, onExams.of)),
                            detail: Text("I \(onExams.count) av \(onExams.of) tentor"))
            }
            LabelledBar(label: "Din nivå", value: mastery,
                        detail: mastery.map { Text($0, format: .percent.precision(.fractionLength(0))) } ?? Text("För lite underlag"),
                        color: Paint.strong)
        }
    }
}

import Foundation
import Testing
@testable import Sno

@Suite struct TutorTests {
    private let a = UUID()
    private func page(_ number: Int, _ text: String) -> MaterialPage {
        MaterialPage(documentID: a, title: "F5", number: number, text: text)
    }

    @Test func aQuoteMatchesDespiteLostSpacesAndLineBreaks() throws {
        let text = "Inledning\nFörUppgift2och3ska fullständiga lös-\nningar lämnas in."
        let range = try #require(QuoteMatcher.range(of: "För Uppgift 2 och 3 ska fullständiga lösningar", in: text))
        let found = (text as NSString).substring(with: range)
        #expect(found.hasPrefix("FörUppgift2"))
        #expect(found.hasSuffix("ningar"))
    }

    @Test func aQuoteThatIsNotThereIsRejected() {
        let text = "Trycket är 800 kPa vid inloppet."
        #expect(QuoteMatcher.range(of: "Trycket är 900 kPa", in: text) == nil)
        // Too short to prove anything.
        #expect(QuoteMatcher.range(of: "800", in: text) == nil)
    }

    @Test func onlyCitationsFoundOnTheirPageAreKept() {
        let pages = [page(1, "Skjuvspänningen är störst i neutrallagret."), page(2, "Vridning av axlar.")]
        let reply = #"""
        I neutrallagret.
        $$\tau = \frac{VQ}{It}$$
        ===
        {"found": true, "citations": [
          {"doc": 1, "page": 1, "quote": "störst i neutrallagret"},
          {"doc": 1, "page": 2, "quote": "störst i neutrallagret"},
          {"doc": 3, "page": 1, "quote": "störst i neutrallagret"}]}
        """#
        let answer = Tutor.answer(from: reply, pages: pages, documents: [a])
        #expect(answer.citations.map(\.page) == [1])
        #expect(answer.rejected == 2)
        #expect(answer.text.contains(#"\frac{VQ}{It}"#))
        #expect(answer.found)
    }

    @Test func aReplyInTheWrongFormatHasNoSources() {
        let answer = Tutor.answer(from: "Bara text", pages: [], documents: [])
        #expect(answer.text == "Bara text")
        #expect(answer.citations.isEmpty)
    }

    @Test func aLargeCourseSendsTheMatchingPagesWithinTheLimit() {
        let filler = String(repeating: "allmän text ", count: 900)
        let pages = (1...6).map { page($0, filler + ($0 == 4 ? " vridmoment vridmoment" : "")) }
        let selection = Tutor.selection(from: pages, for: "Vad är vridmomentet?")
        #expect(selection.text.map(\.number) == [4])
        #expect(selection.images.map(\.number) == [4])
        #expect(selection.text.reduce(0) { $0 + $1.text.count } <= Tutor.textLimit)
    }

    @Test func aRareWordOutweighsCommonOnes() {
        let filler = String(repeating: "vad och för ", count: 20)
        let pages = [page(1, filler), page(2, "verkningsgrad"), page(3, filler)]
        let ranked = Tutor.ranked(pages, for: "Vad är verkningsgraden för och med turbinen?")
        #expect(ranked.first?.number == 2)
    }

    @Test func aChangedSignIsNotTheSameQuote() {
        let text = "Temperaturen är −5 °C ute."
        #expect(QuoteMatcher.range(of: "är -5 °C ute", in: text) != nil)
        #expect(QuoteMatcher.range(of: "är 5 °C ute", in: text) == nil)
    }

    @Test func aSmallCourseSendsEverythingAndAtMostTwoImages() {
        let pages = (1...3).map { page($0, "entalpi") }
        let selection = Tutor.selection(from: pages, for: "entalpi")
        #expect(selection.text.count == 3)
        #expect(selection.images.count == Tutor.imageLimit)
    }

    @Test func imagesAreSentAsPartOfOneUserMessage() throws {
        let line = try ClaudeCLI.message([.text("hej"), .jpeg(Data([1, 2, 3]))])
        #expect(line.last == 0x0A)
        let object = try #require(try JSONSerialization.jsonObject(with: line) as? [String: Any])
        let content = try #require((object["message"] as? [String: Any])?["content"] as? [[String: Any]])
        #expect(content.map { $0["type"] as? String } == ["text", "image"])
    }

    @Test func extraSearchWordsOnlyCountWhenNothingElseMatches() {
        let id = UUID()
        let filler = String(repeating: "x ", count: 3000)
        let pages = ["inget", "entalpi " + filler, "enthalpy " + filler, "annat " + filler].enumerated().map {
            MaterialPage(documentID: id, title: "", number: $0.offset + 1, text: $0.element)
        }
        let selection = Tutor.selection(from: pages, for: "entalpi", extra: "enthalpy annat")
        #expect(selection.images.map(\.number) == [2])
        #expect(Tutor.selection(from: pages, for: "okänt", extra: "enthalpy").images.map(\.number) == [3])
    }

    @Test func onlyRealExamPagesReadLikeExams() {
        #expect(MaterialKind.readsLikeExam("Uppsala universitet\nTentamen i mekanik 2025-03-14"))
        #expect(!MaterialKind.readsLikeExam("Lösningsförslag till tentamen 2025-03-14"))
        #expect(!MaterialKind.readsLikeExam("Kapitel 4. Böjning av balkar."))
    }

    @Test func plainExponentsInTextAreRaised() {
        #expect(AnswerPart.split("W = b·h^2/6 och 10^-3") == [.text("W = b·h²/6 och 10⁻³")])
    }

    @Test func formulasAreParsed() throws {
        let power = try #require(MathMarkup.parse(#"\dot{W} = \frac{1}{2} \rho v^3 \pi r^2 \eta"#))
        #expect(power.linear.contains("1/2"))
        #expect(power.linear.contains("v^3"))
        #expect(power.linear.hasPrefix("W\u{0307} ="))
        #expect(MathMarkup.parse(#"P_2 - P_1 = (\rho_3 - \rho_1) g b"#)?.linear == "P_2 − P_1 = (ρ_3 − ρ_1)gb")
        #expect(MathMarkup.parse(#"v = \sqrt{2 g h}"#) != nil)
    }

    @Test func unsupportedOrBrokenFormulasAreNotGuessed() {
        for source in [#"\begin{aligned} a \end{aligned}"#, #"\frac{1}"#, "x^", "a }", #"\unknown x"#] {
            #expect(MathMarkup.parse(source) == nil, "\(source)")
        }
    }

    @Test func anAnswerIsSplitIntoTextAndFormulas() {
        let parts = AnswerPart.split(#"Effekten med $\eta$ är:"# + "\n$$W = 1$$\nKlart.")
        #expect(parts == [.text("Effekten med η är:"), .formula("W = 1"), .text("Klart.")])
    }

    @Test func cubeRootsAndOpenBracketsAreRead() throws {
        let shaft = try #require(MathMarkup.parse(#"d = \sqrt[3]{\frac{16 M}{\pi \tau}}"#))
        #expect(shaft.linear.contains("3√"))
        #expect(!shaft.linear.contains("["))
        #expect(MathMarkup.parse(#"\left. x \right|"#)?.linear == "x|")
    }

    @Test func brokenSourcesShowOnlyTheAnswer() {
        let reply = "Svar.\n===\n" + #"{"found": true, "citations": [{"quote": "C:\Ek"}]}"#
        let answer = Tutor.answer(from: reply, pages: [], documents: [])
        #expect(answer.text == "Svar.")
        #expect(answer.citations.isEmpty)
    }

    @Test func aMissingAnswerIsReported() {
        let answer = Tutor.answer(from: "Nej.\n===\n{\"found\": false, \"citations\": []}", pages: [], documents: [])
        #expect(!answer.found)
        #expect(answer.text == "Nej.")
    }
}

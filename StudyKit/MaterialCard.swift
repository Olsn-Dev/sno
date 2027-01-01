import SwiftUI
import UniformTypeIdentifiers

/// The course's uploaded PDFs.
struct MaterialCard: View {
    let courseKey: String
    @State private var browsing = false
    @Environment(AppState.self) private var state
    @Environment(StudyStore.self) private var store: StudyStore?
    @State private var picking = false
    @State private var pickedKind = MaterialKind.other
    @State private var importing = false
    @State private var problems: [String] = []
    @State private var reading: StudyDocument?
    @State private var deleting: StudyDocument?
    /// The headings that are folded, as their names with commas between.
    @AppStorage("foldedMaterial") private var folded = ""

    private func isFolded(_ kind: MaterialKind) -> Bool { folded.split(separator: ",").contains(Substring("\(kind)")) }

    private func fold(_ kind: MaterialKind, _ fold: Bool) {
        var names = folded.split(separator: ",").map(String.init).filter { $0 != "\(kind)" }
        if fold { names.append("\(kind)") }
        folded = names.joined(separator: ",")
    }

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Kursmaterial").font(.app(20, .medium))
                    Spacer()
                    if CampusFilesSheet.available, store != nil, state.campus != nil, courseKey.hasPrefix("campus:") {
                        PillButton(title: "Hämta från kursplattformen", icon: "arrow.down.circle") { browsing = true }
                    }
                }
                content
                ForEach(problems, id: \.self) { problem in
                    Label(problem, systemImage: "exclamationmark.triangle")
                        .font(.app(12)).foregroundStyle(Paint.warning)
                }
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            let pdfs = urls.filter { $0.pathExtension.lowercased() == "pdf" }
            add(pdfs, as: nil)
            return !pdfs.isEmpty
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.pdf], allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { add(urls, as: pickedKind) }
        }
        .sheet(isPresented: $browsing) {
            if let store { CampusFilesSheet(courseKey: courseKey, store: store).environment(state) }
        }
        .sheet(item: $reading) { document in
            PageTextSheet(document: document, pages: store?.pages(of: document.id) ?? [])
        }
        .confirmationDialog("Ta bort filen?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                            presenting: deleting) { document in
            Button("Ta bort", role: .destructive) { store?.delete(document.id) }
        }
    }

    @ViewBuilder private var content: some View {
        if let store {
            let documents = store.documents(for: courseKey)
            if importing {
                MascotEmpty(pose: .thinking, text: "Läser in …")
            } else if documents.isEmpty {
                MascotEmpty(pose: .reading, text: "Inga filer än. Dra hit en PDF eller välj plustecknet vid en rubrik.", size: 84)
            }
            ForEach(MaterialKind.allCases, id: \.self) { kind in
                let filed = documents.filter { $0.kind == kind }
                HStack {
                    Button { withAnimation(.snappy) { fold(kind, !isFolded(kind)) } } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold))
                                .rotationEffect(.degrees(isFolded(kind) ? 0 : 90))
                            Text(kind.title).font(.app(13, .semibold))
                            if isFolded(kind), !filed.isEmpty { Badge(count: filed.count) }
                        }
                        .frame(height: 28)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityValue(isFolded(kind) ? Text("Hopfälld") : Text("Utfälld"))
                    Spacer()
                    CircleButton(icon: "plus", label: addLabel(kind), size: 28) {
                        fold(kind, false)
                        pickedKind = kind
                        picking = true
                    }
                }
                .padding(.top, 6)
                if !isFolded(kind) {
                    ForEach(filed) { row($0) }
                    if kind == .book { BookText(courseKey: courseKey, store: store) }
                }
            }
        } else {
            MascotEmpty(pose: .surprised, text: "Studiedatabasen kunde inte öppnas.")
        }
    }

    private func row(_ document: StudyDocument) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "doc.text")
                .frame(width: 34, height: 34)
                .background(Paint.surface, in: RoundedRectangle(cornerRadius: 11))
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: document.title).font(.app(13, .medium)).lineLimit(1)
                Text("Sidor: \(document.pageCount)").font(.app(11)).foregroundStyle(Paint.muted)
                if document.awaitsImageText {
                    Text("Läser text i bilder, sidor kvar: \(document.pagesWithoutText)")
                        .font(.app(11)).foregroundStyle(Paint.muted)
                } else if document.pagesWithoutText > 0 {
                    Text("Sidor utan läsbar text: \(document.pagesWithoutText)")
                        .font(.app(11)).foregroundStyle(Paint.warning)
                }
            }
            Spacer()
            Menu {
                ForEach(MaterialKind.allCases.filter { $0 != document.kind }, id: \.self) { kind in
                    Button { store?.setKind(kind, of: document.id) } label: { Text(kind.title) }
                }
            } label: {
                Image(systemName: "folder")
                    .font(.system(size: 11, weight: .medium))
                    .frame(width: 30, height: 30)
                    .background(Paint.surface.opacity(0.8), in: Circle())
                    .overlay(Circle().strokeBorder(Paint.line))
                    .contentShape(Circle())
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("Flytta till en annan rubrik")
            .accessibilityLabel("Flytta till en annan rubrik")
            CircleButton(icon: "text.magnifyingglass", label: "Visa texten", size: 30) { reading = document }
            CircleButton(icon: "trash", label: "Ta bort filen", size: 30) { deleting = document }
        }
        .padding(12)
        .background(Paint.inset, in: RoundedRectangle(cornerRadius: 17))
    }

    private func addLabel(_ kind: MaterialKind) -> LocalizedStringKey {
        switch kind {
        case .exam: "Lägg till gamla tentor"
        case .book: "Lägg till kursbok (PDF)"
        case .notes: "Lägg till anteckningar"
        case .other: "Lägg till övrigt material"
        }
    }

    private func add(_ urls: [URL], as kind: MaterialKind?) {
        guard let store, !urls.isEmpty, !importing else { return }
        importing = true
        problems = []
        Task {
            for url in urls {
                do {
                    try await store.add(pdfAt: url, courseKey: courseKey, kind: kind)
                } catch {
                    problems.append(Self.describe(error, url.lastPathComponent))
                }
            }
            importing = false
        }
    }

    static func describe(_ error: Error, _ name: String) -> String {
        switch error as? ImportError {
        case .alreadyAdded: String(localized: "\(name) finns redan i kursen.")
        case .locked: String(localized: "\(name) är lösenordsskyddad.")
        case .notSaved: String(localized: "\(name) kunde inte sparas.")
        case .unreadable, nil: String(localized: "\(name) kunde inte läsas som PDF.")
        }
    }
}

/// Shows exactly what Snø read from each page, which is what Snø will be able to quote.
private struct PageTextSheet: View {
    let document: StudyDocument
    let pages: [String]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(verbatim: document.title).font(.app(18, .medium)).lineLimit(1)
                Spacer()
                PillButton(title: "Stäng", style: .dark) { dismiss() }
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    ForEach(pages.indices, id: \.self) { index in
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Sida \(index + 1)").font(.app(11, .bold)).foregroundStyle(Paint.muted)
                            if pages[index].isEmpty {
                                Text("Ingen läsbar text på sidan.").font(.app(12)).foregroundStyle(Paint.warning)
                            } else {
                                Text(verbatim: pages[index]).font(.app(12)).textSelection(.enabled)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(Paint.inset, in: RoundedRectangle(cornerRadius: 14))
                    }
                }
            }
        }
        .padding(20)
        .frame(width: 640, height: 560)
        .foregroundStyle(Paint.ink)
        .background(Paint.panel)
    }
}

/// The course book by name, and its table of contents as pasted text. No file needed.
private struct BookText: View {
    let courseKey: String
    let store: StudyStore

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            TextField("Bokens namn, författare och upplaga", text: field(\.bookName))
                .snoField()
            if !store.study(courseKey).bookName.isEmpty || !store.study(courseKey).bookContents.isEmpty {
                TextField("Klistra in innehållsförteckningen för sidnummer (valfritt)", text: field(\.bookContents), axis: .vertical)
                    .snoField()
                    .lineLimit(2...6)
            }
        }
        .font(.app(12))
    }

    private func field(_ path: WritableKeyPath<CourseStudy, String>) -> Binding<String> {
        Binding(get: { store.study(courseKey)[keyPath: path] },
                set: { value in store.update(courseKey) { $0[keyPath: path] = value } })
    }
}

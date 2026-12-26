import SwiftUI
import UniformTypeIdentifiers

/// Paste or choose a picture.
struct ImagePickRow: View {
    var reading = false
    let read: (Data?) -> Void
    @State private var choosing = false

    var body: some View {
        HStack {
            PillButton(title: "Klistra in", icon: "doc.on.clipboard", style: .dark, action: paste)
            PillButton(title: "Välj bild …", icon: "photo") { choosing = true }
            if reading { ProgressView().controlSize(.small) }
        }
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.image]) { result in
            guard let url = try? result.get() else { return }
            read(try? Data(contentsOf: url))
        }
    }

    private func paste() {
        let board = NSPasteboard.general
        // A screenshot is a picture on the clipboard, a copied file is its address.
        let file = (board.readObjects(forClasses: [NSURL.self]) as? [URL])?.first(where: \.isFileURL)
        read(board.data(forType: .png) ?? board.data(forType: .tiff) ?? file.flatMap { try? Data(contentsOf: $0) })
    }
}

extension View {
    /// A picture can also be dragged in.
    func imageDrop(_ read: @escaping (Data?) -> Void) -> some View {
        dropDestination(for: Data.self) { items, _ in
            read(items.first)
            return true
        }
    }
}

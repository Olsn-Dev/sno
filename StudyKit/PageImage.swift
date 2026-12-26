import AppKit
import PDFKit

enum PageImage {
    /// A page as JPEG, small enough to be cheap to send and large enough to read indices.
    static func jpeg(of file: URL, page number: Int,
                     within size: NSSize = NSSize(width: 1000, height: 1400)) -> Data? {
        guard let page = PDFDocument(url: file)?.page(at: number - 1) else { return nil }
        let image = page.thumbnail(of: size, for: .mediaBox)
        guard let tiff = image.tiffRepresentation, let bitmap = NSBitmapImageRep(data: tiff) else { return nil }
        return bitmap.representation(using: .jpeg, properties: [.compressionFactor: 0.75])
    }

    /// The page with the quoted passage marked. The stored file is not changed.
    static func highlighted(of file: URL, page number: Int, quote: String) -> NSImage? {
        guard let page = PDFDocument(url: file)?.page(at: number - 1) else { return nil }
        if let text = page.string, let range = QuoteMatcher.range(of: quote, in: text),
           let selection = page.selection(for: range) {
            for line in selection.selectionsByLine() {
                let mark = PDFAnnotation(bounds: line.bounds(for: page), forType: .highlight, withProperties: nil)
                mark.color = NSColor.systemYellow.withAlphaComponent(0.5)
                page.addAnnotation(mark)
            }
        }
        return page.thumbnail(of: NSSize(width: 1200, height: 1700), for: .mediaBox)
    }
}

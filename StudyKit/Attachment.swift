import AppKit
import ImageIO
import PDFKit

/// A photo or PDF of a solution, turned into images that are cheap to send.
enum SolutionImages {
    static let limit = 6

    /// Whether some of the attached pages and photos do not fit.
    static func exceedsLimit(_ files: [URL]) -> Bool {
        files.reduce(0) { sum, file in
            sum + (file.pathExtension.lowercased() == "pdf" ? PDFDocument(url: file)?.pageCount ?? 0 : 1)
        } > limit
    }

    /// Photos are redrawn upright and smaller, which also leaves out their location and other metadata.
    static func jpegs(from file: URL, maxPages: Int = limit) -> [Data] {
        if file.pathExtension.lowercased() == "pdf" {
            let count = min(PDFDocument(url: file)?.pageCount ?? 0, maxPages)
            return (0..<count).compactMap { PageImage.jpeg(of: file, page: $0 + 1) }
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 1600,
        ]
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              let data = NSBitmapImageRep(cgImage: image).representation(using: .jpeg, properties: [.compressionFactor: 0.75])
        else { return [] }
        return [data]
    }
}

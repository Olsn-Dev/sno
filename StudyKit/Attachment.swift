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
        return CGImageSourceCreateWithURL(file as CFURL, nil).flatMap(jpeg).map { [$0] } ?? []
    }

    static func jpeg(of picture: Data) -> Data? {
        CGImageSourceCreateWithData(picture as CFData, nil).flatMap(jpeg)
    }

    private static func jpeg(_ source: CGImageSource) -> Data? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 1600,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return NSBitmapImageRep(cgImage: image).representation(using: .jpeg, properties: [.compressionFactor: 0.75])
    }
}

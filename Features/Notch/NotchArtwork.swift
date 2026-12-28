import AppKit

/// The colours of the cover, which the bars take, as on an iPhone.
enum NotchArtwork {
    struct Tint: Equatable, Sendable {
        let hue: Double, saturation: Double, brightness: Double
    }

    /// The two strongest colours, lifted so that they show on black. A grey cover gives white.
    static func tints(of image: CGImage) -> [Tint] {
        let side = 32
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let drawn = pixels.withUnsafeMutableBytes { bytes in
            guard let context = CGContext(data: bytes.baseAddress, width: side, height: side, bitsPerComponent: 8,
                                          bytesPerRow: side * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard drawn else { return [] }
        // Twelve slices of the colour wheel, weighed by how colourful and light their pixels are.
        var weight = [Double](repeating: 0, count: 12)
        var red = weight, green = weight, blue = weight
        for i in stride(from: 0, to: pixels.count, by: 4) {
            let r = Double(pixels[i]) / 255, g = Double(pixels[i + 1]) / 255, b = Double(pixels[i + 2]) / 255
            let (hue, saturation, brightness) = hsb(r, g, b)
            guard saturation > 0.2, brightness > 0.15 else { continue }
            let slice = min(11, Int(hue * 12))
            let share = saturation * saturation * brightness
            weight[slice] += share
            red[slice] += r * share
            green[slice] += g * share
            blue[slice] += b * share
        }
        let ranked = weight.indices.sorted { weight[$0] > weight[$1] }
        // A few stray pixels do not make a cover colourful.
        guard let first = ranked.first, weight[first] > Double(side * side) * 0.01 else {
            return [Tint(hue: 0, saturation: 0, brightness: 0.92)]
        }
        return ranked.prefix(2).filter { weight[$0] > weight[first] * 0.25 }.map { slice in
            let (hue, saturation, brightness) = hsb(red[slice] / weight[slice], green[slice] / weight[slice],
                                                    blue[slice] / weight[slice])
            return Tint(hue: hue, saturation: min(saturation, 0.75), brightness: max(brightness, 0.92))
        }
    }

    private static func hsb(_ r: Double, _ g: Double, _ b: Double) -> (Double, Double, Double) {
        let high = max(r, g, b), low = min(r, g, b), span = high - low
        guard span > 0 else { return (0, 0, high) }
        let turn = high == r ? (g - b) / span : high == g ? (b - r) / span + 2 : (r - g) / span + 4
        return ((turn / 6 + 1).truncatingRemainder(dividingBy: 1), span / high, high)
    }

    /// The cover of what plays now. macOS asks once before Snø may ask the player.
    static func load(_ player: NotchMusic.Player) async -> [Tint] {
        await Task.detached { () -> [Tint] in
            var data: Data?
            switch player {
            case .spotify:
                // Spotify only gives the address of the picture, at its own picture server.
                let address = script("tell application id \"\(player.rawValue)\" to get artwork url of current track")
                if let url = address.flatMap(URL.init(string:)), url.scheme == "https" {
                    data = try? await URLSession.shared.data(from: url).0
                }
            case .music:
                let file = FileManager.default.temporaryDirectory.appending(path: "sno-cover-\(UUID().uuidString)")
                defer { try? FileManager.default.removeItem(at: file) }
                _ = script("""
                tell application id "\(player.rawValue)" to set cover to raw data of artwork 1 of current track
                set target to open for access POSIX file "\(file.path)" with write permission
                write cover to target
                close access target
                """)
                data = try? Data(contentsOf: file)
            }
            guard let data, let image = NSImage(data: data)?.cgImage(forProposedRect: nil, context: nil, hints: nil)
            else { return [] }
            return tints(of: image)
        }.value
    }

    private static func script(_ source: String) -> String? {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/osascript")
        process.arguments = ["-e", source]
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return nil }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { return nil }
        return String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

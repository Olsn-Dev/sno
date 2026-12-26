// Renders the launch video: 1920x1080, 30 fps, with music and sounds made here, so nobody else holds rights to them. Screens are the app's own, with made-up demo data.
// --teaser makes the short cut for social media.
// Usage: swift scripts/launch_video.swift <folder of English screenshots> <out.mp4> [--voice narration.wav] [--teaser]
//        swift scripts/launch_video.swift <folder> <out folder> --stills 4,15,...
// The screenshot folder holds nysno/ (light) and polarnatt/ (dark) captures.
import AppKit
import AVFoundation
import CoreImage

let args = CommandLine.arguments
let shots = args[1], output = args[2]
let W = 1920.0, H = 1080.0, fps = 30.0

func rgb(_ hex: Int, _ a: Double = 1) -> NSColor {
    NSColor(srgbRed: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255, alpha: a)
}
let navy = 0x0E1530, navy2 = 0x1F2C55, ink = 0x1A2340, snow = 0xF2F6FF, ice = 0x98C3EC, pale = 0xEEF5FD, sky = 0xC9DFF6

func clamp(_ x: Double) -> Double { min(1, max(0, x)) }
/// 0 before `start`, 1 after `start + span`, eased in between.
func ease(_ t: Double, _ start: Double, _ span: Double = 0.8) -> Double {
    let x = clamp((t - start) / span)
    return x * x * (3 - 2 * x)
}
func mix(_ a: Double, _ b: Double, _ p: Double) -> Double { a + (b - a) * p }
/// Repeatable randomness, so that two renders are the same.
func random(_ i: Int, _ salt: Int) -> Double {
    var x = UInt64(truncatingIfNeeded: i &* 374761393 &+ salt &* 668265263 &+ 12345)
    x ^= x >> 13; x = x &* 1274126177; x ^= x >> 16
    return Double(x % 100_000) / 100_000
}

var cache: [String: NSImage] = [:]
func image(_ path: String) -> NSImage {
    if let found = cache[path] { return found }
    guard let loaded = NSImage(contentsOfFile: path) else { fatalError("Missing image \(path)") }
    cache[path] = loaded
    return loaded
}

// Drawing uses a top-left origin throughout.
func box(_ rect: CGRect, _ radius: Double, _ color: NSColor, shadow: Bool = false) {
    NSGraphicsContext.saveGraphicsState()
    if shadow {
        let s = NSShadow()
        s.shadowColor = rgb(0x050A1C, 0.35 * color.alphaComponent)
        s.shadowBlurRadius = 40
        s.shadowOffset = NSSize(width: 0, height: -18)
        s.set()
    }
    color.setFill()
    NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
    NSGraphicsContext.restoreGraphicsState()
}

func font(_ size: Double, _ weight: NSFont.Weight) -> NSFont {
    let base = NSFont.systemFont(ofSize: size, weight: weight)
    return base.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: size) } ?? base
}

@discardableResult
func text(_ string: String, _ x: Double, _ y: Double, _ size: Double, _ color: NSColor, _ weight: NSFont.Weight = .medium,
          center: Bool = false, width: Double = 1700) -> Double {
    let style = NSMutableParagraphStyle()
    style.alignment = center ? .center : .left
    let attributed = NSAttributedString(string: string, attributes: [.font: font(size, weight), .foregroundColor: color, .paragraphStyle: style])
    let bounds = attributed.boundingRect(with: NSSize(width: width, height: 2000), options: [.usesLineFragmentOrigin])
    attributed.draw(with: CGRect(x: center ? x - width / 2 : x, y: y, width: width, height: ceil(bounds.height) + 4),
                    options: [.usesLineFragmentOrigin])
    return bounds.width
}

func background(_ top: Int, _ bottom: Int) {
    NSGradient(starting: rgb(top), ending: rgb(bottom))!.draw(in: CGRect(x: 0, y: 0, width: W, height: H), angle: 90)
}

func flakes(_ t: Double, count: Int = 90, alpha: Double = 0.55, speed: Double = 1, wind: Double = 0, color: Int = 0xFFFFFF) {
    for i in 0..<count {
        let r = 1.5 + random(i, 3) * 3.5
        var x = (random(i, 1) * W + sin(t * 0.7 + Double(i)) * 20 + t * wind * (0.5 + random(i, 4))).truncatingRemainder(dividingBy: W)
        if x < 0 { x += W }
        let y = (random(i, 2) * H + t * speed * (25 + random(i, 5) * 45)).truncatingRemainder(dividingBy: H)
        box(CGRect(x: x, y: y, width: r, height: r), r / 2, rgb(color, alpha))
    }
}

/// A mascot or symbol in one colour. The eyes are holes in the picture.
func mascot(_ name: String, _ file: String, _ x: Double, _ y: Double, _ height: Double, _ color: Int, _ alpha: Double = 1) {
    let key = "tint-\(file)-\(color)"
    if cache[key] == nil {
        let source = image("Resources/Assets.xcassets/\(name).imageset/\(file).png")
        let tinted = NSImage(size: source.size)
        tinted.lockFocus()
        source.draw(in: CGRect(origin: .zero, size: source.size))
        rgb(color).set()
        CGRect(origin: .zero, size: source.size).fill(using: .sourceIn)
        tinted.unlockFocus()
        cache[key] = tinted
    }
    let picture = cache[key]!
    let width = height * picture.size.width / picture.size.height
    picture.draw(in: CGRect(x: x - width / 2, y: y, width: width, height: height), from: .zero,
                 operation: .sourceOver, fraction: alpha, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high])
}

/// The app's window. `focus` is the point of the picture, 0...1, that stays put while zooming.
func window(_ name: String, _ rect: CGRect, alpha: Double = 1, zoom: Double = 1, focus: CGPoint = CGPoint(x: 0.5, y: 0.5), dark: Bool = false) {
    guard alpha > 0.001 else { return }
    let picture = image("\(shots)/\(dark ? "polarnatt" : "nysno")/\(name).png")
    let ratio = picture.size.height / picture.size.width
    let frame = CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.width * ratio)
    box(frame, 26, rgb(dark ? navy2 : 0xDCEBFA, alpha), shadow: true)
    NSGraphicsContext.saveGraphicsState()
    NSBezierPath(roundedRect: frame, xRadius: 26, yRadius: 26).addClip()
    let big = CGRect(x: frame.minX - frame.width * (zoom - 1) * focus.x, y: frame.minY - frame.height * (zoom - 1) * focus.y,
                     width: frame.width * zoom, height: frame.height * zoom)
    picture.draw(in: big, from: .zero, operation: .sourceOver, fraction: alpha, respectFlipped: true,
                 hints: [.interpolation: NSImageInterpolation.high])
    for (i, hex) in [0xFF5F57, 0xFEBC2E, 0x28C840].enumerated() {
        box(CGRect(x: frame.minX + 16 + Double(i) * 24, y: frame.minY + 14, width: 14, height: 14), 7, rgb(hex, alpha))
    }
    NSGraphicsContext.restoreGraphicsState()
}

func card(_ string: String, _ cx: Double, _ cy: Double, _ size: Double, alpha: Double = 1, fill: Int = 0xFFFFFF,
          color: Int = ink, angle: Double = 0, width: Double? = nil) {
    guard alpha > 0.001 else { return }
    let measured = (string as NSString).size(withAttributes: [.font: font(size, .medium)]).width
    let w = width ?? measured + size * 1.8, h = size * 2.2
    NSGraphicsContext.saveGraphicsState()
    let turn = NSAffineTransform()
    turn.translateX(by: cx, yBy: cy)
    turn.rotate(byDegrees: angle)
    turn.concat()
    box(CGRect(x: -w / 2, y: -h / 2, width: w, height: h), size * 0.6, rgb(fill, alpha), shadow: true)
    text(string, 0, -size * 0.66, size, rgb(color, alpha), center: true, width: w)
    NSGraphicsContext.restoreGraphicsState()
}

func pointer(_ x: Double, _ y: Double, _ alpha: Double = 1) {
    let path = NSBezierPath()
    path.move(to: NSPoint(x: x, y: y))
    for p in [(0.0, 34.0), (9, 26), (15, 40), (22, 37), (16, 24), (27, 23)] { path.line(to: NSPoint(x: x + p.0, y: y + p.1)) }
    path.close()
    rgb(0xFFFFFF, alpha).setFill(); path.fill()
    rgb(0x000000, alpha).setStroke(); path.lineWidth = 2; path.stroke()
}

func typed(_ string: String, _ t: Double, _ start: Double, _ perSecond: Double = 14) -> String {
    String(string.prefix(max(0, Int((t - start) * perSecond))))
}

/// The headline of a chapter, above the window.
func heading(_ string: String, _ t: Double, _ start: Double, _ end: Double, dark: Bool = false) {
    let a = ease(t, start) * (1 - ease(t, end - 0.5, 0.5))
    text(string, W / 2, 62 + (1 - ease(t, start)) * 24, 68, rgb(dark ? snow : ink, a), .bold, center: true)
}

// MARK: Motion

/// Overshoots a little and settles, for things that pop in.
func spring(_ t: Double, _ start: Double, _ span: Double = 0.55) -> Double {
    let x = clamp((t - start) / span)
    return x == 0 ? 0 : 1 - exp(-6 * x) * cos(9 * x)
}

func transform(scale: Double, dx: Double = 0, dy: Double = 0, around: CGPoint = CGPoint(x: W / 2, y: H / 2), _ drawing: () -> Void) {
    NSGraphicsContext.saveGraphicsState()
    let t = NSAffineTransform()
    t.translateX(by: around.x + dx, yBy: around.y + dy)
    t.scale(by: scale)
    t.translateX(by: -around.x, yBy: -around.y)
    t.concat()
    drawing()
    NSGraphicsContext.restoreGraphicsState()
}

func paper(_ t: Double, flakeColor: Int = ice) {
    background(0xFFFFFF, 0xEDF4FD)
    flakes(t, count: 46, alpha: 0.5, speed: 0.8, color: flakeColor)
}

func night(_ t: Double) {
    background(0x080D22, navy2)
    flakes(t, count: 70, alpha: 0.4, speed: 0.6)
}

/// A title card: the words arrive one by one, grey first and then in full colour.
func title(_ t: Double, _ string: String, dark: Bool = false, size: Double = 118, y: Double = H / 2, fresh: Bool = true) {
    if fresh { if dark { night(t) } else { paper(t) } }
    let words = string.split(separator: " ").map(String.init)
    let widths = words.map { ($0 as NSString).size(withAttributes: [.font: font(size, .bold)]).width }
    let gap = size * 0.27
    let total = widths.reduce(0, +) + gap * Double(words.count - 1)
    transform(scale: 1 + 0.035 * t, around: CGPoint(x: W / 2, y: y)) {
        var x = W / 2 - total / 2
        for (i, word) in words.enumerated() {
            let at = 0.08 + Double(i) * 0.17
            let a = ease(t, at, 0.28), full = ease(t, at + 0.2, 0.4)
            let base = dark ? (full > 0.5 ? snow : 0x6C7CA8) : (full > 0.5 ? ink : 0x9AA6C4)
            text(word, x, y - size * 0.62 + (1 - spring(t, at)) * 46, size, rgb(base, a), .bold, width: widths[i] + 40)
            x += widths[i] + gap
        }
    }
}

// MARK: Perspective

let ci = CIContext()
var flat: [String: CIImage] = [:]

func source(_ name: String, dark: Bool) -> CIImage {
    let key = "\(dark ? "polarnatt" : "nysno")/\(name)"
    if let found = flat[key] { return found }
    let picture = image("\(shots)/\(key).png")
    let size = CGSize(width: 2880, height: 2880 * picture.size.height / picture.size.width)
    let context = CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
    let rect = CGRect(origin: .zero, size: size)
    NSBezierPath(roundedRect: rect, xRadius: 40, yRadius: 40).addClip()
    rgb(dark ? navy2 : 0xDCEBFA).setFill(); rect.fill()
    picture.draw(in: rect)
    for (i, hex) in [0xFF5F57, 0xFEBC2E, 0x28C840].enumerated() {
        rgb(hex).setFill()
        NSBezierPath(ovalIn: CGRect(x: 26 + Double(i) * 36, y: size.height - 46, width: 22, height: 22)).fill()
    }
    NSGraphicsContext.restoreGraphicsState()
    let made = CIImage(cgImage: context.makeImage()!)
    flat[key] = made
    return made
}

/// The app's window as a card in space: turned around its own axes, and seen with a camera.
func screen(_ name: String, x: Double, y: Double, width: Double, yaw: Double, pitch: Double, roll: Double = 0,
            alpha: Double = 1, dark: Bool = false) {
    guard alpha > 0.001 else { return }
    let picture = source(name, dark: dark)
    let height = width * picture.extent.height / picture.extent.width
    let lens = 2600.0
    let (cy, sy, cp, sp, cr, sr) = (cos(yaw), sin(yaw), cos(pitch), sin(pitch), cos(roll), sin(roll))
    func project(_ px: Double, _ py: Double) -> CGPoint {
        let (rx, ry) = (px * cr - py * sr, px * sr + py * cr)
        let z1 = rx * sy
        let y2 = ry * cp - z1 * sp, z2 = ry * sp + z1 * cp
        let k = lens / (lens + z2)
        return CGPoint(x: x + rx * cy * k, y: y + y2 * k)
    }
    let corners = [project(-width / 2, -height / 2), project(width / 2, -height / 2), project(width / 2, height / 2), project(-width / 2, height / 2)]
    let shape = NSBezierPath()
    shape.move(to: corners[0]); for c in corners.dropFirst() { shape.line(to: c) }; shape.close()
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = rgb(0x0B1230, 0.3 * alpha); shadow.shadowBlurRadius = 70; shadow.shadowOffset = NSSize(width: 0, height: -34)
    shadow.set()
    rgb(dark ? navy2 : 0xDCEBFA, alpha).setFill(); shape.fill()
    NSGraphicsContext.restoreGraphicsState()
    // Core Image counts from the bottom.
    func up(_ p: CGPoint) -> CIVector { CIVector(x: p.x, y: H - p.y) }
    let warped = picture.applyingFilter("CIPerspectiveTransform", parameters: [
        "inputTopLeft": up(corners[0]), "inputTopRight": up(corners[1]), "inputBottomRight": up(corners[2]), "inputBottomLeft": up(corners[3]),
    ])
    let visible = warped.extent.intersection(CGRect(x: 0, y: 0, width: W, height: H)).integral
    guard !visible.isEmpty, let made = ci.createCGImage(warped, from: visible) else { return }
    NSImage(cgImage: made, size: visible.size).draw(in: CGRect(x: visible.minX, y: H - visible.maxY, width: visible.width, height: visible.height),
                                                    from: .zero, operation: .sourceOver, fraction: alpha, respectFlipped: true, hints: nil)
}

/// The window seen head on, with the point (u, v) of the picture, 0...1, placed at `at`.
func focused(_ name: String, u: Double, v: Double, at: CGPoint, width: Double, yaw: Double = 0, pitch: Double = 0, alpha: Double = 1) {
    let picture = source(name, dark: false).extent
    let height = width * picture.height / picture.width
    screen(name, x: at.x - (u - 0.5) * width, y: at.y - (v - 0.5) * height, width: width, yaw: yaw, pitch: pitch, alpha: alpha)
}

func tick(_ x: Double, _ y: Double, _ p: Double, color: Int = 0x2F6FA8) {
    guard p > 0 else { return }
    box(CGRect(x: x - 26 * p, y: y - 26 * p, width: 52 * p, height: 52 * p), 26 * p, rgb(color))
    let mark = NSBezierPath()
    mark.move(to: NSPoint(x: x - 12, y: y + 1)); mark.line(to: NSPoint(x: x - 3, y: y + 10)); mark.line(to: NSPoint(x: x + 13, y: y - 9))
    mark.lineWidth = 6; mark.lineCapStyle = .round; mark.lineJoinStyle = .round
    rgb(0xFFFFFF, clamp(p * 2 - 1)).setStroke(); mark.stroke()
}

/// A close-up of a text field. The camera follows the caret.
func closeUp(_ t: Double, _ line: String, speed: Double = 13) {
    paper(t)
    let shown = typed(line, t, 0.3, speed)
    let width = (shown as NSString).size(withAttributes: [.font: font(132, .medium)]).width
    let x = min(220.0, W - 420 - width)
    transform(scale: 1 + 0.02 * t) {
        box(CGRect(x: x - 90, y: 410, width: 2300, height: 260), 70, rgb(0xFFFFFF), shadow: true)
        text(shown, x, 460, 132, rgb(ink), width: 2400)
        if Int(t * 2.5) % 2 == 0 || shown.count < line.count { box(CGRect(x: x + width + 10, y: 468, width: 9, height: 148), 4, rgb(0x2F6FA8)) }
    }
}

// MARK: Scenes. Each gets the time since it began.

func lateNight(_ t: Double) { closeUp(t, "when is the exam??", speed: 13) }

func searching(_ t: Double) {
    night(t)
    text("11:47 PM", W - 290, 60, 40, rgb(snow, 0.8))
    // A new window on top of the last one, faster than one can follow.
    let windows = [("Schedule, week 52", 0x2C3A66), ("Inbox (12)", 0x33447A), ("Downloads", 0x2C3A66), ("Course page", 0x33447A),
                   ("Group chat (48)", 0x2C3A66), ("exam_final_2 (3).pdf", 0x3D5290)]
    transform(scale: 1 + 0.05 * t) {
        for (i, (name, fill)) in windows.enumerated() where t > Double(i) * 0.42 {
            let p = spring(t, Double(i) * 0.42)
            let x = 420 + Double(i % 3) * 190 + Double(i) * 45, y = 150 + Double(i) * 82 + (1 - p) * 90
            box(CGRect(x: x, y: y, width: 800, height: 430), 28, rgb(fill), shadow: true)
            text(name, x + 40, y + 26, 40, rgb(snow), .semibold, width: 700)
            for row in 0..<5 {
                box(CGRect(x: x + 40, y: y + 110 + Double(row) * 58, width: 680 - random(i * 7 + row, 2) * 300, height: 20), 10, rgb(snow, 0.16))
            }
        }
    }
}

func pile(_ t: Double) {
    background(0xDDE9F8, 0xF5F9FF)
    // The camera backs away and there are always more files.
    let zoom = mix(2.3, 0.82, ease(t, 0, 2.9))
    let names = ["Lecture 6.pdf", "notes FINAL.docx", "old exam.pdf", "IMG_2291.jpg", "Lab v2.docx", "slides (1).pptx", "exam_final.pdf",
                 "Screenshot.png", "plan v3.xlsx", "untitled 4.txt", "seminar.pdf", "scan0007.pdf"]
    transform(scale: zoom) {
        for i in 0..<84 {
            let x = -240 + Double(i % 12) * 200 + random(i, 1) * 70, y = -120 + Double(i / 12) * 200 + random(i, 2) * 60
            let p = spring(t, random(i, 3) * 1.7)
            guard p > 0 else { continue }
            box(CGRect(x: x + 55 - 45 * p, y: y + 60 - 58 * p, width: 90 * p, height: 116 * p), 12, rgb(0xFFFFFF), shadow: true)
            for row in 0..<4 { box(CGRect(x: x + 28, y: y + 26 + Double(row) * 18, width: 54 - random(i + row, 5) * 22, height: 6), 3, rgb(ice, p)) }
            text(names[(i * 5) % names.count], x + 55, y + 128, 20, rgb(ink, p), center: true, width: 190)
        }
    }
}

func storm(_ t: Double) {
    background(0x0B1128, 0x1A254A)
    let spin = t * t * 0.09 + t * 0.2
    flakes(t, count: 160, alpha: 0.55, speed: 2 + t, wind: t * 110)
    // Every card is its own worry: none appears twice.
    let words = ["Deadline Friday", "Re: group room", "Which room?", "12 unread", "Lab report due", "TODO!!!", "Sign up!", "Resit?",
                 "Which tab?", "Lecture 08:15?", "CSN papers?", "Laundry", "Who has the notes?", "Essay: 0 words", "Rent due",
                 "Exam moved?!", "Page 214–260", "Call mom", "Lab partner?", "Seminar prep", "Buy coffee", "Reply to Sam",
                 "Battery 4%", "Quiz tonight", "Printer broken", "Problem set 6", "Which chapter?", "Library fine", "Thesis topic?",
                 "Meeting 17:00", "Missed lecture", "Slides uploaded", "Course survey", "Internship CV", "Password reset",
                 "Old exams?", "Calculator?", "Zoom link?", "Peer review", "Bus at 07:42", "Gym?", "Sleep??", "Draft v7",
                 "Source missing", "Code won't run", "Borrow textbook", "Pay union fee", "Oral exam time?", "Lab coat",
                 "Extension?", "Group chat (99+)", "Re-sit signup", "Report template", "Where is Ångström?", "Due tonight"]
    transform(scale: 1 + t * t * 0.006) {
        for i in 0..<min(words.count, Int(10 + t * t * 3.2)) {
            let angle = random(i, 7) * 6.283 + spin * (0.5 + random(i, 8))
            let radius = 230 + random(i, 9) * 700
            card(words[i], W / 2 + cos(angle) * radius * 1.25, H / 2 + sin(angle) * radius * 0.72, 26 + random(i, 10) * 26,
                 alpha: ease(t, Double(i) * 0.06, 0.3), angle: (random(i, 11) - 0.5) * 36 + sin(t * 4 + Double(i)) * 8)
        }
    }
    for (i, question) in ["Schedule?", "Deadline?", "Which file?"].enumerated() {
        let at = 0.8 + Double(i) * 1.15
        if t >= at, t < at + 1.1 {
            let s = mix(1.5, 1, spring(t, at))
            transform(scale: s) { card(question, W / 2, H / 2, 110, fill: ink, color: snow, angle: Double(i - 1) * 3, width: 820) }
        }
    }
}

func stillness(_ t: Double) {
    background(navy, navy2)
    let y = mix(80, 690, ease(t, 0.1, 2.2))
    box(CGRect(x: W / 2 - 10 + sin(t * 1.6) * 34, y: y, width: 20, height: 20), 10, rgb(0xFFFFFF, ease(t, 0.1, 0.3)))
    text("Breathe.", W / 2, 420, 84, rgb(snow, ease(t, 0.5) * (1 - ease(t, 2.1, 0.4))), .medium, center: true)
}

func thisIsSno(_ t: Double) {
    night(t)
    // The flake bursts and Snø is there.
    for i in 0..<60 {
        let angle = random(i, 4) * 6.283, far = ease(t, 0, 1.1) * (260 + random(i, 5) * 700)
        let r = 4 + random(i, 6) * 8
        box(CGRect(x: W / 2 + cos(angle) * far, y: 420 + sin(angle) * far * 0.7, width: r, height: r), r / 2, rgb(0xFFFFFF, 1 - ease(t, 0.3, 1)))
    }
    let p = spring(t, 0, 0.8)
    transform(scale: 0.4 + 0.6 * p, around: CGPoint(x: W / 2, y: 370)) { mascot("mascot-waving", "waving", W / 2, 140, 450, snow, ease(t, 0, 0.2)) }
    title(t - 0.5, "This is Snø.", dark: true, size: 130, y: 760, fresh: false)
}

func arrival(_ t: Double) {
    paper(t)
    let p = ease(t, 0, 1.5), near = ease(t, 2.6, 1)
    if near == 0 {
        screen("1dashboard", x: W / 2 + mix(420, 0, p), y: mix(1100, 655, p), width: mix(1050, 1350, p) + t * 30,
               yaw: mix(-0.75, -0.08, p), pitch: mix(0.55, 0.07, p), roll: mix(0.09, 0, p))
    } else {
        // Closer, straight on, until the tasks can be read on a phone.
        let width = mix(1430, 3150, near) + max(0, t - 3.6) * 40
        focused("1dashboard", u: mix(0.5, 0.87, near), v: mix(0.5, 0.675, near), at: CGPoint(x: mix(W / 2, 1180, near), y: mix(655, 540, near)),
                width: width, yaw: mix(-0.08, 0, near), pitch: mix(0.07, 0, near))
    }
    text("Student life in one window.", W / 2, 66 + (1 - spring(t, 1)) * 40, 70, rgb(ink, ease(t, 1) * (1 - ease(t, 2.6, 0.3))), .bold, center: true)
    card("Today's tasks", 420, 540, 60, alpha: ease(t, 3.4), fill: ink, color: snow)
}

func schedule(_ t: Double) {
    paper(t)
    if t < 2.4 {
        screen("5calendar", x: W / 2 - t * 30, y: 570, width: 1500 + t * 70, yaw: 0.14 - t * 0.04, pitch: 0.07)
    } else {
        // Close in on the week, straight on.
        let u = t - 2.4
        screen("5calendar", x: 1500 - u * 150, y: 640 - u * 30, width: 3200 + u * 90, yaw: 0, pitch: 0)
    }
    card("From your own calendar", W / 2, 960, 48, alpha: ease(t, 0.8), fill: ink, color: snow)
}

func fromScreenshot(_ t: Double) {
    paper(t)
    let out = ease(t, 3.3, 0.5), fade = 1 - out
    transform(scale: 1 + 0.015 * t) {
        let drop = spring(t, 0.05, 0.7), top = 130 - (1 - drop) * 900
        if fade > 0 {
            box(CGRect(x: 330, y: top, width: 1260, height: 760), 30, rgb(0xFFFFFF, fade), shadow: true)
            text("Fwd: Fwd: deadlines this week!!", 390, top + 40, 46, rgb(ink, fade), .bold, width: 1150)
            text("From: course coordinator   ·   to: everyone", 390, top + 110, 30, rgb(0x6B769B, fade), width: 1150)
            let lines: [(String, String?)] = [
                ("Hi all!! sorry for the long mail, a few things:", nil),
                ("the heat pump lab report is due FRIDAY (not Thu!)", "heat pump lab report"),
                ("PID simulation -> monday, upload in the portal", "PID simulation"),
                ("also concept report on wed, one per group", "concept report"),
                ("dont forget problem set 7!! (thursday)", "problem set 7"),
                ("+ prep for the seminar next fri :) /K", "prep for the seminar"),
            ]
            let scan = ease(t, 1.5, 1.6)
            for (i, (line, found)) in lines.enumerated() {
                let y = top + 195 + Double(i) * 88
                // The line that reads it marks what it finds.
                if let found, scan * 640 + 150 > y - top, let range = line.range(of: found) {
                    let attributes: [NSAttributedString.Key: Any] = [.font: font(40, .medium)]
                    let before = (String(line[..<range.lowerBound]) as NSString).size(withAttributes: attributes).width
                    let width = (found as NSString).size(withAttributes: attributes).width
                    box(CGRect(x: 386 + before, y: y - 4, width: width + 10, height: 56), 10, rgb(0xFFE27A, 0.85 * fade))
                }
                text(line, 390, y, 40, rgb(ink, fade), width: 1180)
            }
            box(CGRect(x: 300, y: top + 150 + 640 * scan, width: 1320, height: 8), 4, rgb(0x2F6FA8, ease(t, 1.5, 0.2) * (1 - ease(t, 3.1, 0.2))))
        }
        let rows = ["Lab report: heat pump", "PID simulation", "Concept report", "Problem set 7", "Seminar preparation"]
        let days = ["Fri", "Mon", "Wed", "Thu", "Fri"]
        for (i, row) in rows.enumerated() {
            let p = spring(t, 3.5 + Double(i) * 0.2)
            guard p > 0 else { continue }
            let y = 150 + Double(i) * 150
            box(CGRect(x: 420 + (1 - p) * 500, y: y, width: 1080, height: 126), 34, rgb(0xFFFFFF, clamp(p)), shadow: true)
            tick(490 + (1 - p) * 500, y + 63, spring(t, 4.7 + Double(i) * 0.16))
            text(row, 550 + (1 - p) * 500, y + 32, 52, rgb(ink, clamp(p)), width: 800)
            text(days[i], 1360 + (1 - p) * 500, y + 34, 48, rgb(0x2F6FA8, clamp(p)), .bold, width: 130)
        }
    }
    card(out < 0.5 ? "From a screenshot" : "To tasks, with dates", W / 2, 990, 48, alpha: ease(t, 0.5), fill: ink, color: snow)
}

func files(_ t: Double) {
    paper(t)
    screen("2courses", x: W / 2, y: 590, width: 1600 + t * 70, yaw: -0.07 + t * 0.012, pitch: 0.05)
    for (i, file) in ["Lecture 7.pdf", "Exam 2025.pdf", "My notes.pdf", "Lab manual.pdf"].enumerated() {
        let p = ease(t, 0.4 + Double(i) * 0.45, 1)
        let fromX = [-200.0, 2100, -200, 2100][i], fromY = [200.0, 260, 900, 860][i]
        transform(scale: 1 - 0.5 * p, around: CGPoint(x: mix(fromX, 1100, p), y: mix(fromY, 720, p))) {
            card(file, mix(fromX, 1100, p), mix(fromY, 720, p), 60, alpha: 1 - ease(t, 1.5 + Double(i) * 0.45, 0.3), angle: (1 - p) * Double(i % 2 == 0 ? -14 : 14))
        }
    }
    card("Drop it in the course", W / 2, 990, 48, alpha: ease(t, 0.3), fill: ink, color: snow)
}

func typingTask(_ t: Double) { closeUp(t, "CAD due on Thursday", speed: 10) }

func dated(_ t: Double) {
    paper(t)
    transform(scale: 1 + 0.035 * t) {
        let p = spring(t, 0.05)
        box(CGRect(x: 360, y: 380 + (1 - p) * 120, width: 1200, height: 260), 60, rgb(0xFFFFFF), shadow: true)
        tick(470, 510 + (1 - p) * 120, spring(t, 0.9))
        text("Hand in: CAD", 560, 430 + (1 - p) * 120, 96, rgb(ink), .bold)
        text("Due Thursday 31 December", 564, 552 + (1 - p) * 120, 44, rgb(0x2F6FA8, ease(t, 0.6)))
    }
}

func reminded(_ t: Double) {
    paper(t)
    focused("1dashboard", u: 0.52, v: 0.76, at: CGPoint(x: 900 + t * 12, y: 700), width: 2300 + t * 40, yaw: 0.06 - t * 0.01, pitch: 0.04)
    let p = spring(t, 1, 0.8)
    box(CGRect(x: mix(2000, 1010, p), y: 120, width: 830, height: 220), 46, rgb(0xFFFFFF), shadow: true)
    mascot("mascot-waving", "waving", mix(2000, 1010, p) + 110, 150 + sin(t * 9) * 6, 155, ink)
    text("Tomorrow: CAD", mix(2000, 1010, p) + 220, 165, 54, rgb(ink), .bold)
    text("Reminder, the evening before", mix(2000, 1010, p) + 222, 245, 36, rgb(0x45527A))
}

func typingQuestion(_ t: Double) { closeUp(t, "Why does the column buckle first?", speed: 19) }

func working(_ t: Double) {
    paper(t)
    transform(scale: 1 + 0.03 * t) {
        box(CGRect(x: 420, y: 250, width: 1080, height: 600), 50, rgb(0xFFFFFF), shadow: true)
        mascot("mascot-thinking", "thinking", 560, 290 + sin(t * 4) * 8, 190, ink)
        text("Snø is thinking...", 690, 350, 56, rgb(ink), .bold)
        for (i, step) in ["Picked the pages that matter", "Wrote the answer from them", "Checked each quote against the page"].enumerated() {
            let y = 550 + Double(i) * 96, at = 0.4 + Double(i) * 1.1
            text(step, 620, y - 28, 46, rgb(ink, 0.25 + 0.75 * ease(t, at + 0.6, 0.4)))
            if t < at + 0.8 {
                for dot in 0..<8 {
                    let a = Double(dot) / 8 * 6.283 + t * 7
                    box(CGRect(x: 530 + cos(a) * 20 - 4, y: y + sin(a) * 20 - 4, width: 8, height: 8), 4, rgb(0x2F6FA8, Double(dot) / 8 * ease(t, at, 0.2)))
                }
            } else {
                tick(530, y, spring(t, at + 0.8))
            }
        }
    }
}

func answered(_ t: Double) {
    paper(t)
    let zoom = 1 + 0.55 * ease(t, 3, 1.2)
    transform(scale: zoom, around: CGPoint(x: 620, y: 780)) {
        box(CGRect(x: 360, y: 150, width: 1200, height: 760), 46, rgb(0xFFFFFF), shadow: true)
        let words = "The column is slender, so it reaches its critical load first. That load falls with the square of the length:".split(separator: " ")
        text(words.prefix(Int(t * 13)).joined(separator: " "), 440, 230, 52, rgb(ink), width: 1040)
        // Numerator over a bar over the denominator.
        let drop = (1 - spring(t, 1.6)) * 50, shade = rgb(ink, ease(t, 1.6))
        text("P  =", 760, 537 + drop, 90, shade, .semibold, center: true, width: 260)
        text("π² E I", 1060, 466 + drop, 90, shade, .semibold, center: true, width: 400)
        box(CGRect(x: 900, y: 592 + drop, width: 320, height: 8), 4, shade)
        text("L²", 1060, 606 + drop, 90, shade, .semibold, center: true, width: 400)
        card("Lecture 7, page 12", 620, 800, 44, alpha: ease(t, 2.2), fill: ice)
        pointer(mix(1400, 720, ease(t, 2.3, 1)), mix(1050, 790, ease(t, 2.3, 1)), ease(t, 2.3, 0.3))
    }
}

func thePage(_ t: Double) {
    paper(t)
    let p = ease(t, 0, 0.9)
    transform(scale: 1.05 + 0.09 * t, around: CGPoint(x: W / 2, y: 560)) {
        box(CGRect(x: 510, y: mix(1100, 110, p), width: 900, height: 1100), 24, rgb(0xFFFFFF), shadow: true)
        let top = mix(1100, 110, p)
        text("7. Stability of columns", 590, top + 70, 58, rgb(ink), .bold, width: 800)
        for i in 0..<18 where !(7...10).contains(i) {
            box(CGRect(x: 590, y: top + 210 + Double(i) * 44, width: 740 - random(i, 6) * 220, height: 16), 8, rgb(0xC3CCDF))
        }
        box(CGRect(x: 575, y: top + 510, width: 770 * ease(t, 1, 1), height: 180), 14, rgb(0xFFE27A, 0.8))
        text("The critical load is inversely proportional to the square of the length of the column.", 590, top + 522, 40, rgb(ink), width: 740)
    }
    card("The source is on the page", W / 2, 990, 42, alpha: ease(t, 1.8), fill: ink, color: snow)
}

func comesBack(_ t: Double) {
    paper(t)
    transform(scale: 1 + 0.025 * t) {
        text("6 old exams", 250, 130, 52, rgb(0x45527A, ease(t, 0.1)))
        for (i, (topic, times)) in [("Buckling", 6), ("Beam bending", 5), ("Torsion", 4), ("Stress states", 2)].enumerated() {
            let y = 240 + Double(i) * 190, p = spring(t, 0.3 + Double(i) * 0.25, 1)
            text(topic, 250, y + 30, 64, rgb(ink, clamp(p)), .semibold)
            box(CGRect(x: 760, y: y, width: max(1, 140 * Double(times) * p), height: 130), 36, rgb(i == 0 ? ink : ice))
            text("\(Int((Double(times) * clamp(p)).rounded())) of 6", 790 + 140 * Double(times) * p, y + 30, 60, rgb(ink, clamp(p)), .bold)
        }
    }
}

func planned(_ t: Double) {
    paper(t)
    let moved = ease(t, 4.2, 0.6)
    text("Your plan. Your rules.", W / 2, 55, 70, rgb(ink, ease(t, 0.2)), .bold, center: true)
    transform(scale: 1 + 0.018 * t) {
        let days = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
        let topics = ["Buckling", "Torsion", "Beams", "Buckling", "Mock exam", "Stress", "Review"]
        for i in 0..<7 {
            let x = 130 + Double(i) * 240, p = spring(t, Double(i) * 0.14)
            guard p > 0 else { continue }
            box(CGRect(x: x, y: 190 + (1 - p) * 500, width: 220, height: 470), 34, rgb(i == 5 && moved > 0.5 ? 0xDCE7F6 : 0xFFFFFF), shadow: true)
            text(days[i], x + 110, 225 + (1 - p) * 500, 48, rgb(ink), .bold, center: true, width: 200)
            if i != 5 { card(topics[i], x + 110, 390 + (1 - p) * 500, 30, fill: i == 4 ? ink : ice, color: i == 4 ? snow : ink, width: 192) }
        }
        let arc = sin(moved * .pi) * -150
        card("Stress", mix(1440, 1680, moved), mix(390, 500, moved) + arc, 30, alpha: ease(t, 1), fill: ice, angle: sin(moved * .pi) * 14, width: 192)
        text("Off", 1440, 370, 52, rgb(0x45527A, moved), center: true, width: 200)
        let line = typed("Saturday off", t, 2.4, 9)
        box(CGRect(x: 420, y: 780, width: 800, height: 140), 44, rgb(0xFFFFFF, ease(t, 1.8)), shadow: true)
        text(line, 480, 814, 58, rgb(ink))
        let press = t > 5.6 && t < 5.85 ? 0.93 : 1.0
        transform(scale: press, around: CGPoint(x: 1440, y: 850)) { card("Approve", 1440, 850, 58, alpha: ease(t, 4.6), fill: t > 5.7 ? 0x2F6FA8 : ink, color: snow, width: 380) }
        tick(1680, 850, spring(t, 5.8))
        pointer(mix(1850, 1470, ease(t, 4.8, 0.8)), mix(1050, 870, ease(t, 4.8, 0.8)), ease(t, 4.8, 0.2))
    }
}

func flashcard(_ t: Double) {
    paper(t)
    let turn = ease(t, 1.5, 0.5), squeeze = abs(cos(turn * .pi))
    let answer = turn > 0.5
    let p = spring(t, 0)
    transform(scale: 1 + 0.04 * t) {
        let w = 1100 * max(0.02, squeeze)
        box(CGRect(x: W / 2 - w / 2, y: 300 + (1 - p) * 700, width: w, height: 540), 56, rgb(answer ? ink : 0xFFFFFF), shadow: true)
        if squeeze > 0.6 {
            text(answer ? "The load at which a slender column bends out sideways." : "What is the critical load?", W / 2, 500 + (1 - p) * 700,
                 62, rgb(answer ? snow : ink), .semibold, center: true, width: 920)
        }
    }
    text("Flashcards", W / 2, 100, 84, rgb(ink, ease(t, 0.1)), .bold, center: true)
    mascot("mascot-reading", "reading", 230, 660 - spring(t, 0.4) * 60, 300, ink, ease(t, 0.4))
}

func mockExam(_ t: Double) {
    paper(t)
    text("Mock exams", W / 2, 100, 84, rgb(ink, ease(t, 0.1)), .bold, center: true)
    for (i, task) in ["1.  Find the critical load of the strut.   5 p", "2.  Draw the moment diagram.   4 p", "3.  Which shaft twists the most?   3 p"].enumerated() {
        let p = spring(t, 0.2 + Double(i) * 0.3)
        box(CGRect(x: 420 + (1 - p) * 1600, y: 310 + Double(i) * 190, width: 1180, height: 150), 40, rgb(0xFFFFFF), shadow: true)
        text(task, 480 + (1 - p) * 1600, 355 + Double(i) * 190, 46, rgb(ink), width: 1100)
    }
    mascot("mascot-determined", "determined", 220, 640 - spring(t, 0.5) * 60, 300, ink, ease(t, 0.5))
}

func oral(_ t: Double) {
    night(t)
    text("Oral practice", W / 2, 100, 84, rgb(snow, ease(t, 0.1)), .bold, center: true)
    mascot("mascot-thinking", "thinking", W / 2, 300 + sin(t * 5) * 8, 340, snow)
    card("Walk me through why it buckles.", W / 2, 880, 56, alpha: ease(t, 0.8), fill: navy2, color: snow)
}

func grading(_ t: Double) {
    paper(t)
    text("Photograph your solution", W / 2, 90, 76, rgb(ink, ease(t, 0.1)), .bold, center: true)
    let shutter = max(0, 1 - abs(t - 0.6) / 0.14)
    for (i, (line, good)) in [("Free body diagram", true), ("Moment of inertia", true), ("Buckling length: L, should be 2L", false)].enumerated() {
        let y = 300 + Double(i) * 200, p = spring(t, 0.8 + Double(i) * 0.5)
        box(CGRect(x: 430, y: y + (1 - p) * 800, width: 1100, height: 160), 40, rgb(good ? 0xFFFFFF : 0xFFF1D6), shadow: true)
        text(line, 570, y + 48 + (1 - p) * 800, 50, rgb(ink))
        if good { tick(500, y + 80 + (1 - p) * 800, spring(t, 1.4 + Double(i) * 0.5)) }
        else {
            let q = spring(t, 2.6)
            box(CGRect(x: 500 - 28 * q, y: y + 80 - 28 * q, width: 56 * q, height: 56 * q), 28 * q, rgb(0xD98A1F))
            text("!", 500, y + 48, 48, rgb(0xFFFFFF, clamp(q)), .bold, center: true, width: 60)
        }
    }
    box(CGRect(x: 0, y: 0, width: W, height: H), 0, rgb(0xFFFFFF, shutter))
}

func calm(_ t: Double) {
    night(t)
    screen("4inbox", x: 720, y: 640, width: 1300 + t * 24, yaw: 0.08 - t * 0.008, pitch: 0.03, alpha: ease(t, 0.1), dark: true)
    mascot("mascot-sleeping", "sleeping", 1600, 290 + sin(t * 1.6) * 10, 290, snow, ease(t, 0.4))
    let seconds = 1500 - max(0, Int(t))
    text(String(format: "%02d:%02d", seconds / 60, seconds % 60), 1600, 650, 130, rgb(snow, ease(t, 0.7)), .light, center: true, width: 500)
    text("When it's all too much: calm.", W / 2, 80, 72, rgb(snow, ease(t, 0.2)), .bold, center: true)
}

func promise(_ t: Double, _ big: String, _ small: String) {
    title(t, big, dark: true, size: 112, y: 470)
    text(small, W / 2, 610, 48, rgb(ice, ease(t, 0.9)), center: true)
}
func saved(_ t: Double) { promise(t, "Saved on your Mac.", "Snø has no server.") }
func reads(_ t: Double) { promise(t, "Reads, never edits.", "Your calendar and mail stay as they are.") }
func asks(_ t: Double) {
    title(t, "Know what is sent.", dark: true, size: 112, y: 380)
    text("Your questions and the course pages\nthey need go to Claude. It can be wrong.", W / 2, 520, 60, rgb(0xFFFFFF, ease(t, 0.7)), .semibold, center: true)
    text("The tutor uses your own Claude account, through Claude Code. No API key.", W / 2, 870, 38, rgb(0xC9D6F2, ease(t, 1.2)), center: true)
}
func clearsTheWay(_ t: Double) { title(t, "It clears the way.", size: 130) }

func ending(_ t: Double) {
    night(t)
    for (base, shade) in [(900.0, 0x2A3A6A), (970, 0x3A4D84), (1035, 0xDCE9FA)] {
        let path = NSBezierPath()
        path.move(to: NSPoint(x: 0, y: H))
        for x in stride(from: 0.0, through: W, by: 24) { path.line(to: NSPoint(x: x, y: base + 34 * sin(x / 270 + base) + 14 * sin(x / 97))) }
        path.line(to: NSPoint(x: W, y: H))
        rgb(shade).setFill(); path.fill()
    }
    let out = ease(t, 0, 2.4)
    // The last frame is held before it goes dark.
    screen("1dashboard", x: W / 2, y: mix(520, 760, out), width: mix(1500, 340, out), yaw: mix(-0.2, 0, out), pitch: mix(0.15, 0, out),
           alpha: 1 - ease(t, 2.6, 0.5))
    let p = spring(t, 3, 0.8)
    mascot("mascot-waving", "waving", W / 2, 130 + (1 - p) * 500, 350, snow, ease(t, 3, 0.3))
    text("Snø", W / 2, 500, 180, rgb(snow, ease(t, 3.4)), .bold, center: true)
    title(t - 4.2, "Let it settle.", dark: true, size: 78, y: 755, fresh: false)
    let call = ease(t, 5.2, 0.6)
    card("Free for Mac  ·  olsn-dev.github.io/sno", W / 2, 880, 46, alpha: call, fill: 0xFFFFFF, color: ink)
    text("macOS 26 on Apple silicon", W / 2, 945, 28, rgb(snow, 0.85 * call), center: true)
    box(CGRect(x: 0, y: 0, width: W, height: H), 0, rgb(0x000000, ease(t, 10.2, 0.6)))
}

func card1(_ t: Double) { title(t, "Don't start from zero.") }
func card2(_ t: Double) { title(t, "Just type it.", size: 140) }
func card3(_ t: Double) { title(t, "Ask your own course.") }
func card4(_ t: Double) { title(t, "Know what comes back.") }
func card5(_ t: Double) { title(t, "Same material. More ways in.", size: 100) }
func card6(_ t: Double) { title(t, "You decide.", dark: true, size: 140) }
func card7(_ t: Double) { title(t, "Snø won't study for you.", dark: true) }

/// Each scene, by name, and how long it lasts, in order.
let full: [(String, Double, (Double) -> Void)] = [
    ("late", 2, lateNight), ("searching", 3, searching), ("pile", 3, pile), ("storm", 4.5, storm), ("still", 2.5, stillness),
    ("sno", 3, thisIsSno), ("arrival", 6, arrival),
    ("card1", 2, card1), ("schedule", 5.5, schedule), ("screenshot", 7.5, fromScreenshot), ("files", 4.5, files),
    ("card2", 2, card2), ("typing", 3, typingTask), ("dated", 3.5, dated), ("reminded", 5, reminded),
    ("card3", 2, card3), ("question", 3, typingQuestion), ("working", 5, working), ("answered", 5, answered), ("page", 4.5, thePage),
    ("card4", 2, card4), ("comesBack", 4.5, comesBack), ("planned", 8, planned),
    ("card5", 2.5, card5), ("flash", 4, flashcard), ("mock", 4, mockExam), ("oral", 3.5, oral), ("grading", 4.5, grading), ("calm", 6.5, calm),
    ("card6", 1.5, card6), ("saved", 3, saved), ("reads", 3, reads), ("asks", 7, asks),
    ("card7", 2.5, card7), ("clears", 2.5, clearsTheWay), ("end", 11, ending),
]
/// Chaos, the reveal, the main features and where to get it.
let teaser = ["late": 2, "storm": 4.5, "still": 2, "sno": 3, "arrival": 5.5, "screenshot": 7, "typing": 3, "dated": 3, "answered": 5,
              "planned": 7.5, "grading": 4, "calm": 3, "end": 10.5]
let timeline = args.contains("--teaser") ? full.compactMap { scene in teaser[scene.0].map { (scene.0, $0, scene.2) } } : full
// Every cut lands on a beat.
let beat = 0.5  // 120 beats a minute
// Without narration the cut runs faster, except where there is something to read. With it, the voice sets the pace.
let readable = ["screenshot": 1.15, "asks": 1.1, "end": 1.15, "still": 1.2]
let lengths = timeline.map { scene in
    let pace = args.contains("--voice") ? 1 : readable[scene.0] ?? 1.3
    return (scene.1 / pace / beat).rounded() * beat
}
/// How much faster each scene's own movements run, so that they fit its length.
let speeds = timeline.indices.map { timeline[$0].1 / lengths[$0] }
let starts = lengths.indices.map { lengths[..<$0].reduce(0, +) }
let total = starts.last! + lengths.last!

func draw(_ t: Double) {
    let index = starts.lastIndex { t >= $0 }!
    let u = t - starts[index], left = lengths[index] - u
    // Every scene comes in from slightly too large and leaves by pushing through.
    let hard = ["still", "sno"].contains(timeline[index].0)
    let scale = hard ? 1 : 1 + 0.07 * (1 - ease(u, 0, 0.3)) + 0.09 * (1 - ease(left, 0, 0.18))
    transform(scale: scale) { timeline[index].2(u * speeds[index]) }
}

// MARK: Sound

let rate = 44100.0

/// Where each phrase of the narration is in the recording, and in which scene it is said, how far in.
/// These times belong to one recording: a new one needs new numbers.
let narration: [(from: Double, to: Double, scene: String, after: Double)] = [
    (0.0, 7.85, "late", 1.2), (8.6, 9.84, "sno", 0.4), (10.18, 12.24, "arrival", 0.6), (12.86, 15.08, "schedule", 0.5),
    (15.36, 17.82, "screenshot", 1.2), (18.0, 20.34, "files", 0.6), (20.84, 22.56, "typing", 0.1), (22.72, 25.86, "dated", 0.4),
    (26.44, 28.34, "card3", 0.2), (28.54, 31.72, "answered", 2.2), (32.16, 34.44, "card4", 0.3), (34.76, 38.16, "planned", 1),
    (38.7, 39.8, "flash", 0.3), (39.8, 40.86, "mock", 0.2), (41.02, 42.06, "oral", 0.2), (42.06, 43.72, "grading", 0.2),
    (44.02, 47.4, "calm", 0.2), (48.24, 50.08, "saved", 0.3), (50.34, 54.0, "asks", 0.8), (54.58, 56.0, "card7", 0.3),
    (56.32, 57.28, "clears", 0.3), (57.76, 58.55, "end", 4.3),
]
/// The time of something that happens `after` seconds into a scene's own movements.
func moment(_ scene: String, _ after: Double) -> Double? {
    timeline.firstIndex { $0.0 == scene }.map { starts[$0] + after / speeds[$0] }
}
/// When a scene begins, if this cut has it.
func startOf(_ scene: String) -> Double? { timeline.firstIndex { $0.0 == scene }.map { starts[$0] } }

/// Lays the narration on top, with the music lowered while someone speaks.
func addVoice(_ url: URL, _ left: inout [Float], _ right: inout [Float]) throws {
    let file = try AVAudioFile(forReading: url)
    let input = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))!
    try file.read(into: input)
    let samples = input.floatChannelData![0], from = file.processingFormat.sampleRate
    var voice = [Float](repeating: 0, count: left.count), duck = [Float](repeating: 0, count: left.count)
    for phrase in narration {
        guard let start = startOf(phrase.scene) else { continue }
        let span = phrase.to - phrase.from, at = start + phrase.after
        for n in 0..<Int(span * rate) {
            let x = Double(n) / rate, position = (phrase.from + x) * from, i = Int(position), target = Int(at * rate) + n
            guard i + 1 < Int(input.frameLength), target < voice.count else { continue }
            let part = Float(position - Double(i))
            voice[target] += (samples[i] * (1 - part) + samples[i + 1] * part) * Float(min(1, x / 0.02, (span - x) / 0.02))
        }
        let ramp = 0.35
        for n in max(0, Int((at - ramp) * rate))..<min(duck.count, Int((at + span + ramp) * rate)) {
            let x = Double(n) / rate
            duck[n] = max(duck[n], Float(min(1, (x - at + ramp) / ramp, (at + span + ramp - x) / ramp)))
        }
    }
    for n in left.indices {
        left[n] = left[n] * (1 - 0.72 * duck[n]) + voice[n]
        right[n] = right[n] * (1 - 0.72 * duck[n]) + voice[n]
    }
    let peak = (left + right).map(abs).max()!
    if peak > 0.84 { for n in left.indices { left[n] *= 0.84 / peak; right[n] *= 0.84 / peak } }
}

/// Music and effects, computed sample by sample.
func soundtrack(to url: URL) throws {
    var left = [Float](repeating: 0, count: Int(total * rate)), right = left
    func add(_ at: Double, _ span: Double, _ gain: Double, pan: Double = 0, _ wave: (Double) -> Double) {
        let first = Int(at * rate)
        for n in 0..<Int(span * rate) where first + n >= 0 && first + n < left.count {
            let v = wave(Double(n) / rate) * gain
            left[first + n] += Float(v * (1 - max(0, pan))); right[first + n] += Float(v * (1 + min(0, pan)))
        }
    }
    func hz(_ note: Int) -> Double { 440 * pow(2, Double(note - 69) / 12) }
    let tau = 2 * Double.pi
    var seed: UInt64 = 1
    func noise() -> Double { seed = seed &* 6364136223846793005 &+ 1; return Double(seed >> 40) / Double(1 << 23) - 1 }

    func kick(_ at: Double, _ gain: Double = 0.5) { add(at, 0.3, gain) { x in sin(tau * (48 * x + 70 * (1 - exp(-x * 28)) / 28)) * exp(-x * 11) } }
    func hat(_ at: Double, _ gain: Double) { var last = 0.0; add(at, 0.06, gain, pan: 0.3) { x in let n = noise(); defer { last = n }; return (n - last) * exp(-x * 70) } }
    func clap(_ at: Double) { var low = 0.0; add(at, 0.18, 0.16) { x in low += 0.35 * (noise() - low); return low * exp(-x * 24) } }
    func pluck(_ at: Double, _ note: Int, _ gain: Double, pan: Double = 0) {
        add(at, 0.7, gain, pan: pan) { x in (sin(tau * hz(note) * x) + 0.3 * sin(tau * hz(note) * 2 * x) * exp(-x * 9)) * exp(-x * 7) * min(1, x * 300) }
    }
    func pad(_ at: Double, _ notes: [Int], _ span: Double, _ gain: Double) {
        for (i, note) in notes.enumerated() {
            add(at, span, gain, pan: Double(i - 1) * 0.35) { x in
                (sin(tau * hz(note) * x) + sin(tau * hz(note) * 1.003 * x)) * 0.5 * min(1, x / 0.25) * min(1, (span - x) / 0.25)
            }
        }
    }
    func whoosh(_ at: Double, _ gain: Double = 0.22) {
        var low = 0.0
        add(at - 0.28, 0.5, gain) { x in low += (0.02 + 0.5 * x * x) * (noise() - low); return low * sin(.pi * x / 0.5) }
    }
    func click(_ at: Double) { add(at, 0.025, 0.12) { x in (noise() * 0.6 + sin(tau * 2400 * x)) * exp(-x * 260) } }
    func pop(_ at: Double, _ note: Int = 84) { add(at, 0.18, 0.14) { x in sin(tau * hz(note) * (x + 0.6 * x * x)) * exp(-x * 26) } }

    let stillAt = startOf("still")!, dropAt = startOf("sno")!, outro = startOf("end")!
    let calmIndex = timeline.firstIndex { $0.0 == "calm" }!
    let quietFrom = starts[calmIndex], quietTo = quietFrom + lengths[calmIndex]
    let riseAt = startOf("storm")!

    // The restless opening: a low drone, a heartbeat that speeds up, and a rise into silence.
    pad(0, [45, 52, 57], stillAt, 0.05)
    var at = 0.0
    while at < stillAt - 0.1 { kick(at, 0.28 + 0.25 * at / stillAt); hat(at + 0.25, 0.04); at += max(0.22, 1 - at * 0.045) }
    var low = 0.0
    add(riseAt, stillAt - riseAt, 0.3) { x in
        let p = x / (stillAt - riseAt); low += (0.01 + 0.3 * p * p) * (noise() - low); return low * p * p
    }
    // One bell while you breathe.
    pluck(stillAt + 0.5, 88, 0.12)
    pluck(stillAt + 1.4, 83, 0.08)

    // Then the groove, from the moment Snø appears.
    let chords = [[60, 64, 67], [57, 60, 64], [53, 57, 60], [55, 59, 62]]
    let arpeggio = [0, 1, 2, 1, 2, 0, 1, 2]
    var bar = 0
    var t = dropAt
    while t < outro {
        let chord = chords[bar % 4]
        let soft = t >= quietFrom - 0.1 && t < quietTo - 0.1
        pad(t, chord, 2, soft ? 0.05 : 0.04)
        add(t, 1.9, soft ? 0.09 : 0.14) { x in sin(tau * hz(chord[0] - 24) * x) * min(1, x * 60) * min(1, (1.9 - x) * 8) }
        for step in 0..<8 where !soft || step % 4 == 0 {
            pluck(t + Double(step) * 0.25, chord[arpeggio[step]] + (bar % 8 >= 4 ? 24 : 12), soft ? 0.05 : 0.075, pan: step % 2 == 0 ? -0.3 : 0.3)
        }
        if !soft {
            for b in 0..<4 { kick(t + Double(b) * beat, 0.34); hat(t + Double(b) * beat + 0.25, 0.07) }
            clap(t + beat); clap(t + 3 * beat)
        }
        bar += 1; t += 2
    }
    pad(outro, [48, 64, 67, 72], total - outro, 0.06)

    // Effects that follow the picture.
    for (i, start) in starts.enumerated() where i > 0 && timeline[i].0 != "still" { whoosh(start, timeline[i].0 == "sno" ? 0.4 : 0.2) }
    for (scene, line, typing) in [("late", "when is the exam??", 13.0), ("typing", "CAD due on Thursday", 10), ("question", "Why does the column buckle first?", 19)] {
        for k in 0..<line.count { if let at = moment(scene, 0.3 + Double(k) / typing) { click(at) } }
    }
    for k in 0..<6 { if let at = moment("searching", Double(k) * 0.42) { pop(at, 72 + k) } }
    for k in 0..<5 {
        if let at = moment("screenshot", 3.5 + Double(k) * 0.2) { pop(at, 76 + k * 2) }
        if let at = moment("screenshot", 4.7 + Double(k) * 0.16) { click(at) }
    }
    if let at = moment("dated", 0.9) { pop(at, 91) }
    if let at = moment("reminded", 1.0) { pop(at, 88) }
    for k in 0..<3 { if let at = moment("working", 1.2 + Double(k) * 1.1) { pop(at, 84 + k * 3) } }
    if let at = moment("planned", 5.7) { click(at) }
    if let at = moment("planned", 5.8) { pop(at, 91) }
    for x in [0.6, 0.68] { if let at = moment("grading", x) { click(at) } }
    if let at = moment("end", 3) { for (i, note) in [72, 76, 79, 84].enumerated() { pluck(at + Double(i) * 0.18, note, 0.1) } }

    // No clipping, and a clean end.
    let peak = max(0.001, (left + right).map(abs).max()!)
    for n in left.indices {
        let fade = Float(min(1, (total - Double(n) / rate) / 1.2))
        left[n] *= 0.89 / peak * fade; right[n] *= 0.89 / peak * fade
    }
    if let i = args.firstIndex(of: "--voice") { try addVoice(URL(filePath: args[i + 1]), &left, &right) }
    let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 2)!
    let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(left.count))!
    buffer.frameLength = buffer.frameCapacity
    for n in left.indices { buffer.floatChannelData![0][n] = left[n]; buffer.floatChannelData![1][n] = right[n] }
    let file = try AVAudioFile(forWriting: url, settings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: rate,
                                                           AVNumberOfChannelsKey: 2, AVEncoderBitRateKey: 160_000])
    try file.write(from: buffer)
}

func render(_ t: Double, into context: CGContext) {
    context.saveGState()
    context.translateBy(x: 0, y: H)
    context.scaleBy(x: 1, y: -1)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
    draw(t)
    NSGraphicsContext.restoreGraphicsState()
    context.restoreGState()
}

let space = CGColorSpace(name: CGColorSpace.sRGB)!
let info = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue

if let i = args.firstIndex(of: "--stills") {
    for t in args[i + 1].split(separator: ",").compactMap({ Double($0) }) {
        let context = CGContext(data: nil, width: Int(W), height: Int(H), bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: info)!
        render(t, into: context)
        let data = NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!
        try data.write(to: URL(filePath: "\(output)/t\(String(format: "%05.1f", t)).png"))
    }
    exit(0)
}

let temporary = FileManager.default.temporaryDirectory
let picture = temporary.appending(path: "sno-picture.mp4"), music = temporary.appending(path: "sno-music.m4a")
for url in [picture, music, URL(filePath: output)] { try? FileManager.default.removeItem(at: url) }
try soundtrack(to: music)
let writer = try AVAssetWriter(outputURL: picture, fileType: .mp4)
let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
    AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: Int(W), AVVideoHeightKey: Int(H),
    AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 1_500_000],
])
let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
    kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
    kCVPixelBufferWidthKey as String: Int(W), kCVPixelBufferHeightKey as String: Int(H),
])
writer.add(input)
guard writer.startWriting() else { fatalError("\(writer.error!)") }
writer.startSession(atSourceTime: .zero)
for frame in 0..<Int(total * fps) {
    autoreleasepool {
        while !input.isReadyForMoreMediaData { Thread.sleep(forTimeInterval: 0.005) }
        var buffer: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &buffer)
        CVPixelBufferLockBaseAddress(buffer!, [])
        let context = CGContext(data: CVPixelBufferGetBaseAddress(buffer!), width: Int(W), height: Int(H), bitsPerComponent: 8,
                                bytesPerRow: CVPixelBufferGetBytesPerRow(buffer!), space: space, bitmapInfo: info)!
        render(Double(frame) / fps, into: context)
        CVPixelBufferUnlockBaseAddress(buffer!, [])
        adaptor.append(buffer!, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: CMTimeScale(fps)))
    }
}
input.markAsFinished()
await writer.finishWriting()
guard writer.status == .completed else { fatalError("\(String(describing: writer.error))") }

let mix = AVMutableComposition()
for (url, type) in [(picture, AVMediaType.video), (music, .audio)] {
    let asset = AVURLAsset(url: url)
    let track = try await asset.loadTracks(withMediaType: type)[0]
    let length = min(try await asset.load(.duration), CMTime(seconds: total, preferredTimescale: 600))
    try mix.addMutableTrack(withMediaType: type, preferredTrackID: kCMPersistentTrackID_Invalid)!
        .insertTimeRange(CMTimeRange(start: .zero, duration: length), of: track, at: .zero)
}
let export = AVAssetExportSession(asset: mix, presetName: AVAssetExportPresetPassthrough)!
export.shouldOptimizeForNetworkUse = true
try await export.export(to: URL(filePath: output), as: .mp4)
for url in [picture, music] { try? FileManager.default.removeItem(at: url) }
print("done", total, "seconds")

import AppKit
import SwiftUI

/// The badge's background: snow, and higher up stars and northern lights. Core Animation moves it, so the app
/// draws nothing while it runs. It stands still when motion is turned down or the window is not the active one.
struct RankSky: NSViewRepresentable {
    let rank: Rank
    /// Fades out into whatever lies behind, where the sky has no edge of its own.
    var feathered = false
    @Environment(\.motionDisabled) private var motionDisabled
    @Environment(\.appearsActive) private var appearsActive

    func makeNSView(context: Context) -> RankSkyView { RankSkyView() }

    func updateNSView(_ view: RankSkyView, context: Context) {
        view.show(rank: rank, feathered: feathered, motion: motionDisabled ? .still : appearsActive ? .moving : .paused)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: RankSkyView, context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions()
    }
}

final class RankSkyView: NSView {
    enum Motion { case moving, paused, still }

    private var rank = Rank.allCases[0]
    private var feathered = false
    private var motion = Motion.moving
    private var built = CGSize.zero
    private let sky = CALayer()

    /// Where the sky is shown when motion is turned down.
    private static let stillTime = 3.0
    /// Every animation counts from here, so that the sky looks the same after it is built again.
    private static let epoch = 1e-6

    override var isFlipped: Bool { true }
    /// It is a background, and takes no clicks.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = true
        layer?.addSublayer(sky)
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func show(rank: Rank, feathered: Bool, motion: Motion) {
        if rank != self.rank || feathered != self.feathered {
            (self.rank, self.feathered) = (rank, feathered)
            built = .zero
            needsLayout = true
        }
        if motion != self.motion {
            self.motion = motion
            run()
        }
    }

    override func layout() {
        super.layout()
        guard bounds.size != built, bounds.width > 0, bounds.height > 0 else { return }
        built = bounds.size
        build(bounds.width, bounds.height)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        // Core Animation drops the animations of a view that leaves its window.
        built = .zero
        needsLayout = true
    }

    private func run() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        switch motion {
        case .moving:
            // Goes on from where it stopped.
            if sky.speed == 0 {
                let held = sky.timeOffset
                sky.speed = 1
                sky.timeOffset = 0
                sky.beginTime = 0
                sky.beginTime = sky.convertTime(CACurrentMediaTime(), from: nil) - held
            }
        case .paused:
            if sky.speed != 0 {
                let now = sky.convertTime(CACurrentMediaTime(), from: nil)
                sky.speed = 0
                sky.timeOffset = now
            }
        case .still:
            sky.speed = 0
            sky.timeOffset = Self.stillTime
        }
        CATransaction.commit()
    }

    // MARK: The sky

    /// Fixed numbers per flake or star, so that each keeps its own path.
    private func seed(_ index: Int, _ kind: Int) -> Double {
        let value = sin(Double(index) * 91.7 + Double(kind) * 47.3) * 43758.5
        return value - value.rounded(.down)
    }

    private func build(_ w: Double, _ h: Double) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer {
            CATransaction.commit()
            run()
        }
        sky.sublayers = nil
        sky.frame = CGRect(x: 0, y: 0, width: w, height: h)
        layer?.mask = feathered ? feather(w, h) : nil

        let backdrop = CAGradientLayer()
        backdrop.frame = sky.bounds
        backdrop.colors = rank.sky.map { NSColor($0).cgColor }
        // Across the corners, as a gradient from one corner to the other lies.
        backdrop.startPoint = .zero
        backdrop.endPoint = CGPoint(x: 1, y: 1)
        sky.addSublayer(backdrop)

        if rank.rawValue >= Rank.igloo.rawValue {
            northernLights(w)
            stars(w, h)
        }
        if rank == .summit {
            ridges(w, h)
            shootingStar(w)
        }
        snow(w, h)
        if rank == .ball { snowball(w, h) }
        if rank == .snowman { glows(w, h) }
    }

    /// The bands, drawn once: opening the card builds the sky at every size on the way.
    private static var lights: [String: CGImage] = [:]

    /// Three slow bands. Each is one picture of a wave, slid sideways by exactly one wavelength, over and over.
    private func northernLights(_ w: Double) {
        let colors: [(Double, Double, Double)] = [(0.36, 1, 0.77), (0.47, 0.59, 1), (0.78, 0.51, 1)]
        let wavelength = 2 * Double.pi * 60
        for (band, color) in colors.enumerated() {
            // Wider than the card gets, so that one picture does for every size of it.
            let size = CGSize(width: (max(w, 480) + wavelength).rounded(.up), height: 70)
            let key = "\(band) \(size.width) \(window?.backingScaleFactor ?? 2)"
            let shades = [0, 0.15, 0].map { CGColor(srgbRed: color.0, green: color.1, blue: color.2, alpha: $0) }
            guard let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: shades as CFArray,
                                            locations: nil),
                  let picture = Self.lights[key] ?? picture(size, { context in
                      for x in stride(from: 0.0, to: size.width, by: 2) {
                          let top = 10 + sin(x / 60 + Double(band) * 2) * 10
                          context.saveGState()
                          context.clip(to: CGRect(x: x, y: top, width: 2, height: 50))
                          context.drawLinearGradient(gradient, start: CGPoint(x: x, y: top),
                                                     end: CGPoint(x: x, y: top + 50), options: [])
                          context.restoreGState()
                      }
                  }) else { continue }
            Self.lights[key] = picture
            let light = CALayer()
            light.contents = picture
            light.anchorPoint = .zero
            light.bounds = CGRect(origin: .zero, size: size)
            light.position = CGPoint(x: 0, y: 8 + Double(band) * 14 - 20)
            move(light, "position.x", from: 0, to: -wavelength, every: wavelength / 15)
            sky.addSublayer(light)
        }
    }

    private func stars(_ w: Double, _ h: Double) {
        for i in 0..<22 {
            let star = dot(0.6 + seed(i, 3), .white)
            star.position = CGPoint(x: seed(i, 1) * w, y: seed(i, 2) * h * 0.6)
            let half = Double.pi / 0.6
            let twinkle = animation("opacity", from: 0.1, to: 0.8, every: half)
            twinkle.autoreverses = true
            twinkle.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            twinkle.timeOffset = ((Double(i) * 3 + .pi / 2) / (2 * .pi)).truncatingRemainder(dividingBy: 1) * 2 * half
            star.add(twinkle, forKey: "opacity")
            sky.addSublayer(star)
        }
    }

    private func ridges(_ w: Double, _ h: Double) {
        func ridge(_ points: [(Double, Double)], _ color: NSColor) {
            let path = CGMutablePath()
            path.addLines(between: points.map { CGPoint(x: $0.0 * w, y: h - $0.1) })
            path.closeSubpath()
            let shape = CAShapeLayer()
            shape.path = path
            shape.fillColor = color.cgColor
            sky.addSublayer(shape)
        }
        ridge([(0.45, 0), (0.6, 40), (0.66, 25), (0.75, 52), (0.83, 28), (0.91, 42), (1, 15), (1, 0)],
              NSColor(srgbRed: 0.27, green: 0.2, blue: 0.45, alpha: 1))
        ridge([(0.52, 0), (0.66, 23), (0.73, 13), (0.83, 33), (0.91, 15), (1, 25), (1, 0)],
              NSColor(srgbRed: 0.16, green: 0.11, blue: 0.3, alpha: 1))
    }

    /// A shooting star now and then: 1.8 seconds out of every 12.
    private func shootingStar(_ w: Double) {
        let size = CGSize(width: 57, height: 11)
        guard let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                                        colors: [CGColor(gray: 1, alpha: 0), CGColor(gray: 1, alpha: 1)] as CFArray,
                                        locations: nil),
              let picture = picture(size, { context in
                  context.setLineWidth(1.5)
                  context.move(to: CGPoint(x: 1, y: 1))
                  context.addLine(to: CGPoint(x: 56, y: 10))
                  context.replacePathWithStrokedPath()
                  context.clip()
                  context.drawLinearGradient(gradient, start: CGPoint(x: 1, y: 1), end: CGPoint(x: 56, y: 10), options: [])
              }) else { return }
        let star = CALayer()
        star.contents = picture
        star.anchorPoint = CGPoint(x: 1, y: 1)
        star.bounds = CGRect(origin: .zero, size: size)
        star.opacity = 0
        let share = NSNumber(value: 1.8 / 12)
        let path = CAKeyframeAnimation(keyPath: "position")
        let start = CGPoint(x: w * 0.3, y: 5), end = CGPoint(x: w * 0.85, y: 45)
        path.values = [start, end, end].map { NSValue(point: $0) }
        path.keyTimes = [0, share, 1]
        let glow = CAKeyframeAnimation(keyPath: "opacity")
        glow.values = [0, 1, 0, 0]
        glow.keyTimes = [0, NSNumber(value: 0.9 / 12), share, 1]
        for animation in [path, glow] {
            repeating(animation, every: 12)
            star.add(animation, forKey: animation.keyPath)
        }
        sky.addSublayer(star)
    }

    /// The higher the rank up to the snowman, the more of it.
    private func snow(_ w: Double, _ h: Double) {
        let flakes = [18, 28, 40, 14, 24][rank.rawValue] * (h > 100 ? 2 : 1)
        for i in 0..<flakes {
            let depth = 0.3 + seed(i, 5) * 0.7
            let flake = dot(0.5 + depth * 1.7, NSColor(white: 1, alpha: 0.2 + depth * 0.45))
            flake.position = CGPoint(x: seed(i, 6) * w, y: seed(i, 7) * h)
            // Down and to the side at its own speed, each starting somewhere else on the way.
            let fall = (h + 10) / (4 + depth * 7), across = (w + 6) / ((rank == .snowman ? 7 : 1.5) * depth)
            let down = animation("position.y", from: -5, to: h + 5, every: fall)
            down.timeOffset = seed(i, 7) * fall
            let sideways = animation("position.x", from: -3, to: w + 3, every: across)
            sideways.timeOffset = seed(i, 6) * across
            let sway = animation("transform.translation.x", from: -8, to: 8, every: .pi / 0.4)
            sway.autoreverses = true
            sway.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            sway.timeOffset = ((Double(i) + .pi / 2) / (2 * .pi)).truncatingRemainder(dividingBy: 1) * 2 * .pi / 0.4
            for animation in [down, sideways, sway] { flake.add(animation, forKey: animation.keyPath) }
            sky.addSublayer(flake)
        }
    }

    /// A snowball rolls across and grows.
    private func snowball(_ w: Double, _ h: Double) {
        let trail = CALayer()
        for i in 1..<10 {
            let mark = dot(2.5 - Double(i) * 0.2, NSColor(white: 1, alpha: 0.35 - Double(i) * 0.03))
            mark.position = CGPoint(x: -Double(i) * 9, y: h - 3)
            trail.addSublayer(mark)
        }
        move(trail, "position.x", from: w * 0.15, to: w * 1.15, every: 16)
        sky.addSublayer(trail)

        let ball = dot(4.5, NSColor(srgbRed: 0.92, green: 0.96, blue: 1, alpha: 0.75))
        for i in 0..<3 {
            let angle = Double(i) * 2
            let speck = dot(4.5 * 0.12, NSColor(srgbRed: 0.62, green: 0.75, blue: 0.91, alpha: 1))
            speck.position = CGPoint(x: 4.5 + cos(angle) * 4.5 * 0.55, y: 4.5 + sin(angle) * 4.5 * 0.55)
            ball.addSublayer(speck)
        }
        move(ball, "position.x", from: w * 0.15, to: w * 1.15, every: 16)
        move(ball, "position.y", from: h - 4.5, to: h - 13.5, every: 16)
        move(ball, "transform.scale", from: 1, to: 3, every: 16)
        move(ball, "transform.rotation.z", from: 0, to: 14, every: 16)
        sky.addSublayer(ball)
    }

    private func glows(_ w: Double, _ h: Double) {
        let color = NSColor(srgbRed: 1, green: 0.91, blue: 0.66, alpha: 1)
        let period = 2 * Double.pi / 0.8
        for i in 0..<9 {
            let glow = dot(4.5, color.withAlphaComponent(0.2))
            let core = dot(1.5, color)
            core.position = CGPoint(x: 4.5, y: 4.5)
            glow.addSublayer(core)
            glow.position = CGPoint(x: w * (0.25 + seed(i, 11) * 0.7), y: 8 + seed(i, 12) * (h - 16))
            glow.opacity = 0
            let shine = CAKeyframeAnimation(keyPath: "opacity")
            shine.values = (0...32).map { max(0, sin(Double($0) / 32 * 2 * .pi)) }
            repeating(shine, every: period)
            shine.timeOffset = (Double(i) * 2.3 / (2 * .pi)).truncatingRemainder(dividingBy: 1) * period
            glow.add(shine, forKey: "opacity")
            sky.addSublayer(glow)
        }
    }

    // MARK: Parts

    private func dot(_ radius: Double, _ color: NSColor) -> CALayer {
        let layer = CALayer()
        layer.bounds = CGRect(x: 0, y: 0, width: radius * 2, height: radius * 2)
        layer.cornerRadius = radius
        layer.backgroundColor = color.cgColor
        return layer
    }

    private func repeating(_ animation: CAAnimation, every duration: Double) {
        animation.duration = duration
        animation.repeatCount = .infinity
        animation.beginTime = Self.epoch
        animation.isRemovedOnCompletion = false
        // Snow drifts slowly, and every frame costs the window server a redraw of the glass around it.
        animation.preferredFrameRateRange = CAFrameRateRange(minimum: 20, maximum: 24, preferred: 24)
    }

    private func animation(_ path: String, from: Double, to: Double, every duration: Double) -> CABasicAnimation {
        let animation = CABasicAnimation(keyPath: path)
        animation.fromValue = from
        animation.toValue = to
        repeating(animation, every: duration)
        return animation
    }

    private func move(_ layer: CALayer, _ path: String, from: Double, to: Double, every duration: Double) {
        layer.add(animation(path, from: from, to: to, every: duration), forKey: path)
    }

    /// A picture drawn with y going down, as the sky is.
    private func picture(_ size: CGSize, _ draw: (CGContext) -> Void) -> CGImage? {
        let scale = window?.backingScaleFactor ?? 2
        guard let context = CGContext(data: nil, width: Int(size.width * scale), height: Int(size.height * scale),
                                      bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.scaleBy(x: scale, y: -scale)
        context.translateBy(x: 0, y: -size.height)
        draw(context)
        return context.makeImage()
    }

    private func feather(_ w: Double, _ h: Double) -> CALayer? {
        let inner = CGRect(x: 9, y: 9, width: w - 18, height: h - 18)
        guard inner.width > 0, inner.height > 0 else { return nil }
        let mask = CALayer()
        mask.frame = CGRect(x: 0, y: 0, width: w, height: h)
        mask.shadowPath = CGPath(roundedRect: inner, cornerWidth: min(26, inner.width / 2),
                                 cornerHeight: min(26, inner.height / 2), transform: nil)
        mask.shadowOpacity = 1
        mask.shadowRadius = 9
        mask.shadowOffset = .zero
        return mask
    }
}

import AppKit

/// JTweakz is written normally for search, speech, filenames, and system UI.
/// The wordmark draws its final Z in a mirror instead of substituting another letter.
enum BrandTheme {
    static let ink = NSColor(calibratedRed: 0.10, green: 0.09, blue: 0.18, alpha: 1)
    static let potion = NSColor(calibratedRed: 0.73, green: 0.94, blue: 0.34, alpha: 1)
    static let violet = NSColor(calibratedRed: 0.68, green: 0.53, blue: 1, alpha: 1)
    static let cream = NSColor(calibratedRed: 0.98, green: 0.96, blue: 0.89, alpha: 1)
    static let accent = NSColor(name: "JTweakz accent") { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? violet : NSColor(calibratedRed: 0.38, green: 0.25, blue: 0.66, alpha: 1)
    }
    static let cardBorder = NSColor(name: "JTweakz card border") { appearance in
        (appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? violet : NSColor(calibratedRed: 0.38, green: 0.25, blue: 0.66, alpha: 1)).withAlphaComponent(0.22)
    }
    static let cardFill = NSColor(name: "JTweakz card fill") { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(calibratedRed: 0.13, green: 0.12, blue: 0.18, alpha: 1)
            : NSColor(calibratedRed: 0.99, green: 0.98, blue: 0.95, alpha: 1)
    }

    static func drawWordmark(in rect: NSRect, color: NSColor) {
        let font = NSFont.systemFont(ofSize: rect.height * 0.78, weight: .heavy)
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color, .kern: -rect.height * 0.025]
        let prefix = NSAttributedString(string: "JTweak", attributes: attributes)
        let z = NSAttributedString(string: "Z", attributes: attributes)
        let width = prefix.size().width + z.size().width
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.saveGState()
        let scale = min(1, rect.width / width)
        context.translateBy(x: rect.minX, y: rect.minY + (rect.height - prefix.size().height * scale) / 2)
        context.scaleBy(x: scale, y: scale)
        prefix.draw(at: .zero)
        context.translateBy(x: width, y: 0)
        context.scaleBy(x: -1, y: 1)
        z.draw(at: .zero)
        context.restoreGState()
    }
}

/// A friendly flask, a little electricity, and a Z that escaped the usual rules.
/// The same drawing supplies application artwork, permission guides, and previews.
enum BrandIcon {
    static var flask: NSBezierPath {
        let path = NSBezierPath()
        path.move(to: NSPoint(x: 41, y: 78))
        path.line(to: NSPoint(x: 41, y: 58))
        path.line(to: NSPoint(x: 23, y: 27))
        path.curve(to: NSPoint(x: 30, y: 17), controlPoint1: NSPoint(x: 19, y: 20), controlPoint2: NSPoint(x: 23, y: 17))
        path.line(to: NSPoint(x: 70, y: 17))
        path.curve(to: NSPoint(x: 77, y: 27), controlPoint1: NSPoint(x: 77, y: 17), controlPoint2: NSPoint(x: 81, y: 20))
        path.line(to: NSPoint(x: 59, y: 58))
        path.line(to: NSPoint(x: 59, y: 78))
        path.close()
        return path
    }

    private static func line(_ points: [NSPoint], width: CGFloat, color: NSColor) {
        guard let first = points.first else { return }
        let path = NSBezierPath(); path.move(to: first)
        points.dropFirst().forEach { path.line(to: $0) }
        path.lineWidth = width; path.lineCapStyle = .round; path.lineJoinStyle = .round
        color.setStroke(); path.stroke()
    }

    static func drawFlask(in rect: NSRect, monochrome: Bool = false) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.saveGState()
        context.translateBy(x: rect.minX, y: rect.minY)
        context.scaleBy(x: rect.width / 100, y: rect.height / 100)
        if !monochrome {
            NSGraphicsContext.saveGraphicsState()
            flask.addClip()
            let liquid = NSBezierPath()
            liquid.move(to: NSPoint(x: 15, y: 75))
            liquid.curve(to: NSPoint(x: 85, y: 75), controlPoint1: NSPoint(x: 38, y: 80), controlPoint2: NSPoint(x: 58, y: 70))
            liquid.line(to: NSPoint(x: 85, y: 12)); liquid.line(to: NSPoint(x: 15, y: 12)); liquid.close()
            BrandTheme.potion.setFill(); liquid.fill()
            NSGraphicsContext.restoreGraphicsState()
        }
        let glass: NSColor = monochrome ? .black : BrandTheme.cream
        glass.setStroke(); flask.lineWidth = monochrome ? 7 : 4; flask.lineJoinStyle = .round; flask.stroke()
        line([NSPoint(x: 38, y: 79), NSPoint(x: 62, y: 79)], width: monochrome ? 7 : 5, color: glass)
        if !monochrome {
            // A frothy cap crosses the rim; uneven rivulets visibly spill outside
            // the glass instead of reading as bubbles contained in the flask.
            let foam = NSBezierPath()
            for (x, y, radius) in [(CGFloat(39), CGFloat(79), CGFloat(5)), (44, 83, 6),
                                    (51, 84, 7), (58, 82, 6), (63, 78, 5),
                                    (37, 75, 4), (43, 77, 5), (52, 78, 6), (59, 76, 5)] {
                foam.appendOval(in: NSRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
            }
            let froth = NSColor(calibratedRed: 0.84, green: 0.98, blue: 0.55, alpha: 1)
            froth.setFill(); foam.fill()
            let spill = NSBezierPath()
            spill.move(to: NSPoint(x: 63, y: 78))
            spill.curve(to: NSPoint(x: 65, y: 64), controlPoint1: NSPoint(x: 70, y: 75), controlPoint2: NSPoint(x: 62, y: 68))
            spill.curve(to: NSPoint(x: 67, y: 57), controlPoint1: NSPoint(x: 67, y: 61), controlPoint2: NSPoint(x: 67, y: 61))
            spill.lineWidth = 6; spill.lineCapStyle = .round
            froth.setStroke(); spill.stroke()
            line([NSPoint(x: 37, y: 77), NSPoint(x: 36, y: 69)], width: 4, color: froth)
            let drop = NSBezierPath(ovalIn: NSRect(x: 65, y: 47, width: 4.5, height: 6))
            BrandTheme.potion.setFill(); drop.fill()
            // Small hollow cells and a few light beads make the cap foamy.
            for (x, y, radius) in [(CGFloat(40), CGFloat(79), CGFloat(1.8)), (46, 84, 2.3),
                                    (54, 86, 2), (59, 81, 2.5), (51, 79, 1.7),
                                    (37, 74, 1.3), (63, 76, 1.5), (64.5, 69, 1.2)] {
                let cell = NSBezierPath(ovalIn: NSRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
                BrandTheme.cream.withAlphaComponent(0.8).setFill(); cell.fill()
                BrandTheme.potion.withAlphaComponent(0.8).setStroke(); cell.lineWidth = 0.6; cell.stroke()
            }
        }
        // Mirrored Z: top bar left-to-right, diagonal down to the right, bottom bar.
        line([NSPoint(x: 56, y: 48), NSPoint(x: 43, y: 48), NSPoint(x: 57, y: 28), NSPoint(x: 43, y: 28)],
             width: monochrome ? 5 : 4, color: monochrome ? .black : BrandTheme.ink)
        for (x, y, size) in [(CGFloat(48), CGFloat(88), CGFloat(5)), (60, 97, 3.5), (35, 96, 2.4)] {
            let bubble = NSBezierPath(ovalIn: NSRect(x: x - size / 2, y: y - size / 2, width: size, height: size))
            (monochrome ? NSColor.black : BrandTheme.potion).setFill(); bubble.fill()
        }
        context.restoreGState()
    }

    static func applicationImage(size: CGFloat) -> NSImage {
        NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
            let tile = NSBezierPath(roundedRect: rect.insetBy(dx: size * 0.055, dy: size * 0.055),
                                    xRadius: size * 0.20, yRadius: size * 0.20)
            NSGradient(starting: NSColor(calibratedRed: 0.25, green: 0.18, blue: 0.39, alpha: 1), ending: BrandTheme.ink)?.draw(in: tile, angle: -70)
            NSGraphicsContext.saveGraphicsState(); tile.addClip()
            let orbit = NSBezierPath(ovalIn: NSRect(x: size * 0.12, y: size * 0.20, width: size * 0.76, height: size * 0.54))
            let transform = AffineTransform(translationByX: size / 2, byY: size / 2)
            var rotate = transform; rotate.rotate(byDegrees: -25); rotate.translate(x: -size / 2, y: -size / 2)
            orbit.transform(using: rotate); orbit.lineWidth = size * 0.009
            BrandTheme.violet.withAlphaComponent(0.40).setStroke(); orbit.stroke()
            drawFlask(in: rect.insetBy(dx: size * 0.12, dy: size * 0.09))
            // Off-kilter spark, more curious inventor than ominous laboratory.
            line([NSPoint(x: size * 0.77, y: size * 0.78), NSPoint(x: size * 0.73, y: size * 0.69),
                  NSPoint(x: size * 0.81, y: size * 0.71), NSPoint(x: size * 0.77, y: size * 0.62)],
                 width: size * 0.019, color: BrandTheme.violet)
            NSGraphicsContext.restoreGraphicsState()
            return true
        }
    }

    static func menuBarImage() -> NSImage {
        let image = NSImage(size: NSSize(width: 20, height: 20), flipped: false) { _ in
            drawFlask(in: NSRect(x: 0, y: 0, width: 20, height: 20), monochrome: true)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "JTweakz — potion flask with a backward Z"
        return image
    }
}

/// A static lockup respects Reduce Motion and stays legible in either appearance.
final class BrandLockup: NSView {
    override var intrinsicContentSize: NSSize { NSSize(width: 190, height: 66) }
    override init(frame: NSRect) {
        super.init(frame: frame)
        setAccessibilityElement(true); setAccessibilityRole(.image)
        setAccessibilityLabel("JTweakz. A little mad. A little magic. Logo with a backward Z.")
    }
    required init?(coder: NSCoder) { fatalError("Programmatic interface") }
    override func draw(_ dirtyRect: NSRect) {
        BrandTheme.drawWordmark(in: NSRect(x: 0, y: 23, width: bounds.width, height: 36), color: .labelColor)
        ("A LITTLE MAD. A LITTLE MAGIC." as NSString).draw(at: NSPoint(x: 1, y: 9), withAttributes: [
            .font: NSFont.monospacedSystemFont(ofSize: 8.5, weight: .medium), .foregroundColor: BrandTheme.accent])
    }
}

final class LabWelcomeView: NSView {
    override var intrinsicContentSize: NSSize { NSSize(width: 400, height: 140) }
    override init(frame: NSRect) {
        super.init(frame: frame)
        setAccessibilityElement(true); setAccessibilityRole(.image)
        setAccessibilityLabel("Welcome to the lab. Small experiments. A happier habitat. Make your Mac feel like you.")
    }
    required init?(coder: NSCoder) { fatalError("Programmatic interface") }
    override func draw(_ dirtyRect: NSRect) {
        let panel = NSBezierPath(roundedRect: bounds, xRadius: 16, yRadius: 16)
        BrandTheme.ink.setFill(); panel.fill()
        NSGraphicsContext.saveGraphicsState(); panel.addClip()
        let grid = NSBezierPath(); grid.lineWidth = 0.5
        for x in stride(from: CGFloat(0), through: bounds.width, by: 22) {
            grid.move(to: NSPoint(x: x, y: 0)); grid.line(to: NSPoint(x: x, y: bounds.height))
        }
        for y in stride(from: CGFloat(0), through: bounds.height, by: 22) {
            grid.move(to: NSPoint(x: 0, y: y)); grid.line(to: NSPoint(x: bounds.width, y: y))
        }
        BrandTheme.violet.withAlphaComponent(0.13).setStroke(); grid.stroke()
        ("WELCOME TO THE LAB" as NSString).draw(at: NSPoint(x: 20, y: 107), withAttributes: [
            .font: NSFont.monospacedSystemFont(ofSize: 10, weight: .semibold), .foregroundColor: BrandTheme.potion])
        ("Small experiments.\nA happier habitat." as NSString).draw(in: NSRect(x: 20, y: 42, width: bounds.width - 135, height: 58), withAttributes: [
            .font: NSFont.systemFont(ofSize: 21, weight: .semibold), .foregroundColor: BrandTheme.cream])
        ("Make your Mac feel like you." as NSString).draw(at: NSPoint(x: 20, y: 19), withAttributes: [
            .font: NSFont.systemFont(ofSize: 12), .foregroundColor: BrandTheme.cream.withAlphaComponent(0.75)])
        BrandIcon.drawFlask(in: NSRect(x: bounds.width - 111, y: 15, width: 100, height: 108))
        NSGraphicsContext.restoreGraphicsState()
    }
}

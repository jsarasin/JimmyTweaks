import AppKit

/// Little companions for the encouragement line, separate from activity icons.
enum TimelyEncouragementArt {
    enum Character: String, CaseIterable {
        case sunflower, goldenStar, twinkleStar, shootingStar, diamond, amethyst, emerald
        case pebble, riverStone, oak, pine, broccoli, mushroom, cloud
        case sun, moon, planet, comet, rainbow, raindrop, snowflake, leaf, cactus, bamboo, daisy, tulip, acorn, pinecone
        case strawberry, apple, pear, orange, lemon, watermelon, avocado, carrot, peaPod, pumpkin, cupcake, toast, teacup, coffeeBean

        var title: String {
            switch self {
            case .sunflower: return "Smiling sunflower"
            case .goldenStar: return "Happy golden star"
            case .twinkleStar: return "Twinkling lavender star"
            case .shootingStar: return "Cheerful shooting star"
            case .diamond: return "Smiling blue diamond"
            case .amethyst: return "Happy amethyst crystals"
            case .emerald: return "Smiling emerald"
            case .pebble: return "Friendly smooth pebble"
            case .riverStone: return "Winking river stone"
            case .oak: return "Happy leafy tree"
            case .pine: return "Smiling pine tree"
            case .broccoli: return "Cheerful broccoli"
            case .mushroom: return "Smiling mushroom"
            case .cloud: return "Happy little cloud"
            case .sun: return "Beaming sunshine"
            case .moon: return "Sleepy smiling moon"
            case .planet: return "Friendly ringed planet"
            case .comet: return "Grinning little comet"
            case .rainbow: return "Happy rainbow"
            case .raindrop: return "Smiling raindrop"
            case .snowflake: return "Cheerful snowflake"
            case .leaf: return "Winking green leaf"
            case .cactus: return "Friendly cactus"
            case .bamboo: return "Happy bamboo"
            case .daisy: return "Smiling daisy"
            case .tulip: return "Cheerful pink tulip"
            case .acorn: return "Happy little acorn"
            case .pinecone: return "Smiling pinecone"
            case .strawberry: return "Sweet smiling strawberry"
            case .apple: return "Happy red apple"
            case .pear: return "Cheerful green pear"
            case .orange: return "Smiling orange"
            case .lemon: return "Winking lemon"
            case .watermelon: return "Happy watermelon slice"
            case .avocado: return "Smiling avocado"
            case .carrot: return "Cheerful carrot"
            case .peaPod: return "Three happy peas"
            case .pumpkin: return "Friendly pumpkin"
            case .cupcake: return "Happy little cupcake"
            case .toast: return "Smiling buttered toast"
            case .teacup: return "Cheerful teacup"
            case .coffeeBean: return "Winking coffee bean"
            }
        }
    }

    private static var cache: [Character: NSImage] = [:]
    static func image(_ character: Character) -> NSImage {
        if let image = cache[character] { return image }
        let image = NSImage(size: NSSize(width: 64, height: 64), flipped: false) { _ in
            draw(character); return true
        }
        image.accessibilityDescription = character.title
        cache[character] = image; return image
    }

    private static func draw(_ character: Character) {
        let ink = NSColor(calibratedRed: 0.14, green: 0.19, blue: 0.27, alpha: 1)
        let yellow = NSColor(calibratedRed: 1, green: 0.79, blue: 0.25, alpha: 1)
        let green = NSColor(calibratedRed: 0.35, green: 0.76, blue: 0.43, alpha: 1)
        let mint = NSColor(calibratedRed: 0.64, green: 0.91, blue: 0.63, alpha: 1)
        let blue = NSColor(calibratedRed: 0.35, green: 0.78, blue: 0.98, alpha: 1)
        let purple = NSColor(calibratedRed: 0.73, green: 0.58, blue: 0.96, alpha: 1)
        let pink = NSColor(calibratedRed: 1, green: 0.55, blue: 0.65, alpha: 1)
        let cream = NSColor(calibratedRed: 1, green: 0.94, blue: 0.77, alpha: 1)
        let brown = NSColor(calibratedRed: 0.67, green: 0.44, blue: 0.28, alpha: 1)
        let orange = NSColor(calibratedRed: 1, green: 0.61, blue: 0.25, alpha: 1)
        let red = NSColor(calibratedRed: 0.98, green: 0.36, blue: 0.40, alpha: 1)
        func paint(_ path: NSBezierPath, _ fill: NSColor) {
            fill.setFill(); path.fill(); ink.setStroke()
            path.lineWidth = 2.2; path.lineJoinStyle = .round; path.lineCapStyle = .round; path.stroke()
        }
        func oval(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ fill: NSColor) {
            paint(NSBezierPath(ovalIn: NSRect(x: x, y: y, width: w, height: h)), fill)
        }
        func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ fill: NSColor, _ radius: CGFloat = 4) {
            paint(NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: radius, yRadius: radius), fill)
        }
        func shape(_ points: [(CGFloat, CGFloat)], _ fill: NSColor) {
            let path = NSBezierPath(); guard let first = points.first else { return }
            path.move(to: NSPoint(x: first.0, y: first.1))
            for point in points.dropFirst() { path.line(to: NSPoint(x: point.0, y: point.1)) }
            path.close(); paint(path, fill)
        }
        func line(_ points: [(CGFloat, CGFloat)], _ color: NSColor = ink, _ width: CGFloat = 2) {
            let path = NSBezierPath(); guard let first = points.first else { return }
            path.move(to: NSPoint(x: first.0, y: first.1))
            for point in points.dropFirst() { path.line(to: NSPoint(x: point.0, y: point.1)) }
            color.setStroke(); path.lineWidth = width; path.lineCapStyle = .round; path.lineJoinStyle = .round; path.stroke()
        }
        func face(_ x: CGFloat, _ y: CGFloat, wink: Bool = false) {
            ink.setFill()
            NSBezierPath(ovalIn: NSRect(x: x - 8, y: y + 2, width: 3.4, height: 4.6)).fill()
            if wink { line([(x + 5, y + 3), (x + 8, y + 4)], ink, 2) }
            else { NSBezierPath(ovalIn: NSRect(x: x + 5, y: y + 2, width: 3.4, height: 4.6)).fill() }
            let smile = NSBezierPath(); smile.move(to: NSPoint(x: x - 4, y: y - 2))
            smile.curve(to: NSPoint(x: x + 5, y: y - 2), controlPoint1: NSPoint(x: x - 2, y: y - 8), controlPoint2: NSPoint(x: x + 3, y: y - 8))
            ink.setStroke(); smile.lineWidth = 1.8; smile.lineCapStyle = .round; smile.stroke()
            pink.withAlphaComponent(0.65).setFill()
            for dx: CGFloat in [-12, 9] { NSBezierPath(ovalIn: NSRect(x: x + dx, y: y - 2, width: 5, height: 2.8)).fill() }
        }
        func star(_ x: CGFloat, _ y: CGFloat, radius: CGFloat, points: Int, fill: NSColor) {
            let vertices = (0..<(points * 2)).map { index -> (CGFloat, CGFloat) in
                let angle = CGFloat.pi / 2 + CGFloat(index) * .pi / CGFloat(points)
                let distance = index.isMultiple(of: 2) ? radius : radius * 0.48
                return (x + cos(angle) * distance, y + sin(angle) * distance)
            }
            shape(vertices, fill)
        }
        switch character {
        case .sunflower:
            line([(32, 7), (32, 33)], ink, 6); line([(32, 7), (32, 33)], green, 3.5)
            let leaf = NSBezierPath(); leaf.move(to: NSPoint(x: 31, y: 16))
            leaf.curve(to: NSPoint(x: 15, y: 22), controlPoint1: NSPoint(x: 15, y: 12), controlPoint2: NSPoint(x: 14, y: 17))
            leaf.curve(to: NSPoint(x: 31, y: 16), controlPoint1: NSPoint(x: 23, y: 26), controlPoint2: NSPoint(x: 29, y: 20)); paint(leaf, green)
            for index in 0..<12 {
                NSGraphicsContext.saveGraphicsState()
                let transform = NSAffineTransform(); transform.translateX(by: 32, yBy: 40); transform.rotate(byDegrees: CGFloat(index) * 30); transform.concat()
                oval(-4, 9, 8, 14, yellow)
                NSGraphicsContext.restoreGraphicsState()
            }
            oval(19, 27, 26, 26, cream); face(32, 39)
        case .goldenStar:
            star(32, 31, radius: 28, points: 5, fill: yellow); face(32, 30)
            line([(19, 39), (23, 43)], cream, 2.5)
        case .twinkleStar:
            star(32, 32, radius: 29, points: 4, fill: purple); face(32, 31, wink: true)
            oval(7, 48, 4, 4, cream); oval(51, 11, 4, 4, yellow)
        case .shootingStar:
            line([(6, 12), (15, 15), (30, 28)], pink, 7)
            line([(7, 22), (18, 24), (29, 32)], blue, 5)
            line([(14, 8), (24, 14), (33, 25)], purple, 4)
            star(40, 39, radius: 22, points: 5, fill: yellow); face(40, 38)
        case .diamond:
            shape([(7, 40), (18, 55), (46, 55), (57, 40), (32, 8)], blue)
            shape([(7, 40), (22, 40), (32, 8)], NSColor(calibratedRed: 0.22, green: 0.60, blue: 0.91, alpha: 1))
            shape([(18, 55), (26, 55), (22, 40), (7, 40)], .white.withAlphaComponent(0.8))
            line([(22, 40), (42, 40), (46, 55)], ink, 1.4); face(32, 33)
        case .amethyst:
            shape([(8, 10), (7, 30), (16, 41), (25, 30), (25, 10)], purple)
            shape([(39, 10), (39, 34), (49, 46), (58, 34), (57, 10)], NSColor(calibratedRed: 0.88, green: 0.65, blue: 0.96, alpha: 1))
            shape([(21, 10), (20, 44), (31, 61), (43, 44), (43, 10)], purple)
            line([(24, 43), (31, 54)], .white.withAlphaComponent(0.8), 2.5); face(32, 29)
        case .emerald:
            shape([(18, 8), (8, 21), (8, 44), (21, 57), (44, 57), (56, 44), (56, 21), (44, 8)], green)
            rect(19, 18, 26, 29, mint, 5)
            line([(9, 44), (19, 43)], ink, 1.2); line([(44, 44), (55, 44)], ink, 1.2)
            line([(20, 19), (18, 9)], ink, 1.2); line([(44, 19), (44, 9)], ink, 1.2)
            face(32, 31)
        case .pebble:
            let stone = NSBezierPath(); stone.move(to: NSPoint(x: 8, y: 19))
            stone.curve(to: NSPoint(x: 23, y: 47), controlPoint1: NSPoint(x: 5, y: 34), controlPoint2: NSPoint(x: 12, y: 46))
            stone.curve(to: NSPoint(x: 57, y: 23), controlPoint1: NSPoint(x: 44, y: 53), controlPoint2: NSPoint(x: 56, y: 39))
            stone.curve(to: NSPoint(x: 8, y: 19), controlPoint1: NSPoint(x: 64, y: 8), controlPoint2: NSPoint(x: 15, y: 6))
            paint(stone, NSColor(calibratedRed: 0.73, green: 0.74, blue: 0.73, alpha: 1))
            line([(17, 39), (23, 43), (30, 44)], .white.withAlphaComponent(0.65), 3); face(32, 28)
        case .riverStone:
            oval(12, 7, 41, 49, NSColor(calibratedRed: 0.61, green: 0.73, blue: 0.79, alpha: 1))
            line([(21, 45), (26, 49), (33, 50)], .white.withAlphaComponent(0.7), 3); face(32, 30, wink: true)
        case .oak:
            rect(26, 5, 13, 29, brown); line([(28, 9), (28, 17)], cream, 1.5)
            let crown = NSBezierPath(); crown.move(to: NSPoint(x: 16, y: 26))
            crown.curve(to: NSPoint(x: 10, y: 45), controlPoint1: NSPoint(x: 2, y: 26), controlPoint2: NSPoint(x: 2, y: 42))
            crown.curve(to: NSPoint(x: 29, y: 57), controlPoint1: NSPoint(x: 8, y: 58), controlPoint2: NSPoint(x: 20, y: 63))
            crown.curve(to: NSPoint(x: 50, y: 48), controlPoint1: NSPoint(x: 41, y: 65), controlPoint2: NSPoint(x: 54, y: 61))
            crown.curve(to: NSPoint(x: 47, y: 26), controlPoint1: NSPoint(x: 65, y: 45), controlPoint2: NSPoint(x: 61, y: 27))
            crown.curve(to: NSPoint(x: 16, y: 26), controlPoint1: NSPoint(x: 36, y: 21), controlPoint2: NSPoint(x: 25, y: 23))
            paint(crown, green); face(32, 40); line([(14, 47), (18, 51)], mint, 3)
        case .pine:
            rect(26, 5, 12, 16, brown)
            shape([(8, 19), (18, 35), (12, 35), (23, 48), (18, 48), (32, 62), (46, 48), (41, 48), (52, 35), (46, 35), (57, 19)], green)
            line([(19, 24), (23, 24)], mint, 2); face(32, 30)
        case .broccoli:
            shape([(22, 7), (24, 28), (17, 37), (26, 41), (32, 31), (39, 41), (48, 37), (40, 27), (43, 7)], mint)
            oval(6, 32, 22, 22, green); oval(36, 32, 22, 22, green); oval(21, 43, 23, 18, green)
            oval(17, 29, 30, 28, green); face(32, 40)
            line([(28, 10), (29, 23)], green, 2); line([(37, 10), (36, 20)], green, 2)
        case .mushroom:
            rect(23, 7, 19, 30, cream, 8)
            let cap = NSBezierPath(); cap.move(to: NSPoint(x: 7, y: 31))
            cap.curve(to: NSPoint(x: 57, y: 31), controlPoint1: NSPoint(x: 8, y: 67), controlPoint2: NSPoint(x: 55, y: 67))
            cap.curve(to: NSPoint(x: 7, y: 31), controlPoint1: NSPoint(x: 47, y: 25), controlPoint2: NSPoint(x: 17, y: 25)); paint(cap, pink)
            for (x, y, r): (CGFloat, CGFloat, CGFloat) in [(17, 38, 5), (32, 46, 6), (45, 36, 4)] {
                NSColor.white.withAlphaComponent(0.85).setFill(); NSBezierPath(ovalIn: NSRect(x: x - r, y: y - r, width: r * 2, height: r * 2)).fill()
            }
            face(32, 21)
        case .cloud:
            let cloud = NSBezierPath(); cloud.move(to: NSPoint(x: 15, y: 18))
            cloud.curve(to: NSPoint(x: 13, y: 43), controlPoint1: NSPoint(x: 1, y: 17), controlPoint2: NSPoint(x: 1, y: 42))
            cloud.curve(to: NSPoint(x: 41, y: 47), controlPoint1: NSPoint(x: 12, y: 62), controlPoint2: NSPoint(x: 37, y: 65))
            cloud.curve(to: NSPoint(x: 51, y: 18), controlPoint1: NSPoint(x: 63, y: 55), controlPoint2: NSPoint(x: 68, y: 19))
            cloud.close(); paint(cloud, NSColor(calibratedRed: 0.85, green: 0.95, blue: 1, alpha: 1)); face(32, 33)
        case .sun:
            for index in 0..<12 {
                let angle = CGFloat(index) * .pi / 6
                line([(32 + cos(angle) * 24, 32 + sin(angle) * 24), (32 + cos(angle) * 29, 32 + sin(angle) * 29)], orange, 3)
            }
            oval(12, 12, 40, 40, yellow); face(32, 32)
        case .moon:
            let moon = NSBezierPath(); moon.move(to: NSPoint(x: 49, y: 57))
            moon.curve(to: NSPoint(x: 49, y: 7), controlPoint1: NSPoint(x: 1, y: 67), controlPoint2: NSPoint(x: 1, y: -1))
            moon.curve(to: NSPoint(x: 49, y: 57), controlPoint1: NSPoint(x: 35, y: 17), controlPoint2: NSPoint(x: 35, y: 47))
            paint(moon, cream); face(26, 31, wink: true); star(51, 35, radius: 7, points: 4, fill: yellow)
        case .planet:
            oval(5, 24, 54, 16, purple); oval(13, 12, 39, 42, blue)
            let ring = NSBezierPath(); ring.move(to: NSPoint(x: 7, y: 29))
            ring.curve(to: NSPoint(x: 58, y: 35), controlPoint1: NSPoint(x: 5, y: 12), controlPoint2: NSPoint(x: 58, y: 21))
            purple.setStroke(); ring.lineWidth = 5; ring.lineCapStyle = .round; ring.stroke(); face(32, 35)
        case .comet:
            shape([(14, 28), (6, 57), (27, 46), (28, 61), (49, 38)], orange)
            shape([(21, 30), (15, 48), (35, 39), (36, 50), (48, 32)], yellow)
            oval(17, 7, 43, 42, NSColor(calibratedRed: 1, green: 0.76, blue: 0.57, alpha: 1)); face(39, 27)
        case .rainbow:
            for (radius, color): (CGFloat, NSColor) in [(25, pink), (19, yellow), (13, blue)] {
                let arc = NSBezierPath(); arc.appendArc(withCenter: NSPoint(x: 32, y: 19), radius: radius, startAngle: 0, endAngle: 180)
                color.setStroke(); arc.lineWidth = 6; arc.lineCapStyle = .round; arc.stroke()
            }
            rect(15, 8, 34, 22, cream, 10); face(32, 20)
        case .raindrop:
            let drop = NSBezierPath(); drop.move(to: NSPoint(x: 32, y: 60))
            drop.curve(to: NSPoint(x: 10, y: 25), controlPoint1: NSPoint(x: 27, y: 46), controlPoint2: NSPoint(x: 10, y: 38))
            drop.curve(to: NSPoint(x: 54, y: 25), controlPoint1: NSPoint(x: 7, y: -1), controlPoint2: NSPoint(x: 57, y: -1))
            drop.curve(to: NSPoint(x: 32, y: 60), controlPoint1: NSPoint(x: 54, y: 38), controlPoint2: NSPoint(x: 37, y: 46))
            paint(drop, blue); line([(18, 28), (21, 36)], .white.withAlphaComponent(0.7), 3); face(32, 26)
        case .snowflake:
            for index in 0..<6 {
                let angle = CGFloat(index) * .pi / 3
                line([(32, 32), (32 + cos(angle) * 28, 32 + sin(angle) * 28)], blue, 4)
                for offset: CGFloat in [-0.24, 0.24] {
                    line([(32 + cos(angle) * 19, 32 + sin(angle) * 19), (32 + cos(angle + offset) * 26, 32 + sin(angle + offset) * 26)], blue, 3)
                }
            }
            oval(18, 18, 28, 28, NSColor(calibratedRed: 0.80, green: 0.94, blue: 1, alpha: 1)); face(32, 31)
        case .leaf:
            let leaf = NSBezierPath(); leaf.move(to: NSPoint(x: 10, y: 10))
            leaf.curve(to: NSPoint(x: 53, y: 58), controlPoint1: NSPoint(x: 1, y: 46), controlPoint2: NSPoint(x: 30, y: 62))
            leaf.curve(to: NSPoint(x: 10, y: 10), controlPoint1: NSPoint(x: 62, y: 28), controlPoint2: NSPoint(x: 37, y: 3))
            paint(leaf, mint); line([(8, 5), (22, 21)], green, 3); line([(37, 42), (48, 53)], green, 2); face(31, 31, wink: true)
        case .cactus:
            line([(25, 29), (12, 29), (12, 43)], ink, 12); line([(25, 29), (12, 29), (12, 43)], green, 8)
            line([(38, 35), (51, 35), (51, 49)], ink, 12); line([(38, 35), (51, 35), (51, 49)], green, 8)
            rect(22, 7, 20, 49, mint, 10); face(32, 31)
            line([(27, 14), (27, 19)], green, 1.5); oval(26, 51, 12, 9, pink)
        case .bamboo:
            rect(13, 8, 12, 42, green, 5); rect(28, 6, 17, 51, mint, 6)
            for y: CGFloat in [17, 34, 49] { line([(29, y), (44, y)], green, 2) }
            shape([(44, 44), (58, 52), (54, 39)], green); shape([(27, 51), (10, 60), (17, 45)], green)
            face(36, 28)
        case .daisy:
            line([(32, 6), (32, 30)], green, 4)
            for index in 0..<8 {
                NSGraphicsContext.saveGraphicsState()
                let transform = NSAffineTransform(); transform.translateX(by: 32, yBy: 39); transform.rotate(byDegrees: CGFloat(index) * 45); transform.concat()
                oval(-5, 7, 10, 16, .white); NSGraphicsContext.restoreGraphicsState()
            }
            oval(20, 27, 24, 24, yellow); face(32, 38, wink: true)
        case .tulip:
            line([(32, 5), (32, 32)], green, 4)
            shape([(31, 12), (13, 22), (18, 10)], green); shape([(33, 19), (50, 28), (47, 15)], mint)
            let flower = NSBezierPath(); flower.move(to: NSPoint(x: 12, y: 56))
            flower.line(to: NSPoint(x: 24, y: 47)); flower.line(to: NSPoint(x: 32, y: 60)); flower.line(to: NSPoint(x: 41, y: 47)); flower.line(to: NSPoint(x: 53, y: 56))
            flower.curve(to: NSPoint(x: 12, y: 56), controlPoint1: NSPoint(x: 55, y: 12), controlPoint2: NSPoint(x: 10, y: 12))
            paint(flower, pink); face(32, 38)
        case .acorn:
            oval(14, 8, 36, 40, cream); rect(10, 37, 44, 15, brown, 7)
            line([(32, 52), (35, 59)], brown, 5); face(32, 28)
            for x: CGFloat in [19, 29, 39] { line([(x, 41), (x + 4, 47)], cream, 1.4) }
        case .pinecone:
            oval(14, 6, 36, 49, brown); line([(31, 54), (33, 60)], brown, 4)
            for y: CGFloat in [17, 29, 41] {
                line([(18, y), (24, y - 4), (31, y), (38, y - 4), (46, y)], cream, 1.6)
            }
            oval(19, 18, 27, 23, NSColor(calibratedRed: 0.84, green: 0.65, blue: 0.43, alpha: 1)); face(32, 29)
        case .strawberry:
            let berry = NSBezierPath(); berry.move(to: NSPoint(x: 32, y: 7))
            berry.curve(to: NSPoint(x: 11, y: 43), controlPoint1: NSPoint(x: 23, y: 7), controlPoint2: NSPoint(x: 7, y: 30))
            berry.curve(to: NSPoint(x: 53, y: 43), controlPoint1: NSPoint(x: 10, y: 58), controlPoint2: NSPoint(x: 54, y: 58))
            berry.curve(to: NSPoint(x: 32, y: 7), controlPoint1: NSPoint(x: 57, y: 29), controlPoint2: NSPoint(x: 40, y: 7))
            paint(berry, red); shape([(15, 51), (28, 50), (32, 60), (37, 51), (49, 53), (41, 43), (23, 43)], green)
            for (x, y): (CGFloat, CGFloat) in [(18, 38), (46, 38), (23, 19), (41, 19)] { line([(x, y), (x + 1, y - 2)], cream, 1.8) }
            face(32, 32)
        case .apple:
            let apple = NSBezierPath(); apple.move(to: NSPoint(x: 32, y: 47))
            apple.curve(to: NSPoint(x: 10, y: 29), controlPoint1: NSPoint(x: 10, y: 61), controlPoint2: NSPoint(x: 4, y: 43))
            apple.curve(to: NSPoint(x: 32, y: 9), controlPoint1: NSPoint(x: 13, y: 8), controlPoint2: NSPoint(x: 24, y: 3))
            apple.curve(to: NSPoint(x: 54, y: 29), controlPoint1: NSPoint(x: 43, y: 1), controlPoint2: NSPoint(x: 53, y: 15))
            apple.curve(to: NSPoint(x: 32, y: 47), controlPoint1: NSPoint(x: 64, y: 51), controlPoint2: NSPoint(x: 46, y: 57))
            paint(apple, red); line([(32, 47), (35, 58)], brown, 4)
            shape([(35, 53), (48, 60), (45, 49)], green); face(32, 29)
        case .pear:
            let pear = NSBezierPath(); pear.move(to: NSPoint(x: 32, y: 55))
            pear.curve(to: NSPoint(x: 9, y: 22), controlPoint1: NSPoint(x: 18, y: 57), controlPoint2: NSPoint(x: 24, y: 37))
            pear.curve(to: NSPoint(x: 55, y: 22), controlPoint1: NSPoint(x: 3, y: -1), controlPoint2: NSPoint(x: 61, y: -1))
            pear.curve(to: NSPoint(x: 32, y: 55), controlPoint1: NSPoint(x: 40, y: 37), controlPoint2: NSPoint(x: 46, y: 57))
            paint(pear, mint); line([(32, 54), (36, 61)], brown, 3); face(32, 25)
        case .orange:
            oval(9, 6, 46, 46, orange); line([(32, 52), (32, 57)], brown, 3)
            shape([(32, 54), (47, 61), (47, 51)], green); face(32, 28)
            line([(16, 35), (17, 39)], cream, 2)
        case .lemon:
            let lemon = NSBezierPath(); lemon.move(to: NSPoint(x: 5, y: 30))
            lemon.curve(to: NSPoint(x: 59, y: 30), controlPoint1: NSPoint(x: 16, y: 60), controlPoint2: NSPoint(x: 46, y: 59))
            lemon.curve(to: NSPoint(x: 5, y: 30), controlPoint1: NSPoint(x: 46, y: 2), controlPoint2: NSPoint(x: 16, y: 1))
            paint(lemon, yellow); face(32, 30, wink: true); line([(15, 38), (20, 43)], cream, 2)
        case .watermelon:
            let rind = NSBezierPath(); rind.move(to: NSPoint(x: 5, y: 49)); rind.line(to: NSPoint(x: 59, y: 49))
            rind.curve(to: NSPoint(x: 5, y: 49), controlPoint1: NSPoint(x: 54, y: -6), controlPoint2: NSPoint(x: 10, y: -6)); paint(rind, green)
            let flesh = NSBezierPath(); flesh.move(to: NSPoint(x: 11, y: 46)); flesh.line(to: NSPoint(x: 53, y: 46))
            flesh.curve(to: NSPoint(x: 11, y: 46), controlPoint1: NSPoint(x: 47, y: 8), controlPoint2: NSPoint(x: 17, y: 8)); paint(flesh, pink)
            for x: CGFloat in [20, 32, 44] { line([(x, 41), (x, 39)], ink, 1.7) }; face(32, 30)
        case .avocado:
            let avocado = NSBezierPath(); avocado.move(to: NSPoint(x: 32, y: 59))
            avocado.curve(to: NSPoint(x: 10, y: 22), controlPoint1: NSPoint(x: 17, y: 58), controlPoint2: NSPoint(x: 17, y: 37))
            avocado.curve(to: NSPoint(x: 54, y: 22), controlPoint1: NSPoint(x: 4, y: -2), controlPoint2: NSPoint(x: 60, y: -2))
            avocado.curve(to: NSPoint(x: 32, y: 59), controlPoint1: NSPoint(x: 48, y: 37), controlPoint2: NSPoint(x: 48, y: 58)); paint(avocado, green)
            oval(17, 10, 30, 38, mint); oval(23, 15, 18, 18, brown); face(32, 39)
        case .carrot:
            line([(30, 49), (20, 61)], green, 5); line([(32, 49), (34, 62)], mint, 5); line([(35, 49), (47, 59)], green, 5)
            let carrot = NSBezierPath(); carrot.move(to: NSPoint(x: 17, y: 47))
            carrot.curve(to: NSPoint(x: 47, y: 47), controlPoint1: NSPoint(x: 17, y: 57), controlPoint2: NSPoint(x: 47, y: 57))
            carrot.line(to: NSPoint(x: 30, y: 4)); carrot.close(); paint(carrot, orange)
            face(32, 40); line([(27, 18), (32, 19)], brown, 1.4)
        case .peaPod:
            let pod = NSBezierPath(); pod.move(to: NSPoint(x: 6, y: 9))
            pod.curve(to: NSPoint(x: 58, y: 56), controlPoint1: NSPoint(x: 1, y: 46), controlPoint2: NSPoint(x: 26, y: 65))
            pod.curve(to: NSPoint(x: 6, y: 9), controlPoint1: NSPoint(x: 63, y: 20), controlPoint2: NSPoint(x: 33, y: 1)); paint(pod, green)
            for (x, y): (CGFloat, CGFloat) in [(19, 21), (32, 33), (45, 45)] {
                oval(x - 9, y - 9, 18, 18, mint)
                NSGraphicsContext.saveGraphicsState(); let transform = NSAffineTransform(); transform.translateX(by: x, yBy: y); transform.scale(by: 0.55); transform.concat(); face(0, 0); NSGraphicsContext.restoreGraphicsState()
            }
        case .pumpkin:
            line([(32, 45), (35, 58), (42, 58)], brown, 5)
            oval(8, 10, 27, 40, orange); oval(29, 10, 27, 40, orange); oval(20, 8, 24, 44, NSColor(calibratedRed: 1, green: 0.71, blue: 0.30, alpha: 1)); face(32, 29)
        case .cupcake:
            shape([(15, 30), (20, 7), (46, 7), (51, 30)], blue)
            line([(25, 10), (23, 25)], .white.withAlphaComponent(0.6), 1.5); line([(41, 10), (43, 25)], .white.withAlphaComponent(0.6), 1.5)
            oval(9, 25, 46, 22, pink); oval(18, 37, 29, 18, pink); oval(26, 48, 13, 12, cream); face(32, 36)
        case .toast:
            let bread = NSBezierPath(); bread.move(to: NSPoint(x: 14, y: 9)); bread.line(to: NSPoint(x: 14, y: 36))
            bread.curve(to: NSPoint(x: 12, y: 51), controlPoint1: NSPoint(x: 4, y: 37), controlPoint2: NSPoint(x: 4, y: 49))
            bread.curve(to: NSPoint(x: 52, y: 51), controlPoint1: NSPoint(x: 22, y: 61), controlPoint2: NSPoint(x: 42, y: 61))
            bread.curve(to: NSPoint(x: 50, y: 36), controlPoint1: NSPoint(x: 61, y: 49), controlPoint2: NSPoint(x: 60, y: 37))
            bread.line(to: NSPoint(x: 50, y: 9)); bread.close(); paint(bread, brown)
            rect(19, 13, 26, 35, cream, 6); rect(27, 37, 15, 12, yellow, 3); face(32, 28)
        case .teacup:
            oval(39, 20, 20, 23, cream); oval(43, 24, 12, 15, blue)
            rect(9, 14, 37, 33, cream, 9); oval(9, 41, 37, 10, brown)
            line([(13, 10), (49, 10)], blue, 4); line([(23, 54), (20, 58), (23, 61)], .white.withAlphaComponent(0.8), 2); face(28, 31)
        case .coffeeBean:
            oval(10, 7, 44, 50, NSColor(calibratedRed: 0.75, green: 0.53, blue: 0.36, alpha: 1))
            let seam = NSBezierPath(); seam.move(to: NSPoint(x: 37, y: 52))
            seam.curve(to: NSPoint(x: 38, y: 12), controlPoint1: NSPoint(x: 50, y: 38), controlPoint2: NSPoint(x: 28, y: 28))
            cream.setStroke(); seam.lineWidth = 3; seam.stroke(); face(27, 31, wink: true)
        }
    }
}

/// Original 64-point cartoon drawings, matching the app's code-native sidebar artwork.
/// Cached on demand; no downloaded icon packs, emoji fonts, or large image resources.
enum TimelyIconArt {
    private static var cache: [String: NSImage] = [:]
    static let nextArrow: NSImage = {
        let image = NSImage(size: NSSize(width: 54, height: 72), flipped: false) { _ in
            let arrow = NSBezierPath()
            arrow.move(to: NSPoint(x: 7, y: 22))
            arrow.line(to: NSPoint(x: 26, y: 22))
            arrow.line(to: NSPoint(x: 26, y: 7))
            arrow.line(to: NSPoint(x: 49, y: 36))
            arrow.line(to: NSPoint(x: 26, y: 65))
            arrow.line(to: NSPoint(x: 26, y: 50))
            arrow.line(to: NSPoint(x: 7, y: 50)); arrow.close()
            NSGraphicsContext.saveGraphicsState()
            let shadow = NSShadow(); shadow.shadowColor = NSColor.systemBlue.withAlphaComponent(0.35)
            shadow.shadowBlurRadius = 4; shadow.shadowOffset = NSSize(width: 0, height: -2); shadow.set()
            NSColor.systemBlue.setFill(); arrow.fill()
            NSGraphicsContext.restoreGraphicsState()
            NSGradient(starting: NSColor(calibratedRed: 0.08, green: 0.40, blue: 0.96, alpha: 1), ending: NSColor(calibratedRed: 0.29, green: 0.78, blue: 1, alpha: 1))?.draw(in: arrow, angle: 90)
            NSColor(calibratedRed: 0.04, green: 0.22, blue: 0.51, alpha: 1).setStroke()
            arrow.lineWidth = 2.5; arrow.lineJoinStyle = .round; arrow.stroke()
            let shine = NSBezierPath(); shine.move(to: NSPoint(x: 12, y: 44)); shine.line(to: NSPoint(x: 30, y: 44)); shine.line(to: NSPoint(x: 30, y: 52))
            NSColor.white.withAlphaComponent(0.65).setStroke(); shine.lineWidth = 2.5; shine.lineCapStyle = .round; shine.lineJoinStyle = .round; shine.stroke()
            return true
        }
        image.accessibilityDescription = "Next activity"
        return image
    }()
    static func image(_ id: String) -> NSImage {
        let key = TimelyIcons.icon(id).id
        if let image = cache[key] { return image }
        let image = NSImage(size: NSSize(width: 64, height: 64), flipped: false) { _ in
            draw(key); return true
        }
        image.accessibilityDescription = TimelyIcons.icon(key).title
        cache[key] = image; return image
    }
    private static func draw(_ id: String) {
        let ink = NSColor(calibratedRed: 0.16, green: 0.19, blue: 0.25, alpha: 1)
        let blue = NSColor(calibratedRed: 0.33, green: 0.68, blue: 0.95, alpha: 1)
        let green = NSColor(calibratedRed: 0.40, green: 0.76, blue: 0.52, alpha: 1)
        let yellow = NSColor(calibratedRed: 1, green: 0.79, blue: 0.32, alpha: 1)
        let red = NSColor(calibratedRed: 0.97, green: 0.43, blue: 0.39, alpha: 1)
        let purple = NSColor(calibratedRed: 0.69, green: 0.53, blue: 0.88, alpha: 1)
        let silver = NSColor(calibratedRed: 0.76, green: 0.84, blue: 0.88, alpha: 1)
        let cream = NSColor(calibratedRed: 1, green: 0.97, blue: 0.86, alpha: 1)
        let brown = NSColor(calibratedRed: 0.68, green: 0.44, blue: 0.28, alpha: 1)
        let skin = NSColor(calibratedRed: 1, green: 0.80, blue: 0.67, alpha: 1)
        let index = TimelyIcons.all.firstIndex { $0.id == id } ?? 0
        let accent = [blue, green, yellow, red, purple][index % 5]
        func paint(_ path: NSBezierPath, _ fill: NSColor?, _ width: CGFloat = 2.2) {
            fill?.setFill(); if fill != nil { path.fill() }
            ink.setStroke(); path.lineWidth = width; path.lineCapStyle = .round; path.lineJoinStyle = .round; path.stroke()
        }
        func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ fill: NSColor, _ r: CGFloat = 4) {
            paint(NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: r, yRadius: r), fill)
        }
        func oval(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ fill: NSColor) {
            paint(NSBezierPath(ovalIn: NSRect(x: x, y: y, width: w, height: h)), fill)
        }
        func line(_ pts: [(CGFloat, CGFloat)], _ color: NSColor? = nil, _ width: CGFloat = 2.2) {
            let path = NSBezierPath(); guard let first = pts.first else { return }
            path.move(to: NSPoint(x: first.0, y: first.1)); pts.dropFirst().forEach { path.line(to: NSPoint(x: $0.0, y: $0.1)) }
            (color ?? ink).setStroke(); path.lineWidth = width; path.lineCapStyle = .round; path.lineJoinStyle = .round; path.stroke()
        }
        func shape(_ pts: [(CGFloat, CGFloat)], _ color: NSColor) {
            let path = NSBezierPath(); guard let first = pts.first else { return }
            path.move(to: NSPoint(x: first.0, y: first.1)); pts.dropFirst().forEach { path.line(to: NSPoint(x: $0.0, y: $0.1)) }; path.close(); paint(path, color)
        }
        func face(_ x: CGFloat, _ y: CGFloat) {
            oval(x, y, 2, 3, ink); oval(x + 9, y, 2, 3, ink)
            let p = NSBezierPath(); p.move(to: NSPoint(x: x + 2, y: y - 3)); p.curve(to: NSPoint(x: x + 9, y: y - 3), controlPoint1: NSPoint(x: x + 4, y: y - 7), controlPoint2: NSPoint(x: x + 7, y: y - 7)); paint(p, nil, 1.5)
        }
        func book(_ color: NSColor) {
            rect(15, 11, 35, 43, cream); rect(12, 16, 36, 39, color); line([(19, 17), (19, 54)])
            line([(23, 45), (41, 45)], cream, 3); line([(23, 39), (37, 39)], cream, 2)
        }
        func monitor(_ color: NSColor = NSColor.white) {
            rect(9, 22, 46, 31, silver); rect(13, 28, 38, 21, color, 2)
            line([(32, 21), (32, 13)], ink, 4); rect(22, 10, 20, 4, silver, 2)
        }
        func person(_ variant: String) {
            oval(27, 43, 10, 11, skin)
            if variant == "yoga" || variant == "meditation" {
                rect(26, 24, 12, 17, accent); line([(26, 36), (18, 27), (12, 31)]); line([(38, 36), (46, 27), (52, 31)])
                line([(30, 23), (16, 14), (32, 14), (47, 14), (35, 23)], ink, 5)
                if variant == "meditation" { line([(9, 43), (12, 48)], yellow, 2); line([(52, 43), (55, 48)], yellow, 2) }
            } else {
                line([(31, 40), (31, 28)], accent, 8)
                if variant == "stretch" { line([(31, 38), (20, 48), (12, 43)]); line([(31, 38), (42, 49), (50, 44)]); line([(30, 26), (19, 12)]); line([(33, 26), (45, 12)]) }
                else if variant == "running" { line([(31, 38), (21, 31), (13, 36)]); line([(33, 37), (43, 43), (49, 36)]); line([(31, 27), (22, 18), (12, 19)], ink, 4); line([(32, 26), (43, 24), (43, 12)], ink, 4); line([(7, 46), (18, 46)], silver); line([(7, 40), (13, 40)], silver) }
                else { line([(31, 37), (21, 29)]); line([(33, 37), (44, 28)]); line([(30, 25), (20, 12)], ink, 4); line([(33, 25), (43, 12)], ink, 4) }
            }
        }
        let tile = NSBezierPath(roundedRect: NSRect(x: 2, y: 2, width: 60, height: 60), xRadius: 16, yRadius: 16)
        accent.blended(withFraction: 0.87, of: .white)!.setFill(); tile.fill()
        // A soft illustrated ground shadow, kept inside the small transparent tile.
        NSColor.black.withAlphaComponent(0.07).setFill(); NSBezierPath(ovalIn: NSRect(x: 12, y: 6, width: 40, height: 6)).fill()
        switch id {
        case "wrench":
            shape([(16, 9), (11, 15), (33, 37), (31, 46), (37, 55), (40, 43), (46, 41), (54, 49), (53, 37), (44, 32), (38, 33)], silver); oval(15, 13, 3, 3, cream)
        case "hammer":
            shape([(18, 10), (13, 15), (35, 42), (40, 37)], brown); shape([(25, 47), (34, 56), (48, 44), (53, 44), (56, 37), (48, 34), (39, 40)], silver)
        case "screwdriver", "solder":
            line([(18, 15), (45, 43)], silver, 7); shape([(42, 42), (51, 56), (55, 52), (47, 39)], silver)
            shape([(9, 17), (18, 8), (34, 25), (25, 34)], id == "solder" ? blue : red); line([(16, 18), (24, 26)], cream, 2)
            if id == "solder" { line([(8, 14), (7, 7), (20, 5)], ink); line([(51, 53), (56, 56)], yellow) }
        case "saw":
            shape([(10, 17), (42, 49), (54, 35), (47, 32), (46, 25), (39, 25), (38, 18), (31, 18), (30, 11)], silver); rect(8, 14, 15, 17, brown); oval(12, 18, 6, 9, cream)
        case "drill":
            rect(11, 31, 32, 19, yellow); rect(19, 13, 12, 21, yellow); rect(15, 9, 22, 6, ink); rect(43, 35, 7, 11, silver, 1); line([(50, 40), (58, 40)], ink, 4); line([(15, 37), (22, 37)], ink)
        case "tape":
            rect(10, 15, 31, 33, yellow, 10); oval(17, 23, 16, 16, silver); rect(38, 14, 17, 9, cream, 1); line([(43, 14), (43, 20)]); line([(49, 14), (49, 18)])
        case "pliers":
            line([(18, 10), (30, 32), (19, 52)], ink, 7); line([(47, 10), (33, 32), (44, 52)], ink, 7); line([(18, 10), (27, 26)], red, 5); line([(47, 10), (37, 26)], red, 5); oval(28, 28, 8, 8, silver)
        case "paint":
            shape([(14, 10), (9, 15), (31, 37), (37, 31)], brown); shape([(28, 41), (39, 30), (53, 44), (43, 56), (38, 49), (32, 52)], blue); line([(31, 38), (40, 47)], silver, 7)
        case "ladder":
            line([(15, 9), (24, 55)], brown, 5); line([(42, 9), (50, 55)], brown, 5)
            for y in stride(from: 16, through: 49, by: 11) { let v = CGFloat(y); line([(17 + (v - 16) / 6, v), (43 + (v - 16) / 6, v)], yellow, 4) }
        case "hardhat":
            let p = NSBezierPath(); p.move(to: NSPoint(x: 13, y: 25)); p.curve(to: NSPoint(x: 51, y: 25), controlPoint1: NSPoint(x: 10, y: 60), controlPoint2: NSPoint(x: 53, y: 60)); p.close(); paint(p, yellow); rect(8, 21, 48, 7, yellow); line([(29, 30), (29, 52), (36, 52), (36, 30)], brown)
        case "toolbox":
            rect(22, 45, 20, 9, silver); rect(10, 13, 45, 34, red); line([(11, 34), (54, 34)]); rect(28, 28, 9, 12, yellow, 2); face(25, 21)
        case "novel", "textbook", "notebook":
            book(id == "novel" ? purple : id == "textbook" ? green : blue)
            if id == "novel" { shape([(29, 23), (26, 29), (30, 32), (34, 29), (38, 32), (42, 29), (34, 21)], red) }
            else if id == "textbook" { line([(27, 25), (31, 33), (35, 25)]); line([(28, 28), (34, 28)]); oval(38, 25, 4, 6, cream) }
            else { for y in [23, 29, 35] { line([(14, CGFloat(y)), (21, CGFloat(y))], ink) }; face(28, 29) }
        case "pen", "pencil":
            shape([(12, 10), (17, 24), (44, 52), (53, 43), (25, 15)], id == "pen" ? blue : yellow); shape([(12, 10), (17, 24), (25, 15)], cream); line([(12, 10), (15, 13)], ink, 3); line([(41, 47), (23, 28)], cream, 2)
            if id == "pencil" { shape([(44, 52), (49, 57), (58, 48), (53, 43)], red) } else { line([(40, 49), (34, 51), (24, 40)], silver, 3) }
        case "calculator":
            rect(15, 8, 34, 48, accent); rect(20, 39, 24, 11, cream, 2)
            for x in [22, 32, 42] { for y in [17, 27] { rect(CGFloat(x - 3), CGFloat(y - 3), 6, 6, cream, 1) } }; line([(26, 43), (38, 43)], green)
        case "backpack":
            oval(24, 45, 16, 12, brown); rect(13, 10, 38, 39, blue, 12); rect(19, 14, 26, 17, yellow); line([(17, 36), (48, 36)]); oval(30, 34, 3, 4, ink)
        case "music":
            line([(25, 19), (25, 49), (48, 54), (48, 25)], ink, 5); line([(26, 45), (47, 50)], purple, 5); oval(10, 10, 16, 12, purple); oval(33, 16, 16, 12, purple)
        case "headphones":
            let p = NSBezierPath(); p.move(to: NSPoint(x: 13, y: 28)); p.curve(to: NSPoint(x: 51, y: 28), controlPoint1: NSPoint(x: 7, y: 66), controlPoint2: NSPoint(x: 58, y: 66)); paint(p, nil, 7); rect(9, 16, 12, 23, purple); rect(43, 16, 12, 23, purple)
        case "guitar":
            oval(10, 10, 28, 27, brown); oval(22, 27, 18, 18, brown); line([(31, 32), (49, 53)], brown, 8); rect(44, 48, 12, 9, yellow, 2); oval(23, 23, 9, 9, ink); line([(22, 19), (49, 51)], cream, 1)
        case "camera":
            rect(23, 44, 18, 8, silver); rect(8, 14, 48, 33, blue); oval(22, 19, 22, 22, ink); oval(27, 24, 12, 12, silver); oval(29, 30, 3, 3, cream); rect(12, 37, 7, 5, yellow, 1)
        case "gamepad":
            shape([(12, 42), (23, 45), (29, 39), (36, 39), (42, 45), (53, 42), (58, 16), (50, 11), (39, 24), (25, 24), (14, 11), (6, 16)], purple); line([(15, 30), (25, 30)], cream, 4); line([(20, 25), (20, 35)], cream, 4); oval(42, 31, 5, 5, yellow); oval(49, 25, 5, 5, red)
        case "puzzle":
            shape([(12, 13), (32, 13), (32, 23), (39, 23), (43, 28), (39, 33), (32, 33), (32, 51), (12, 51), (12, 36), (19, 36), (22, 31), (19, 26), (12, 26)], green); shape([(35, 10), (55, 10), (55, 30), (46, 30), (46, 23), (40, 20), (35, 23)], yellow)
        case "computer", "code", "terminal", "meeting", "spreadsheet", "design":
            monitor(id == "terminal" ? ink : cream)
            switch id {
            case "code": line([(23, 44), (17, 39), (23, 34)], blue); line([(41, 44), (47, 39), (41, 34)], red); line([(35, 45), (30, 32)], green)
            case "terminal": line([(18, 44), (23, 39), (18, 34)], green); line([(29, 34), (38, 34)], green)
            case "meeting": oval(26, 36, 11, 10, skin); rect(22, 29, 20, 7, blue); oval(43, 30, 5, 5, green)
            case "spreadsheet": for x in [22, 32, 42] { line([(CGFloat(x), 30), (CGFloat(x), 47)], green, 1) }; for y in [35, 41] { line([(15, CGFloat(y)), (49, CGFloat(y))], green, 1) }; rect(14, 42, 7, 6, green, 0)
            case "design": shape([(19, 31), (25, 46), (31, 31)], red); oval(34, 33, 12, 12, blue)
            default: face(26, 40)
            }
        case "keyboard":
            rect(6, 17, 52, 30, silver)
            for x in stride(from: 12, through: 48, by: 9) { for y in [29, 38] { rect(CGFloat(x), CGFloat(y), 5, 5, cream, 1) } }; rect(21, 22, 23, 3, cream, 1)
        case "mouse":
            oval(20, 10, 25, 40, cream); line([(32, 50), (32, 58), (46, 58)], ink, 2); line([(21, 35), (44, 35)]); rect(30, 38, 5, 7, blue, 2); face(26, 27)
        case "email":
            rect(8, 16, 48, 33, cream); shape([(9, 48), (32, 29), (55, 48)], yellow); line([(9, 17), (25, 32)]); line([(55, 17), (39, 32)]); oval(44, 39, 13, 13, red)
        case "research":
            oval(10, 25, 29, 29, blue); oval(15, 30, 19, 19, cream); line([(36, 27), (51, 12)], ink, 9); line([(37, 26), (50, 13)], brown, 5); line([(20, 43), (24, 46)], .white, 3)
        case "backup":
            rect(10, 14, 43, 34, silver); oval(17, 23, 20, 19, cream); line([(27, 36), (27, 26), (31, 23)]); oval(45, 19, 3, 3, green); line([(40, 43), (49, 53), (56, 44)], green, 4)
        case "printer":
            rect(20, 38, 26, 18, cream, 1); rect(10, 21, 46, 25, silver); rect(18, 9, 29, 24, cream, 1); line([(24, 26), (41, 26)], blue); line([(24, 20), (38, 20)], blue); oval(47, 36, 3, 3, green)
        case "pan":
            oval(9, 16, 35, 26, ink); oval(12, 21, 29, 19, silver); line([(42, 29), (57, 41)], brown, 7); oval(20, 25, 13, 11, cream); oval(23, 28, 6, 5, yellow); line([(17, 48), (14, 53)], silver); line([(30, 48), (33, 55)], silver)
        case "eating":
            oval(13, 9, 38, 46, skin); shape([(15, 43), (18, 56), (34, 59), (48, 52), (50, 43), (37, 50), (27, 46)], brown); oval(23, 36, 3, 4, ink); oval(36, 36, 3, 4, ink); oval(24, 19, 18, 12, ink); rect(26, 26, 14, 3, .white, 1); oval(30, 20, 8, 3, red); line([(51, 17), (42, 23)], silver, 3); oval(44, 20, 8, 5, yellow)
        case "coffee", "break":
            oval(43, 23, 13, 19, brown); oval(46, 26, 7, 12, cream); rect(13, 13, 33, 32, id == "coffee" ? brown : green, 8); oval(14, 40, 31, 9, cream); oval(18, 42, 23, 4, brown); face(23, 29); line([(24, 50), (21, 55)], silver); line([(35, 50), (38, 56)], silver)
        case "kettle":
            oval(29, 36, 24, 21, brown); oval(33, 39, 16, 15, cream); oval(13, 11, 36, 34, blue); shape([(16, 24), (7, 39), (18, 35)], blue); rect(20, 41, 23, 5, silver); oval(29, 46, 6, 5, brown); face(25, 26)
        case "baking":
            rect(11, 12, 43, 24, brown, 10); oval(12, 25, 14, 23, cream); oval(24, 28, 14, 24, cream); oval(36, 25, 16, 23, cream); line([(21, 34), (26, 43)], brown); line([(34, 35), (39, 44)], brown)
        case "chopping":
            rect(9, 10, 46, 36, brown, 7); oval(14, 37, 4, 4, cream); oval(29, 19, 15, 15, red); line([(37, 33), (39, 39)], green, 3); shape([(15, 51), (20, 56), (43, 40), (46, 27)], silver); line([(44, 27), (54, 18)], ink, 5)
        case "groceries":
            rect(13, 11, 38, 31, brown); line([(23, 39), (23, 51), (41, 51), (41, 39)], ink, 3); oval(16, 34, 12, 15, red); shape([(35, 39), (39, 58), (46, 56), (45, 40)], green); face(25, 27)
        case "dishes":
            rect(8, 10, 48, 12, blue); oval(20, 18, 27, 27, cream); oval(25, 23, 17, 17, silver); line([(9, 49), (9, 55), (28, 55), (28, 48)], silver, 5); line([(28, 44), (28, 36)], blue, 2); oval(11, 23, 7, 7, .white); oval(46, 31, 8, 8, .white); oval(49, 43, 5, 5, .white)
        case "spray":
            shape([(18, 10), (18, 34), (27, 43), (37, 43), (46, 34), (46, 10)], blue); rect(25, 43, 15, 8, red, 1); shape([(23, 51), (23, 56), (46, 56), (52, 50), (36, 50)], yellow); line([(39, 49), (44, 41)], red, 3); face(26, 28); line([(53, 53), (59, 55)], blue); line([(53, 49), (59, 47)], blue)
        case "laundry":
            rect(12, 8, 41, 48, cream); line([(13, 46), (51, 46)]); oval(18, 14, 29, 29, silver); oval(22, 18, 21, 21, blue); line([(24, 24), (30, 28), (36, 24), (41, 28)], cream, 3); rect(18, 49, 12, 3, silver, 1); oval(43, 49, 4, 4, red)
        case "clothesline":
            line([(6, 50), (58, 50)], brown); line([(7, 10), (7, 55)], brown, 3); line([(57, 10), (57, 55)], brown, 3); shape([(14, 46), (23, 49), (32, 46), (36, 37), (30, 34), (29, 20), (17, 20), (17, 34), (11, 37)], blue); shape([(38, 48), (51, 48), (50, 21), (45, 21), (44, 36), (43, 21), (37, 21)], red); line([(17, 52), (17, 46)], yellow, 3); line([(48, 52), (48, 46)], yellow, 3)
        case "vacuum":
            oval(11, 11, 28, 25, red); oval(16, 9, 9, 9, ink); line([(31, 34), (30, 47), (41, 53), (48, 47), (47, 20)], ink, 4); rect(38, 9, 20, 10, silver); face(18, 25)
        case "broom", "mop":
            line([(30, 26), (45, 56)], brown, 5); shape([(23, 30), (38, 23), (39, 9), (9, 9)], id == "broom" ? yellow : blue)
            for x in [16, 23, 30] { line([(CGFloat(x), 11), (CGFloat(x + 7), 23)], id == "broom" ? brown : cream, 1.5) }
            if id == "mop" { oval(41, 9, 12, 5, blue); oval(8, 19, 5, 5, blue) }
        case "trash":
            shape([(15, 44), (50, 44), (46, 10), (19, 10)], green); rect(11, 44, 43, 6, silver); rect(25, 50, 15, 5, silver); line([(25, 18), (24, 36)]); line([(39, 18), (40, 36)]); face(27, 32)
        case "bed":
            rect(9, 14, 47, 31, brown); rect(12, 19, 41, 25, blue); rect(15, 36, 16, 13, cream); rect(33, 36, 16, 13, cream); line([(9, 9), (9, 24)], ink, 3); line([(56, 9), (56, 24)], ink, 3); line([(13, 32), (52, 32)], cream, 2)
        case "sewing":
            oval(11, 13, 28, 33, red); line([(12, 17), (39, 17)], cream, 3); line([(12, 40), (39, 40)], cream, 3); line([(16, 24), (35, 24)], cream, 1); line([(16, 29), (35, 29)], cream, 1); line([(16, 34), (35, 34)], cream, 1); line([(43, 12), (53, 53)], silver, 3); oval(49, 44, 3, 6, cream); line([(50, 47), (37, 54), (25, 48)], red, 1.5)
        case "iron":
            shape([(8, 18), (17, 37), (46, 37), (56, 19)], blue); rect(22, 36, 24, 13, silver); rect(27, 37, 14, 6, cream, 1); line([(9, 16), (56, 16)], ink, 4); line([(53, 31), (58, 45), (52, 54)], ink, 2)
        case "plant":
            shape([(20, 10), (15, 31), (49, 31), (44, 10)], brown); line([(32, 32), (32, 54)], green, 4); oval(15, 39, 17, 10, green); oval(32, 47, 18, 10, green); face(26, 24)
        case "dog":
            oval(12, 20, 30, 19, brown); oval(36, 30, 17, 18, brown); oval(37, 40, 8, 15, brown); oval(47, 37, 2, 3, ink); oval(48, 31, 9, 7, cream); line([(16, 21), (14, 10)], ink, 4); line([(36, 21), (39, 10)], ink, 4); line([(12, 30), (6, 40)], brown, 4); line([(41, 30), (33, 46), (24, 56), (18, 53)], red, 2.5)
        case "cat":
            oval(18, 10, 28, 33, yellow); shape([(17, 40), (19, 57), (29, 48), (39, 48), (48, 57), (49, 39)], yellow); oval(17, 29, 33, 23, yellow); face(27, 42); line([(18, 35), (9, 38)]); line([(48, 35), (57, 38)]); line([(43, 15), (54, 20), (56, 30)], brown, 5)
        case "walking", "running", "stretch", "yoga", "meditation": person(id)
        case "cycling":
            oval(5, 10, 21, 21, silver); oval(39, 10, 21, 21, silver); line([(16, 20), (27, 37), (38, 20), (16, 20), (25, 20), (44, 38), (50, 20)], green, 2); oval(32, 46, 9, 9, skin); line([(34, 44), (26, 35), (37, 31), (32, 20)], blue, 4); line([(33, 43), (44, 38)], ink, 3)
        case "weights":
            line([(14, 32), (50, 32)], silver, 6); rect(6, 20, 9, 24, ink); rect(16, 15, 9, 34, blue); rect(39, 15, 9, 34, blue); rect(49, 20, 9, 24, ink)
        case "water":
            shape([(18, 10), (13, 51), (51, 51), (46, 10)], cream); shape([(19, 12), (16, 35), (27, 32), (39, 35), (48, 33), (45, 12)], blue); face(26, 26)
        case "shower":
            line([(13, 11), (13, 49), (25, 55), (37, 50)], silver, 5); shape([(31, 49), (39, 54), (49, 44), (38, 35)], silver)
            for (x, y) in [(37, 28), (45, 31), (52, 34), (32, 17), (40, 20), (48, 23)] { line([(CGFloat(x), CGFloat(y)), (CGFloat(x - 3), CGFloat(y - 5))], blue, 2) }
        case "toothbrush":
            line([(17, 10), (41, 49)], blue, 6); rect(35, 38, 17, 15, cream, 2); for x in [37, 42, 47] { line([(CGFloat(x), 43), (CGFloat(x + 3), 51)], silver, 1) }; line([(36, 54), (43, 57), (52, 55)], green, 4)
        case "medicine":
            rect(15, 12, 29, 36, cream); rect(14, 47, 31, 8, blue); rect(16, 24, 27, 16, red, 1); line([(29, 28), (29, 36)], cream, 3); line([(25, 32), (33, 32)], cream, 3); oval(45, 12, 12, 21, yellow); line([(46, 22), (55, 22)])
        case "sleep":
            oval(11, 12, 36, 39, yellow); oval(25, 26, 28, 28, cream); line([(19, 28), (25, 26)], ink, 1.5); line([(40, 43), (49, 43), (40, 34), (49, 34)], blue, 2); line([(49, 55), (56, 55), (49, 48), (56, 48)], purple, 2)
        case "phone":
            let p = NSBezierPath(); p.move(to: NSPoint(x: 15, y: 49)); p.curve(to: NSPoint(x: 49, y: 15), controlPoint1: NSPoint(x: 8, y: 26), controlPoint2: NSPoint(x: 31, y: 8)); paint(p, nil, 12); rect(9, 41, 17, 14, red, 5); rect(40, 9, 14, 17, red, 5)
        case "car":
            shape([(10, 24), (17, 42), (44, 42), (53, 24)], blue); rect(7, 16, 50, 17, red); shape([(19, 39), (17, 30), (45, 30), (41, 39)], cream); oval(13, 10, 11, 13, ink); oval(41, 10, 11, 13, ink); rect(9, 22, 7, 5, yellow, 1); rect(48, 22, 7, 5, yellow, 1)
        case "mailbox":
            rect(29, 8, 6, 26, brown); rect(11, 27, 43, 25, blue, 10); rect(13, 27, 21, 23, silver, 8); line([(41, 35), (41, 56), (53, 56), (53, 48), (42, 48)], red, 3)
        case "calendar":
            rect(11, 9, 43, 44, cream); rect(11, 42, 43, 11, red); line([(22, 49), (22, 57)], ink, 4); line([(43, 49), (43, 57)], ink, 4); for x in [20, 31, 42] { for y in [20, 31] { oval(CGFloat(x), CGFloat(y), 4, 4, blue) } }; line([(29, 20), (32, 17), (39, 25)], green, 3)
        case "hair":
            shape([(15, 13), (10, 17), (37, 48), (43, 44)], brown); rect(29, 34, 24, 19, yellow, 5); for x in [34, 40, 46] { line([(CGFloat(x), 35), (CGFloat(x - 7), 29)], brown, 2) }
        case "window":
            rect(11, 10, 42, 44, silver, 1); rect(15, 14, 34, 36, blue, 1); line([(32, 15), (32, 49)], cream, 3); line([(16, 32), (48, 32)], cream, 3); line([(36, 38), (47, 49)], .white, 2); line([(12, 10), (42, 41)], brown, 4); line([(34, 43), (49, 31)], ink, 5)
        case "basket":
            shape([(11, 32), (16, 12), (49, 12), (54, 32)], yellow); oval(17, 29, 14, 17, blue); oval(31, 28, 18, 23, red); line([(11, 32), (54, 32)], brown, 3); for x in [22, 32, 42] { line([(CGFloat(x), 16), (CGFloat(x), 28)], brown, 2) }
        case "ruler":
            shape([(9, 20), (45, 55), (56, 44), (20, 9)], yellow); for i in 0..<6 { let p = CGFloat(i * 5); line([(16 + p, 26 + p), (20 + p, 22 + p)], brown, 1.5) }
        default:
            oval(12, 10, 41, 41, cream); oval(17, 15, 31, 31, blue); line([(32, 40), (32, 30), (40, 26)], ink, 3); rect(26, 52, 12, 5, yellow, 2); face(25, 24)
        }
    }
}

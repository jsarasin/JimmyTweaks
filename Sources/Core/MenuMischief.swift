import Foundation
import CoreGraphics

struct MischiefConfiguration: Equatable {
    var count = 2
    var size: Double = 56
    var activity: Double = 0.5
    init() {}
    init(preferences: PreferenceStore) {
        count = preferences.int(.mischiefCount)
        size = Double(preferences.int(.mischiefSize))
        activity = Double(preferences.int(.mischiefActivity)) / 100
    }
    var padding: Double { size * 1.6 + 16 }
}

/// All geometry past discovery uses AppKit desktop coordinates (Y upwards).
struct MischiefMenu: Equatable {
    var id: UInt32
    var frame: CGRect
    var level: Int
    var protectedRect: CGRect = .zero

    static func desktopRect(_ topLeft: CGRect, desktopTop: CGFloat) -> CGRect {
        CGRect(x: topLeft.minX, y: desktopTop - topLeft.maxY, width: topLeft.width, height: topLeft.height)
    }

    func surface(configuration: MischiefConfiguration, screen: CGRect) -> CGRect {
        frame.insetBy(dx: -configuration.padding, dy: -configuration.padding).intersection(screen).integral
    }

    /// AX establishes that this is a menu; window metadata only establishes visibility and ordering.
    static func match(frame: CGRect, candidates: [MischiefMenu]) -> MischiefMenu? {
        candidates.filter {
            $0.level > 0 && $0.level < 500 && $0.frame.width >= frame.width - 4 &&
            $0.frame.height >= frame.height - 4 && $0.frame.width - frame.width < 48 &&
            $0.frame.height - frame.height < 48 && abs($0.frame.midX - frame.midX) < 24 &&
            abs($0.frame.midY - frame.midY) < 24
        }.min { a, b in
            abs(a.frame.width - frame.width) + abs(a.frame.height - frame.height) <
            abs(b.frame.width - frame.width) + abs(b.frame.height - frame.height)
        }.map { var result = $0; result.frame = frame; return result }
    }
}

enum MischiefPart: Int, CaseIterable {
    case head, torso, upperArm, forearm, grip, thigh, shin, foot, openHand
    // Insets are authored against the generated 1254px atlas; no image processing at runtime.
    var uv: CGRect {
        let bounds: [CGRect] = [
            CGRect(x: 12, y: 55, width: 393, height: 345),
            CGRect(x: 438, y: 22, width: 373, height: 391),
            CGRect(x: 915, y: 12, width: 273, height: 403),
            CGRect(x: 105, y: 429, width: 190, height: 397),
            CGRect(x: 447, y: 438, width: 346, height: 365),
            CGRect(x: 911, y: 430, width: 269, height: 395),
            CGRect(x: 109, y: 854, width: 203, height: 383),
            CGRect(x: 443, y: 891, width: 359, height: 328),
            CGRect(x: 844, y: 855, width: 394, height: 379)
        ]
        let r = bounds[rawValue]
        return CGRect(x: r.minX / 1254, y: r.minY / 1254, width: r.width / 1254, height: r.height / 1254)
    }
}

struct MischiefSprite {
    var part: MischiefPart
    var center: CGPoint
    var size: CGSize
    var angle: Double = 0
    var mirrored = false
    var front = false
    var opacity: Double = 1
}

enum MischiefAction: Int, CaseIterable {
    case climb, peek, dangle, reach, slip
}

/// A small authored puppet, with two-bone IK for planted hands and overlapping textured joints.
/// The same pose feeds both Metal passes; neither pass advances animation independently.
enum MischiefRig {
    static func elbow(shoulder: CGPoint, hand: CGPoint, upper: Double, lower: Double, bend: Double) -> CGPoint {
        let dx = hand.x - shoulder.x, dy = hand.y - shoulder.y
        let distance = max(0.001, hypot(dx, dy))
        let d = min(upper + lower - 0.001, distance)
        let along = (upper * upper - lower * lower + d * d) / (2 * d)
        let sideways = sqrt(max(0, upper * upper - along * along)) * bend
        return CGPoint(x: shoulder.x + dx / distance * along - dy / distance * sideways,
                       y: shoulder.y + dy / distance * along + dx / distance * sideways)
    }

    static func action(at time: Double, activity: Double, slot: Int) -> (MischiefAction, Double) {
        let duration = 9 - activity * 4
        let phase = max(0, time + Double(slot) * duration * 0.43) / duration
        let sequence: [MischiefAction] = [.peek, .climb, .dangle, .reach, .slip, .climb]
        return (sequence[Int(phase) % sequence.count], phase.truncatingRemainder(dividingBy: 1))
    }

    static func pose(menu: MischiefMenu, allMenus: [MischiefMenu], screen: CGRect,
                     configuration c: MischiefConfiguration, slot: Int, time: Double,
                     pointer: CGPoint? = nil, forcedAction: MischiefAction? = nil) -> [MischiefSprite] {
        guard menu.frame.width > 24, menu.frame.height > 20 else { return [] }
        let h = min(c.size, max(30, menu.frame.height * 0.8))
        let (chosen, phase) = action(at: time, activity: c.activity, slot: slot)
        let action = forcedAction ?? chosen
        let t = phase * 2 * Double.pi
        let breathing = sin(time * 2.6 + Double(slot))
        // Alternate sides, but use the other side when a submenu or screen edge blocks it.
        func free(_ side: Double) -> Bool {
            let x = side < 0 ? menu.frame.minX - h * 0.55 : menu.frame.maxX + h * 0.55
            let area = CGRect(x: x - h * 0.45, y: menu.frame.midY - h, width: h * 0.9, height: h * 2)
            return screen.contains(area) && !allMenus.contains { $0.id != menu.id && $0.frame.intersects(area) }
        }
        var side: Double = slot % 2 == 0 ? -1 : 1
        if !free(side) { side *= -1 }
        let top = !free(side) || (action == .peek && screen.maxY - menu.frame.maxY > h * 0.65)
        let travel = max(0, menu.frame.height - h * 1.8)
        let cycle = sin(time * (0.23 + c.activity * 0.14) + Double(slot) * 2.1)
        var root = CGPoint(x: side < 0 ? menu.frame.minX - h * 0.30 : menu.frame.maxX + h * 0.30,
                           y: menu.frame.midY + cycle * travel * 0.42)
        var handA = CGPoint(x: side < 0 ? menu.frame.minX + 2 : menu.frame.maxX - 2, y: root.y + h * 0.28)
        var handB = CGPoint(x: handA.x, y: root.y - h * 0.04)
        if top {
            root = CGPoint(x: menu.frame.minX + menu.frame.width * (slot % 2 == 0 ? 0.3 : 0.7),
                           y: menu.frame.maxY - h * 0.30 + h * (0.09 + 0.12 * (0.5 + 0.5 * sin(t))))
            handA = CGPoint(x: root.x - h * 0.24, y: menu.frame.maxY + 1)
            handB = CGPoint(x: root.x + h * 0.24, y: menu.frame.maxY + 1)
        } else if action == .climb {
            // Each hand stays in place for its stance half-cycle; body advances between holds.
            let step = time * (0.6 + c.activity * 0.5) + Double(slot) * 0.5
            let stride = h * 0.24
            root.y = menu.frame.minY + h * 0.7 + (step * stride).truncatingRemainder(dividingBy: max(h, travel))
            let hold = floor(step)
            let base = root.y - (step - hold) * stride
            handA.y = base + h * 0.29 + stride * min(1, max(0, (step - hold - 0.5) * 2))
            handB.y = base + h * 0.02 + stride * min(1, (step - hold) * 2)
        } else if action == .dangle {
            root.x += side * h * 0.06 * sin(t)
            root.y -= h * 0.10 * (0.5 + 0.5 * sin(t))
        } else if action == .slip {
            root.y -= h * 0.14 * pow(sin(Double.pi * phase), 6)
        }
        // A nearby cursor makes the face duck back instead of obstructing selection.
        let nearby = pointer.map { hypot($0.x - root.x, $0.y - root.y) < h * 1.2 } ?? false
        let headFront = top || action == .peek || action == .reach
        var sprites: [MischiefSprite] = []
        func point(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: root.x + x * h, y: root.y + y * h) }
        func part(_ part: MischiefPart, _ center: CGPoint, _ w: Double, _ height: Double,
                  angle: Double = 0, mirrored: Bool = false, front: Bool = false) {
            sprites.append(MischiefSprite(part: part, center: center, size: CGSize(width: w * h, height: height * h),
                                         angle: angle, mirrored: mirrored, front: front))
        }
        func bone(_ partID: MischiefPart, _ a: CGPoint, _ b: CGPoint, width: Double, mirrored: Bool) {
            part(partID, CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2), width,
                 hypot(b.x - a.x, b.y - a.y) / h + 0.07,
                 angle: atan2(b.x - a.x, -(b.y - a.y)), mirrored: mirrored)
        }
        for sign in [-1.0, 1.0] {
            let hip = point(sign * 0.12, -0.18)
            let knee = point(sign * (0.19 + 0.02 * sin(t)), -0.32 + 0.03 * sign * sin(t))
            let ankle = point(sign * 0.22, -0.44 + 0.03 * sign * sin(t))
            bone(.thigh, hip, knee, width: 0.19, mirrored: sign > 0)
            bone(.shin, knee, ankle, width: 0.13, mirrored: sign > 0)
            part(.foot, ankle, 0.23, 0.15, angle: sign * -0.18, mirrored: sign > 0)
        }
        part(.torso, point(0, -0.05), 0.44 + breathing * 0.006, 0.44)
        for (index, hand) in [handA, handB].enumerated() {
            let sign: Double = index == 0 ? -1 : 1
            let shoulder = point(sign * 0.18, 0.10)
            var target = hand
            let reaching = action == .reach && index == 1 && !nearby
            if reaching {
                target.x += top ? h * 0.08 * sin(t) : -side * h * 0.10 * sin(Double.pi * phase)
                target.y += top ? -h * 0.12 * sin(Double.pi * phase) : h * 0.06 * sin(t)
            }
            let joint = elbow(shoulder: shoulder, hand: target, upper: h * 0.29, lower: h * 0.29, bend: sign)
            bone(.upperArm, shoulder, joint, width: 0.18, mirrored: index == 1)
            bone(.forearm, joint, target, width: 0.14, mirrored: index == 1)
            part(reaching ? .openHand : .grip, target, 0.22, 0.22,
                 angle: top ? 0 : -side * 0.45, mirrored: index == 1, front: true)
        }
        let duck = nearby ? -0.10 : 0.0
        part(.head, point(top ? 0 : -side * 0.03, 0.27 + duck + breathing * 0.006), 0.62, 0.50,
             angle: 0.045 * sin(time * 1.7 + Double(slot)), front: headFront)
        return sprites
    }
}

import Foundation
import CoreGraphics

enum MouseEffect: String, CaseIterable {
    case none, noxSparkles, sparksAndSmoke

    var title: String {
        switch self {
        case .none: return "Off"
        case .noxSparkles: return "Nox Sparkles"
        case .sparksAndSmoke: return "Sparks & Smoke"
        }
    }

    var options: [(String, PreferenceKey)] {
        switch self {
        case .none: return []
        case .noxSparkles: return [("Intensity", .mouseNoxIntensity), ("Trail Persistence", .mouseNoxPersistence)]
        case .sparksAndSmoke: return [("Intensity", .mouseEmberIntensity), ("Trail Persistence", .mouseEmberPersistence),
                                     ("Activation Speed", .mouseActivationSpeed)]
        }
    }
}

struct MouseEffectConfiguration: Equatable {
    var effect: MouseEffect = .none
    var intensity: Double = 0.5
    var persistence: Double = 1
    var activationSpeed: Double = 1_000
}

extension MouseEffectConfiguration {
    init(preferences: PreferenceStore) {
        effect = preferences.mouseEffect
        let nox = effect == .noxSparkles
        intensity = Double(preferences.int(nox ? .mouseNoxIntensity : .mouseEmberIntensity)) / 100
        let value = Double(preferences.int(nox ? .mouseNoxPersistence : .mouseEmberPersistence))
        persistence = value <= 50 ? 0.5 + (value - 1) / 98 : 1 + (value - 50) / 50
        activationSpeed = Double(preferences.int(.mouseActivationSpeed))
    }
}

struct MouseEffectParticle: Equatable {
    enum Kind { case sparkle, ember, smoke }
    let kind: Kind
    var position: CGPoint
    var velocity: CGPoint
    let size: Double
    let lifetime: Double
    let seed: Double
    let tint: Int
    var age: Double = 0

    var phase: Double { min(1, age / lifetime) }
    var opacity: Double {
        let remaining = 1 - phase
        switch kind {
        case .smoke: return 0.22 * min(1, age / 0.10) * remaining * remaining
        case .sparkle: return pow(remaining, 1.4) * (0.75 + 0.25 * sin(seed + age * 24))
        case .ember: return pow(remaining, 1.2)
        }
    }
    var drawingSize: CGSize {
        switch kind {
        case .smoke:
            let diameter = size * (0.8 + phase * 2.2)
            return CGSize(width: diameter, height: diameter)
        case .sparkle: return CGSize(width: size * 6, height: size * 6)
        case .ember:
            let width = size * 4
            return CGSize(width: max(width, min(22, hypot(velocity.x, velocity.y) * 0.035 + width)), height: width)
        }
    }
    var bounds: CGRect {
        let size = drawingSize
        let diameter = kind == .ember ? hypot(size.width, size.height) : size.width
        return CGRect(x: position.x - diameter / 2, y: position.y - diameter / 2, width: diameter, height: diameter)
    }
}

/// Pure desktop-coordinate simulation. No input capture, display, or drawing APIs.
struct MouseEffectSimulation {
    static let capacity = 600
    private(set) var particles: [MouseEffectParticle] = []
    private(set) var smoothedSpeed = 0.0
    private(set) var isFast = false
    private(set) var isMoving = false
    private var previousPoint: CGPoint?
    private var previousTime: TimeInterval?
    private var selectedEffect: MouseEffect = .none
    private var emissionCredit = 0.0
    private var emissionCount = 0
    private var randomState: UInt64

    init(seed: UInt64 = 0x4E4F_5854_5241_494C) { randomState = seed }

    mutating func reset() {
        particles.removeAll(keepingCapacity: true)
        previousPoint = nil; previousTime = nil
        resetMotion()
    }

    private mutating func resetMotion() {
        smoothedSpeed = 0; isFast = false; isMoving = false; emissionCredit = 0
    }

    private mutating func random(_ lower: Double, _ upper: Double) -> Double {
        randomState = randomState &* 6364136223846793005 &+ 1442695040888963407
        return lower + (upper - lower) * Double(randomState >> 11) / 9_007_199_254_740_992
    }

    mutating func advance(pointer: CGPoint?, at time: TimeInterval, configuration: MouseEffectConfiguration) {
        guard time.isFinite else { return }
        if selectedEffect != configuration.effect { reset(); selectedEffect = configuration.effect }
        guard configuration.effect != .none else { return }
        // Do not let a stale/out-of-order callback rewind the movement sample.
        if let previousTime, time <= previousTime { return }
        let elapsed = previousTime.map { time - $0 } ?? 0
        advanceParticles(elapsed: elapsed)
        let next = pointer.flatMap { $0.x.isFinite && $0.y.isFinite ? $0 : nil }
        defer { previousPoint = next; previousTime = time }
        guard let next, let previousPoint, previousTime != nil, elapsed <= 0.25 else { resetMotion(); return }
        let dx = next.x - previousPoint.x, dy = next.y - previousPoint.y
        let distance = hypot(dx, dy)
        guard distance <= 600 else { resetMotion(); return }
        isMoving = distance > 0.1
        let speed = distance / max(elapsed, 0.001)
        smoothedSpeed += (speed - smoothedSpeed) * (1 - exp(-elapsed / 0.045))
        let threshold = max(1, configuration.activationSpeed)
        if isFast { isFast = smoothedSpeed >= threshold * 0.8 }
        else { isFast = smoothedSpeed >= threshold }
        guard isMoving, configuration.effect == .noxSparkles || isFast else {
            if !isMoving { emissionCredit = 0 }
            return
        }
        let intensity = min(1, max(0.01, configuration.intensity))
        let energy = min(2.5, max(0.15, (smoothedSpeed / threshold - 0.8) / 1.5))
        let density = configuration.effect == .noxSparkles ? 0.10 + intensity * 0.42 : (0.15 + intensity * 0.45) * energy
        let oldCredit = emissionCredit
        emissionCredit += distance * density
        let requested = Int(emissionCredit)
        emissionCredit -= Double(requested)
        let count = min(requested, Self.capacity - particles.count)
        guard count > 0 else { return }
        let direction = CGPoint(x: dx / distance, y: dy / distance)
        for index in 0..<count {
            // Use distance credit across samples, rather than dumping particles at the pointer.
            let fraction = min(1, (Double(index) + 1 - oldCredit) / density / distance)
            let point = CGPoint(x: previousPoint.x + dx * fraction, y: previousPoint.y + dy * fraction)
            emit(at: point, direction: direction, energy: energy, configuration: configuration)
            if particles.count >= Self.capacity { break }
        }
    }

    private mutating func advanceParticles(elapsed: Double) {
        let dt = min(elapsed, 0.05)
        for index in particles.indices {
            particles[index].age += elapsed
            let kind = particles[index].kind
            let drag = exp(-dt * (kind == .smoke ? 1.2 : 2.8))
            particles[index].velocity.x *= drag
            particles[index].velocity.y *= drag
            if kind == .smoke {
                particles[index].velocity.x += sin(particles[index].seed + particles[index].age * 2.3) * 12 * dt
                particles[index].velocity.y += 18 * dt
            } else { particles[index].velocity.y -= (kind == .ember ? 150 : 28) * dt }
            particles[index].position.x += particles[index].velocity.x * dt
            particles[index].position.y += particles[index].velocity.y * dt
        }
        particles.removeAll { $0.age >= $0.lifetime }
    }

    private mutating func emit(at point: CGPoint, direction: CGPoint, energy: Double, configuration: MouseEffectConfiguration) {
        emissionCount &+= 1
        let nox = configuration.effect == .noxSparkles
        let lateral = random(nox ? -38 : -100, nox ? 38 : 100)
        let backward = nox ? random(0, 28) : random(80, 240) * (0.7 + energy * 0.5)
        let position = CGPoint(x: point.x + random(-4, 4), y: point.y + random(-4, 4))
        let velocity = CGPoint(x: -direction.x * backward - direction.y * lateral,
                               y: -direction.y * backward + direction.x * lateral)
        let size = random(nox ? 0.8 : 0.7, nox ? 2.1 : 1.6)
        let life = random(nox ? 0.35 : 0.28, nox ? 0.8 : 0.65) * configuration.persistence
        let seed = random(0, .pi * 2), tint = Int(random(0, 3))
        particles.append(MouseEffectParticle(kind: nox ? .sparkle : .ember, position: position, velocity: velocity,
                                            size: size, lifetime: life, seed: seed, tint: tint))
        if !nox, emissionCount % 4 == 0, particles.count < Self.capacity {
            let smokeVelocity = CGPoint(x: -direction.x * 28 + random(-12, 12), y: -direction.y * 28 + random(10, 28))
            let smokeSize = random(16, 28), smokeLife = random(0.9, 1.5) * configuration.persistence
            particles.append(MouseEffectParticle(kind: .smoke, position: position, velocity: smokeVelocity,
                                                size: smokeSize, lifetime: smokeLife, seed: seed, tint: tint))
        }
    }
}

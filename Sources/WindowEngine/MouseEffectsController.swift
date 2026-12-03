import AppKit

private final class MouseEffectPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Small, cached procedural sprites keep per-frame drawing independent of asset loading.
enum MouseEffectDrawing {
    private static let sparks: [CGImage] = (0..<3).compactMap { makeSprite(smoke: false, variant: $0) }
    private static let smoke: [CGImage] = (0..<3).compactMap { makeSprite(smoke: true, variant: $0) }

    static func draw(_ particles: [MouseEffectParticle], origin: CGPoint, in context: CGContext) {
        context.saveGState()
        context.translateBy(x: -origin.x, y: -origin.y)
        context.interpolationQuality = .high
        // Smoke sits under the hot cores, regardless of particle birth order.
        for smoky in [true, false] {
            // Preserve amber on light windows too; additive-only particles vanish on white.
            context.setBlendMode(.normal)
            let images = smoky ? smoke : sparks
            guard !images.isEmpty else { continue }
            for particle in particles where (particle.kind == .smoke) == smoky {
                let size = particle.drawingSize
                context.saveGState()
                context.setAlpha(particle.opacity)
                context.translateBy(x: particle.position.x, y: particle.position.y)
                let angle = particle.kind == .ember ? atan2(particle.velocity.y, particle.velocity.x) : particle.seed
                context.rotate(by: angle)
                context.draw(images[particle.tint % images.count], in: CGRect(x: -size.width / 2, y: -size.height / 2,
                                                                            width: size.width, height: size.height))
                context.restoreGState()
            }
        }
        context.restoreGState()
    }

    private static func makeSprite(smoke: Bool, variant: Int) -> CGImage? {
        let side = smoke ? 128 : 64
        let space = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                      space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        func colour(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat, _ alpha: CGFloat) -> CGColor {
            CGColor(colorSpace: space, components: [red, green, blue, alpha])!
        }
        if smoke {
            for puff in 0..<7 {
                let angle = CGFloat(puff) * 2.399 + CGFloat(variant)
                let distance: CGFloat = puff == 0 ? 0 : 18
                let centre = CGPoint(x: 64 + cos(angle) * distance, y: 64 + sin(angle) * distance)
                let grey: CGFloat = 0.40 + CGFloat((puff + variant) % 3) * 0.08
                let colours = [colour(grey, grey, grey, 0.5), colour(grey, grey, grey, 0)]
                guard let gradient = CGGradient(colorsSpace: space, colors: colours as CFArray, locations: [0, 1]) else { continue }
                context.drawRadialGradient(gradient, startCenter: centre, startRadius: 0,
                                           endCenter: centre, endRadius: 40, options: [])
            }
        } else {
            let green: CGFloat = [0.54, 0.69, 0.82][variant]
            let colours = [colour(1, 0.99, 0.84, 1), colour(1, 0.99, 0.84, 1), colour(1, 0.87, 0.34, 1),
                           colour(1, green, 0.08, 0.62), colour(0.9, 0.30, 0.01, 0)]
            guard let gradient = CGGradient(colorsSpace: space, colors: colours as CFArray, locations: [0, 0.10, 0.20, 0.40, 1]) else { return nil }
            context.drawRadialGradient(gradient, startCenter: CGPoint(x: 32, y: 32), startRadius: 0,
                                       endCenter: CGPoint(x: 32, y: 32), endRadius: 32, options: [])
            if variant == 2 {
                context.setStrokeColor(colour(1, 0.97, 0.72, 0.7)); context.setLineWidth(1.2)
                context.move(to: CGPoint(x: 25, y: 32)); context.addLine(to: CGPoint(x: 39, y: 32))
                context.move(to: CGPoint(x: 32, y: 25)); context.addLine(to: CGPoint(x: 32, y: 39)); context.strokePath()
            }
        }
        return context.makeImage()
    }
}

private final class MouseEffectView: NSView {
    var origin = CGPoint.zero
    private var particles: [MouseEffectParticle] = []
    private var previousBounds = CGRect.null
    override var isOpaque: Bool { false }

    func update(_ next: [MouseEffectParticle]) {
        let nextBounds = next.reduce(CGRect.null) { $0.union($1.bounds) }
        let dirty = previousBounds.union(nextBounds).offsetBy(dx: -origin.x, dy: -origin.y).insetBy(dx: -2, dy: -2)
        particles = next; previousBounds = nextBounds
        if !dirty.isNull { setNeedsDisplay(dirty.intersection(bounds)) }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.clear(dirtyRect)
        MouseEffectDrawing.draw(particles, origin: origin, in: context)
    }
}

/// Decorative pointer sampling is independent of the gesture event tap and its permissions.
final class MouseEffectsController {
    private let preferences: PreferenceStore
    private let reducedMotion: () -> Bool
    private let screens: () -> [StaticEffectScreen]
    private let pointer: () -> CGPoint?
    private let clock: () -> TimeInterval
    private let present: (NSPanel) -> Void
    private let automaticTimers: Bool
    private var configuration = MouseEffectConfiguration()
    private var simulation = MouseEffectSimulation()
    private var connectedScreens: [StaticEffectScreen] = []
    private var panels: [CGDirectDisplayID: MouseEffectPanel] = [:]
    private var timer: Timer?
    private var interval: TimeInterval?
    private var observers: [NSObjectProtocol] = []
    private var activeSession = true
    private var sleeping = false
    private var displaysAsleep = false
    private var running = false
    private var stopped = false

    init(preferences: PreferenceStore,
         reducedMotion: @escaping () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion },
         screens: @escaping () -> [StaticEffectScreen] = { StaticEffectScreen.connected },
         pointer: @escaping () -> CGPoint? = { NSEvent.mouseLocation },
         clock: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
         present: @escaping (NSPanel) -> Void = { $0.orderFrontRegardless() },
         automaticTimers: Bool = true) {
        self.preferences = preferences; self.reducedMotion = reducedMotion; self.screens = screens
        self.pointer = pointer; self.clock = clock; self.present = present; self.automaticTimers = automaticTimers
        observers.append(NotificationCenter.default.addObserver(forName: .preferencesChanged, object: preferences, queue: .main) { [weak self] _ in self?.reconcile() })
        observers.append(NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            self?.clear(); self?.reconcile()
        })
        let workspace = NSWorkspace.shared.notificationCenter
        observers.append(workspace.addObserver(forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main) { [weak self] _ in self?.reconcile() })
        for name in [NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification] {
            observers.append(workspace.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                guard let self else { return }
                if name == NSWorkspace.willSleepNotification { self.sleeping = true }
                else if name == NSWorkspace.screensDidSleepNotification { self.displaysAsleep = true }
                else { self.activeSession = false }
                self.reconcile()
            })
        }
        for name in [NSWorkspace.sessionDidBecomeActiveNotification, NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification] {
            observers.append(workspace.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                guard let self else { return }
                if name == NSWorkspace.didWakeNotification { self.sleeping = false }
                else if name == NSWorkspace.screensDidWakeNotification { self.displaysAsleep = false }
                else { self.activeSession = true }
                self.reconcile()
            })
        }
        reconcile()
    }

    deinit {
        for observer in observers {
            NotificationCenter.default.removeObserver(observer)
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
        clear()
    }

    func shutdown() { stopped = true; clear() }

    func reconcile() {
        precondition(Thread.isMainThread)
        let next = MouseEffectConfiguration(preferences: preferences)
        guard !stopped, activeSession, !sleeping, !displaysAsleep, !preferences.bool(.suspended),
              !reducedMotion(), next.effect != .none else { clear(); return }
        if configuration.effect != next.effect { clear() }
        configuration = next
        guard !running else { return }
        connectedScreens = Array(screens().filter { !$0.frame.isEmpty && !$0.frame.isInfinite && !$0.frame.isNull }.prefix(8))
        guard !connectedScreens.isEmpty else { return }
        running = true
        tick()
    }

    private func setInterval(_ next: TimeInterval) {
        guard interval != next else { return }
        timer?.invalidate(); timer = nil; interval = next
        guard automaticTimers else { return }
        let timer = Timer(timeInterval: next, repeats: true) { [weak self] _ in self?.tick() }
        timer.tolerance = next * 0.12
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func tick() {
        guard running else { return }
        let position = pointer().flatMap { point in connectedScreens.contains { $0.frame.contains(point) } ? point : nil }
        simulation.advance(pointer: position, at: clock(), configuration: configuration)
        for screen in connectedScreens {
            let visible = simulation.particles.filter { $0.bounds.intersects(screen.frame) }
            guard !visible.isEmpty else {
                (panels[screen.id]?.contentView as? MouseEffectView)?.update([])
                panels[screen.id]?.orderOut(nil)
                continue
            }
            let panel = panels[screen.id] ?? makePanel(screen)
            (panel.contentView as? MouseEffectView)?.update(visible)
            if !panel.isVisible { present(panel) }
        }
        setInterval(simulation.isMoving || !simulation.particles.isEmpty ? 1.0 / 60 : 1.0 / 30)
    }

    private func makePanel(_ screen: StaticEffectScreen) -> MouseEffectPanel {
        let panel = MouseEffectPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = false
        panel.ignoresMouseEvents = true; panel.acceptsMouseMovedEvents = false
        panel.hidesOnDeactivate = false; panel.isReleasedWhenClosed = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.setAccessibilityHidden(true)
        let view = MouseEffectView(frame: CGRect(origin: .zero, size: screen.frame.size))
        view.origin = screen.frame.origin; view.wantsLayer = true; view.setAccessibilityHidden(true)
        panel.contentView = view
        // Match the existing screen overlays: avoid AppKit relocating negative-coordinate screens.
        panel.setFrame(screen.frame, display: false)
        panels[screen.id] = panel
        return panel
    }

    private func clear() {
        timer?.invalidate(); timer = nil; interval = nil; running = false
        simulation.reset()
        for panel in panels.values { panel.orderOut(nil); panel.close() }
        panels.removeAll(); connectedScreens.removeAll()
    }

    #if TESTING
    var panelsForTesting: [NSPanel] { Array(panels.values) }
    var particlesForTesting: [MouseEffectParticle] { simulation.particles }
    var intervalForTesting: TimeInterval? { interval }
    #endif
}

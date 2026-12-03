import AppKit

enum MouseEffectsTests {
    static func run(root: URL) throws {
        let prefs = PreferenceStore(defaults: MemoryDefaults())
        var reduced = false, time = 10.0
        var pointer = CGPoint(x: 100, y: 150)
        var screens = [StaticEffectScreen(id: 1, frame: CGRect(x: 0, y: 0, width: 800, height: 600)),
                       StaticEffectScreen(id: 2, frame: CGRect(x: -800, y: -100, width: 800, height: 600))]
        let controller = MouseEffectsController(preferences: prefs, reducedMotion: { reduced }, screens: { screens },
            pointer: { pointer }, clock: { time }, present: { _ in }, automaticTimers: false)
        defer { controller.shutdown() }
        func move(_ dx: Double, after dt: Double = 1.0 / 60) {
            time += dt; pointer.x += dx; controller.tick()
        }
        func restartTrail() {
            controller.reconcile()
            move(60)
            assert(!controller.particlesForTesting.isEmpty)
        }
        assert(controller.panelsForTesting.isEmpty && controller.intervalForTesting == nil, "Off creates no timer or surfaces")
        prefs.set(MouseEffect.noxSparkles.rawValue, for: .mouseEffect)
        assert(controller.intervalForTesting == 1.0 / 30 && controller.panelsForTesting.isEmpty, "Enabled stationary effects only sample the pointer")
        move(100)
        assert(controller.intervalForTesting == 1.0 / 60 && controller.panelsForTesting.count == 1)
        let panel = controller.panelsForTesting[0]
        assert(panel.ignoresMouseEvents && !panel.acceptsMouseMovedEvents && !panel.canBecomeKey && !panel.canBecomeMain && panel.level == .floating)
        assert(panel.collectionBehavior.contains(.canJoinAllSpaces) && panel.collectionBehavior.contains(.fullScreenAuxiliary))
        prefs.set(StaticEffect.fireflies.rawValue, for: .staticEffect)
        prefs.set(false, for: .enabled)
        assert(controller.panelsForTesting[0] === panel && !controller.particlesForTesting.isEmpty, "Ambient selection and disabled gestures do not restart mouse effects")
        // Cross the origin continuously: particles render on either side without changing coordinates.
        move(-150); move(-150)
        assert(controller.panelsForTesting.count == 2 && controller.panelsForTesting.contains { $0.frame == screens[1].frame }, "Negative-coordinate displays retain the trail")
        move(0, after: 4)
        assert(controller.particlesForTesting.isEmpty && controller.intervalForTesting == 1.0 / 30, "Expired particles stop active drawing")
        prefs.set(MouseEffect.sparksAndSmoke.rawValue, for: .mouseEffect)
        assert(controller.panelsForTesting.isEmpty && controller.particlesForTesting.isEmpty, "Switching effects clears old surfaces")
        for _ in 0..<5 { move(30) }
        assert(controller.particlesForTesting.contains { $0.kind == .smoke } && controller.particlesForTesting.contains { $0.kind == .ember })
        prefs.set(true, for: .suspended)
        assert(controller.panelsForTesting.isEmpty && controller.intervalForTesting == nil)
        prefs.set(MouseEffect.noxSparkles.rawValue, for: .mouseEffect)
        prefs.set(false, for: .suspended); restartTrail()
        reduced = true; controller.reconcile()
        assert(controller.panelsForTesting.isEmpty && controller.intervalForTesting == nil && prefs.mouseEffect == .noxSparkles)
        reduced = false; restartTrail()
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.post(name: NSWorkspace.willSleepNotification, object: nil)
        assert(controller.intervalForTesting == nil)
        workspace.post(name: NSWorkspace.sessionDidResignActiveNotification, object: nil)
        workspace.post(name: NSWorkspace.didWakeNotification, object: nil)
        assert(controller.intervalForTesting == nil, "Waking cannot override an inactive session")
        workspace.post(name: NSWorkspace.sessionDidBecomeActiveNotification, object: nil); restartTrail()
        workspace.post(name: NSWorkspace.screensDidSleepNotification, object: nil)
        assert(controller.intervalForTesting == nil)
        workspace.post(name: NSWorkspace.screensDidWakeNotification, object: nil); restartTrail()
        screens.removeLast()
        pointer = CGPoint(x: 100, y: 150)
        NotificationCenter.default.post(name: NSApplication.didChangeScreenParametersNotification, object: nil)
        assert(controller.panelsForTesting.isEmpty && controller.particlesForTesting.isEmpty, "Topology changes clear movement and particles")
        move(100)
        assert(controller.panelsForTesting.count == 1 && controller.panelsForTesting[0].frame == screens[0].frame)
        controller.shutdown()
        prefs.set(MouseEffect.sparksAndSmoke.rawValue, for: .mouseEffect); move(100)
        assert(controller.panelsForTesting.isEmpty && controller.intervalForTesting == nil, "Late notifications cannot restart shutdown effects")

        // Exercise the real timer's ownership without depending on cursor input or granting access.
        let live = MouseEffectsController(preferences: prefs, reducedMotion: { false }, screens: { screens },
            pointer: { pointer }, present: { _ in })
        assert(live.intervalForTesting == 1.0 / 30)
        live.shutdown()
        assert(live.intervalForTesting == nil)
        try renderPreview(root: root)
        print("Mouse effects passed: independent click-through overlays, multi-display coordinates, pause/resume, idle clock, shutdown, and dark/light rendering.")
    }

    private static func renderPreview(root: URL) throws {
        let width = 1280, height = 600
        let space = CGColorSpaceCreateDeviceRGB()
        let context = CGContext(data: nil, width: width * 2, height: height * 2, bitsPerComponent: 8, bytesPerRow: width * 8,
                                space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.scaleBy(x: 2, y: 2)
        var maximumCount = 0
        for (row, effect) in [MouseEffect.sparksAndSmoke, .noxSparkles].enumerated() {
            var simulation = MouseEffectSimulation(seed: 42)
            let configuration = MouseEffectConfiguration(effect: effect)
            for frame in 0...22 {
                simulation.advance(pointer: CGPoint(x: 55 + Double(frame) * 24, y: 160 + sin(Double(frame) * 0.23) * 55),
                                   at: Double(frame) / 60, configuration: configuration)
            }
            maximumCount = max(maximumCount, simulation.particles.count)
            for column in 0...1 {
                context.saveGState()
                context.translateBy(x: CGFloat(column * 640), y: CGFloat(row * 300))
                context.clip(to: CGRect(x: 0, y: 0, width: 640, height: 300))
                context.setFillColor(CGColor(gray: column == 0 ? 0.06 : 1, alpha: 1))
                context.fill(CGRect(x: 0, y: 0, width: 640, height: 300))
                MouseEffectDrawing.draw(simulation.particles, origin: .zero, in: context)
                context.restoreGState()
            }
        }
        assert(maximumCount > 50)
        let image = context.makeImage()!
        // On the white half, at least some pixels must change: additive-only sprites fail this.
        let bytes = image.dataProvider!.data! as Data
        var coloured = 0
        for y in 0..<(height * 2) {
            for x in (width)..<(width * 2) {
                let offset = y * image.bytesPerRow + x * 4
                if bytes[offset] < 250 || bytes[offset + 1] < 250 || bytes[offset + 2] < 250 { coloured += 1 }
            }
        }
        assert(coloured > 100, "Trails remain visible on white windows")
        let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!
        try png.write(to: root.appendingPathComponent("mouse-effects-dark-and-light.png"))
    }
}

import AppKit

enum FireplaceSettingsTests {
    static func run(root: URL) throws {
        func check(_ condition: @autoclosure () -> Bool, _ message: String) { assert(condition(), message) }
        let prefs = PreferenceStore(defaults: MemoryDefaults()); prefs.set(true, for: .suspended)
        prefs.set(StaticEffect.snowStorm.rawValue, for: .staticEffect)
        let logger = FileLogger(directory: root.appendingPathComponent("logs"), maintenance: false)
        let permissions = PermissionCoordinator(checkAccessibility: { false }, checkEventPosting: { false }, requestEventPosting: { false }, checkListening: { false }, requestListening: { false }, checkScreenRecording: { false })
        let runtime = RuntimeCoordinator(preferences: prefs, permissions: permissions, logger: logger)
        let context = SettingsContext(preferences: prefs, permissions: permissions, runtime: runtime, logger: logger, login: LoginService(preferences: prefs))
        let settings = SettingsWindowController(context: context); settings.showWindow(nil)
        context.navigate?(SearchDestination(page: .visualEffects, controlID: "visualEffects.static.effect"))
        let window = settings.window!; window.layoutIfNeeded()
        defer { window.orderOut(nil); context.iconAbsorber.shutdown(); runtime.shortcuts.shutdown() }
        func views(_ v: NSView) -> [NSView] { [v] + v.subviews.flatMap(views) }
        let page = window.contentViewController!.children.flatMap(\.children).compactMap { $0 as? VisualEffectsPageController }.first!
        let toggle = page.controls["visualEffects.static.option.fireplace"] as! SnowStormOptionsControl
        let fireplaceSegment = SnowStormOptionsControl.options.firstIndex { $0.key == .stormFireplace }!
        let width = page.controls["visualEffects.static.option.fireplaceWidth"] as! NSSlider
        let height = page.controls["visualEffects.static.option.fireplaceHeight"] as! NSSlider
        let offset = page.controls["visualEffects.static.option.fireplaceOffset"] as! NSSlider
        let area = views(page.view).first { $0.identifier?.rawValue == "visualEffects.static.configuration" }!
        check(!toggle.isSelected(forSegment: fireplaceSegment) && toggle.isEnabled, "Snow Storm exposes an opt-in Fireplace segment")
        check(!width.isEnabled && width.minValue == 30 && width.maxValue == 80 && width.integerValue == 50,
              "Fireplace Width is disabled while Fireplace is off and spans thirty to eighty percent")
        check(!height.isEnabled && height.minValue == 80 && height.maxValue == 320 && height.integerValue == 158,
              "Fireplace Height is disabled while Fireplace is off and spans 80 to 320 points")
        check(!offset.isEnabled && offset.minValue == -100 && offset.maxValue == 100 && offset.integerValue == 0 &&
              offset.numberOfTickMarks == 3 && !offset.allowsTickMarkValuesOnly,
              "Fireplace Offset has continuous movement, a center tick, and a centered default")
        _ = toggle.accessibilitySegments[fireplaceSegment].accessibilityPerformPress()
        page.refreshValues(); window.layoutIfNeeded()
        check(prefs.bool(.stormFireplace) && toggle.isSelected(forSegment: fireplaceSegment), "native segmented action saves the Fireplace preference")
        check(width.isEnabled && height.isEnabled && offset.isEnabled, "turning on Fireplace enables its adjusters")
        width.integerValue = 80; _ = width.sendAction(width.action!, to: width.target)
        check(prefs.int(.stormFireplaceWidth) == 80, "the width adjuster saves its value immediately")
        height.integerValue = 260; _ = height.sendAction(height.action!, to: height.target)
        check(prefs.int(.stormFireplaceHeight) == 260, "the height adjuster saves its value immediately")
        offset.integerValue = 4; _ = offset.sendAction(offset.action!, to: offset.target)
        check(prefs.int(.stormFireplaceOffset) == 0 && offset.integerValue == 0, "offset snaps to zero near the center tick")
        offset.integerValue = 12; _ = offset.sendAction(offset.action!, to: offset.target)
        check(prefs.int(.stormFireplaceOffset) == 12, "offset remains continuous beyond the center snap zone")
        check(area.frame.height == 320 && area.bounds.contains(toggle.convert(toggle.bounds, to: area)) &&
              area.bounds.contains(width.convert(width.bounds, to: area)) &&
              area.bounds.contains(height.convert(height.bounds, to: area)) &&
              area.bounds.contains(offset.convert(offset.bounds, to: area)),
              "Fireplace controls fit the fixed-size configuration area")
        check(page.controls.filter { $0.key.hasPrefix("visualEffects.static.option.") }.values.allSatisfy {
            area.bounds.contains($0.convert($0.bounds, to: area))
        }, "all Snow Storm controls remain inside the fixed configuration area")
        check(context.catalog.search("fireplace").contains { $0.id == "visualEffects.static.option.fireplace" }, "Fireplace is searchable in Settings")
        check(context.catalog.search("fireplace width").contains { $0.id == "visualEffects.static.option.fireplaceWidth" },
              "Fireplace Width is searchable in Settings")
        check(context.catalog.search("fireplace height").contains { $0.id == "visualEffects.static.option.fireplaceHeight" },
              "Fireplace Height is searchable in Settings")
        check(context.catalog.search("fireplace offset").contains { $0.id == "visualEffects.static.option.fireplaceOffset" },
              "Fireplace Offset is searchable in Settings")
        let bitmap = area.bitmapImageRepForCachingDisplay(in: area.bounds)!
        area.cacheDisplay(in: area.bounds, to: bitmap)
        try bitmap.representation(using: .png, properties: [:])!.write(to: root.appendingPathComponent("snow-storm-fireplace-settings.png"))
        prefs.set(StaticEffect.rain.rawValue, for: .staticEffect); page.refreshValues()
        check(page.controls["visualEffects.static.option.fireplace"] == nil &&
              page.controls["visualEffects.static.option.fireplaceWidth"] == nil &&
              page.controls["visualEffects.static.option.fireplaceHeight"] == nil &&
              page.controls["visualEffects.static.option.fireplaceOffset"] == nil &&
              prefs.bool(.stormFireplace) && prefs.int(.stormFireplaceWidth) == 80 &&
              prefs.int(.stormFireplaceHeight) == 260 && prefs.int(.stormFireplaceOffset) == 12,
              "other Static effects hide fireplace controls while preserving their saved choices")
        prefs.set(StaticEffect.none.rawValue, for: .staticEffect); page.refreshValues(); window.layoutIfNeeded()
        check(views(area).contains { $0.identifier?.rawValue == "visualEffects.static.empty" } &&
              views(area).compactMap { $0 as? NSTextField }.contains { $0.stringValue == "Choose an effect for options to play with." },
              "No Effect shows a clear empty state in the configuration area")
    }
}

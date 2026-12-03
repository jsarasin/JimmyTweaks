import AppKit

/// Resolve at runtime so unsupported displays/systems leave a disabled slider.
final class DisplayBrightness {
    private typealias Get = @convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32
    private typealias Set = @convention(c) (UInt32, Float) -> Int32
    private let handle = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY)
    private var get: Get? { handle.flatMap { dlsym($0, "DisplayServicesGetBrightness") }.map { unsafeBitCast($0, to: Get.self) } }
    private var set: Set? { handle.flatMap { dlsym($0, "DisplayServicesSetBrightness") }.map { unsafeBitCast($0, to: Set.self) } }
    func read(_ display: CGDirectDisplayID) -> Double? {
        var value: Float = 0
        guard let get, set != nil, get(display, &value) == 0, value.isFinite, (0...1).contains(value) else { return nil }
        return Double(value)
    }
    func write(_ value: Double, display: CGDirectDisplayID) -> Bool {
        guard value.isFinite, let set else { return false }
        return set(display, Float(min(1, max(0, value)))) == 0
    }
    deinit { if let handle { dlclose(handle) } }
}

final class BrightnessMenuView: NSView {
    let slider = NSSlider(value: 0, minValue: 0, maxValue: 1, target: nil, action: nil)
    private let title = NSTextField(labelWithString: "Display Brightness")
    private let value = NSTextField(labelWithString: "")
    private let hardware: DisplayBrightness
    private var display: CGDirectDisplayID = 0
    private let read: (CGDirectDisplayID) -> Double?
    private let write: (Double, CGDirectDisplayID) -> Bool
    init(hardware: DisplayBrightness = DisplayBrightness(), read: ((CGDirectDisplayID) -> Double?)? = nil, write: ((Double, CGDirectDisplayID) -> Bool)? = nil) {
        self.hardware = hardware; self.read = read ?? hardware.read
        self.write = write ?? { hardware.write($0, display: $1) }
        super.init(frame: NSRect(x: 0, y: 0, width: 320, height: 62))
        autoresizingMask = [.width]
        title.font = .menuFont(ofSize: 12)
        value.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular); value.alignment = .right
        value.textColor = .secondaryLabelColor
        slider.isContinuous = true; slider.target = self; slider.action = #selector(adjust)
        slider.identifier = NSUserInterfaceItemIdentifier("mishmash.menu.brightness")
        slider.setAccessibilityLabel("Display brightness")
        for view in [title, value, slider] { addSubview(view) }
    }
    required init?(coder: NSCoder) { fatalError("Programmatic interface") }
    override func layout() {
        super.layout()
        title.frame = NSRect(x: 16, y: 38, width: bounds.width - 84, height: 18)
        value.frame = NSRect(x: bounds.width - 68, y: 38, width: 52, height: 18)
        slider.frame = NSRect(x: 16, y: 10, width: bounds.width - 32, height: 24)
    }
    func refresh(screen: NSScreen?, suspended: Bool) {
        display = (screen?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? CGMainDisplayID()
        let level = read(display)
        slider.isEnabled = level != nil && !suspended
        if let level { slider.doubleValue = level }
        value.stringValue = level.map { "\(Int(($0 * 100).rounded()))%" } ?? "—"
        toolTip = suspended ? "Resume JTweakz to adjust brightness." : level == nil ? "Brightness control is unavailable for this display or connection." : "Adjust brightness on \(screen?.localizedName ?? "the main display")."
        slider.toolTip = toolTip
    }
    @objc private func adjust() {
        guard slider.isEnabled else { return }
        if write(slider.doubleValue, display) { value.stringValue = "\(Int((slider.doubleValue * 100).rounded()))%" }
        else {
            value.stringValue = "—"; slider.isEnabled = false
            slider.toolTip = "The display did not accept the brightness change. Reopen the menu to retry."
        }
    }
}

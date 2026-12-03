import AppKit
import ApplicationServices

/// Owns AX objects and their run-loop sources on a dedicated thread. No menu text is read.
final class MenuMischiefDiscovery {
    private struct Input {
        var revision = 0
        var run = 0
        var native: CGRect?
        var pointer = CGPoint.zero // Quartz, top-left desktop coordinates
        var desktopTop: CGFloat = 0
        var trusted = false
        var excluded = Set<UInt32>()
    }
    private struct Observation {
        var root: AXUIElement
        var observer: AXObserver
    }
    private let input = Locked(Input())
    private var thread: Thread?
    var onMenus: (([MischiefMenu]) -> Void)?

    func update(native: CGRect?, pointer: CGPoint, desktopTop: CGFloat, trusted: Bool, excluded: Set<UInt32>) {
        input.withValue {
            if $0.native != native || $0.trusted != trusted { $0.revision += 1 }
            $0.native = native; $0.pointer = pointer; $0.desktopTop = desktopTop
            $0.trusted = trusted; $0.excluded = excluded
        }
    }
    func start() {
        guard thread == nil else { return }
        let run = input.withValue { $0.run += 1; return $0.run }
        let thread = Thread { [weak self] in self?.scan(run: run) }
        thread.name = "JTweakz Menu Mischief accessibility"; thread.qualityOfService = .utility
        self.thread = thread; thread.start()
    }
    func stop() {
        input.withValue { $0.run += 1; $0.revision += 1 }
        thread?.cancel(); thread = nil
    }
    deinit { stop() }

    private func scan(run: Int) {
        var observations: [pid_t: Observation] = [:]
        var known: [AXUIElement] = []
        var lastApps = -Double.infinity, lastSample = -Double.infinity
        var apps: [NSRunningApplication] = []
        var pending: [NSRunningApplication] = []
        // The callback only records events. Attribute reads happen under the bounded scan below.
        let mailbox = MenuMischiefMailbox()
        let context = Unmanaged.passUnretained(mailbox).toOpaque()
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.04)
        defer {
            for entry in observations.values {
                CFRunLoopRemoveSource(CFRunLoopGetCurrent(), AXObserverGetRunLoopSource(entry.observer), .commonModes)
            }
        }
        func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
            AXUIElementSetMessagingTimeout(element, 0.04)
            var value: CFTypeRef?
            return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
        }
        func element(_ value: CFTypeRef?) -> AXUIElement? {
            guard let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
            return (value as! AXUIElement)
        }
        func frame(_ element: AXUIElement, top: CGFloat) -> CGRect? {
            guard let p = attribute(element, kAXPositionAttribute), CFGetTypeID(p) == AXValueGetTypeID(),
                  let s = attribute(element, kAXSizeAttribute), CFGetTypeID(s) == AXValueGetTypeID() else { return nil }
            var point = CGPoint.zero, size = CGSize.zero
            guard AXValueGetValue(p as! AXValue, .cgPoint, &point), AXValueGetValue(s as! AXValue, .cgSize, &size),
                  point.x.isFinite, point.y.isFinite, size.width.isFinite, size.height.isFinite,
                  size.width > 24, size.height > 16 else { return nil }
            return MischiefMenu.desktopRect(CGRect(origin: point, size: size), desktopTop: top)
        }
        func add(_ item: AXUIElement) {
            if !known.contains(where: { CFEqual($0, item) }) { known.append(item) }
        }
        while !Thread.current.isCancelled {
            autoreleasepool {
                let state = input.snapshot
                guard state.run == run else { return }
                let now = ProcessInfo.processInfo.systemUptime
                if !state.trusted {
                    observations.values.forEach { CFRunLoopRemoveSource(CFRunLoopGetCurrent(), AXObserverGetRunLoopSource($0.observer), .commonModes) }
                    observations.removeAll(); known.removeAll(); pending.removeAll()
                    lastApps = -Double.infinity
                } else if now - lastApps > 2 {
                    apps = NSWorkspace.shared.runningApplications.filter { !$0.isTerminated && $0.processIdentifier != getpid() }
                    let pids = Set(apps.map(\.processIdentifier))
                    for pid in Array(observations.keys) where !pids.contains(pid) {
                        if let old = observations.removeValue(forKey: pid) {
                            CFRunLoopRemoveSource(CFRunLoopGetCurrent(), AXObserverGetRunLoopSource(old.observer), .commonModes)
                        }
                    }
                    pending = apps.filter { observations[$0.processIdentifier] == nil }; lastApps = now
                }
                // Spread registration across iterations instead of blocking discovery on every app at launch.
                if state.trusted {
                    for _ in 0..<4 where !pending.isEmpty {
                        let app = pending.removeFirst(), root = AXUIElementCreateApplication(app.processIdentifier)
                        AXUIElementSetMessagingTimeout(root, 0.04)
                        var observer: AXObserver?
                        if AXObserverCreate(app.processIdentifier, { _, element, name, context in
                            guard let context else { return }
                            Unmanaged<MenuMischiefMailbox>.fromOpaque(context).takeUnretainedValue().events.append((name as String, element))
                        }, &observer) == .success, let observer {
                            for name in [kAXMenuOpenedNotification, kAXMenuClosedNotification, kAXUIElementDestroyedNotification] {
                                AXObserverAddNotification(observer, root, name as CFString, context)
                            }
                            CFRunLoopAddSource(CFRunLoopGetCurrent(), AXObserverGetRunLoopSource(observer), .commonModes)
                            observations[app.processIdentifier] = Observation(root: root, observer: observer)
                        }
                    }
                }
                let events = mailbox.events; mailbox.events.removeAll()
                for (name, item) in events {
                    if name == kAXMenuOpenedNotification as String { add(item) }
                    else { known.removeAll { CFEqual($0, item) } }
                }
                guard now - lastSample > (known.isEmpty && state.native == nil ? 0.25 : 0.10) || !events.isEmpty else { return }
                lastSample = now
                let deadline = ProcessInfo.processInfo.systemUptime + 0.08
                if state.trusted {
                    var hit: AXUIElement?
                    AXUIElementCopyElementAtPosition(system, Float(state.pointer.x), Float(state.pointer.y), &hit)
                    var seeds = [hit, element(attribute(system, kAXFocusedUIElementAttribute))].compactMap { $0 }
                    if let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier, let root = observations[pid]?.root,
                       let shown = element(attribute(root, kAXShownMenuUIElementAttribute)) { seeds.append(shown) }
                    for seed in seeds {
                        var current: AXUIElement? = seed
                        for _ in 0..<8 {
                            guard ProcessInfo.processInfo.systemUptime < deadline, let node = current else { break }
                            if attribute(node, kAXRoleAttribute) as? String == kAXMenuRole as String { add(node) }
                            current = element(attribute(node, kAXParentAttribute))
                        }
                    }
                }
                let windows = Self.windows(desktopTop: state.desktopTop, excluding: state.excluded)
                var menus: [MischiefMenu] = []
                if let native = state.native, let match = MischiefMenu.match(frame: native, candidates: windows) { menus.append(match) }
                var live: [AXUIElement] = []
                for node in known.prefix(16) {
                    guard ProcessInfo.processInfo.systemUptime < deadline else { break }
                    guard attribute(node, kAXRoleAttribute) as? String == kAXMenuRole as String,
                          let rect = frame(node, top: state.desktopTop),
                          let match = MischiefMenu.match(frame: rect, candidates: windows) else { continue }
                    live.append(node)
                    if !menus.contains(where: { $0.id == match.id }) { menus.append(match) }
                }
                // Do not retain stale or closed menu elements indefinitely.
                known = live
                let pointer = CGPoint(x: state.pointer.x, y: state.desktopTop - state.pointer.y)
                for i in menus.indices where menus[i].frame.contains(pointer) {
                    menus[i].protectedRect = CGRect(x: menus[i].frame.minX, y: pointer.y - 13, width: menus[i].frame.width, height: 26)
                }
                let snapshot = Array(menus.prefix(16))
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    let current = self.input.snapshot
                    guard current.run == run, current.revision == state.revision else { return }
                    self.onMenus?(snapshot)
                }
            }
            CFRunLoopRunInMode(.defaultMode, 0.025, false)
        }
    }

    static func windows(desktopTop: CGFloat, excluding: Set<UInt32> = []) -> [MischiefMenu] {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        return list.compactMap { row in
            guard let id = row[kCGWindowNumber as String] as? UInt32, !excluding.contains(id),
                  let level = row[kCGWindowLayer as String] as? Int, level > 0, level < 500,
                  let bounds = row[kCGWindowBounds as String] as? [String: Any], let rect = CGRect(dictionaryRepresentation: bounds as CFDictionary) else { return nil }
            return MischiefMenu(id: id, frame: MischiefMenu.desktopRect(rect, desktopTop: desktopTop), level: level)
        }
    }
}

private final class MenuMischiefMailbox {
    // Accessed exclusively on the discovery thread, including AX callbacks.
    var events: [(String, AXUIElement)] = []
}

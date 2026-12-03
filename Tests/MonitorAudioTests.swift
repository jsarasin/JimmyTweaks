import AppKit

private final class MonitorCoreFixture: OutputAudioHardware {
    private let routing = Locked(AudioEndpoint(id: 7, uid: "display-output", name: "LG HDR 4K"))
    var output: AudioEndpoint { get { routing.snapshot } set { routing.withValue { $0 = newValue } } }
    var nativeVolume: Float32?
    var nativeWrites = 0
    func defaultOutput() throws -> AudioEndpoint { output }
    func gains(_ device: UInt32) throws -> [AudioGain] { nativeVolume.map { [AudioGain(channel: 0, value: $0)] } ?? [] }
    func setGain(_ device: UInt32, channel: UInt32, value: Float32) throws { nativeVolume = value; nativeWrites += 1 }
    func mutes(_ device: UInt32) throws -> [AudioMute] { [] }
    func setMute(_ device: UInt32, channel: UInt32, muted: Bool) throws { fatalError("No native mute") }
}

private final class MonitorFixture: MonitorAudioHardware {
    var display = MonitorAudioTarget(registryID: 42, name: "LG HDR 4K")
    var level = MonitorAudioLevel(current: 75, maximum: 250)
    var reads = 0, resolutions = 0
    var writes: [UInt16] = []
    var failRead = false, failWrite = false
    var afterRead: (() -> Void)?
    func target(for endpoint: AudioEndpoint) throws -> MonitorAudioTarget {
        resolutions += 1
        return try NativeMonitorAudioHardware.match(endpoint, candidates: [display])
    }
    func read(_ target: MonitorAudioTarget) throws -> MonitorAudioLevel {
        reads += 1
        if failRead { throw MonitorAudioError.invalidReply }
        afterRead?()
        return level
    }
    func write(_ target: MonitorAudioTarget, value: UInt16) throws {
        if failWrite { throw MonitorAudioError.failed }
        writes.append(value); level = MonitorAudioLevel(current: value, maximum: level.maximum)
    }
}

private final class QueuedMonitorFixture: MonitorAudioHardware {
    struct State { var level: UInt16 = 20; var writes: [UInt16] = []; var reads = 0 }
    let state = Locked(State())
    let entered = DispatchSemaphore(value: 0), resume = DispatchSemaphore(value: 0)
    let display = MonitorAudioTarget(registryID: 123, name: "LG HDR 4K")
    func target(for endpoint: AudioEndpoint) throws -> MonitorAudioTarget {
        try NativeMonitorAudioHardware.match(endpoint, candidates: [display])
    }
    func read(_ target: MonitorAudioTarget) throws -> MonitorAudioLevel {
        let first = state.withValue { $0.reads += 1; return $0.reads == 1 }
        if first {
            entered.signal()
            guard resume.wait(timeout: .now() + 3) == .success else { throw MonitorAudioError.failed }
        }
        return MonitorAudioLevel(current: state.snapshot.level, maximum: 100)
    }
    func write(_ target: MonitorAudioTarget, value: UInt16) throws {
        state.withValue { $0.writes.append(value); $0.level = value }
    }
}

enum MonitorAudioTests {
    static func run() throws {
        func rejects(_ work: () throws -> Void) {
            do { try work(); assertionFailure("Expected monitor operation to fail") } catch {}
        }
        let core = MonitorCoreFixture(), monitor = MonitorFixture()
        let audio = OutputAudioController(hardware: core, monitorHardware: monitor)
        rejects { _ = try audio.adjust(by: 0.1) }
        assert(monitor.reads == 0 && monitor.resolutions == 0, "DDC is opt-in")
        core.nativeVolume = 0.4
        _ = try audio.adjust(by: 0.1, monitorEnabled: true)
        assert(core.nativeWrites == 1 && monitor.reads == 0, "Native volume takes precedence")
        core.nativeVolume = nil
        let adjusted = try audio.adjust(by: 0.1, monitorEnabled: true)
        assert(monitor.writes == [100] && adjusted.volume == 0.4, "Scale by the reported maximum, not an assumed 100")
        _ = try audio.adjust(by: 10, monitorEnabled: true)
        assert(monitor.writes.last == 250)
        _ = try audio.adjust(by: -10, monitorEnabled: true)
        assert(monitor.writes.last == 0)
        monitor.level = MonitorAudioLevel(current: 75, maximum: 250)
        assert(try! audio.toggleMute(monitorEnabled: true).muted)
        assert(monitor.writes.last == 0)
        assert(try! !audio.toggleMute(monitorEnabled: true).muted)
        assert(monitor.writes.last == 75)
        _ = try audio.toggleMute(monitorEnabled: true)
        _ = try audio.adjust(by: 0.04, monitorEnabled: true)
        assert(monitor.writes.last == 85, "Scroll restores the saved level before adjusting")

        // External controls invalidate our saved mute rather than restoring a stale level.
        _ = try audio.toggleMute(monitorEnabled: true)
        monitor.level = MonitorAudioLevel(current: 30, maximum: 250)
        _ = try audio.toggleMute(monitorEnabled: true)
        assert(monitor.writes.last == 0)
        _ = try audio.toggleMute(monitorEnabled: true)
        assert(monitor.writes.last == 30)
        _ = try audio.toggleMute(monitorEnabled: true)
        monitor.failWrite = true
        rejects { _ = try audio.toggleMute(monitorEnabled: true) }
        monitor.failWrite = false
        _ = try audio.toggleMute(monitorEnabled: true)
        assert(monitor.writes.last == 30, "A failed restore preserves mute state for a retry")

        let writes = monitor.writes.count
        monitor.failRead = true
        rejects { _ = try audio.adjust(by: 0.1, monitorEnabled: true) }
        assert(monitor.writes.count == writes, "Failed reads never cause guessed writes")
        monitor.failRead = false; monitor.level = MonitorAudioLevel(current: 0, maximum: 0)
        rejects { _ = try audio.toggleMute(monitorEnabled: true) }
        assert(monitor.writes.count == writes)
        monitor.level = MonitorAudioLevel(current: 30, maximum: 250)
        let originalOutput = core.output
        monitor.afterRead = { core.output = AudioEndpoint(id: 8, uid: "headphones") }
        rejects { _ = try audio.adjust(by: 0.1, monitorEnabled: true) }
        assert(monitor.writes.count == writes, "Changing outputs during a DDC read cancels its write")
        core.output = originalOutput
        monitor.afterRead = { monitor.display = MonitorAudioTarget(registryID: 99, name: "LG HDR 4K") }
        rejects { _ = try audio.adjust(by: 0.1, monitorEnabled: true) }
        assert(monitor.writes.count == writes, "A replaced physical display cannot inherit an in-flight write")
        var allowed = true
        monitor.afterRead = { allowed = false }
        rejects { _ = try audio.adjust(by: 0.1, monitorEnabled: true, stillAllowed: { allowed }) }
        assert(monitor.writes.count == writes, "Disabling or suspending during a read cancels its write")
        monitor.afterRead = nil
        rejects { _ = try audio.adjust(by: 0.1, monitorEnabled: true, expectedEndpoint: AudioEndpoint(id: 99, uid: "old")) }
        rejects { _ = try audio.adjust(by: .nan, monitorEnabled: true) }
        assert(monitor.writes.count == writes)

        let fresh = OutputAudioController(hardware: core, monitorHardware: monitor)
        monitor.level = MonitorAudioLevel(current: 0, maximum: 250)
        _ = try fresh.toggleMute(monitorEnabled: true)
        assert(monitor.writes.count == writes, "Zero after relaunch has no invented restoration level")
        let match = try NativeMonitorAudioHardware.match(AudioEndpoint(id: 1, uid: "test", name: "lg hdr-4k"), candidates: [monitor.display])
        assert(match == monitor.display)
        rejects { _ = try NativeMonitorAudioHardware.match(originalOutput, candidates: [monitor.display, monitor.display]) }
        rejects { _ = try NativeMonitorAudioHardware.match(AudioEndpoint(id: 1, uid: "x", name: "LG HDR 5K"), candidates: [monitor.display]) }
        rejects { _ = try NativeMonitorAudioHardware.match(AudioEndpoint(id: 1, uid: "x"), candidates: [monitor.display]) }

        // Known DDC/CI wire examples exercise checksum, command/result, type,
        // ranges, truncation, and non-100 maxima without accessing real hardware.
        assert(NativeMonitorAudioHardware.packet(value: nil) == [0x82, 0x01, 0x62, 0x8f])
        assert(NativeMonitorAudioHardware.packet(value: 100) == [0x84, 0x03, 0x62, 0, 100, 0xbe])
        func reply(current: UInt16, maximum: UInt16, command: UInt8 = 0x62, result: UInt8 = 0) -> [UInt8] {
            var data: [UInt8] = [0x6e, 0x88, 2, result, command, 0, UInt8(maximum >> 8), UInt8(maximum & 255), UInt8(current >> 8), UInt8(current & 255)]
            data.append(data.reduce(UInt8(0x50), ^)); return data
        }
        assert(try! NativeMonitorAudioHardware.decode(reply(current: 75, maximum: 250)) == MonitorAudioLevel(current: 75, maximum: 250))
        rejects { _ = try NativeMonitorAudioHardware.decode(reply(current: 251, maximum: 250)) }
        rejects { _ = try NativeMonitorAudioHardware.decode(reply(current: 0, maximum: 0)) }
        rejects { _ = try NativeMonitorAudioHardware.decode(reply(current: 75, maximum: 250, command: 0x10)) }
        rejects { _ = try NativeMonitorAudioHardware.decode(reply(current: 75, maximum: 250, result: 1)) }
        var corrupt = reply(current: 75, maximum: 250); corrupt[10] ^= 1
        rejects { _ = try NativeMonitorAudioHardware.decode(corrupt) }
        rejects { _ = try NativeMonitorAudioHardware.decode(Array(corrupt.prefix(9))) }
        var edid = [UInt8](repeating: 0, count: 128)
        edid.replaceSubrange(0..<8, with: [0, 255, 255, 255, 255, 255, 255, 0])
        edid.replaceSubrange(54..<59, with: [0, 0, 0, 0xfc, 0])
        edid.replaceSubrange(59..<72, with: Array("LG HDR 4K\n   ".utf8))
        edid[127] = 0 &- edid.prefix(127).reduce(UInt8(0), &+)
        assert(NativeMonitorAudioHardware.productName(edid: Data(edid)) == "LG HDR 4K")
        edid[20] ^= 1
        assert(NativeMonitorAudioHardware.productName(edid: Data(edid)) == nil)
        assert(NativeMonitorAudioHardware.productName(edid: Data(edid.prefix(100))) == nil)
        assert(monitor.writes.count > 0)
        print("PASS: monitor volume opt-in, routing, scaling, mute restoration, cancellation, unique matching, and DDC wire validation")
    }

    static func queuedInput() throws {
        func settle() { _ = RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.005)) }
        for scenario in ["combine", "disable", "suspend", "switch"] {
            let prefs = PreferenceStore(defaults: MemoryDefaults())
            prefs.set(true, for: .menuBarAudio); prefs.set(true, for: .monitorAudio)
            let core = MonitorCoreFixture(), monitor = QueuedMonitorFixture()
            let bar = MenuBarController(preferences: prefs, openSettings: {}, audio: OutputAudioController(hardware: core, monitorHardware: monitor))
            defer { bar.shutdown() }
            let input = bar.audioInputForTesting!
            func wheel() {
                let event = CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1, wheel1: 1, wheel2: 0, wheel3: 0)!
                input.handle(NSEvent(cgEvent: event)!, inside: true)
            }
            wheel()
            assert(monitor.entered.wait(timeout: .now() + 1) == .success)
            for _ in 0..<10 { wheel() }
            switch scenario {
            case "disable": prefs.set(false, for: .monitorAudio)
            case "suspend": prefs.set(true, for: .suspended)
            case "switch": core.output = AudioEndpoint(id: 8, uid: "headphones", name: "Headphones"); wheel()
            default: break
            }
            monitor.resume.signal()
            let deadline = Date().addingTimeInterval(2)
            while bar.isAudioBusyForTesting && Date() < deadline { settle() }
            assert(!bar.isAudioBusyForTesting)
            if scenario == "combine" {
                assert(monitor.state.snapshot.writes == [24, 64], "A slow monitor receives one combined pending scroll command")
            } else {
                assert(monitor.state.snapshot.writes.isEmpty, "Changing configuration/routing cancels in-flight and pending monitor writes")
            }
        }
        print("PASS: slow DDC scroll coalescing and cancellation on disable, suspension, and output switching")
    }
}

import Foundation
import IOKit

struct MonitorAudioTarget: Equatable {
    let registryID: UInt64
    let name: String
    let edid: Data
    init(registryID: UInt64, name: String, edid: Data = Data()) {
        self.registryID = registryID; self.name = name; self.edid = edid
    }
}

struct MonitorAudioLevel: Equatable {
    let current: UInt16
    let maximum: UInt16
    var valid: Bool { maximum > 0 && current <= maximum }
    var scalar: Float32 { Float32(current) / Float32(maximum) }
}

protocol MonitorAudioHardware {
    func target(for endpoint: AudioEndpoint) throws -> MonitorAudioTarget
    func read(_ target: MonitorAudioTarget) throws -> MonitorAudioLevel
    func write(_ target: MonitorAudioTarget, value: UInt16) throws
}

enum MonitorAudioError: LocalizedError {
    case noMatch, ambiguous, unavailable, invalidReply, failed
    var errorDescription: String? {
        switch self {
        case .noMatch: return "No connected DDC monitor uniquely matches the current sound output."
        case .ambiguous: return "More than one monitor matches the current sound output. Monitor volume was not changed."
        case .unavailable: return "Hardware DDC volume control is unavailable for this monitor or connection."
        case .invalidReply: return "The monitor did not return a valid volume reading. Its volume was not changed."
        case .failed: return "The monitor did not accept the volume command."
        }
    }
}

/// Runs only on the status item's audio queue. Never substitutes a guessed
/// volume when reading fails, and keeps mute restoration specific to an output
/// UID and a physical registry entry (not a recyclable CoreAudio device ID).
final class MonitorAudioController {
    private let hardware: MonitorAudioHardware
    private var saved: [String: (target: MonitorAudioTarget, level: MonitorAudioLevel)] = [:]
    init(hardware: MonitorAudioHardware) { self.hardware = hardware }

    private func snapshot(_ endpoint: AudioEndpoint) throws -> (MonitorAudioTarget, MonitorAudioLevel) {
        let target = try hardware.target(for: endpoint)
        let level = try hardware.read(target)
        guard level.valid else { throw MonitorAudioError.invalidReply }
        if let previous = saved[endpoint.uid], previous.target != target || level.current != 0 || previous.level.maximum != level.maximum {
            saved.removeValue(forKey: endpoint.uid)
        }
        return (target, level)
    }
    private func write(_ value: UInt16, target: MonitorAudioTarget, endpoint: AudioEndpoint, stillValid: () throws -> Bool) throws {
        guard try stillValid(), try hardware.target(for: endpoint) == target else { throw OutputAudioError.unavailable }
        try hardware.write(target, value: value)
    }
    func adjust(_ endpoint: AudioEndpoint, by delta: Float32, stillValid: () throws -> Bool) throws -> AudioFeedback {
        guard delta.isFinite else { throw OutputAudioError.unsupported }
        let (target, current) = try snapshot(endpoint)
        let original = saved[endpoint.uid]?.level ?? current
        let next = min(1, max(0, original.scalar + delta))
        let raw = UInt16((next * Float32(current.maximum)).rounded())
        try write(raw, target: target, endpoint: endpoint, stillValid: stillValid)
        saved.removeValue(forKey: endpoint.uid)
        return AudioFeedback(volume: Float32(raw) / Float32(current.maximum), muted: false)
    }
    func toggleMute(_ endpoint: AudioEndpoint, stillValid: () throws -> Bool) throws -> AudioFeedback {
        let (target, current) = try snapshot(endpoint)
        if let previous = saved[endpoint.uid] {
            try write(previous.level.current, target: target, endpoint: endpoint, stillValid: stillValid)
            saved.removeValue(forKey: endpoint.uid)
            return AudioFeedback(volume: previous.level.scalar, muted: false)
        }
        // Zero without saved state is already silent; never invent a loud
        // restoration level after relaunch or another utility's mute action.
        guard current.current > 0 else { return AudioFeedback(volume: 0, muted: true) }
        try write(0, target: target, endpoint: endpoint, stillValid: stillValid)
        saved[endpoint.uid] = (target, current)
        return AudioFeedback(volume: current.scalar, muted: true)
    }
}

/// Apple silicon DDC/CI, using the IOAVService entry points also used by
/// MonitorControl. Symbols are resolved at runtime so unsupported macOS builds
/// fail gracefully. No helper, driver, or external executable is installed.
/// Protocol/registry reference: MonitorControl Arm64DDC.swift (MIT); see
/// Resources/MonitorControl-LICENSE.txt for the upstream notice.
final class NativeMonitorAudioHardware: MonitorAudioHardware {
    private typealias Create = @convention(c) (CFAllocator?, io_service_t) -> Unmanaged<CFTypeRef>?
    private typealias CopyEDID = @convention(c) (CFTypeRef, UnsafeMutablePointer<Unmanaged<CFData>?>) -> IOReturn
    private typealias Transfer = @convention(c) (CFTypeRef, UInt32, UInt32, UnsafeMutableRawPointer, UInt32) -> IOReturn
    private let library = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_LAZY | RTLD_LOCAL)
    private func symbol<T>(_ name: String, as type: T.Type) throws -> T {
        guard let library, let address = dlsym(library, name) else { throw MonitorAudioError.unavailable }
        return unsafeBitCast(address, to: type)
    }
    deinit { if let library { dlclose(library) } }

    static func normalizedName(_ name: String) -> String {
        name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }.map(String.init).joined()
    }
    static func match(_ endpoint: AudioEndpoint, candidates: [MonitorAudioTarget]) throws -> MonitorAudioTarget {
        let name = normalizedName(endpoint.name)
        guard !name.isEmpty else { throw MonitorAudioError.noMatch }
        let matches = candidates.filter { normalizedName($0.name) == name }
        guard matches.count <= 1 else { throw MonitorAudioError.ambiguous }
        guard let target = matches.first else { throw MonitorAudioError.noMatch }
        return target
    }
    private func property(_ entry: io_registry_entry_t, _ key: String) -> Any? {
        IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
    }
    private func edid(_ service: CFTypeRef) throws -> Data {
        let copy = try symbol("IOAVServiceCopyEDID", as: CopyEDID.self)
        var data: Unmanaged<CFData>?
        let status = copy(service, &data)
        let retained = data?.takeRetainedValue()
        guard status == KERN_SUCCESS, let retained else { throw MonitorAudioError.unavailable }
        return retained as Data
    }
    static func productName(edid: Data) -> String? {
        let bytes = [UInt8](edid)
        guard bytes.count >= 128, Array(bytes.prefix(8)) == [0, 255, 255, 255, 255, 255, 255, 0],
              bytes.prefix(128).reduce(UInt8(0), &+) == 0 else { return nil }
        for start in stride(from: 54, through: 108, by: 18) {
            if Array(bytes[start..<(start + 5)]) == [0, 0, 0, 0xfc, 0],
               let text = String(bytes: bytes[(start + 5)..<(start + 18)], encoding: .ascii) {
                let name = text.trimmingCharacters(in: .whitespacesAndNewlines.union(.controlCharacters))
                if !name.isEmpty { return name }
            }
        }
        return nil
    }
    func target(for endpoint: AudioEndpoint) throws -> MonitorAudioTarget {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("DCPAVServiceProxy"), &iterator) == KERN_SUCCESS else {
            throw MonitorAudioError.unavailable
        }
        defer { IOObjectRelease(iterator) }
        var targets: [MonitorAudioTarget] = []
        while true {
            let entry = IOIteratorNext(iterator)
            guard entry != 0 else { break }
            defer { IOObjectRelease(entry) }
            guard property(entry, "Location") as? String == "External" else { continue }
            let create = try symbol("IOAVServiceCreateWithService", as: Create.self)
            guard let service = create(kCFAllocatorDefault, entry)?.takeRetainedValue(),
                  let data = try? edid(service), let name = Self.productName(edid: data) else { continue }
            var id: UInt64 = 0
            if IORegistryEntryGetRegistryEntryID(entry, &id) == KERN_SUCCESS {
                targets.append(MonitorAudioTarget(registryID: id, name: name, edid: data))
            }
        }
        return try Self.match(endpoint, candidates: targets)
    }
    private func service(_ target: MonitorAudioTarget) throws -> CFTypeRef {
        let create = try symbol("IOAVServiceCreateWithService", as: Create.self)
        let entry = IOServiceGetMatchingService(kIOMainPortDefault, IORegistryEntryIDMatching(target.registryID))
        guard entry != 0 else { throw MonitorAudioError.unavailable }
        defer { IOObjectRelease(entry) }
        guard let service = create(kCFAllocatorDefault, entry)?.takeRetainedValue() else { throw MonitorAudioError.unavailable }
        guard try edid(service) == target.edid else { throw MonitorAudioError.unavailable }
        return service
    }
    static func packet(value: UInt16?) -> [UInt8] {
        var bytes: [UInt8]
        if let value { bytes = [0x84, 0x03, 0x62, UInt8(value >> 8), UInt8(value & 0xff)] }
        else { bytes = [0x82, 0x01, 0x62] }
        bytes.append(bytes.reduce(value == nil ? UInt8(0x6e) : UInt8(0x6e ^ 0x51), ^))
        return bytes
    }
    static func decode(_ bytes: [UInt8]) throws -> MonitorAudioLevel {
        guard bytes.count == 11, bytes[0] == 0x6e, bytes[1] == 0x88, bytes[2] == 0x02,
              bytes[3] == 0, bytes[4] == 0x62, bytes[5] == 0,
              bytes.reduce(UInt8(0x50), ^) == 0 else { throw MonitorAudioError.invalidReply }
        let level = MonitorAudioLevel(current: UInt16(bytes[8]) << 8 | UInt16(bytes[9]),
                                      maximum: UInt16(bytes[6]) << 8 | UInt16(bytes[7]))
        guard level.valid else { throw MonitorAudioError.invalidReply }
        return level
    }
    func read(_ target: MonitorAudioTarget) throws -> MonitorAudioLevel {
        let service = try service(target)
        let send = try symbol("IOAVServiceWriteI2C", as: Transfer.self)
        let receive = try symbol("IOAVServiceReadI2C", as: Transfer.self)
        for _ in 0..<3 {
            var request = Self.packet(value: nil)
            usleep(10_000)
            let sent = request.withUnsafeMutableBytes { send(service, 0x37, 0x51, $0.baseAddress!, UInt32($0.count)) }
            guard sent == KERN_SUCCESS else { continue }
            usleep(50_000)
            var reply = [UInt8](repeating: 0, count: 11)
            let received = reply.withUnsafeMutableBytes { receive(service, 0x37, 0, $0.baseAddress!, UInt32($0.count)) }
            if received == KERN_SUCCESS, let level = try? Self.decode(reply) { return level }
        }
        throw MonitorAudioError.invalidReply
    }
    func write(_ target: MonitorAudioTarget, value: UInt16) throws {
        let service = try service(target)
        let send = try symbol("IOAVServiceWriteI2C", as: Transfer.self)
        for _ in 0..<3 {
            var request = Self.packet(value: value)
            usleep(10_000)
            let result = request.withUnsafeMutableBytes { send(service, 0x37, 0x51, $0.baseAddress!, UInt32($0.count)) }
            if result == KERN_SUCCESS { return }
        }
        throw MonitorAudioError.failed
    }
}

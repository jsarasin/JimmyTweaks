import AppKit

protocol TimelySoundPlaying: AnyObject {
    var onError: ((String?) -> Void)? { get set }
    func play(named: String, volume: Float)
    func stop()
}

protocol TimelySoundClip: AnyObject {
    var volume: Float { get set }
    var deviceUID: String? { get set }
    var duration: TimeInterval { get }
    var finished: (() -> Void)? { get set }
    func play() -> Bool
    func stop()
}

private final class NativeTimelySound: NSObject, TimelySoundClip, NSSoundDelegate {
    private let sound: NSSound
    var finished: (() -> Void)?
    init?(name: String) {
        guard let sound = NSSound(contentsOf: TimelyNotificationSound.url(name), byReference: false) else { return nil }
        self.sound = sound; super.init(); sound.delegate = self
    }
    var volume: Float { get { sound.volume } set { sound.volume = newValue } }
    var deviceUID: String? { get { sound.playbackDeviceIdentifier } set { sound.playbackDeviceIdentifier = newValue } }
    var duration: TimeInterval { sound.duration }
    func play() -> Bool { sound.play() }
    func stop() { sound.stop() }
    func sound(_ sound: NSSound, didFinishPlaying flag: Bool) { finished?() }
}

/// One alert at a time. The lease belongs to a stable device UID, even if the default output changes.
final class TimelyNotificationSound: TimelySoundPlaying {
    static let names = ["Basso", "Blow", "Bottle", "Frog", "Funk", "Glass", "Hero", "Morse", "Ping", "Pop", "Purr", "Sosumi", "Submarine", "Tink"]
    static let defaultName = "Glass"
    static func url(_ name: String) -> URL { URL(fileURLWithPath: "/System/Library/Sounds").appendingPathComponent(names.contains(name) ? name : defaultName).appendingPathExtension("aiff") }
    private let hardware: OutputAudioHardware
    private let makeClip: (String) -> TimelySoundClip?
    private var clip: TimelySoundClip?
    private var device: AudioEndpoint?
    private var gains: [AudioGain] = []
    private var mutes: [AudioMute] = []
    private var appliedVolume: Float = 1
    private var watchdog: Timer?
    var onError: ((String?) -> Void)?
    init(hardware: OutputAudioHardware = CoreAudioOutputHardware(), makeClip: ((String) -> TimelySoundClip?)? = nil) {
        self.hardware = hardware; self.makeClip = makeClip ?? { NativeTimelySound(name: $0) }
    }
    func play(named name: String, volume: Float = 1) {
        stop()
        guard device == nil else { return } // Preserve an unresolved restoration for retry.
        onError?(nil)
        appliedVolume = volume.isFinite ? min(1, max(0, volume)) : 1
        guard appliedVolume > 0 else { return }
        guard let sound = makeClip(name) else { onError?("The selected notification sound could not be opened."); return }
        var softwareVolume: Float = 1
        do {
            let target = try hardware.defaultOutput()
            let originalGains = try hardware.gains(target.id), originalMutes = try hardware.mutes(target.id)
            guard !originalGains.isEmpty else { throw OutputAudioError.unsupported }
            device = target
            for gain in originalGains {
                gains.append(gain); try hardware.setGain(target.id, channel: gain.channel, value: appliedVolume)
            }
            for mute in originalMutes {
                mutes.append(mute); try hardware.setMute(target.id, channel: mute.channel, muted: false)
            }
            guard try hardware.gains(target.id).allSatisfy({ abs($0.value - appliedVolume) < 0.001 }),
                  try hardware.mutes(target.id).allSatisfy({ !$0.muted }) else { throw OutputAudioError.unsupported }
            sound.deviceUID = target.uid
        } catch {
            restoreVolume()
            // Fixed-volume outputs can still apply the selected gain to the clip.
            softwareVolume = appliedVolume
            onError?("Notification sound: " + error.localizedDescription)
        }
        sound.volume = softwareVolume
        clip = sound
        sound.finished = { [weak self, weak sound] in
            guard let self, let sound, self.clip === sound else { return }
            self.stop()
        }
        guard sound.play() else { stop(); onError?("The notification sound could not be played."); return }
        let timer = Timer(timeInterval: max(1, min(30, sound.duration + 0.5)), repeats: false) { [weak self] _ in self?.stop() }
        RunLoop.main.add(timer, forMode: .common); watchdog = timer
    }
    func stop() {
        watchdog?.invalidate(); watchdog = nil
        let previous = clip; clip = nil; previous?.finished = nil; previous?.stop()
        restoreVolume()
    }
    private func restoreVolume() {
        guard let device else { return }
        do {
            guard try hardware.endpoint(device.id) == device else {
                // The device disappeared and its numeric ID was reused; never alter its replacement.
                self.device = nil; gains = []; mutes = []; return
            }
            let currentGains = try hardware.gains(device.id), currentMutes = try hardware.mutes(device.id)
            var failedGains: [AudioGain] = [], failedMutes: [AudioMute] = []
            for gain in gains {
                guard currentGains.first(where: { $0.channel == gain.channel }).map({ abs($0.value - appliedVolume) < 0.001 }) == true else { continue }
                do { try hardware.setGain(device.id, channel: gain.channel, value: gain.value) } catch { failedGains.append(gain) }
            }
            for mute in mutes {
                guard currentMutes.first(where: { $0.channel == mute.channel })?.muted == false else { continue }
                do { try hardware.setMute(device.id, channel: mute.channel, muted: mute.muted) } catch { failedMutes.append(mute) }
            }
            gains = failedGains; mutes = failedMutes
            if gains.isEmpty && mutes.isEmpty { self.device = nil }
            else { onError?("The previous output volume could not be fully restored. Check your sound output settings.") }
        } catch { onError?("The previous output volume could not be restored: " + error.localizedDescription) }
    }
    deinit { stop() }
}

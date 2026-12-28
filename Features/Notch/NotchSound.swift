import Accelerate
import CoreAudio
import Foundation
import Synchronization

/// Turns the sound into one height for each bar, from deep to bright, 0...1.
struct NotchSpectrum {
    static let size = 2048
    /// The edges of the bands in hertz, one more than there are bars.
    static let edges: [Float] = [50, 140, 350, 800, 1800, 4500, 14000]
    static let bars = edges.count - 1

    private let rate: Float
    private let fft = vDSP.FFT(log2n: 11, radix: .radix2, ofType: DSPSplitComplex.self)!
    private let window = vDSP.window(ofType: Float.self, usingSequence: .hanningDenormalized, count: size, isHalfWindow: false)
    /// How loud each band has usually been lately. A bar shows how far above or below that it is now,
    /// so that loud and quiet songs move alike and none of them stays at the top.
    private var usual = [Float](repeating: -50, count: bars)
    private(set) var levels = [Float](repeating: 0, count: bars)

    init(rate: Double) { self.rate = Float(rate) }

    /// `seconds` is the time since the last call.
    mutating func take(_ samples: [Float], seconds: Float) {
        guard samples.count == Self.size else { return }
        let half = Self.size / 2
        let windowed = vDSP.multiply(samples, window)
        var real = [Float](repeating: 0, count: half), imaginary = real, power = real
        real.withUnsafeMutableBufferPointer { r in
            imaginary.withUnsafeMutableBufferPointer { i in
                var split = DSPSplitComplex(realp: r.baseAddress!, imagp: i.baseAddress!)
                windowed.withUnsafeBytes {
                    vDSP_ctoz($0.bindMemory(to: DSPComplex.self).baseAddress!, 2, &split, 1, vDSP_Length(half))
                }
                fft.forward(input: split, output: &split)
                vDSP.squareMagnitudes(split, result: &power)
            }
        }
        let width = rate / Float(Self.size)
        for bar in 0..<Self.bars {
            let low = max(1, Int(Self.edges[bar] / width))
            let high = min(half, max(low + 1, Int(Self.edges[bar + 1] / width)))
            let sum = power[low..<high].reduce(0, +)
            // 0 dB is about a full scale tone.
            let level = 10 * log10(sum / Float(half * half) + 1e-12)
            usual[bar] += (level - usual[bar]) * (1 - exp(-seconds / 1.5))
            // As usual is a third of the way up, 12 dB above it is full. Near silence is nothing.
            let target = level < -65 ? 0 : max(0, min(1, (level - max(usual[bar], -55) + 6) / 18))
            // Soft up and slower down, which reads as calm and still follows the beat.
            let time: Float = target > levels[bar] ? 0.13 : 0.4
            levels[bar] += (target - levels[bar]) * (1 - exp(-seconds / time))
        }
    }
}

/// Listens to what one app plays, through a Core Audio tap. Nothing is kept or sent anywhere.
/// macOS asks once for "System Audio Recording", and gives silence until it is allowed.
final class NotchTap: Sendable {
    private struct Heard {
        var levels = [Float](repeating: 0, count: NotchSpectrum.bars)
        /// When the last sound that was not pure silence arrived.
        var at = Date.distantPast
    }

    private final class Output: Sendable {
        let heard = Mutex(Heard())
    }

    private struct Session {
        var tap = AudioObjectID(kAudioObjectUnknown)
        var device = AudioObjectID(kAudioObjectUnknown)
        var proc: AudioDeviceIOProcID?
    }

    private let output = Output()
    private let session = Mutex(Session())
    private let queue = DispatchQueue(label: "dev.olsn.sno.sound", qos: .userInteractive)

    /// The bar heights right now, or nil when nothing has been heard for a moment.
    var levels: [Float]? {
        output.heard.withLock { Date.now.timeIntervalSince($0.at) < 1.5 ? $0.levels : nil }
    }

    /// False when the app has no sound of its own to listen to yet.
    func start(bundleID: String) -> Bool {
        stop()
        let processes = Self.processes(of: bundleID)
        guard !processes.isEmpty else { return false }
        var new = Session()
        let description = CATapDescription(stereoMixdownOfProcesses: processes)
        description.name = "Snø"
        description.isPrivate = true
        // The music is heard as usual.
        description.muteBehavior = .unmuted
        guard AudioHardwareCreateProcessTap(description, &new.tap) == noErr else { return false }
        let aggregate: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Snø",
            kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceTapListKey: [[
                kAudioSubTapUIDKey: description.uuid.uuidString,
                kAudioSubTapDriftCompensationKey: true,
            ]],
        ]
        var format = AudioStreamBasicDescription()
        var size = UInt32(MemoryLayout.size(ofValue: format))
        var address = Self.address(kAudioTapPropertyFormat)
        guard AudioObjectGetPropertyData(new.tap, &address, 0, nil, &size, &format) == noErr,
              format.mFormatFlags & kAudioFormatFlagIsFloat != 0, format.mSampleRate > 0,
              AudioHardwareCreateAggregateDevice(aggregate as CFDictionary, &new.device) == noErr,
              AudioDeviceCreateIOProcIDWithBlock(&new.proc, new.device, queue, Self.reader(output, format)) == noErr,
              AudioDeviceStart(new.device, new.proc) == noErr else {
            Self.destroy(new)
            return false
        }
        session.withLock { $0 = new }
        return true
    }

    func stop() {
        let old = session.withLock { session in
            defer { session = Session() }
            return session
        }
        Self.destroy(old)
        output.heard.withLock { $0 = Heard() }
    }

    private static func destroy(_ session: Session) {
        if session.device != kAudioObjectUnknown {
            if let proc = session.proc {
                AudioDeviceStop(session.device, proc)
                AudioDeviceDestroyIOProcID(session.device, proc)
            }
            AudioHardwareDestroyAggregateDevice(session.device)
        }
        if session.tap != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(session.tap) }
    }

    /// Runs on the sound's own queue.
    private static func reader(_ output: Output, _ format: AudioStreamBasicDescription) -> AudioDeviceIOBlock {
        let rate = format.mSampleRate
        var spectrum = NotchSpectrum(rate: rate)
        var recent = [Float](repeating: 0, count: NotchSpectrum.size)
        var fresh = 0
        var audible = false
        return { _, input, _, _, _ in
            let buffers = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
            guard let buffer = buffers.first, let data = buffer.mData else { return }
            let channels = max(1, Int(buffer.mNumberChannels))
            let frames = Int(buffer.mDataByteSize) / MemoryLayout<Float>.size / channels
            let samples = data.assumingMemoryBound(to: Float.self)
            // A new analysis for every 1024 frames, about 45 a second.
            for frame in 0..<frames {
                var mono: Float = 0
                for channel in 0..<channels { mono += samples[frame * channels + channel] }
                mono /= Float(channels)
                if mono != 0 { audible = true }
                recent[fresh + NotchSpectrum.size / 2] = mono
                fresh += 1
                if fresh == NotchSpectrum.size / 2 {
                    spectrum.take(recent, seconds: Float(fresh) / Float(rate))
                    let levels = spectrum.levels, now = audible ? Date.now : nil
                    output.heard.withLock {
                        $0.levels = levels
                        if let now { $0.at = now }
                    }
                    recent.replaceSubrange(0..<NotchSpectrum.size / 2, with: recent[(NotchSpectrum.size / 2)...])
                    fresh = 0
                    audible = false
                }
            }
        }
    }

    private static func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal,
                                   mElement: kAudioObjectPropertyElementMain)
    }

    /// The audio processes of an app and of its helpers.
    private static func processes(of bundleID: String) -> [AudioObjectID] {
        let system = AudioObjectID(kAudioObjectSystemObject)
        var list = address(kAudioHardwarePropertyProcessObjectList)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &list, 0, nil, &size) == noErr else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &list, 0, nil, &size, &ids) == noErr else { return [] }
        return ids.filter { id in
            var property = address(kAudioProcessPropertyBundleID)
            var name: Unmanaged<CFString>?
            var size = UInt32(MemoryLayout.size(ofValue: name))
            guard AudioObjectGetPropertyData(id, &property, 0, nil, &size, &name) == noErr,
                  let found = name?.takeRetainedValue() as String? else { return false }
            return found == bundleID || found.hasPrefix(bundleID + ".")
        }
    }
}

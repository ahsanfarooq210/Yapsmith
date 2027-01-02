import AVFoundation

/// One dictation's microphone. A capture session opens the picked mic and no other: AVAudioEngine always opens the
/// default one first, so with a Bluetooth headset it waited seconds for the headset to change format, then kept that
/// format for the Mac's own mic and heard nothing at all.
final class Mic: NSObject, AVCaptureAudioDataOutputSampleBufferDelegate, @unchecked Sendable {
    let name: String
    /// Whether any audio came. Read it after `stop`, set it only before `start`.
    var heard = false
    private let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "yapsmith.mic", qos: .userInteractive)
    private let format: AVAudioFormat
    private let boost: Bool
    private let hear: @Sendable (AVAudioPCMBuffer) -> Void
    private var converter: AVAudioConverter?
    private var loudness = Loudness()
    private var observers: [NSObjectProtocol] = []

    /// `hear` gets audio in `format`, on the audio thread. `lost`: the mic was unplugged or failed.
    @MainActor init(format: AVAudioFormat, boost: Bool, hear: @escaping @Sendable (AVAudioPCMBuffer) -> Void, lost: @escaping @MainActor () -> Void) throws {
        guard let device = Microphones.current(), let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) else {
            throw YapsmithError(message: "No microphone found. Pick one in Settings › Listening.")
        }
        (name, self.format, self.boost, self.hear) = (device.localizedName, format, boost, hear)
        super.init()
        let output = AVCaptureAudioDataOutput()
        // Floats, to boost and measure; at the recognizer's rate, so only the sample type is left to convert.
        output.audioSettings = [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: format.sampleRate, AVNumberOfChannelsKey: 1,
                                AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true, AVLinearPCMIsNonInterleaved: false]
        output.setSampleBufferDelegate(self, queue: queue)
        session.addInput(input)
        session.addOutput(output)
        for (name, object) in [(AVCaptureDevice.wasDisconnectedNotification, device as AnyObject), (AVCaptureSession.runtimeErrorNotification, session)] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: object, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, !self.observers.isEmpty else { return } // unplugging sends both; one is enough
                    self.forget()
                    lost()
                }
            })
        }
    }

    deinit { forget() }

    private func forget() {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
    }

    func start() async { await onBackground { self.session.startRunning() } }

    /// Returns once the last of the audio has been handed over.
    @MainActor func stop() async {
        forget()
        await onBackground {
            self.session.stopRunning()
            self.queue.sync {}
        }
    }

    /// Starting and stopping block for a moment, which would freeze the pill.
    private func onBackground(_ work: @escaping @Sendable () -> Void) async {
        await withCheckedContinuation { done in
            DispatchQueue.global(qos: .userInteractive).async { work(); done.resume() }
        }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sample: CMSampleBuffer, from connection: AVCaptureConnection) {
        let frames = AVAudioFrameCount(sample.numSamples)
        guard frames > 0, let description = sample.formatDescription else { return }
        let source = AVAudioFormat(cmAudioFormatDescription: description)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: source, frameCapacity: frames) else { return }
        buffer.frameLength = frames
        guard CMSampleBufferCopyPCMDataIntoAudioBufferList(sample, at: 0, frameCount: Int32(frames), into: buffer.mutableAudioBufferList) == noErr,
              let samples = buffer.floatChannelData?[0] else { return }
        heard = true
        for frame in 0..<Int(frames) {
            if let level = loudness.add(samples[frame], rate: source.sampleRate) { // before the boost, which would max it out
                DispatchQueue.main.async { MainActor.assumeIsolated { Meter.shared.add(level) } }
            }
            // Whisper mode: lift quiet speech so the recognizer hears it.
            if boost { samples[frame] = max(-1, min(1, samples[frame] * 2.5)) }
        }
        if converter == nil { converter = AVAudioConverter(from: source, to: format) }
        guard let converted = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames),
              (try? converter?.convert(to: converted, from: buffer)) != nil else { return }
        hear(converted)
    }
}

/// How loud each short slice of sound is, 0 to 1, for the waveform. Measured from the room's own noise, so a fan
/// draws nothing and a voice over it still moves the bars.
struct Loudness {
    static let slice = 0.03 // seconds; one bar
    /// What an empty and a full bar stand for in a quiet room, in dB. Speech at a Mac's own mic is about -35 to -20.
    static let quiet: Float = -52, loud: Float = -22
    /// Bars start this far over the noise, and need at least this much more to fill. The noise is the quietest recent
    /// slice: it drops at once, in the gaps between words, and creeps up by `rise` a slice (about 3 dB a second).
    static let margin: Float = 5, range: Float = 16, rise: Float = 0.1
    private var noise: Float?
    private var sum: Float = 0
    private var count = 0

    mutating func add(_ sample: Float, rate: Double) -> Float? {
        sum += sample * sample
        count += 1
        guard Double(count) >= rate * Self.slice else { return nil }
        let decibels = 10 * log10(max(sum / Float(count), 1e-10))
        (sum, count) = (0, 0)
        guard decibels > -90 else { return 0 } // the mic is still opening: not the room yet
        noise = min(decibels, (noise ?? decibels) + Self.rise)
        let empty = max(Self.quiet, noise! + Self.margin), full = max(Self.loud, empty + Self.range)
        return max(0, min(1, (decibels - empty) / (full - empty)))
    }
}

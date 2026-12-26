import AVFoundation

/// Mono audio at one sample rate.
struct AudioSegment: Sendable {
    var samples: [Float]
    let sampleRate: Double
}

/// Records the microphone into memory as mono samples. Nothing is written to disk.
///
/// The tap callback runs on an audio thread, so what it writes is guarded by a lock.
final class AudioRecorder: @unchecked Sendable {
    enum RecorderError: LocalizedError {
        case noInput
        var errorDescription: String? { "No microphone found" }
    }

    /// The microphone went away and could not be replaced. `stop()` still returns what was recorded.
    @MainActor var onInterrupted: (() -> Void)?

    /// The chosen microphone's `AVCaptureDevice.uniqueID`, or nil for the system default.
    @MainActor var microphoneID: String?

    private let lock = NSLock()
    /// More than one if the microphone changed during the recording.
    private var segments: [AudioSegment] = []
    private var latestLevel: Float = 0

    @MainActor private var engine: AVAudioEngine?
    @MainActor private var configurationObserver: (any NSObjectProtocol)?

    @MainActor init() {}

    /// Loudness of the latest audio, from 0 (silence) to 1 (loud speech).
    var level: Float { lock.withLock { latestLevel } }

    var currentSegment: Int { lock.withLock { max(0, segments.count - 1) } }

    /// The audio so far, from a time in seconds within one segment. `nil` if there is none.
    func audio(inSegment index: Int, from start: TimeInterval) -> AudioSegment? {
        lock.withLock {
            guard segments.indices.contains(index) else { return nil }
            let segment = segments[index]
            let samples = segment.samples.dropFirst(Int(start * segment.sampleRate))
            return samples.isEmpty ? nil : AudioSegment(samples: Array(samples), sampleRate: segment.sampleRate)
        }
    }

    @MainActor
    func start() throws {
        _ = stop()
        try startEngine()
    }

    @MainActor
    func stop() -> [AudioSegment] {
        stopEngine()
        return lock.withLock {
            defer { segments = [] }
            latestLevel = 0
            return segments.filter { !$0.samples.isEmpty }
        }
    }

    @MainActor
    private func startEngine() throws {
        // A new engine each time picks up the current default microphone.
        let engine = AVAudioEngine()
        let input = engine.inputNode
        // Fall back to the default while the chosen microphone is not connected.
        if let microphoneID, let device = Self.audioDevice(withID: microphoneID) {
            try input.auAudioUnit.setDeviceID(device)
        }
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw RecorderError.noInput }
        lock.withLock { segments.append(AudioSegment(samples: [], sampleRate: format.sampleRate)) }
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
            self?.append(buffer)
        }
        engine.prepare()
        do {
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            throw error
        }
        self.engine = engine

        // The engine stops when the microphone changes, for example when headphones connect.
        let id = ObjectIdentifier(engine)
        configurationObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil
        ) { [weak self] _ in
            // Not handled here: the engine must not be released inside its own notification.
            Task { @MainActor in self?.configurationChanged(engineID: id) }
        }
    }

    @MainActor
    private func stopEngine() {
        if let configurationObserver { NotificationCenter.default.removeObserver(configurationObserver) }
        configurationObserver = nil
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
    }

    @MainActor
    private func configurationChanged(engineID: ObjectIdentifier) {
        guard let engine, ObjectIdentifier(engine) == engineID, !engine.isRunning else { return }
        stopEngine()
        do { try startEngine() } catch { onInterrupted?() }
    }

    private func append(_ buffer: AVAudioPCMBuffer) {
        guard let channels = buffer.floatChannelData, buffer.frameLength > 0 else { return }
        let count = Int(buffer.format.channelCount)
        var mono = [Float](repeating: 0, count: Int(buffer.frameLength))
        for channel in 0..<count {
            for frame in mono.indices {
                mono[frame] += channels[channel][frame * buffer.stride] / Float(count)
            }
        }
        let level = Self.level(of: mono)
        lock.withLock {
            // Empty if a last buffer arrives after `stop()`.
            guard !segments.isEmpty else { return }
            segments[segments.count - 1].samples += mono
            latestLevel = level
        }
    }

    static func audioDevice(withID id: String) -> AudioDeviceID? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyTranslateUIDToDevice, mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        var uid = id as CFString
        var device = AudioDeviceID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        let status = withUnsafePointer(to: &uid) {
            AudioObjectGetPropertyData(
                AudioObjectID(kAudioObjectSystemObject), &address,
                UInt32(MemoryLayout<CFString>.size), $0, &size, &device)
        }
        return status == noErr && device != kAudioObjectUnknown ? device : nil
    }

    static func level(of samples: [Float]) -> Float {
        guard !samples.isEmpty else { return 0 }
        let meanSquare = samples.reduce(0) { $0 + $1 * $1 } / Float(samples.count)
        let decibels = 10 * log10(max(meanSquare, 1e-10))
        // Room noise is around -50 dB and close speech around -15 dB.
        return min(max((decibels + 50) / 35, 0), 1)
    }
}

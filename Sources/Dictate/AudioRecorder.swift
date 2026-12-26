import AVFoundation

/// Records the default microphone into memory as mono samples. Nothing is written to disk.
///
/// The tap callback runs on an audio thread, so the buffer is guarded by a lock.
final class AudioRecorder: @unchecked Sendable {
    struct Recording: Sendable {
        let samples: [Float]
        let sampleRate: Double
    }

    enum RecorderError: LocalizedError {
        case noInput
        var errorDescription: String? { "No microphone found" }
    }

    private let lock = NSLock()
    private var samples: [Float] = []
    private var sampleRate = 0.0
    private var engine: AVAudioEngine?

    func start() throws {
        _ = stop()
        // A new engine each time picks up the current default microphone.
        let engine = AVAudioEngine()
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw RecorderError.noInput }
        lock.withLock {
            samples.removeAll(keepingCapacity: true)
            sampleRate = format.sampleRate
        }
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
    }

    func stop() -> Recording {
        if let engine {
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
            self.engine = nil
        }
        return lock.withLock {
            defer { samples = [] }
            return Recording(samples: samples, sampleRate: sampleRate)
        }
    }

    private func append(_ buffer: AVAudioPCMBuffer) {
        guard let channels = buffer.floatChannelData else { return }
        let count = Int(buffer.format.channelCount)
        var mono = [Float](repeating: 0, count: Int(buffer.frameLength))
        for channel in 0..<count {
            for frame in mono.indices {
                mono[frame] += channels[channel][frame * buffer.stride] / Float(count)
            }
        }
        lock.withLock { samples += mono }
    }
}

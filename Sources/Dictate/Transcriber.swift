import FluidAudio
import Foundation

/// Runs Parakeet Ultra on this Mac.
actor Transcriber {
    static let sampleRate = 16_000.0
    private static let version = AsrModelVersion.ultra

    private let manager = AsrManager(config: .default)

    /// Uses the model inside the app bundle if there is one; otherwise the
    /// cached copy, downloading it on first launch.
    func load(progress: @escaping @Sendable (Double) -> Void) async throws {
        let models: AsrModels
        if let bundled = Bundle.main.resourceURL?.appendingPathComponent("SpeechModel"),
            FileManager.default.fileExists(atPath: bundled.path)
        {
            models = try AsrModels.loadLocal(from: bundled, version: Self.version)
        } else {
            models = try await AsrModels.downloadAndLoad(version: Self.version) { update in
                if case .downloading = update.phase { progress(update.fractionCompleted) }
            }
        }
        try await manager.loadModels(models)
    }

    /// - Parameter samples: mono audio at any sample rate.
    func transcribe(_ samples: [Float], sampleRate: Double) async throws -> String {
        var audio = try AudioConverter(sampleRate: Self.sampleRate).resample(samples, from: sampleRate)
        // The model rejects very short clips, so pad them with silence to one second.
        let minimum = Int(Self.sampleRate)
        if audio.count < minimum {
            audio += [Float](repeating: 0, count: minimum - audio.count)
        }
        var state = TdtDecoderState.make(decoderLayers: Self.version.decoderLayers)
        let result = try await manager.transcribe(audio, decoderState: &state)
        return result.text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

func transcribeFile(_ url: URL) async throws {
    let samples = try AudioConverter(sampleRate: Transcriber.sampleRate).resampleAudioFile(url)
    let transcriber = Transcriber()
    let clock = ContinuousClock()
    let loadTime = try await clock.measure { try await transcriber.load { _ in } }
    var text = ""
    let runTime = try await clock.measure {
        text = try await transcriber.transcribe(samples, sampleRate: Transcriber.sampleRate)
    }
    print(text)
    let seconds = Double(samples.count) / Transcriber.sampleRate
    FileHandle.standardError.write(
        Data("audio \(seconds)s, model load \(loadTime), transcription \(runTime)\n".utf8))
}

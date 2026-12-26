import FluidAudio
import Foundation

/// What was heard, with what the custom words need to correct it.
struct Transcript: Sendable {
    let text: String
    let timings: [TokenTiming]
    /// The audio at `Transcriber.sampleRate`.
    let samples: [Float]
}

/// Runs Parakeet Ultra on this Mac.
actor Transcriber {
    static let sampleRate = 16_000.0
    static let version = AsrModelVersion.ultra

    private let manager = AsrManager(config: .default)

    /// Uses the model on this Mac if there is one; otherwise downloads it.
    func load(progress: @escaping @Sendable (Double) -> Void) async throws {
        let models: AsrModels
        if let folder = SpeechModel.transcription.installedFolder {
            // Not `downloadAndLoad`, which deletes a model that fails to load and downloads it again.
            models = try AsrModels.loadLocal(from: folder, version: Self.version)
        } else {
            models = try await AsrModels.downloadAndLoad(version: Self.version) { update in
                if case .downloading = update.phase { progress(update.fractionCompleted) }
            }
        }
        try await manager.loadModels(models)
    }

    /// Lets go of the model's files, so that they can be replaced or deleted.
    func unload() async { await manager.cleanup() }

    /// - Parameter segments: consecutive parts of one recording, at any sample rates.
    func transcribe(_ segments: [AudioSegment]) async throws -> Transcript {
        let (result, samples) = try await run(segments, reuse: nil)
        return Transcript(
            text: result.text.trimmingCharacters(in: .whitespacesAndNewlines),
            timings: result.tokenTimings ?? [], samples: samples)
    }

    /// For the live preview.
    /// - Parameter reuse: the same one for each call that starts at the same place in a growing recording.
    func words(in segment: AudioSegment, reuse: BatchWindowReuseContext) async throws -> [PreviewWord] {
        let timings = try await run([segment], reuse: reuse).result.tokenTimings ?? []
        return buildWordTimings(from: timings).map { PreviewWord(text: $0.word, start: $0.startTime) }
    }

    private func run(
        _ segments: [AudioSegment], reuse: BatchWindowReuseContext?
    ) async throws -> (result: ASRResult, samples: [Float]) {
        var audio: [Float] = []
        for segment in segments {
            audio += try AudioConverter(sampleRate: Self.sampleRate)
                .resample(segment.samples, from: segment.sampleRate)
        }
        // The model rejects very short clips, so pad them with silence to one second.
        let minimum = Int(Self.sampleRate)
        if audio.count < minimum {
            audio += [Float](repeating: 0, count: minimum - audio.count)
        }
        var state = TdtDecoderState.make(decoderLayers: Self.version.decoderLayers)
        return (try await manager.transcribe(audio, decoderState: &state, reuse: reuse), audio)
    }
}

func transcribeFile(_ url: URL) async throws {
    let samples = try AudioConverter(sampleRate: Transcriber.sampleRate).resampleAudioFile(url)
    let transcriber = Transcriber()
    let clock = ContinuousClock()
    let loadTime = try await clock.measure { try await transcriber.load { _ in } }
    var text = ""
    let runTime = try await clock.measure {
        text = try await transcriber.transcribe([AudioSegment(samples: samples, sampleRate: Transcriber.sampleRate)]).text
    }
    print(text)
    let seconds = Double(samples.count) / Transcriber.sampleRate
    FileHandle.standardError.write(
        Data("audio \(seconds)s, model load \(loadTime), transcription \(runTime)\n".utf8))
}

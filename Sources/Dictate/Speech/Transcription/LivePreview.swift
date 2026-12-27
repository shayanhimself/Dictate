import FluidAudio
import Foundation

/// Transcribes a recording about once a second while it is being made.
@MainActor
final class LivePreview {
    private static let interval: Duration = .seconds(1)

    private(set) var text: [String] = []
    private var task: Task<Void, Never>?

    init(recorder: AudioRecorder, transcriber: Transcriber) {
        task = Task { [weak self] in
            var transcript = PreviewTranscript()
            var segment = 0
            var reuse = BatchWindowReuseContext()
            while true {
                // Waiting after each update, not on a fixed beat, means updates can never pile up.
                try? await Task.sleep(for: Self.interval)
                guard !Task.isCancelled else { return }
                if recorder.currentSegment != segment {
                    segment = recorder.currentSegment
                    transcript.startNewSegment()
                    reuse = BatchWindowReuseContext()
                }
                guard let audio = recorder.audio(inSegment: segment, from: transcript.readStart),
                    let words = try? await transcriber.words(in: audio, reuse: reuse)
                else { continue }
                guard !Task.isCancelled, let self else { return }

                let start = transcript.readStart
                let end = start + Double(audio.samples.count) / audio.sampleRate
                let moved = transcript.update(
                    words.map { PreviewWord(text: $0.text, start: $0.start + start) }, end: end)
                if moved { reuse = BatchWindowReuseContext() }
                self.text = transcript.text
            }
        }
    }

    /// Stops at once, so that the final transcription has the model to itself.
    func stop() { task?.cancel() }
}

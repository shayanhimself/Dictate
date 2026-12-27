import Foundation

extension CommandLineTool {
    /// `Dictate --transcribe <audio file>`
    ///
    /// Runs the speech model once and prints the text.
    static func transcribeFile(_ url: URL) async throws {
        let audio = try AudioSegment(file: url)
        let transcriber = Transcriber()
        let clock = ContinuousClock()
        let loadTime = try await clock.measure { try await transcriber.load { _ in } }
        var text = ""
        let runTime = try await clock.measure { text = try await transcriber.transcribe([audio]).text }
        print(text)
        let seconds = Double(audio.samples.count) / audio.sampleRate
        printError("audio \(seconds)s, model load \(loadTime), transcription \(runTime)")
    }
}

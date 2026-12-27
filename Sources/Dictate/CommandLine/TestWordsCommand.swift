import Foundation

extension CommandLineTool {
    /// `Dictate --test-words <word list> <sentences> <recordings folder>`
    ///
    /// Each line of the sentences file is a recording's name without extension, a tab, and what is said in it.
    static func testCustomWords(list: URL, sentences: URL, recordings: URL) async throws {
        let words = try [CustomWord].load(from: list)
        let files = try FileManager.default.contentsOfDirectory(at: recordings, includingPropertiesForKeys: nil)
        let transcriber = Transcriber()
        try await transcriber.load { _ in }
        let session = try await CustomWordCorrector.makeSession(words, models: CustomWordCorrector.loadModels())

        var score = CustomWordsScore()
        var tested = 0
        var missing: [String] = []
        var time = Duration.zero
        for line in try String(contentsOf: sentences, encoding: .utf8).split(separator: "\n") where !line.hasPrefix("#") {
            let parts = line.split(separator: "\t", maxSplits: 1).map(String.init)
            guard parts.count == 2 else { continue }
            guard let file = files.first(where: { $0.deletingPathExtension().lastPathComponent == parts[0] }) else {
                missing.append(parts[0])
                continue
            }
            let transcript = try await transcriber.transcribe([AudioSegment(file: file)])
            var corrected = ""
            time += await ContinuousClock().measure {
                corrected = await CustomWordCorrector.correct(transcript, words: words, session: session)
            }
            score.add(words: words, spoken: parts[1], heard: transcript.text, corrected: corrected)
            tested += 1
            print("\(parts[0])  spoken     \(parts[1])")
            print("\(parts[0])  heard      \(transcript.text)")
            if corrected != transcript.text { print("\(parts[0])  corrected  \(corrected)") }
            print()
        }
        if !missing.isEmpty { print("No recording for: \(missing.joined(separator: ", "))") }
        print("\(tested) sentences. Words misheard: \(score.misheard). Fixed: \(score.fixed). Wrong changes: \(score.wrongChanges).")
        if tested > 0 { print("Average time to correct: \(time / tested)") }
    }
}

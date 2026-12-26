import FluidAudio
import Foundation

/// How often the listed words were fixed, missed, or put where they were not spoken.
struct CustomWordsScore: Equatable {
    var misheard = 0
    var fixed = 0
    var wrongChanges = 0

    /// - Parameters:
    ///   - spoken: what was really said.
    ///   - heard: the transcript before correction.
    mutating func add(words: [CustomWord], spoken: String, heard: String, corrected: String) {
        for word in words.map(\.word) {
            let (spoken, heard, corrected) = (spoken.count(of: word), heard.count(of: word), corrected.count(of: word))
            let missing = max(0, spoken - heard)
            let stillMissing = max(0, spoken - corrected)
            misheard += missing
            fixed += max(0, missing - stillMissing)
            // Added where it was not spoken, or lost although it was heard correctly.
            wrongChanges += max(0, corrected - max(spoken, heard)) + max(0, stillMissing - missing)
        }
    }
}

extension String {
    fileprivate func count(of word: String) -> Int {
        var count = 0
        var rest = self[...]
        while let range = rest.range(
            of: Self.wholeWordPattern(word), options: [.regularExpression, .caseInsensitive])
        {
            count += 1
            rest = rest[range.upperBound...]
        }
        return count
    }
}

/// `Dictate --test-words <word list> <sentences> <recordings folder>`
///
/// Each line of the sentences file is a recording's name without extension, a tab, and what is said in it.
func testCustomWords(list: URL, sentences: URL, recordings: URL) async throws {
    let words = try [CustomWord].load(from: list)
    let files = try FileManager.default.contentsOfDirectory(at: recordings, includingPropertiesForKeys: nil)
    let transcriber = Transcriber()
    try await transcriber.load { _ in }
    let models: CtcModels
    if let folder = SpeechModel.customWords.installedFolder {
        models = try await CtcModels.loadDirect(from: folder)
    } else {
        models = try await CtcModels.downloadAndLoad()
    }
    let session = try await CustomWords.makeSession(words, models: models)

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
        let samples = try AudioConverter(sampleRate: Transcriber.sampleRate).resampleAudioFile(file)
        let transcript = try await transcriber.transcribe(
            [AudioSegment(samples: samples, sampleRate: Transcriber.sampleRate)])
        var corrected = ""
        time += await ContinuousClock().measure {
            corrected = await CustomWords.correct(transcript, words: words, session: session)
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

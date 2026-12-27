import Foundation

/// Mono audio at one sample rate.
struct AudioSegment: Sendable {
    var samples: [Float]
    let sampleRate: Double
}

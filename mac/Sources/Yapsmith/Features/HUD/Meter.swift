import Combine

/// The microphone's loudness for the pill's waveform, updated from the audio tap.
@MainActor
final class Meter: ObservableObject {
    static let shared = Meter()
    @Published var level: Float = 0
}

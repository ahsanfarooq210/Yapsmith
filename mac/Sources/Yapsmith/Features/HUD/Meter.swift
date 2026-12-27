import Combine
import Foundation

/// The last moments of sound from the microphone, for the pill's waveform.
@MainActor
final class Meter: ObservableObject {
    static let shared = Meter()
    /// Bars on each side of the middle one.
    nonisolated static let reach = 11
    private(set) var levels = [Float](repeating: 0, count: reach + 2) // newest first
    private var updated = Date.distantPast

    /// A bar jumps up with the sound and sinks after it, rather than flickering with every syllable.
    func add(_ level: Float, at date: Date = .now) {
        levels = [max(level, levels[0] * 0.72)] + levels.dropLast()
        updated = date
    }

    func reset() { levels = levels.map { _ in 0 } }

    /// The loudness `slices` ago, sliding from one slice to the next in between, so the wave flows at the screen's own rate.
    func level(_ slices: Int, at date: Date) -> Float {
        let slid = Float(max(0, min(1, date.timeIntervalSince(updated) / Loudness.slice)))
        return levels[slices + 1] + (levels[slices] - levels[slices + 1]) * slid
    }
}

/// How tall each bar of the waveform is, 0 to 1: the newest sound in the middle, running out to both ends.
enum Wave {
    /// Neighbouring bars differ a little, or loud speech would draw a solid block.
    private static let texture: [Float] = [1, 0.72, 0.94, 0.6, 0.86, 0.68, 0.9, 0.56, 0.8, 0.64, 0.84, 0.6]

    /// `bar`: from -reach to reach, 0 in the middle.
    static func height(_ level: Float, bar: Int) -> Float {
        let away = abs(bar), edge = Float(away) / Float(Meter.reach + 1)
        return level * texture[away % texture.count] * (1 - edge * edge)
    }
}

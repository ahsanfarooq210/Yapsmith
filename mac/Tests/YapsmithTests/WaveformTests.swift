import Foundation
import Testing
@testable import Yapsmith

struct WaveformTests {
    /// The bar drawn for a tone, after a second of the room's noise.
    private func bar(_ amplitude: Float, over noise: Float) -> Float {
        var loudness = Loudness(), bar: Float = 0
        for frame in 0..<16640 { // 26 slices of 40 ms
            bar = loudness.add((frame < 16000 ? noise : amplitude) * sin(Float(frame) * 0.3), rate: 16000) ?? bar
        }
        return bar
    }

    @Test("Louder speech draws taller bars") func louderSpeechDrawsTallerBars() {
        let soft = bar(0.01, over: 0.001), normal = bar(0.05, over: 0.001)
        #expect(soft > 0.1 && normal > soft + 0.2 && normal < 1, "speech moves the bars without filling them")
        #expect(bar(1, over: 0.001) == 1)
    }

    @Test("Room noise draws nothing, a voice over it does") func roomNoiseDrawsNothing() {
        #expect(bar(0, over: 0) == 0)
        #expect(bar(0.001, over: 0.001) == 0, "a quiet room")
        #expect(bar(0.016, over: 0.016) == 0, "a loud fan")
        #expect(bar(0.1, over: 0.016) > 0.5, "talking over the fan")
    }

    @Test("The wave slides from one moment of sound to the next") @MainActor func theWaveSlides() {
        let meter = Meter(), now = Date()
        meter.add(0.2, at: now)
        meter.add(0.8, at: now)
        #expect(meter.level(0, at: now) == 0.2, "just in: still where the last one was")
        #expect(abs(meter.level(0, at: now + Loudness.slice / 2) - 0.5) < 0.01)
        #expect(meter.level(0, at: now + 1) == 0.8 && meter.level(1, at: now + 1) == 0.2, "then it moves outward")
        #expect(meter.level(Meter.reach, at: now) == 0, "the last bar has something to slide to")
        meter.add(0, at: now)
        #expect(meter.level(0, at: now + 1) > 0.4, "sinks rather than drops")
        meter.reset()
        #expect(meter.level(0, at: now + 1) == 0)
    }

    @Test("The wave is tallest in the middle and the same both ways") func theWaveIsTallestInTheMiddle() {
        #expect(Wave.height(1, bar: 0) == 1)
        #expect((1...Meter.reach).allSatisfy { Wave.height(1, bar: $0) == Wave.height(1, bar: -$0) && Wave.height(1, bar: $0) < 1 && Wave.height(1, bar: $0) > 0 })
        #expect(Wave.height(0, bar: 3) == 0)
    }
}

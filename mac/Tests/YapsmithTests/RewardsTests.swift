import Foundation
import Testing
@testable import Yapsmith

struct RewardsTests {
    @Test("The monthly target grows by a tenth") func theMonthlyTargetGrowsByATenth() {
        #expect(Rewards.target(previous: 0) == 2_000 && Rewards.target(previous: 4_600) == 5_500, "10% more, in 500s")
    }

    @Test("Longest streak") func longestStreak() {
        let midnight = Calendar.current.startOfDay(for: .now), ago = { Calendar.current.date(byAdding: .day, value: -$0, to: midnight)! }
        #expect(Rewards.longest([ago(0), ago(1), ago(5), ago(6), ago(7)]) == 3 && Rewards.longest([]) == 0)
    }
}

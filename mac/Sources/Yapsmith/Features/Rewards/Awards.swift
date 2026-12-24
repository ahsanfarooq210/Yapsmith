import SwiftUI

/// A one-time badge, like Apple Fitness's milestones: earned once, kept for good.
struct Badge: Identifiable {
    enum Kind { case milestone, time, streak }
    let id: String
    let title: String
    let detail: String
    let symbol: String
    let kind: Kind
    let goal: Double

    var tint: Color {
        switch kind {
        case .milestone: UI.medalWords
        case .time: UI.medalTime
        case .streak: UI.medalStreak
        }
    }
}

/// A repeatable award, earned again each week, month or quarter.
enum Award: String, CaseIterable {
    case perfectWeek, bestWeek, monthChallenge, quarter

    var title: String {
        switch self {
        case .perfectWeek: "Perfect week"
        case .bestWeek: "Best week ever"
        case .monthChallenge: "Monthly challenge"
        case .quarter: "Quarter regular"
        }
    }
    var symbol: String {
        switch self {
        case .perfectWeek: "calendar.badge.checkmark"
        case .bestWeek: "chart.line.uptrend.xyaxis"
        case .monthChallenge: "target"
        case .quarter: "star.fill"
        }
    }
    var period: String {
        switch self {
        case .perfectWeek, .bestWeek: "Weekly"
        case .monthChallenge: "Monthly"
        case .quarter: "Quarterly"
        }
    }
}

import SwiftUI

/// The streak with this week's days as dots, on Home and at the top of Rewards.
struct StreakCard: View {
    @ObservedObject var rewards: Rewards
    var onOpen: (() -> Void)? = nil

    var body: some View {
        let streak = rewards.streak
        HStack(spacing: 16) {
            Medal(symbol: "flame.fill", tint: UI.medalStreak, earned: streak > 0, size: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(streak == 1 ? "1-day streak" : "\(streak)-day streak").font(.headline).foregroundStyle(UI.ink)
                Text(streak == 0 ? "Dictate today to start one" : "Longest: \(rewards.longestStreak) days")
                    .font(.callout).foregroundStyle(UI.secondary)
            }
            Spacer(minLength: 12)
            HStack(spacing: 6) {
                ForEach(rewards.weekDays, id: \.date) { day in
                    VStack(spacing: 4) {
                        Circle().fill(day.used ? UI.medalStreak : UI.track).frame(width: 14, height: 14)
                        if onOpen == nil { Text(day.date.formatted(.dateTime.weekday(.narrow))).font(.caption2).foregroundStyle(UI.tertiary) }
                    }
                }
            }
            .accessibilityElement().accessibilityLabel("\(rewards.weekDays.filter(\.used).count) days used this week")
            if let onOpen {
                let recent = Rewards.badges.filter { rewards.earnedDate($0) != nil }
                    .sorted { rewards.earnedDate($0)! > rewards.earnedDate($1)! }.prefix(3)
                HStack(spacing: -8) {
                    ForEach(Array(recent)) { Medal(symbol: $0.symbol, tint: $0.tint, size: 30) }
                }
                Button("Rewards", action: onOpen).buttonStyle(.link).foregroundStyle(UI.accentText)
            }
        }
        .card(padding: 16)
    }
}

import SwiftUI

/// Apple Fitness–style awards page: streak, this period's awards, then every badge.
struct RewardsView: View {
    @ObservedObject var rewards: Rewards
    private let columns = [GridItem(.adaptive(minimum: 132), spacing: 12, alignment: .top)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                PageHeader(title: "Rewards", subtitle: "Badges for making Yapsmith a habit. Counted on this Mac only.")
                StreakCard(rewards: rewards)
                section("Weekly, monthly and quarterly") {
                    ForEach(Award.allCases, id: \.self) { award in
                        let (progress, line) = rewards.progress(award), count = rewards.count(award)
                        cell(Medal(symbol: award.symbol, tint: UI.medalAward, earned: count > 0, progress: progress),
                             title: award.title, line: count > 0 ? "Earned \(count == 1 ? "once" : "\(count) times") · \(line)" : line)
                    }
                }
                section("Milestones") { badges([.milestone, .time]) }
                section("Streaks") { badges([.streak]) }
            }
            .columnPage()
        }
    }

    private func badges(_ kinds: [Badge.Kind]) -> some View {
        ForEach(Rewards.badges.filter { kinds.contains($0.kind) }) { badge in
            let date = rewards.earnedDate(badge)
            cell(Medal(symbol: badge.symbol, tint: badge.tint, earned: date != nil, progress: min(1, rewards.value(badge) / badge.goal)),
                 title: badge.title, line: date.map { "Earned \($0.formatted(date: .abbreviated, time: .omitted))" } ?? badge.detail)
        }
    }

    private func section(_ title: String, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.headline)
            LazyVGrid(columns: columns, alignment: .leading, spacing: 18, content: content)
        }
    }

    private func cell(_ medal: Medal, title: String, line: String) -> some View {
        VStack(spacing: 8) {
            medal
            Text(title).font(.callout.weight(.medium)).foregroundStyle(UI.ink)
            Text(line).font(.caption).foregroundStyle(UI.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

import SwiftUI

/// A round medal: coloured once earned, grey with a progress ring until then.
struct Medal: View {
    let symbol: String
    let tint: Color
    var earned = true
    var progress: Double = 0
    var size: CGFloat = 64

    var body: some View {
        ZStack {
            if earned {
                Circle().fill(LinearGradient(colors: [tint.opacity(0.7), tint], startPoint: .top, endPoint: .bottom))
                Circle().strokeBorder(.white.opacity(0.35), lineWidth: max(1.5, size * 0.04)).padding(size * 0.08)
            } else {
                Circle().fill(UI.track)
                if progress > 0 {
                    Circle().trim(from: 0, to: progress).stroke(tint, style: StrokeStyle(lineWidth: max(2, size * 0.05), lineCap: .round))
                        .rotationEffect(.degrees(-90)).padding(size * 0.03)
                }
            }
            Image(systemName: symbol).font(.system(size: size * 0.38, weight: .semibold))
                .foregroundStyle(earned ? .white : UI.tertiary)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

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

/// The medal spins in and confetti falls; clicking opens Rewards.
struct CelebrationView: View {
    let item: Celebration.Item
    let more: Int
    let open: () -> Void
    @State private var shown = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 28).fill(.black.opacity(0.94))
                .overlay(RoundedRectangle(cornerRadius: 28).strokeBorder(.white.opacity(0.12)))
            Confetti(colors: [item.tint, UI.medalWords, UI.medalTime, UI.medalStreak, UI.medalAward], falling: shown)
                .clipShape(RoundedRectangle(cornerRadius: 28))
            VStack(spacing: 10) {
                Text(item.heading).font(.system(size: 13, weight: .semibold)).foregroundStyle(item.tint).textCase(.uppercase)
                Medal(symbol: item.symbol, tint: item.tint, size: 120)
                    .scaleEffect(shown ? 1 : 0.2)
                    .rotation3DEffect(.degrees(shown ? 0 : 540), axis: (x: 0, y: 1, z: 0))
                    .shadow(color: item.tint.opacity(0.6), radius: shown ? 24 : 0)
                    .padding(.vertical, 6)
                Text(item.title).font(.system(size: 22, weight: .bold)).foregroundStyle(.white)
                Text(item.detail).font(.system(size: 13)).foregroundStyle(.white.opacity(0.7))
                if more > 0 { Text("+\(more) more in Rewards").font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.6)) }
            }
            .multilineTextAlignment(.center)
            .padding(24)
            .opacity(shown ? 1 : 0)
        }
        .environment(\.colorScheme, .dark)
        .contentShape(Rectangle())
        .onTapGesture(perform: open)
        .onAppear { withAnimation(.spring(response: 0.9, dampingFraction: 0.65)) { shown = true } }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

/// Paper bits that drop from above the card once `falling` turns on.
private struct Confetti: View {
    let colors: [Color]
    let falling: Bool
    // Fixed scatter so every celebration looks the same and nothing re-randomizes on redraw.
    private let bits: [(x: CGFloat, delay: Double, spin: Double, width: CGFloat)] = (0..<36).map { index in
        let seed = Double(index)
        return (CGFloat((seed * 0.618).truncatingRemainder(dividingBy: 1)), (seed * 0.37).truncatingRemainder(dividingBy: 0.6),
                (seed * 97).truncatingRemainder(dividingBy: 360), index.isMultiple(of: 3) ? 10 : 6)
    }

    var body: some View {
        GeometryReader { box in
            ForEach(bits.indices, id: \.self) { index in
                let bit = bits[index]
                RoundedRectangle(cornerRadius: 1.5).fill(colors[index % colors.count])
                    .frame(width: bit.width, height: 4)
                    .rotationEffect(.degrees(falling ? bit.spin + 360 : bit.spin))
                    .position(x: bit.x * box.size.width, y: falling ? box.size.height + 20 : -20)
                    .animation(.easeIn(duration: 2.2).delay(bit.delay), value: falling)
            }
        }
        .allowsHitTesting(false)
    }
}
